"""Admin → Sicurezza → Visibilità nella community.

Regole per ruolo (in app_config) e eccezioni per persona (in users), con l'elenco delle persone nascoste
e il motivo. Le regole le applica services/community_visibility.py.
"""
import logging
from contextlib import contextmanager
from datetime import datetime, timezone
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.user import User
from services.app_config import get_app_config
from services.community_visibility import load_rules, status

router = APIRouter(prefix='/admin/community-visibility', tags=['admin-community-visibility'])
log = logging.getLogger(__name__)


@contextmanager
def _guard(db: Session, action: str, **ids):
    """Dettaglio tecnico nei log di Vercel, all'app una frase semplice."""
    try:
        yield
    except HTTPException:
        raise
    except Exception:
        db.rollback()
        log.exception('Visibilità: %s non riuscito %s', action, ids)
        raise HTTPException(500, 'Non è stato possibile completare l\'operazione. Riprova tra qualche minuto.')


class Rules(BaseModel):
    teachers: bool
    tutors: bool
    creators: bool
    admins: bool
    staff_label: Literal['staff', 'role'] = 'staff'


class Choice(BaseModel):
    mode: Literal['auto', 'visible', 'hidden']
    note: str | None = Field(default=None, max_length=300)


def _name(user: User | None) -> str:
    if user is None:
        return 'Amministratore'
    return f'{user.first_name or ""} {user.last_name or ""}'.strip() or 'Amministratore'


def person_data(user, rules: dict, by_names: dict[int, str]) -> dict:
    info = status(user, rules)
    mode = getattr(user, 'community_visibility', None) or 'auto'
    changed_at = getattr(user, 'community_visibility_at', None)
    by_id = getattr(user, 'community_visibility_by', None)
    return {
        'id': user.id,
        'name': f'{user.first_name or ""} {user.last_name or ""}'.strip() or 'Utente',
        'email': user.email,
        'role': (user.role or '').strip().lower(),
        'course': user.course,
        'mode': mode,
        'visible': info['visible'],
        'kind': info['kind'],
        'why': info['why'],
        'changed_by': by_names.get(by_id) if mode != 'auto' and by_id else None,
        'changed_at': changed_at.isoformat() if mode != 'auto' and changed_at else None,
    }


def counts(people: list[dict]) -> dict:
    hidden = [p for p in people if not p['visible']]
    return {
        'hidden': len(hidden),
        'rule': sum(1 for p in hidden if p['kind'] == 'rule'),
        'manual': sum(1 for p in hidden if p['kind'] == 'manual'),
        'account': sum(1 for p in hidden if p['kind'] == 'account'),
        'exceptions': sum(1 for p in people if p['mode'] != 'auto'),
        'all': len(people),
    }


def _people(db: Session) -> list[dict]:
    rules = load_rules(db)
    users = db.query(User).order_by(User.last_name.asc(), User.first_name.asc()).all()
    by_ids = {u.community_visibility_by for u in users if u.community_visibility_by}
    by_names = {u.id: _name(u) for u in users if u.id in by_ids}
    return [person_data(u, rules, by_names) for u in users]


@router.get('/rules')
def get_rules(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'lettura regole'):
        return load_rules(db)


@router.put('/rules')
def save_rules(body: Rules, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'salvataggio regole', admin=admin.id):
        config = get_app_config(db)
        config.community_show_teachers = body.teachers
        config.community_show_tutors = body.tutors
        config.community_show_creators = body.creators
        config.community_show_admins = body.admins
        config.community_staff_label = body.staff_label
        db.commit()
        log.info('Visibilità: regole cambiate da admin %s: %s', admin.id, body.model_dump())
        return load_rules(db)


@router.get('/people')
def list_people(view: Literal['hidden', 'exceptions', 'all'] = 'hidden',
                kind: Literal['rule', 'manual', 'account'] | None = None,
                q: str | None = Query(default=None, max_length=100),
                db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'elenco persone'):
        people = _people(db)
        selected = people
        if view == 'hidden':
            selected = [p for p in people if not p['visible'] and (kind is None or p['kind'] == kind)]
        elif view == 'exceptions':
            selected = [p for p in people if p['mode'] != 'auto']
        text = (q or '').strip().lower()
        if text:
            selected = [p for p in selected if text in f"{p['name']} {p['email'] or ''}".lower()]
        return {'counts': counts(people), 'people': selected[:500]}


@router.get('/users/{user_id}')
def get_person(user_id: int, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'lettura persona', user=user_id):
        user = db.get(User, user_id)
        if user is None:
            raise HTTPException(404, 'Utente non trovato.')
        by = db.get(User, user.community_visibility_by) if user.community_visibility_by else None
        return person_data(user, load_rules(db), {by.id: _name(by)} if by else {})


@router.post('/users/{user_id}')
def set_person(user_id: int, body: Choice, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    note = (body.note or '').strip()
    if body.mode != 'auto' and len(note) < 3:
        raise HTTPException(422, 'Scrivi il motivo (almeno 3 caratteri).')
    with _guard(db, 'scelta persona', user=user_id, mode=body.mode):
        user = db.get(User, user_id)
        if user is None:
            raise HTTPException(404, 'Utente non trovato.')
        user.community_visibility = body.mode
        user.community_visibility_note = note if body.mode != 'auto' else None
        user.community_visibility_by = admin.id if body.mode != 'auto' else None
        user.community_visibility_at = datetime.now(timezone.utc) if body.mode != 'auto' else None
        db.commit()
        log.info('Visibilità: utente %s → %s da admin %s', user_id, body.mode, admin.id)
        return person_data(user, load_rules(db), {admin.id: _name(admin)})
