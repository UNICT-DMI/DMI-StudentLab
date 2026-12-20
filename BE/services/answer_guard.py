"""Sicurezza delle risposte: l'app non riceve mai le risposte giuste prima di aver risposto, e ogni domanda si
può verificare UNA volta sola (la prima risposta è quella che vale, come in un vero quiz).

- Quiz di un utente collegato: la verifica è legata al suo tentativo in corso (POST /quiz-attempts/{id}/answer,
  oppure /validate_answer col token di accesso). La prima risposta resta bloccata sul server e alla consegna
  conta solo quella: non si possono provare le opzioni una a una né cambiare risposta.
- Ospiti: /shuffle_filter dà le domande senza soluzione e con un «quiz_session» firmato; /validate_answer
  verifica solo le domande di quella sessione, una volta ciascuna. Per gli ospiti c'è anche un limite di
  verifiche per indirizzo (le app vecchie, senza sessione, hanno solo quello).
Le soluzioni restano nei file delle domande sul server e nello snapshot del tentativo.
"""
import base64
import hashlib
import hmac
import json
import secrets
import time
from datetime import datetime, timedelta, timezone

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from core.config import settings
from models.quiz_answer_lock import QuizAnswerLock

SESSION_HOURS = 6
GUEST_LIMIT = 200                 # verifiche da ospite per indirizzo ogni 10 minuti
# App installate prima di questo aggiornamento: non hanno la sessione e non bloccano le risposte. Finché è True
# funzionano ancora (con il solo limite per indirizzo). Quando tutti hanno l'app nuova mettilo a False: le
# verifiche senza sessione vengono rifiutate e un «Quiz» consegnato senza risposte bloccate non dà punti.
OLD_APPS_ALLOWED = True
SECRET_FIELDS = ('id_correct', 'question_response_explanation', 'formal_explanation', 'informal_explanation',
                 'explanation', 'answer_explanations', 'solution', 'solutions')


def public_question(question: dict) -> dict:
    """La domanda senza soluzione né spiegazioni (arrivano solo dopo aver risposto)."""
    return {k: v for k, v in question.items() if k not in SECRET_FIELDS}


def _sign(payload: bytes) -> str:
    return hmac.new(settings.secret_key.encode(), payload, hashlib.sha256).hexdigest()[:32]


def issue_session(question_ids: list[str], department: str, course: str, subject: str) -> str:
    payload = json.dumps({'d': department.strip().lower(), 'c': course.strip().lower(), 's': subject.strip().lower(),
                          'q': [str(q) for q in question_ids], 'e': int(time.time()) + SESSION_HOURS * 3600},
                         separators=(',', ':')).encode()
    return base64.urlsafe_b64encode(payload).decode().rstrip('=') + '.' + _sign(payload)


def read_session(token: str | None) -> dict | None:
    if not token or '.' not in token:
        return None
    body, sig = token.rsplit('.', 1)
    try:
        payload = base64.urlsafe_b64decode(body + '=' * (-len(body) % 4))
    except Exception:
        return None
    if not hmac.compare_digest(_sign(payload), sig):
        return None
    try:
        data = json.loads(payload)
    except Exception:
        return None
    return data if isinstance(data, dict) and data.get('e', 0) >= time.time() else None


def _hash(value: str) -> str:
    return hashlib.sha256(value.encode()).hexdigest()[:40]


def lock_answer(db: Session, scope: str, question_id: str, option_id: str | None,
                response_time_seconds: int | None = None) -> str | None:
    """Blocca la prima risposta a una domanda in quello scope; ritorna l'opzione bloccata (la prima data)."""
    existing = db.query(QuizAnswerLock).filter(QuizAnswerLock.scope == scope,
                                               QuizAnswerLock.question_id == str(question_id)).first()
    if existing is not None:
        return existing.selected_option_id
    db.add(QuizAnswerLock(scope=scope, question_id=str(question_id), selected_option_id=option_id,
                          response_time_seconds=response_time_seconds))
    try:
        db.commit()
    except IntegrityError:          # due richieste insieme: vale quella arrivata prima
        db.rollback()
        existing = db.query(QuizAnswerLock).filter(QuizAnswerLock.scope == scope,
                                                   QuizAnswerLock.question_id == str(question_id)).first()
        return existing.selected_option_id if existing else option_id
    return option_id


