"""Punteggio, sfide e badge (Esercitazioni). Le sfide hanno già le tabelle ma si attivano più avanti."""
from datetime import datetime, timezone

from sqlalchemy import JSON, Boolean, Column, Date, DateTime, Float, ForeignKey, Integer, String, UniqueConstraint

from core.database import Base


def utc_now():
    return datetime.now(timezone.utc)


class GameChallenge(Base):
    __tablename__ = 'game_challenges'

    id = Column(Integer, primary_key=True, index=True)
    mode = Column(String(10), nullable=False)                 # async (avversario offline) | live (in diretta)
    challenger_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    opponent_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    subjects = Column(JSON, nullable=False, default=list)     # [{department, course, subject, cfu}]
    weight = Column(Float, nullable=False, default=1.0)
    question_ids = Column(JSON, nullable=False, default=list)
    question_count = Column(Integer, nullable=False)
    seconds_per_question = Column(Integer, nullable=False, default=30)
    status = Column(String(20), nullable=False, default='pending', index=True)
    challenger_attempt_id = Column(Integer, ForeignKey('quiz_attempts.id', ondelete='SET NULL'))
    opponent_attempt_id = Column(Integer, ForeignKey('quiz_attempts.id', ondelete='SET NULL'))
    winner_id = Column(Integer, ForeignKey('users.id', ondelete='SET NULL'))
    expires_at = Column(DateTime(timezone=True))
    reminded_at = Column(DateTime(timezone=True))
    reminders_sent = Column(Integer, nullable=False, default=0)   # promemoria a 24 h e a 2 h
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
    completed_at = Column(DateTime(timezone=True))
    config = Column(JSON)                                     # modalità (services/challenge_modes.py)
    reply_to_id = Column(Integer, ForeignKey('game_challenges.id', ondelete='SET NULL'))   # controproposta


class GameScore(Base):
    """Ogni assegnazione di punti, con il dettaglio di come è stata calcolata."""
    __tablename__ = 'game_scores'
    __table_args__ = (UniqueConstraint('user_id', 'attempt_id', 'source', name='uq_game_score_attempt'),)

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    source = Column(String(20), nullable=False)                # practice | challenge | challenge_penalty
    attempt_id = Column(Integer, ForeignKey('quiz_attempts.id', ondelete='SET NULL'))
    challenge_id = Column(Integer, ForeignKey('game_challenges.id', ondelete='SET NULL'))
    subject = Column(String(255))
    cfu = Column(Integer)
    weight = Column(Float, nullable=False, default=1.0)
    correct = Column(Integer, nullable=False, default=0)
    scored_questions = Column(Integer, nullable=False, default=0)
    base_points = Column(Integer, nullable=False, default=0)
    speed_bonus = Column(Integer, nullable=False, default=0)
    win_bonus = Column(Integer, nullable=False, default=0)
    multiplier = Column(Integer, nullable=False, default=1)
    total = Column(Integer, nullable=False, default=0)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now, index=True)


class GameQuestionAward(Base):
    """Una domanda dà punti una sola volta al giorno per persona."""
    __tablename__ = 'game_question_awards'

    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), primary_key=True)
    question_key = Column(String(400), primary_key=True)
    day = Column(Date, primary_key=True)


class GameBadge(Base):
    __tablename__ = 'game_badges'
    __table_args__ = (UniqueConstraint('user_id', 'code', 'partner_user_id', name='uq_game_badge'),)

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    code = Column(String(30), nullable=False)                  # friendship | wins | correct | streak …
    partner_user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'))
    count = Column(Integer, nullable=False, default=0)
    level = Column(Integer, nullable=False, default=0)
    level_dates = Column(JSON)                                  # data ISO di ogni livello sbloccato
    first_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)


class GamePlayerSettings(Base):
    __tablename__ = 'game_player_settings'

    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), primary_key=True)
    accept_challenges = Column(Boolean, nullable=False, default=True)
    rank_level = Column(Integer, nullable=False, default=0)      # classe raggiunta (services/game_classes.py)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
