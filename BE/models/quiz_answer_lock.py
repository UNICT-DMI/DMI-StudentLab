"""Prima risposta data a una domanda (bloccata): per tentativo ('a:<id>') o per sessione ospite ('s:…');
le righe 'ip:…' contano le verifiche degli ospiti. Regole in services/answer_guard.py."""
from datetime import datetime, timezone

from sqlalchemy import Column, DateTime, Integer, String, UniqueConstraint

from core.database import Base


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


class QuizAnswerLock(Base):
    __tablename__ = 'quiz_answer_locks'
    __table_args__ = (UniqueConstraint('scope', 'question_id', name='uq_quiz_answer_lock'),)

    id = Column(Integer, primary_key=True, index=True)
    scope = Column(String(80), nullable=False, index=True)
    question_id = Column(String(160), nullable=False)
    selected_option_id = Column(String(100))
    response_time_seconds = Column(Integer)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now, index=True)
