"""Medaglie per argomento (catalogo modificabile dall'admin), medaglie ottenute e risposte giuste per domanda.

Una medaglia si ottiene quando hai risposto giusto almeno una volta a tutte le domande dei suoi argomenti
e hai già tutte le medaglie che richiede. Regole in services/game_medals.py.
"""
from datetime import datetime, timezone

from sqlalchemy import JSON, Boolean, Column, DateTime, ForeignKey, Integer, String, UniqueConstraint

from core.database import Base


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


class GameMedal(Base):
    __tablename__ = 'game_medals'

    code = Column(String(60), primary_key=True)
    name = Column(String(120), nullable=False)
    icon = Column(String(60), nullable=False, default='workspace_premium')
    color = Column(String(9), nullable=False, default='#2F64F0')
    is_title = Column(Boolean, nullable=False, default=False)      # titolo: medaglia grande, di solito senza argomenti propri
    visible = Column(Boolean, nullable=False, default=True)        # nascosta: non si mostra e non si assegna
    sort = Column(Integer, nullable=False, default=0)
    note = Column(String(500))
    topics = Column(JSON, nullable=False, default=list)            # [{department, course, subject, topic}]
    requires = Column(JSON, nullable=False, default=list)          # [codice medaglia]
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)


class GameMedalAward(Base):
    __tablename__ = 'game_medal_awards'
    __table_args__ = (UniqueConstraint('user_id', 'medal_code', name='uq_game_medal_award'),)

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    medal_code = Column(String(60), nullable=False, index=True)
    awarded_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)


class GameCorrectAnswer(Base):
    """Prima risposta giusta di un utente a una domanda (una riga per domanda, per sempre)."""
    __tablename__ = 'game_correct_answers'
    __table_args__ = (UniqueConstraint('user_id', 'department', 'course', 'subject', 'question_id',
                                       name='uq_game_correct_answer'),)

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    department = Column(String(100), nullable=False)
    course = Column(String(100), nullable=False)
    subject = Column(String(255), nullable=False)
    topic = Column(String(255))
    question_id = Column(String(100), nullable=False)
    first_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
