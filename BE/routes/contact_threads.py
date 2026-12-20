"""Richieste tra utenti: le conversazioni nate da «Contatta» (Profilo → Contatta).

Chi riceve la richiesta risponde nell'app; l'altro vede la risposta nell'app e per email.
Le email partono da StudentLab: nessuno vede l'indirizzo dell'altro. Si risponde solo dall'app.
"""
import logging
from datetime import datetime, timezone
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import or_
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_current_user
from models.contact_thread import ContactMessage, ContactThread
from models.user import User
from services.notification import create_notification
from services.user_block import is_block_relationship_present

router = APIRouter(prefix='/contact/threads', tags=['contact-threads'])
log = logging.getLogger(__name__)

TYPE_LABELS = {'general': 'Generale', 'help': 'Aiuto in una materia', 'private_lesson': 'Lezioni private',
               'institutional_tutoring': 'Tutoraggio'}
MAX_MESSAGE = 2000


class ReplyIn(BaseModel):
    message: str = Field(min_length=1, max_length=MAX_MESSAGE)


def _name(user: User | None) -> str:
    if user is None:
        return 'Utente'
    return f'{user.first_name or ""} {user.last_name or ""}'.strip() or 'Utente'


def _thread_for(db: Session, thread_id: int, user: User) -> ContactThread:
    thread = db.get(ContactThread, thread_id)
    if thread is None or user.id not in (thread.sender_id, thread.recipient_id):
        raise HTTPException(404, 'Richiesta non trovata.')
    return thread


def thread_data(thread: ContactThread, viewer_id: int, other: User | None, last: ContactMessage | None) -> dict:
    mine = thread.sender_id == viewer_id
    return {
        'id': thread.id,
        'box': 'sent' if mine else 'received',
        'other': {'id': other.id if other else None, 'name': _name(other), 'role': ('teacher' if (getattr(other, 'role', '') or '') == 'teacher' else 'student')},
        'request_type': thread.request_type,
        'request_label': TYPE_LABELS.get(thread.request_type, 'Richiesta'),
        'subject': thread.subject,
        'status': thread.status,
        'unread': thread.sender_unread if mine else thread.recipient_unread,
        'last_message_at': thread.last_message_at.isoformat() if thread.last_message_at else None,
        'preview': (last.body[:160] if last else ''),
        'last_is_mine': bool(last and last.author_id == viewer_id),
    }


@router.get('')
def list_threads(box: Literal['received', 'sent', 'all'] = 'all', limit: int = Query(default=100, ge=1, le=200),
                 db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    query = db.query(ContactThread)
    if box == 'received':
        query = query.filter(ContactThread.recipient_id == user.id)
    elif box == 'sent':
        query = query.filter(ContactThread.sender_id == user.id)
    else:
        query = query.filter(or_(ContactThread.recipient_id == user.id, ContactThread.sender_id == user.id))
    threads = query.order_by(ContactThread.last_message_at.desc()).limit(limit).all()
    if not threads:
        return {'threads': [], 'unread': 0}
    other_ids = {t.recipient_id if t.sender_id == user.id else t.sender_id for t in threads}
    others = {u.id: u for u in db.query(User).filter(User.id.in_(other_ids)).all()}
    lasts: dict[int, ContactMessage] = {}
    for message in (db.query(ContactMessage).filter(ContactMessage.thread_id.in_([t.id for t in threads]))
                    .order_by(ContactMessage.created_at.asc(), ContactMessage.id.asc())):
        lasts[message.thread_id] = message
    items = [thread_data(t, user.id, others.get(t.recipient_id if t.sender_id == user.id else t.sender_id),
                         lasts.get(t.id)) for t in threads]
    return {'threads': items, 'unread': sum(1 for i in items if i['unread'])}


@router.get('/{thread_id}')
def get_thread(thread_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    thread = _thread_for(db, thread_id, user)
    if thread.sender_id == user.id and thread.sender_unread:
        thread.sender_unread = False
        db.commit()
    elif thread.recipient_id == user.id and thread.recipient_unread:
        thread.recipient_unread = False
        db.commit()
    other = db.get(User, thread.recipient_id if thread.sender_id == user.id else thread.sender_id)
    messages = (db.query(ContactMessage).filter(ContactMessage.thread_id == thread.id)
                .order_by(ContactMessage.created_at.asc(), ContactMessage.id.asc()).all())
    return {
        **thread_data(thread, user.id, other, messages[-1] if messages else None),
        'messages': [{'id': m.id, 'mine': m.author_id == user.id,
                      'author': 'Tu' if m.author_id == user.id else _name(other), 'body': m.body,
                      'created_at': m.created_at.isoformat() if m.created_at else None} for m in messages],
        'can_reply': thread.status != 'closed' and other is not None and other.is_active,
    }


@router.post('/{thread_id}/reply')
def reply(thread_id: int, body: ReplyIn, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    thread = _thread_for(db, thread_id, user)
    if thread.status == 'closed':
        raise HTTPException(409, 'La richiesta è chiusa.')
    other_id = thread.recipient_id if thread.sender_id == user.id else thread.sender_id
    other = db.get(User, other_id)
    if other is None or not other.is_active:
        raise HTTPException(409, 'L\'utente non è più disponibile.')
    if is_block_relationship_present(db, user.id, other_id):
        raise HTTPException(403, 'Non puoi rispondere a questo utente.')
    text = body.message.strip()
    if not text:
        raise HTTPException(422, 'Scrivi un messaggio.')
    try:
        now = datetime.now(timezone.utc)
        db.add(ContactMessage(thread_id=thread.id, author_id=user.id, body=text))
        thread.last_message_at = now
        if user.id == thread.recipient_id:
            thread.status = 'answered'
            thread.sender_unread = True
        else:
            thread.recipient_unread = True
        create_notification(db, user_id=other_id, notification_type='system',
                            title=f'{_name(user)} ti ha risposto', message=f'{thread.subject}\n{text}'[:500],
                            actor_user_id=user.id, resource_type='user', resource_id=user.id,
                            action_type='open_profile', action_resource_id=user.id, commit=False)
        db.commit()
    except Exception:
        db.rollback()
        log.exception('Richieste: risposta alla richiesta %s non salvata', thread_id)
        raise HTTPException(500, 'Non è stato possibile inviare la risposta. Riprova tra qualche minuto.')
    try:
        from services.mail_service import send_transactional_email
        send_transactional_email(
            to_email=other.email, subject=f'StudentLab · {thread.subject}',
            text=(f'{_name(user)} ti ha scritto su StudentLab.\nRichiesta: {thread.subject}\n\n{text}\n\n'
                  'Per rispondere apri StudentLab → Richieste (rispondere a questa email non invia il messaggio).'))
    except Exception:
        log.warning('Richieste: email per la richiesta %s non inviata', thread_id, exc_info=True)
    return get_thread(thread_id, db, user)


@router.post('/{thread_id}/close')
def close(thread_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    thread = _thread_for(db, thread_id, user)
    thread.status = 'closed'
    db.commit()
    return {'id': thread.id, 'status': thread.status}
