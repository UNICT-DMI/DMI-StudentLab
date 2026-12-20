"""Admin → Utenti → Modifica account: correzioni per situazioni particolari.

Campi: nome, cognome, email, percorso (ateneo, dipartimento, corso), stato della verifica studente.
Non si cambiano qui il ruolo né la password. Ogni modifica richiede un motivo e resta nel registro
admin_account_changes (prima → dopo, chi e quando). Se cambia l'email, di base serve una nuova conferma.
"""
import logging
import re
from contextlib import contextmanager
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func
from sqlalchemy.orm import Session

from core.config import settings
from core.database import get_db
from core.security import get_admin_user
from models.user import User
from models.verification_message import AdminAccountChange
from services.notification import create_notification

router = APIRouter(prefix='/admin/accounts', tags=['admin-accounts'])
log = logging.getLogger(__name__)

FIELDS = {
    'first_name': 'Nome',
    'last_name': 'Cognome',
    'email': 'Email',
    'university': 'Ateneo',
    'department': 'Dipartimento',
    'course': 'Corso',
    'student_verification_status': 'Verifica studente',
}
VERIFICATION_STATES = ('none', 'pending', 'info_requested', 'answered', 'verified', 'rejected', 'closed')


@contextmanager
def _guard(db: Session, action: str, **ids):
    try:
        yield
    except HTTPException:
        raise
    except Exception:
        db.rollback()
        log.exception('Modifica account: %s non riuscito %s', action, ids)
        raise HTTPException(500, 'Non è stato possibile completare l\'operazione. Riprova tra qualche minuto.')


class AccountEdit(BaseModel):
    first_name: str | None = Field(default=None, max_length=100)
    last_name: str | None = Field(default=None, max_length=100)
    email: str | None = Field(default=None, max_length=255)
    university: str | None = Field(default=None, max_length=255)
    department: str | None = Field(default=None, max_length=255)
    course: str | None = Field(default=None, max_length=255)
    student_verification_status: Literal[VERIFICATION_STATES] | None = None
    reason: str = Field(min_length=3, max_length=300)
    notify: bool = True
    confirm_new_email: bool = True


def _name(user: User | None) -> str:
    if user is None:
        return 'Amministratore'
    return f'{user.first_name or ""} {user.last_name or ""}'.strip() or 'Amministratore'


def account_data(user: User) -> dict:
    return {key: getattr(user, key) for key in FIELDS} | {
        'id': user.id, 'role': user.role, 'email_verified': user.email_verified_at is not None,
    }


def changes_for(user: User, body: AccountEdit) -> list[tuple[str, str | None, str | None]]:
    """(campo, prima, dopo) per i soli campi che cambiano davvero."""
    result = []
    for key in FIELDS:
        new = getattr(body, key)
        if new is None:
            continue
        new = new.strip()
        if key == 'email':
            new = new.lower()
        if key in ('first_name', 'last_name', 'email') and not new:
            raise ValueError(f'{FIELDS[key]}: il campo non può essere vuoto.')
        old = getattr(user, key)
        if (old or '') != new:
            result.append((key, old, new or None))
    return result


def _history(db: Session, user_id: int) -> list[dict]:
    rows = (db.query(AdminAccountChange).filter(AdminAccountChange.user_id == user_id)
            .order_by(AdminAccountChange.created_at.desc(), AdminAccountChange.id.desc()).limit(100).all())
    admin_ids = {r.admin_id for r in rows if r.admin_id}
    admins = {u.id: _name(u) for u in db.query(User).filter(User.id.in_(admin_ids)).all()} if admin_ids else {}
    return [{'field': r.field, 'label': FIELDS.get(r.field, r.field), 'old': r.old_value, 'new': r.new_value,
             'reason': r.reason, 'admin': admins.get(r.admin_id, 'Amministratore'),
             'created_at': r.created_at.isoformat() if r.created_at else None} for r in rows]


@router.get('/{user_id}')
def get_account(user_id: int, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'lettura', user=user_id):
        user = db.get(User, user_id)
        if user is None:
            raise HTTPException(404, 'Utente non trovato.')
        return {'account': account_data(user), 'history': _history(db, user.id),
                'verification_states': list(VERIFICATION_STATES)}


@router.patch('/{user_id}')
def edit_account(user_id: int, body: AccountEdit, db: Session = Depends(get_db),
                 admin: User = Depends(get_admin_user)):
    with _guard(db, 'salvataggio', user=user_id):
        user = db.get(User, user_id)
        if user is None:
            raise HTTPException(404, 'Utente non trovato.')
        try:
            changes = changes_for(user, body)
        except ValueError as error:
            raise HTTPException(422, str(error))
        if not changes:
            raise HTTPException(422, 'Non hai cambiato nessun dato.')
        email_changed = any(key == 'email' for key, _, _ in changes)
        if email_changed:
            email = body.email.strip().lower()
            if not re.fullmatch(r'[^@\s]+@[^@\s]+\.[a-z]{2,}', email):
                raise HTTPException(422, 'L\'email non è valida.')
            taken = db.query(User.id).filter(func.lower(User.email) == email, User.id != user.id).first()
            if taken:
                raise HTTPException(409, 'Questa email è già usata da un altro account.')
        reason = body.reason.strip()
        for key, old, new in changes:
            setattr(user, key, new)
            db.add(AdminAccountChange(user_id=user.id, admin_id=admin.id, field=key,
                                      old_value=old, new_value=new, reason=reason))
        if email_changed and body.confirm_new_email:
            user.email_verified_at = None
            user.email_verification_id = None
        if body.notify:
            labels = ', '.join(FIELDS[key].lower() for key, _, _ in changes)
            create_notification(db, user_id=user.id, notification_type='system',
                                title='Un amministratore ha aggiornato il tuo account',
                                message=f'Dati aggiornati: {labels}. Motivo: {reason}'[:500],
                                actor_user_id=admin.id, resource_type='user', resource_id=user.id, commit=False)
        db.commit()
        log.info('Modifica account: admin %s ha cambiato %s di utente %s', admin.id,
                 [key for key, _, _ in changes], user.id)
    if email_changed and body.confirm_new_email:
        try:
            from services.auth import begin_email_verification
            begin_email_verification(db, user=user, secret_key=settings.secret_key)
        except Exception:
            db.rollback()
            log.warning('Modifica account: codice di conferma non inviato a utente %s', user.id, exc_info=True)
    return {'account': account_data(user), 'history': _history(db, user.id)}