def attempt_locks(db: Session, attempt_id: int) -> dict[str, QuizAnswerLock]:
    return {row.question_id: row for row in
            db.query(QuizAnswerLock).filter(QuizAnswerLock.scope == f'a:{attempt_id}').all()}


def book_scope(attempt_id: int) -> str:
    """Domande per cui il libro (spiegazioni) è stato aperto prima di rispondere: valgono 0 punti.
    Inizia con 'a:' così cleanup() non la toglie, ed è diversa da 'a:<id>' delle risposte."""
    return f'a:{attempt_id}:libro'


def open_book(db: Session, attempt_id: int, question_id: str) -> bool:
    """Registra il libro aperto; True se la domanda conta ancora per i punti (già risposta prima del libro)."""
    answered = db.query(QuizAnswerLock).filter(QuizAnswerLock.scope == f'a:{attempt_id}',
                                               QuizAnswerLock.question_id == str(question_id)).first()
    if answered is not None:
        return True
    lock_answer(db, book_scope(attempt_id), question_id, None)
    return False


def book_questions(db: Session, attempt_id: int) -> set[str]:
    return {row.question_id for row in
            db.query(QuizAnswerLock).filter(QuizAnswerLock.scope == book_scope(attempt_id)).all()}


def find_practice_attempt(db: Session, user, department: str, course: str, subject: str, question_id: str):
    """Il tentativo «Quiz» in corso dell'utente che contiene quella domanda (per le app che usano /validate_answer)."""
    from models.quiz_attempt import QuizAttempt
    since = datetime.now(timezone.utc) - timedelta(hours=SESSION_HOURS)
    rows = (db.query(QuizAttempt).filter(QuizAttempt.user_id == user.id, QuizAttempt.status == 'in_progress',
                                         QuizAttempt.execution_mode == 'practice', QuizAttempt.started_at >= since)
            .order_by(QuizAttempt.started_at.desc()).limit(10).all())
    for attempt in rows:
        if str(question_id) in {str(q) for q in (attempt.question_ids or [])}:
            return attempt
    return None


def guest_scope(db: Session, token: str | None, department: str, course: str, subject: str,
                question_id: str, client_ip: str) -> str | None:
    """Scope del blocco per un ospite (None: nessun blocco). Solleva PermissionError se la verifica non è ammessa.

    Ogni verifica da ospite conta nel limite per indirizzo; con la sessione la domanda si verifica una volta sola.
    Senza sessione (app vecchie) non si blocca nulla: dietro la stessa rete (es. Wi-Fi dell'università) ci sono
    tante persone e la risposta di una non deve valere per le altre."""
    ip_scope = 'ip:' + _hash(client_ip or 'sconosciuto')
    since = datetime.now(timezone.utc) - timedelta(minutes=10)
    recent = db.query(QuizAnswerLock).filter(QuizAnswerLock.scope == ip_scope,
                                             QuizAnswerLock.created_at >= since).count()
    if recent >= GUEST_LIMIT:
        raise PermissionError("Troppe verifiche: riprova tra qualche minuto o accedi.")
    data = read_session(token)
    if data is None and not OLD_APPS_ALLOWED:
        raise PermissionError("Aggiorna l'app per continuare.")
    if data is not None:
        same = (data.get('d') == department.strip().lower() and data.get('c') == course.strip().lower()
                and data.get('s') == subject.strip().lower())
        if not same or str(question_id) not in {str(q) for q in data.get('q', [])}:
            raise PermissionError('Questa domanda non fa parte del quiz.')
    db.add(QuizAnswerLock(scope=ip_scope, question_id=f'{str(question_id)[:100]}:{time.time_ns()}',
                          selected_option_id=None))
    db.commit()
    if secrets.randbelow(200) == 0:
        cleanup(db)
    return 's:' + _hash(token) if data is not None else None


def cleanup(db: Session) -> None:
    """Toglie i blocchi degli ospiti più vecchi di un giorno (quelli dei tentativi restano col tentativo)."""
    cutoff = datetime.now(timezone.utc) - timedelta(days=1)
    db.query(QuizAnswerLock).filter(~QuizAnswerLock.scope.like('a:%'),
                                    QuizAnswerLock.created_at < cutoff).delete(synchronize_session=False)
    db.commit()
