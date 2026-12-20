"""Admin → Ruoli e permessi: il creator decide cosa può gestire ogni admin.

Dal pannello non si nomina nessun admin: il ruolo si assegna fuori dall'app. Qui solo le aree.
GET  /admin/permissions/me              qualunque admin: ruolo e aree (l'app nasconde il resto del pannello)
GET  /admin/permissions                 creator: aree disponibili ed elenco degli admin
PUT  /admin/permissions/{id}            creator: aree di un admin
POST /admin/permissions/{id}/revoke     creator: toglie il ruolo admin (torna al ruolo di prima)
Regole in services/admin_permissions.py.
"""
import logging
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.user import User
from services import admin_permissions as perms

router = APIRouter(prefix='/admin/permissions', tags=['admin-permissions'])
log = logging.getLogger(__name__)


class AreasIn(BaseModel):
    areas: list[str] = Field(default_factory=list, max_length=len(perms.AREAS))


def _creator(user: User = Depends(get_admin_user)) -> User:
    if perms.role_of(user) != perms.CREATOR:
        raise HTTPException(403, 'Solo il creator può gestire ruoli e permessi.')
    return user


def _name(user: User) -> str:
    return f'{user.first_name or ""} {user.last_name or ""}'.strip() or user.email or 'Utente'


def _admin_data(user: User, names: dict[int, str]) -> dict:
    by = getattr(user, 'admin_permissions_by', None)
    at = getattr(user, 'admin_permissions_at', None)
    return {'id': user.id, 'name': _name(user), 'email': user.email, 'active': bool(user.is_active),
            'areas': sorted(perms.areas_of(user)), 'previous_role': getattr(user, 'admin_previous_role', None),
            'changed_by': names.get(by), 'changed_at': at.isoformat() if at else None}


def _clean(areas: list[str]) -> list[str]:
    unknown = [a for a in areas if a not in perms.AREAS]
    if unknown:
        raise HTTPException(422, 'Area non valida: ' + ', '.join(unknown[:3]))
    return sorted(set(areas))


def _target(db: Session, user_id: int, creator: User) -> User:
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(404, 'Utente non trovato.')
    if user.id == creator.id or perms.role_of(user) == perms.CREATOR:
        raise HTTPException(409, 'Il ruolo del creator non si cambia da qui.')
    return user


def _stamp(user: User, creator: User) -> None:
    user.admin_permissions_by = creator.id
    user.admin_permissions_at = datetime.now(timezone.utc)


def _guarded_commit(db: Session, what: str) -> None:
    try:
        db.commit()
    except Exception:
        db.rollback()
        log.exception('Permessi: %s non riuscito', what)
        raise HTTPException(500, 'Non è stato possibile salvare. Riprova tra qualche minuto.')


@router.get('/me')
def my_permissions(user: User = Depends(get_admin_user)):
    return perms.me(user)


@router.get('')
def list_admins(db: Session = Depends(get_db), creator: User = Depends(_creator)):
    admins = db.query(User).filter(User.role == perms.ADMIN).order_by(User.last_name.asc(), User.first_name.asc()).all()
    by_ids = {a.admin_permissions_by for a in admins if getattr(a, 'admin_permissions_by', None)}
    names = {u.id: _name(u) for u in db.query(User).filter(User.id.in_(by_ids)).all()} if by_ids else {}
    return {'areas': perms.catalog(), 'admins': [_admin_data(a, names) for a in admins]}


@router.put('/{user_id}')
def set_areas(user_id: int, body: AreasIn, db: Session = Depends(get_db), creator: User = Depends(_creator)):
    user = _target(db, user_id, creator)
    if perms.role_of(user) != perms.ADMIN:
        raise HTTPException(409, 'Questa persona non è admin.')
    areas = _clean(body.areas)
    user.admin_permissions = perms.encode(areas)
    _stamp(user, creator)
    _guarded_commit(db, 'aree')
    log.info('Permessi: admin %s → %s (creator %s)', user.id, areas, creator.id)
    return _admin_data(user, {creator.id: _name(creator)})


@router.post('/{user_id}/revoke')
def revoke(user_id: int, db: Session = Depends(get_db), creator: User = Depends(_creator)):
    user = _target(db, user_id, creator)
    if perms.role_of(user) != perms.ADMIN:
        raise HTTPException(409, 'Questa persona non è admin.')
    previous = (getattr(user, 'admin_previous_role', None) or 'student').strip().lower()
    if previous in (perms.ADMIN, perms.CREATOR):
        previous = 'student'
    user.role = previous
    user.admin_permissions = None
    user.admin_previous_role = None
    _stamp(user, creator)
    _guarded_commit(db, 'revoca')
    log.info('Permessi: admin %s tornato %s (creator %s)', user.id, previous, creator.id)
    return {'id': user.id, 'role': previous}
