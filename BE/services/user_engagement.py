"""Registra il primo accesso del giorno e aggiorna striscia e punti.

Si chiama da get_current_user: ogni richiesta con accesso «tocca» l'utente,
ma si scrive nel database al massimo una volta al giorno per utente e per
istanza del server (cache in memoria). Il giorno è quello italiano.

Regole dei punti (modificabili qui):
- POINTS_DAILY punti per ogni giorno con almeno un accesso;
- POINTS_STREAK_BONUS punti in più ogni STREAK_BONUS_EVERY giorni di fila.
"""
import logging
import threading
from datetime import date, datetime, timedelta, timezone

from sqlalchemy import case, func

from core.database import SessionLocal
from models.user_engagement import UserActivityDay, UserEngagement, UserPointEvent

log = logging.getLogger(__name__)

POINTS_DAILY = 1
POINTS_STREAK_BONUS = 5
STREAK_BONUS_EVERY = 7

_seen: dict[int, date] = {}
_lock = threading.Lock()

try:
    from zoneinfo import ZoneInfo
    _ROME = ZoneInfo('Europe/Rome')
except Exception:  # server senza dati dei fusi orari
    _ROME = None


def _last_sunday(year: int, month: int) -> datetime:
    d = datetime(year, month + 1, 1, tzinfo=timezone.utc) - timedelta(days=1) if month < 12 \
        else datetime(year, 12, 31, tzinfo=timezone.utc)
    return d - timedelta(days=(d.weekday() + 1) % 7)


def today_rome(now: datetime | None = None) -> date:
    """Data di oggi in Italia (ora legale compresa)."""
    now = now or datetime.now(timezone.utc)
    if _ROME is not None:
        return now.astimezone(_ROME).date()
    start = _last_sunday(now.year, 3).replace(hour=1)
    end = _last_sunday(now.year, 10).replace(hour=1)
    offset = 2 if start <= now < end else 1
    return (now + timedelta(hours=offset)).date()


def _insert_ignore(db, model, values: dict):
    """INSERT … ON CONFLICT DO NOTHING; True se la riga è nuova."""
    name = db.bind.dialect.name
    if name == 'postgresql':
        from sqlalchemy.dialects.postgresql import insert
    elif name == 'sqlite':
        from sqlalchemy.dialects.sqlite import insert
    else:
        exists = db.get(model, tuple(values[k.name] for k in model.__table__.primary_key.columns))
        if exists is not None:
            return False
        db.add(model(**values))
        db.flush()
        return True
    result = db.execute(insert(model).values(**values).on_conflict_do_nothing())
    return (result.rowcount or 0) > 0


def _apply_new_day(db, user_id: int, day: date) -> None:
    _insert_ignore(db, UserEngagement, {'user_id': user_id})
    row = db.query(UserEngagement).filter(UserEngagement.user_id == user_id).with_for_update().one()
    if row.last_active_day is not None and row.last_active_day >= day:
        return
    if row.last_active_day == day - timedelta(days=1):
        row.current_streak = (row.current_streak or 0) + 1
    else:
        row.current_streak = 1
    if row.current_streak > (row.longest_streak or 0):
        row.longest_streak = row.current_streak
        row.longest_streak_end = day
    elif row.current_streak == row.longest_streak:
        row.longest_streak_end = day
    row.first_active_day = row.first_active_day or day
    row.last_active_day = day
    row.active_days = (row.active_days or 0) + 1
    gained = POINTS_DAILY
    db.add(UserPointEvent(user_id=user_id, kind='daily_access', points=POINTS_DAILY, day=day))
    if STREAK_BONUS_EVERY and row.current_streak % STREAK_BONUS_EVERY == 0:
        gained += POINTS_STREAK_BONUS
        db.add(UserPointEvent(user_id=user_id, kind='streak_bonus', points=POINTS_STREAK_BONUS, day=day,
                              note=f'{row.current_streak} giorni di fila'))
    row.points = (row.points or 0) + gained


def record_daily_access(user_id: int | None) -> None:
    """Segna l'accesso di oggi. Non solleva mai errori verso la richiesta."""
    if not user_id:
        return
    day = today_rome()
    with _lock:
        if _seen.get(user_id) == day:
            return
        if len(_seen) > 50000:
            _seen.clear()
        _seen[user_id] = day
    db = SessionLocal()
    try:
        if _insert_ignore(db, UserActivityDay, {'user_id': user_id, 'day': day,
                                                'first_seen_at': datetime.now(timezone.utc)}):
            _apply_new_day(db, user_id, day)
        db.commit()
    except Exception:
        db.rollback()
        with _lock:
            _seen.pop(user_id, None)
        log.exception('continuità: accesso non registrato per l’utente %s', user_id)
    finally:
        db.close()


def effective_streak_expr(today: date):
    """Striscia «viva»: vale solo se l'ultimo accesso è di oggi o di ieri."""
    return case((UserEngagement.last_active_day >= today - timedelta(days=1), UserEngagement.current_streak),
                else_=0)


def effective_streak(row: UserEngagement, today: date) -> int:
    if row.last_active_day is None or row.last_active_day < today - timedelta(days=1):
        return 0
    return row.current_streak or 0


def summary(db) -> dict:
    today = today_rome()
    tracked = db.query(func.count(UserEngagement.user_id)).scalar() or 0
    active_today = db.query(func.count(UserEngagement.user_id)) \
        .filter(UserEngagement.last_active_day == today).scalar() or 0
    active_7 = db.query(func.count(func.distinct(UserActivityDay.user_id))) \
        .filter(UserActivityDay.day > today - timedelta(days=7)).scalar() or 0
    alive = db.query(func.count(UserEngagement.user_id)) \
        .filter(UserEngagement.last_active_day >= today - timedelta(days=1),
                UserEngagement.current_streak >= 2).scalar() or 0
    best = db.query(func.max(UserEngagement.longest_streak)).scalar() or 0
    return {'tracked_users': tracked, 'active_today': active_today, 'active_last_7_days': active_7,
            'live_streaks': alive, 'best_streak': best, 'today': today.isoformat()}

