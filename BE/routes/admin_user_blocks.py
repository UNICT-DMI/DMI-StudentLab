"""Blocchi tra utenti visti dagli admin: chi ha bloccato chi, quando e perché; sblocco per conto dell'utente.

Il blocco resta una scelta dell'utente (BE/routes/user_block.py). L'admin può vederlo e, se serve,
rimuoverlo: chi aveva bloccato riceve una notifica con il motivo scritto dall'admin.
"""
import logging
from contextlib import contextmanager

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, or_
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.user import User
from models.user_block import UserBlock
from services.notification import create_notification

router = APIRouter(prefix='/admin/user-blocks', tags=['admin-user-blocks'])
log = logging.getLogger(__name__)


@contextmanager
def _guard(db: Session, action: str, **ids):
    """Dettaglio tecnico nei log di Vercel, all'app una frase semplice (con le intestazioni CORS)."""
    try:
        yield
    except HTTPException:
        raise
    except Exception:
        db.rollback()
        log.exception('Blocchi utenti: %s non riuscito %s', action, ids)
        raise HTTPException(500, 'Non è stato possibile completare l\'operazione. Riprova tra qualche minuto.')


class AdminUnblock(BaseModel):
    note: str = Field(min_length=3, max_length=500)


def _person(user: User | None) -> dict | None:
    if user is None:
        return None
    return {'id': user.id, 'name': f'{user.first_name or ""} {user.last_name or ""}'.strip() or 'Utente',
            'email': user.email, 'role': user.role, 'is_active': bool(user.is_active)}


def block_data(row: UserBlock, users: dict[int, User]) -> dict:
    return {
        'id': row.id,
        'blocker': _person(users.get(row.blocker_user_id)),
        'blocked': _person(users.get(row.blocked_user_id)),
        'reason': (row.reason or '').strip() or None,
        'created_at': row.created_at.isoformat() if row.created_at else None,
    }


@router.get('')
def list_blocks(user_id: int | None = None, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    """Blocchi più recenti; con user_id solo quelli in cui l'utente ha bloccato o è stato bloccato."""
    with _guard(db, 'list_blocks', user_id=user_id):
        query = db.query(UserBlock).order_by(UserBlock.created_at.desc(), UserBlock.id.desc())
        if user_id:
            query = query.filter(or_(UserBlock.blocker_user_id == user_id, UserBlock.blocked_user_id == user_id))
        rows = query.limit(500).all()
        ids = {r.blocker_user_id for r in rows} | {r.blocked_user_id for r in rows}
        users = {u.id: u for u in db.query(User).filter(User.id.in_(ids)).all()} if ids else {}
        return [block_data(row, users) for row in rows]


@router.get('/counts')
def block_counts(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    """Per ogni utente coinvolto: da quanti è bloccato e quanti ne ha bloccati."""
    with _guard(db, 'block_counts'):
        blocked_by = dict(db.query(UserBlock.blocked_user_id, func.count(UserBlock.id))
                          .group_by(UserBlock.blocked_user_id).all())
        blocking = dict(db.query(UserBlock.blocker_user_id, func.count(UserBlock.id))
                        .group_by(UserBlock.blocker_user_id).all())
        return {str(uid): {'blocked_by': int(blocked_by.get(uid, 0)), 'blocking': int(blocking.get(uid, 0))}
                for uid in set(blocked_by) | set(blocking)}


@router.post('/{block_id}/remove')
def admin_unblock(block_id: int, body: AdminUnblock, db: Session = Depends(get_db),
                  admin: User = Depends(get_admin_user)):
    """Rimuove il blocco per conto di chi l'aveva messo; lui riceve una notifica con il motivo."""
    with _guard(db, 'admin_unblock', block_id=block_id):
        row = db.query(UserBlock).filter(UserBlock.id == block_id).first()
        if row is None:
            raise HTTPException(404, 'Il blocco non esiste più: aggiorna la pagina.')
        blocker = db.query(User).filter(User.id == row.blocker_user_id).first()
        blocked = db.query(User).filter(User.id == row.blocked_user_id).first()
        blocked_name = (_person(blocked) or {}).get('name', 'un utente')
        note = ' '.join(body.note.split())
        db.delete(row)
        if blocker is not None and blocker.is_active:
            create_notification(db, user_id=blocker.id, notification_type='system',
                                title='Blocco rimosso da un amministratore',
                                message=f'Un amministratore ha rimosso il blocco verso {blocked_name}. Motivo: {note}',
                                actor_user_id=admin.id, commit=False)
        db.commit()
        log.info('Admin %s ha rimosso il blocco %s (utente %s → utente %s)', admin.id, block_id,
                 getattr(blocker, 'id', None), getattr(blocked, 'id', None))
        return {'ok': True}
