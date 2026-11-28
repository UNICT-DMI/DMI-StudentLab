"""Fonti degli avvisi istituzionali (pagine elenco dei siti di ateneo e dei corsi).

Prima erano scritte nel codice (DMI e DSBGA). Ora le gestisce l'admin da
Admin Panel → Istituzione → Fonti degli avvisi: aggiungere un dipartimento o un
corso non richiede più di aggiornare l'app o il backend.
"""

from sqlalchemy import Boolean, Column, DateTime, ForeignKey, Integer, String, Text
from sqlalchemy.sql import func

from core.database import Base


class NoticeSource(Base):
    __tablename__ = "notice_sources"

    id = Column(Integer, primary_key=True, index=True)

    # ateneo | corso | docente
    kind = Column(String(16), nullable=False)

    university = Column(String(255), nullable=False, default="Università di Catania")

    # Sigla e nome del dipartimento (es. DMI, «Dipartimento di Matematica e Informatica»).
    department = Column(String(64), nullable=True)
    department_name = Column(String(255), nullable=True)

    # Codice e nome del corso (es. L-31, «Informatica L-31»).
    course = Column(String(32), nullable=True)
    course_name = Column(String(255), nullable=True)

    # Pagina elenco ufficiale (HTTPS), es. https://web.dmi.unict.it/corsi/l-31/avvisi
    listing_url = Column(Text, nullable=False, unique=True)

    is_active = Column(Boolean, nullable=False, default=True, index=True)

    created_by = Column(Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now())
    updated_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now())
