"""Admin → Account → «Continuità di accesso».

GET /admin/engagement/streaks?sort=current|longest|points|recent|days&q=&limit=&offset=
GET /admin/engagement/users/{user_id}?days=91
"""
from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func, or_
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.user import User
from models.user_engagement import UserActivityDay, UserEngagement, UserPointEvent
from services import user_engagement as service

router = APIRouter(prefix='/admin/engagement', tags=['admin-engagement'])

_SORTS = {'current', 'longest', 'points', 'recent', 'days'}


def _name(user: User) -> str:
    full = ' '.join(p for p in ((user.first_name or '').strip(), (user.last_name or '').strip()) if p)
    return full or (user.email or '').split('@')[0]


def _row(user: User, eng: UserEngagement, today) -> dict:
    return {
        'user_id': user.id,
        'name': _name(user),
        'email': user.email,
        'role': user.role,
        'is_active': bool(getattr(user, 'is_active', True)),
        'current_streak': service.effective_streak(eng, today),
        'longest_streak': eng.longest_streak or 0,
        'longest_streak_end': eng.longest_streak_end.isoformat() if eng.longest_streak_end else None,
        'active_days': eng.active_days or 0,
        'first_active_day': eng.first_active_day.isoformat() if eng.first_active_day else None,
        'last_active_day': eng.last_active_day.isoformat() if eng.last_active_day else None,
        'points': eng.points or 0,
    }


@router.get('/streaks')
def list_streaks(sort: str = 'current', q: str | None = Query(default=None, max_length=80),
                 limit: int = Query(default=50, ge=1, le=200), offset: int = Query(default=0, ge=0),
                 admin: User = Depends(get_admin_user), db: Session = Depends(get_db)):
    if sort not in _SORTS:
        sort = 'current'
    today = service.today_rome()
    query = db.query(User, UserEngagement).join(UserEngagement, UserEngagement.user_id == User.id)
    if q and q.strip():
        like = f'%{q.strip()}%'
        query = query.filter(or_(User.first_name.ilike(like), User.last_name.ilike(like), User.email.ilike(like)))
    total = query.count()
    order = {
        'current': (service.effective_streak_expr(today).desc(), UserEngagement.longest_streak.desc()),
        'longest': (UserEngagement.longest_streak.desc(), UserEngagement.last_active_day.desc()),
        'points': (UserEngagement.points.desc(), UserEngagement.longest_streak.desc()),
        'recent': (UserEngagement.last_active_day.desc().nullslast(), UserEngagement.current_streak.desc()),
        'days': (UserEngagement.active_days.desc(), UserEngagement.points.desc()),
    }[sort]
    rows = query.order_by(*order, User.id).offset(offset).limit(limit).all()
    return {'summary': service.summary(db), 'total': total, 'sort': sort,
            'items': [_row(u, e, today) for u, e in rows]}


@router.get('/users/{user_id}')
def user_detail(user_id: int, days: int = Query(default=91, ge=7, le=366),
                admin: User = Depends(get_admin_user), db: Session = Depends(get_db)):
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail='Utente non trovato.')
    today = service.today_rome()
    eng = db.get(UserEngagement, user_id) or UserEngagement(user_id=user_id, current_streak=0, longest_streak=0,
                                                             active_days=0, points=0)
    active = db.query(UserActivityDay.day).filter(UserActivityDay.user_id == user_id,
                                                 UserActivityDay.day > today - timedelta(days=days)) \
        .order_by(UserActivityDay.day).all()
    events = db.query(UserPointEvent).filter(UserPointEvent.user_id == user_id) \
        .order_by(UserPointEvent.created_at.desc()).limit(30).all()
    by_kind = dict(db.query(UserPointEvent.kind, func.coalesce(func.sum(UserPointEvent.points), 0))
                   .filter(UserPointEvent.user_id == user_id).group_by(UserPointEvent.kind).all())
    data = _row(user, eng, today)
    data.update({
        'today': today.isoformat(),
        'window_days': days,
        'days': [d.day.isoformat() for d in active],
        'points_by_kind': {k: int(v) for k, v in by_kind.items()},
        'point_events': [{'kind': e.kind, 'points': e.points, 'day': e.day.isoformat() if e.day else None,
                          'note': e.note} for e in events],
    })
    return data
