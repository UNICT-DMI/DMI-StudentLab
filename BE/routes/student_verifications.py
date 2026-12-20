"""Badge «studente verificato»: richiesta dello studente e decisione di un amministratore.

In più: l'admin può chiedere informazioni (percorso, matricola, certificato…), lo studente risponde
dall'app con allegati, e tutto resta nella conversazione della richiesta (verification_messages).
Regole e controlli in services/student_verification.py.
"""
from services.admin_permissions import staff_can
import logging
import re
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import ADMIN_ROLES, get_admin_user, get_current_user
from core.config import settings
from models.user import User, UserAcademicPath
from models.verification_message import (AcademicEmailDomain, InstitutionalEmailCode, VerificationAttachment,
                                         VerificationMessage)
from services import student_verification as sv
from services.notification import create_notification
from services.private_blob import delete_private_blob, private_blob_response

router = APIRouter(prefix='/student-verifications', tags=['Student verifications'])
log = logging.getLogger(__name__)
ERROR = 'Non è stato possibile completare l\'operazione. Riprova tra qualche minuto.'


@contextmanager
def _guard(db: Session, action: str, **ids):
    """Dettaglio tecnico nei log di Vercel, all'app una frase semplice."""
    try:
        yield
    except HTTPException:
        raise
    except Exception:
        db.rollback()
        log.exception('Verifica studenti: %s non riuscito %s', action, ids)
        raise HTTPException(500, ERROR)


class Decision(BaseModel):
    approved: bool
    reason: str | None = Field(default=None, max_length=500)


class EmailSend(BaseModel):
    local_part: str = Field(min_length=1, max_length=120)
    domain: str = Field(min_length=4, max_length=255)


class EmailConfirm(BaseModel):
    code: str = Field(min_length=6, max_length=6, pattern=r'^[0-9]{6}$')


class InfoRequest(BaseModel):
    items: list[str] = Field(default_factory=list)
    message: str = Field(min_length=3, max_length=1500)
    due_days: int | None = Field(default=None, ge=3, le=60)


def _name(user: User | None) -> str:
    if user is None:
        return 'Amministratore'
    return f'{user.first_name or ""} {user.last_name or ""}'.strip() or 'Utente'


def message_data(message: VerificationMessage, author: User | None, attachments: list) -> dict:
    items = sv.clean_items(sv.loads(message.requested_items, []))
    return {
        'id': message.id,
        'kind': message.kind,
        'body': message.body or '',
        'items': [{'key': key, 'label': sv.ITEMS[key]} for key in items],
        'answers': sv.loads(message.answers, {}),
        'due_at': message.due_at.isoformat() if message.due_at else None,
        'created_at': message.created_at.isoformat() if message.created_at else None,
        'author_name': _name(author) if message.author_id else 'StudentLab',
        'attachments': [{
            'id': a.id, 'name': a.original_name, 'size': a.size, 'content_type': a.content_type,
            'deleted': a.deleted_at is not None, 'url': f'/student-verifications/attachments/{a.id}',
        } for a in attachments],
    }


def _thread(db: Session, user_id: int) -> list[dict]:
    messages = (db.query(VerificationMessage).filter(VerificationMessage.user_id == user_id)
                .order_by(VerificationMessage.created_at.asc(), VerificationMessage.id.asc()).all())
    if not messages:
        return []
    ids = [m.id for m in messages]
    files = (db.query(VerificationAttachment).filter(VerificationAttachment.message_id.in_(ids))
             .order_by(VerificationAttachment.id).all())
    by_message: dict[int, list] = {}
    for item in files:
        by_message.setdefault(item.message_id, []).append(item)
    author_ids = {m.author_id for m in messages if m.author_id}
    authors = {u.id: u for u in db.query(User).filter(User.id.in_(author_ids)).all()} if author_ids else {}
    return [message_data(m, authors.get(m.author_id), by_message.get(m.id, [])) for m in messages]


def _last_request(db: Session, user_id: int) -> VerificationMessage | None:
    return (db.query(VerificationMessage)
            .filter(VerificationMessage.user_id == user_id, VerificationMessage.kind == 'request')
            .order_by(VerificationMessage.created_at.desc(), VerificationMessage.id.desc()).first())


