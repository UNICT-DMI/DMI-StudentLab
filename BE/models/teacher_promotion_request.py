"""Richiesta di promozione a docente fatta da uno studente dal suo profilo.

Flusso: lo studente invia la richiesta (materie che insegna, email istituzionale,
nota) → resta studente finché un admin non decide → se approvata diventa
docente verificato con gli insegnamenti già verificati.
"""

from sqlalchemy import (
    Column,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
)
from sqlalchemy.sql import func

from core.database import Base


class TeacherPromotionRequest(Base):
    __tablename__ = "teacher_promotion_requests"

    id = Column(Integer, primary_key=True, index=True)

    user_id = Column(
        Integer,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )

    # pending | approved | rejected | cancelled
    status = Column(String(20), nullable=False, default="pending", index=True)

    institutional_email = Column(String(255), nullable=True)

    note = Column(Text, nullable=True)

    # JSON: [{"subject_id": 1, "offering_id": null}, ...]
    subjects_json = Column(Text, nullable=False, default="[]")

    decided_by = Column(
        Integer,
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )

    decided_at = Column(DateTime(timezone=True), nullable=True)

    decision_note = Column(Text, nullable=True)

    created_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now())

    __table_args__ = (
        Index("ix_teacher_promotion_requests_user_status", "user_id", "status"),
    )
