"""Sfide lanciate da un ospite (senza account) a un utente registrato. Regole in services/guest_challenges.py."""
from datetime import datetime, timezone

from sqlalchemy import JSON, Column, DateTime, Float, ForeignKey, Integer, String

from core.database import Base


def utc_now():
    return datetime.now(timezone.utc)


class GameGuestChallenge(Base):
    __tablename__ = 'game_guest_challenges'

    id = Column(Integer, primary_key=True, index=True)
    nickname = Column(String(24), nullable=False)
    token_hash = Column(String(64), nullable=False, unique=True)      # il codice resta solo sul dispositivo
    ip_hash = Column(String(40), nullable=False, index=True)          # limite di sfide per rete
    opponent_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    config = Column(JSON, nullable=False)
    questions_snapshot = Column(JSON, nullable=False, default=list)   # 12 domande con soluzioni (solo server)
    guest_answers = Column(JSON)                                       # {question_id: option_id | None}
    guest_correct = Column(Integer)
    guest_elapsed_seconds = Column(Integer)
    guest_completed_at = Column(DateTime(timezone=True))
    # playing (l'ospite gioca) | pending (tocca all'utente) | accepted | completed | declined | expired
    status = Column(String(20), nullable=False, default='playing', index=True)
    opponent_attempt_id = Column(Integer, ForeignKey('quiz_attempts.id', ondelete='SET NULL'))
    opponent_correct = Column(Integer)
    opponent_elapsed_seconds = Column(Integer)
    winner = Column(String(10))                                        # guest | opponent | pari
    weight = Column(Float, nullable=False, default=1.0)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now, index=True)
    completed_at = Column(DateTime(timezone=True))