def _notify(db: Session, user_id: int, title: str, message: str, actor_id: int | None = None):
    create_notification(db, user_id=user_id, notification_type='system', title=title, message=message[:500],
                        actor_user_id=actor_id, resource_type='user', resource_id=user_id, commit=False)


def _close_expired(db: Session, user: User) -> bool:
    """Richiesta d'informazioni scaduta senza risposta: si chiude e lo studente può farne una nuova."""
    if user.student_verification_status != 'info_requested':
        return False
    request = _last_request(db, user.id)
    if request is None or not sv.is_expired(request.due_at):
        return False
    user.student_verification_status = 'closed'
    db.add(VerificationMessage(user_id=user.id, kind='system',
                               body='Richiesta chiusa: nessuna risposta entro la scadenza.'))
    _notify(db, user.id, 'Verifica del profilo chiusa',
            'La richiesta di informazioni è scaduta. Puoi richiedere di nuovo la verifica dal profilo.')
    return True


async def _purge_old_files(db: Session) -> None:
    """90 giorni dopo la decisione: via gli allegati e la matricola (ci serve solo per decidere)."""
    limit = datetime.now(timezone.utc) - timedelta(days=sv.RETENTION_DAYS)
    decided = (db.query(VerificationMessage.user_id)
               .filter(VerificationMessage.kind.in_(('decision', 'system')),
                       VerificationMessage.created_at < limit).distinct().all())
    user_ids = [row[0] for row in decided]
    if not user_ids:
        return
    still_open = {u.id for u in db.query(User.id).filter(User.id.in_(user_ids),
                                                        User.student_verification_status.in_(sv.OPEN_STATES))}
    user_ids = [uid for uid in user_ids if uid not in still_open]
    if not user_ids:
        return
    replies = (db.query(VerificationMessage)
               .filter(VerificationMessage.user_id.in_(user_ids), VerificationMessage.kind == 'reply',
                       VerificationMessage.created_at < limit).all())
    for reply in replies:
        answers = sv.loads(reply.answers, {})
        if 'matricola' in answers:
            answers.pop('matricola')
            reply.answers = sv.dumps(answers)
        for item in db.query(VerificationAttachment).filter(VerificationAttachment.message_id == reply.id,
                                                            VerificationAttachment.deleted_at.is_(None)):
            try:
                await delete_private_blob(item.stored_name)
            except Exception:
                log.warning('Verifica studenti: allegato %s non cancellato da Blob', item.id, exc_info=True)
                continue
            item.deleted_at = datetime.now(timezone.utc)
    db.commit()


def _send_email(user: User, subject: str, text: str) -> None:
    try:
        from services.mail_service import send_transactional_email
        send_transactional_email(to_email=user.email, subject=subject, text=text)
    except Exception:
        log.warning('Verifica studenti: email a utente %s non inviata', user.id, exc_info=True)


def student_domains(db: Session, user: User) -> list[AcademicEmailDomain]:
    """Domini «studenti» dell'ateneo dichiarato (percorsi e profilo), per codice o per nome."""
    paths = db.query(UserAcademicPath.university, UserAcademicPath.university_code).filter(
        UserAcademicPath.user_id == user.id).all()
    keys = sv.university_keys(user.university, *[p[0] for p in paths], *[p[1] for p in paths])
    if not keys:
        return []
    rows = db.query(AcademicEmailDomain).filter(AcademicEmailDomain.kind == 'students').all()
    return [r for r in rows if sv.university_keys(r.university_code, r.university) & keys]


def _email_info(user: User) -> dict | None:
    if not getattr(user, 'institutional_email_verified_at', None):
        return None
    return {'domain': user.institutional_email_domain, 'verified_at': user.institutional_email_verified_at.isoformat()}


# ---------------------------------------------------------------- studente

