"""Continuità di accesso e punteggio degli utenti.

- user_activity_days: un giorno (ora italiana) in cui l'utente ha usato l'app.
- user_engagement: riepilogo per utente (striscia attuale, record, giorni, punti).
- user_point_events: registro dei punti. Il punteggio è la somma di questo
  registro, così classifica e sfide potranno aggiungere altre voci
  (esercizi, sfide vinte, ricompense) senza cambiare le tabelle.
"""
from datetime import datetime, timezone

from sqlalchemy import Column, Date, DateTime, ForeignKey, Integer, String

from core.database import Base


def utc_now():
    return datetime.now(timezone.utc)


class UserActivityDay(Base):
    __tablename__ = 'user_activity_days'

    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), primary_key=True)
    day = Column(Date, primary_key=True, index=True)
    first_seen_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)


class UserEngagement(Base):
    __tablename__ = 'user_engagement'

    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), primary_key=True)
    current_streak = Column(Integer, nullable=False, default=0)
    longest_streak = Column(Integer, nullable=False, default=0, index=True)
    longest_streak_end = Column(Date, nullable=True)
    first_active_day = Column(Date, nullable=True)
    last_active_day = Column(Date, nullable=True, index=True)
    active_days = Column(Integer, nullable=False, default=0)
    points = Column(Integer, nullable=False, default=0, index=True)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now)


class UserPointEvent(Base):
    __tablename__ = 'user_point_events'

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    # daily_access | streak_bonus | (in futuro: exercise, challenge, reward, admin)
    kind = Column(String(40), nullable=False, index=True)
    points = Column(Integer, nullable=False)
    day = Column(Date, nullable=True)
    note = Column(String(200), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now, index=True)