@router.post('/request')
def request_verification(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    if user.role != 'student':
        raise HTTPException(403, 'Solo gli studenti possono richiedere il badge studente verificato.')
    if user.student_verification_status in sv.OPEN_STATES + ('verified',):
        raise HTTPException(409, 'Verifica già richiesta o completata.')
    if not user.first_name or not user.last_name or not user.email:
        raise HTTPException(400, 'Completa nome, cognome ed email nel profilo.')
    user.student_verification_status = 'pending'
    db.commit()
    return {'status': 'pending'}


@router.get('/me')
def my_verification(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    with _guard(db, 'stato studente', user=user.id):
        if _close_expired(db, user):
            db.commit()
        request = _last_request(db, user.id) if user.student_verification_status == 'info_requested' else None
        return {
            'status': user.student_verification_status or 'none',
            'request': message_data(request, None, []) if request else None,
            'profile': {'university': user.university, 'department': user.department, 'course': user.course},
            'email_domains': [d.domain for d in student_domains(db, user)],
            'institutional_email': _email_info(user),
            'messages': _thread(db, user.id),
            'limits': {'max_files': sv.MAX_FILES, 'max_file_mb': sv.MAX_FILE_SIZE // (1024 * 1024),
                       'formats': ['pdf', 'jpg', 'jpeg', 'png']},
        }


@router.post('/me/email/send')
def send_email_code(body: EmailSend, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Codice di 6 cifre all'email dell'ateneo. Non salviamo l'indirizzo: solo impronta e dominio."""
    if user.role != 'student':
        raise HTTPException(403, 'La verifica con l\'email dell\'ateneo è per gli studenti.')
    if user.student_verification_status == 'verified':
        raise HTTPException(409, 'Il tuo profilo è già verificato.')
    try:
        domain = sv.clean_domain(body.domain)
    except ValueError as error:
        raise HTTPException(422, str(error))
    with _guard(db, 'invio codice email', user=user.id):
        allowed = [d.domain for d in student_domains(db, user)]
        if not any(sv.domain_matches(domain, a) for a in allowed):
            raise HTTPException(422, 'Questo dominio non è quello del tuo ateneo.')
    try:
        email = sv.build_email(body.local_part, domain)
    except ValueError as error:
        raise HTTPException(422, str(error))
    now = datetime.now(timezone.utc)
    with _guard(db, 'invio codice email', user=user.id):
        record = db.get(InstitutionalEmailCode, user.id)
        if record is not None:
            window = record.window_started_at if record.window_started_at.tzinfo else \
                record.window_started_at.replace(tzinfo=timezone.utc)
            last = record.last_sent_at if record.last_sent_at.tzinfo else record.last_sent_at.replace(tzinfo=timezone.utc)
            if now - last < timedelta(seconds=sv.RESEND_SECONDS):
                wait = sv.RESEND_SECONDS - int((now - last).total_seconds())
                raise HTTPException(429, f'Aspetta {wait} secondi prima di chiedere un nuovo codice.')
            if now - window >= timedelta(hours=1):
                record.sends, record.window_started_at = 0, now
            if record.sends >= sv.SENDS_PER_HOUR:
                raise HTTPException(429, 'Hai chiesto troppi codici: riprova tra un\'ora.')
        else:
            record = InstitutionalEmailCode(user_id=user.id, sends=0, window_started_at=now)
            db.add(record)
        code = sv.new_code()
        record.email_hash = sv.keyed_hash(settings.secret_key, 'institutional-email', email)
        record.domain = domain
        record.code_hash = sv.keyed_hash(settings.secret_key, 'institutional-code', user.id, code)
        record.expires_at = now + timedelta(minutes=sv.CODE_TTL_MINUTES)
        record.attempts = 0
        record.sends = (record.sends or 0) + 1
        record.last_sent_at = now
        db.commit()
    try:
        from services.mail_service import send_transactional_email
        send_transactional_email(
            to_email=email, subject=f'StudentLab: il tuo codice è {code}',
            text=(f'Il tuo codice per verificare l\'email dell\'ateneo su StudentLab è: {code}\n\n'
                  f'Vale {sv.CODE_TTL_MINUTES} minuti. Se non l\'hai chiesto tu, ignora questa email.'))
    except Exception:
        log.exception('Verifica studenti: codice email non inviato a utente %s', user.id)
        raise HTTPException(502, 'Non siamo riusciti a inviare il codice. Riprova tra qualche minuto.')
    log.info('Verifica studenti: codice inviato a utente %s su %s', user.id, domain)
    return {'sent_to': f'•••@{domain}', 'expires_in': sv.CODE_TTL_MINUTES * 60, 'resend_in': sv.RESEND_SECONDS}


@router.post('/me/email/confirm')
def confirm_email_code(body: EmailConfirm, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    with _guard(db, 'conferma codice email', user=user.id):
        record = db.get(InstitutionalEmailCode, user.id)
        if record is None:
            raise HTTPException(404, 'Chiedi prima un codice.')
        if sv.is_expired(record.expires_at):
            raise HTTPException(410, 'Il codice è scaduto: chiedine uno nuovo.')
        if record.attempts >= sv.CODE_MAX_ATTEMPTS:
            raise HTTPException(429, 'Troppi tentativi: chiedi un nuovo codice.')
        import hmac
        expected = sv.keyed_hash(settings.secret_key, 'institutional-code', user.id, body.code)
        if not hmac.compare_digest(expected, record.code_hash):
            record.attempts += 1
            db.commit()
            left = sv.CODE_MAX_ATTEMPTS - record.attempts
            raise HTTPException(422, f'Codice sbagliato. Tentativi rimasti: {left}.' if left > 0
                                else 'Troppi tentativi: chiedi un nuovo codice.')
        used = db.query(User.id).filter(User.institutional_email_hash == record.email_hash,
                                        User.id != user.id).first()
        if used:
            raise HTTPException(409, 'Questa email è già stata usata per verificare un altro account.')
        user.institutional_email_domain = record.domain
        user.institutional_email_verified_at = datetime.now(timezone.utc)
        user.institutional_email_hash = record.email_hash
        db.delete(record)
        if user.student_verification_status in (None, '', 'none', 'rejected', 'closed'):
            user.student_verification_status = 'pending'
        db.add(VerificationMessage(user_id=user.id, kind='system',
                                   body=f'Email dell\'ateneo confermata ({record.domain}).'))
        admins = db.query(User.id).filter(User.role.in_(tuple(ADMIN_ROLES)), User.is_active.is_(True)).all()
        for (admin_id,) in admins:
            _notify(db, admin_id, 'Verifica studente: email dell\'ateneo confermata',
                    f'{_name(user)} ha confermato l\'email {record.domain}.', actor_id=user.id)
        db.commit()
        return {'status': user.student_verification_status, 'institutional_email': _email_info(user)}


@router.post('/me/reply')
async def reply(message: str = Form(default='', max_length=1500),
                matricola: str = Form(default='', max_length=40),
                university: str = Form(default='', max_length=255),
                department: str = Form(default='', max_length=255),
                course: str = Form(default='', max_length=255),
                institutional_email: str = Form(default='', max_length=255),
                files: list[UploadFile] | None = File(default=None),
                db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    if _close_expired(db, user):
        db.commit()
        raise HTTPException(409, 'La richiesta è scaduta: puoi richiedere di nuovo la verifica dal profilo.')
    if user.student_verification_status != 'info_requested':
        raise HTTPException(409, 'Non ci sono richieste a cui rispondere.')
    request = _last_request(db, user.id)
    items = sv.clean_items(sv.loads(request.requested_items, [])) if request else []
    uploads = [f for f in (files or []) if f is not None and (f.filename or '').strip()]
    if len(uploads) > sv.MAX_FILES:
        raise HTTPException(422, f'Puoi allegare al massimo {sv.MAX_FILES} file.')
    if sv.mentions_identity_document(message):
        raise HTTPException(422, sv.IDENTITY_MESSAGE)

    answers: dict[str, str] = {}
    try:
        value = sv.clean_matricola(matricola)
    except ValueError as error:
        raise HTTPException(422, str(error))
    if value:
        answers['matricola'] = value
    for key, text in (('university', university), ('department', department), ('course', course)):
        if text.strip():
            answers[key] = text.strip()
    email = institutional_email.strip().lower()
    if email:
        if not re.fullmatch(r'[^@\s]+@[^@\s]+\.[a-z]{2,}', email):
            raise HTTPException(422, 'L\'email istituzionale non è valida.')
        # Per UNICT la parte prima della @ è il codice fiscale: resta solo il dominio.
        answers['institutional_email'] = sv.mask_email(email)

    missing = []
    if 'matricola' in items and 'matricola' not in answers:
        missing.append('la matricola')
    if 'path' in items and not ({'university', 'course'} <= answers.keys()):
        missing.append('ateneo e corso')
    if 'institutional_email' in items and 'institutional_email' not in answers:
        missing.append('l\'email istituzionale')
    if 'certificate' in items and not uploads:
        missing.append('il certificato d\'iscrizione o il libretto')
    if missing:
        raise HTTPException(422, 'Manca ' + ', '.join(missing) + '.')

    checked = []
    for upload in uploads:
        content = await upload.read(sv.MAX_FILE_SIZE + 1)
        try:
            extension, mime = sv.check_file(upload.filename or '', content)
        except ValueError as error:
            raise HTTPException(422, f'{upload.filename}: {error}')
        checked.append((upload.filename or f'allegato{extension}', content, extension, mime))

    stored_names: list[str] = []
    try:
        record = VerificationMessage(user_id=user.id, author_id=user.id, kind='reply',
                                     body=message.strip() or None, answers=sv.dumps(answers))
        db.add(record)
        db.flush()
        for name, content, extension, mime in checked:
            stored = await sv.store_file(user.id, content, extension, mime)
            stored_names.append(stored)
            db.add(VerificationAttachment(message_id=record.id, stored_name=stored, original_name=name[:200],
                                          content_type=mime, size=len(content)))
        # Il percorso indicato aggiorna anche il profilo.
        for key in ('university', 'department', 'course'):
            if key in answers:
                setattr(user, key, answers[key][:255])
        user.student_verification_status = 'answered'
        admins = db.query(User.id).filter(User.role.in_(tuple(ADMIN_ROLES)), User.is_active.is_(True)).all()
        for (admin_id,) in admins:
            _notify(db, admin_id, 'Risposta per una verifica studente',
                    f'{_name(user)} ha risposto alla richiesta di informazioni.', actor_id=user.id)
        db.commit()
    except HTTPException:
        raise
    except Exception:
        db.rollback()
        for stored in stored_names:
            try:
                await delete_private_blob(stored)
            except Exception:
                pass
        log.exception('Verifica studenti: risposta di %s non salvata', user.id)
        raise HTTPException(500, ERROR)
    return {'status': 'answered', 'messages': _thread(db, user.id)}


@router.get('/attachments/{attachment_id}')
async def download_attachment(attachment_id: int, db: Session = Depends(get_db),
                              user: User = Depends(get_current_user)):
    item = db.get(VerificationAttachment, attachment_id)
    message = db.get(VerificationMessage, item.message_id) if item else None
    if item is None or message is None:
        raise HTTPException(404, 'File non disponibile.')
    if message.user_id != user.id and not staff_can(user, 'utenti'):
        raise HTTPException(404, 'File non disponibile.')
    if item.deleted_at is not None:
        raise HTTPException(410, 'Il file è stato cancellato dopo la conclusione della verifica.')
    log.info('Verifica studenti: allegato %s aperto da utente %s', item.id, user.id)
    return await private_blob_response(stored_name=item.stored_name, original_name=item.original_name,
                                       mime_type=item.content_type, inline=True)


# ---------------------------------------------------------------- amministratori

@router.get('/admin/pending')
def pending(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    users = db.query(User).filter(User.student_verification_status == 'pending').order_by(User.id).all()
    return [{'id': item.id, 'first_name': item.first_name, 'last_name': item.last_name,
             'email': item.email} for item in users]


@router.get('/admin/requests')
async def admin_requests(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'elenco richieste'):
        users = (db.query(User).filter(User.student_verification_status.in_(sv.OPEN_STATES))
                 .order_by(User.id).all())
        changed = False
        for user in users:
            changed = _close_expired(db, user) or changed
        if changed:
            db.commit()
    try:
        await _purge_old_files(db)
    except Exception:
        db.rollback()
        log.warning('Verifica studenti: pulizia allegati non riuscita', exc_info=True)
    with _guard(db, 'elenco richieste'):
        result = []
        for user in users:
            if user.student_verification_status not in sv.OPEN_STATES:
                continue
            result.append({
                'id': user.id, 'first_name': user.first_name, 'last_name': user.last_name,
                'email': user.email, 'email_verified': user.email_verified_at is not None,
                'university': user.university, 'department': user.department, 'course': user.course,
                'status': user.student_verification_status,
                'institutional_email': _email_info(user),
                'messages': _thread(db, user.id),
            })
        counts = {state: sum(1 for r in result if r['status'] == state) for state in sv.OPEN_STATES}
        return {'counts': counts, 'items': result, 'items_catalog': sv.ITEMS}


@router.post('/admin/{user_id}/ask')
def ask_information(user_id: int, body: InfoRequest, db: Session = Depends(get_db),
                    admin: User = Depends(get_admin_user)):
    items = sv.clean_items(body.items)
    if not items:
        raise HTTPException(422, 'Scegli almeno una cosa da chiedere.')
    if sv.mentions_identity_document(body.message):
        raise HTTPException(422, sv.IDENTITY_MESSAGE)
    with _guard(db, 'richiesta informazioni', user=user_id):
        user = db.query(User).filter(User.id == user_id, User.role == 'student',
                                     User.student_verification_status.in_(sv.OPEN_STATES)).first()
        if user is None:
            raise HTTPException(404, 'Richiesta non trovata.')
        due = sv.due_date(body.due_days)
        db.add(VerificationMessage(user_id=user.id, author_id=admin.id, kind='request',
                                   body=body.message.strip(), requested_items=sv.dumps(items), due_at=due))
        user.student_verification_status = 'info_requested'
        _notify(db, user.id, 'Verifica del profilo: servono alcune informazioni',
                'Apri Profilo → Verifiche del profilo e rispondi entro il ' + due.strftime('%d/%m') + '.',
                actor_id=admin.id)
        db.commit()
        log.info('Verifica studenti: admin %s chiede %s a utente %s', admin.id, items, user.id)
    _send_email(user, 'StudentLab: completa la verifica del profilo',
                f'Ciao {user.first_name or ""},\n\n'
                'per completare la verifica del tuo profilo StudentLab ci servono alcune informazioni:\n'
                + ''.join(f'- {sv.ITEMS[key]}\n' for key in items)
                + f'\nRispondi entro il {due.strftime("%d/%m/%Y")} da StudentLab: '
                'Profilo → Verifiche del profilo → Rispondi.\n\nIl team StudentLab')
    return {'status': 'info_requested', 'messages': _thread(db, user.id)}


@router.patch('/admin/{user_id}')
def decide(user_id: int, decision: Decision, db: Session = Depends(get_db),
           admin: User = Depends(get_admin_user)):
    reason = (decision.reason or '').strip()
    with _guard(db, 'decisione', user=user_id):
        user = db.query(User).filter(User.id == user_id,
                                     User.role == 'student',
                                     User.student_verification_status.in_(sv.OPEN_STATES)).first()
        if user is None:
            raise HTTPException(404, 'Richiesta non trovata.')
        user.student_verification_status = 'verified' if decision.approved else 'rejected'
        db.add(VerificationMessage(user_id=user.id, author_id=admin.id, kind='decision',
                                   body=('Profilo verificato.' if decision.approved else 'Verifica non approvata.')
                                   + (f' {reason}' if reason else '')))
        text = ('Il tuo profilo studente è stato verificato.' if decision.approved
                else 'La richiesta di verifica del profilo studente non è stata approvata.'
                + (f' Motivo: {reason}' if reason else ''))
        _notify(db, user.id, 'Verifica profilo studente aggiornata', text, actor_id=admin.id)
        db.commit()
        return {'status': user.student_verification_status}
