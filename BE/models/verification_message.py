"""Verifica studenti: conversazione admin ↔ studente, allegati e registro delle modifiche agli account."""
from datetime import datetime, timezone

from sqlalchemy import Column, DateTime, ForeignKey, Integer, String, Text

from core.database import Base


def utc_now():
    return datetime.now(timezone.utc)


class VerificationMessage(Base):
    """Un messaggio legato alla verifica di uno studente.

    kind: 'request' (l'admin chiede dati), 'reply' (lo studente risponde), 'decision' (verificato/rifiutato),
    'system' (es. richiesta chiusa per scadenza).
    """
    __tablename__ = 'verification_messages'

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    author_id = Column(Integer, ForeignKey('users.id', ondelete='SET NULL'), nullable=True)
    kind = Column(String(20), nullable=False)
    body = Column(Text, nullable=True)
    requested_items = Column(Text, nullable=True)  # JSON: ["path", "matricola", "certificate", ...]
    answers = Column(Text, nullable=True)          # JSON: {"matricola": "...", "university": "..."}
    due_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)


class VerificationAttachment(Base):
    """File inviato dallo studente: Blob privato, cancellato 90 giorni dopo la decisione."""
    __tablename__ = 'verification_attachments'

    id = Column(Integer, primary_key=True, index=True)
    message_id = Column(Integer, ForeignKey('verification_messages.id', ondelete='CASCADE'), nullable=False, index=True)
    stored_name = Column(String(300), nullable=False)
    original_name = Column(String(200), nullable=False)
    content_type = Column(String(80), nullable=False)
    size = Column(Integer, nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
    deleted_at = Column(DateTime(timezone=True), nullable=True)


class AdminAccountChange(Base):
    """Modifica fatta da un amministratore su un account: prima → dopo, motivo, chi e quando."""
    __tablename__ = 'admin_account_changes'

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    admin_id = Column(Integer, ForeignKey('users.id', ondelete='SET NULL'), nullable=True)
    field = Column(String(40), nullable=False)
    old_value = Column(Text, nullable=True)
    new_value = Column(Text, nullable=True)
    reason = Column(String(300), nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)


class AcademicEmailDomain(Base):
    """Dominio email di un ateneo: 'students' abilita la verifica con codice dal profilo, 'staff' è il personale.
    Vale anche per i sottodomini (es. studium.unict.it per unict.it)."""
    __tablename__ = 'academic_email_domains'

    id = Column(Integer, primary_key=True, index=True)
    university_code = Column(String(50), nullable=False, index=True)
    university = Column(String(200), nullable=False)
    domain = Column(String(255), nullable=False, unique=True)
    kind = Column(String(10), nullable=False, default='students')
    created_by = Column(Integer, ForeignKey('users.id', ondelete='SET NULL'), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)


class InstitutionalEmailCode(Base):
    """Codice in attesa di conferma: niente indirizzo in chiaro, solo impronte (HMAC) e dominio."""
    __tablename__ = 'institutional_email_codes'

    user_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), primary_key=True)
    email_hash = Column(String(64), nullable=False)
    domain = Column(String(255), nullable=False)
    code_hash = Column(String(64), nullable=False)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    attempts = Column(Integer, nullable=False, default=0)
    sends = Column(Integer, nullable=False, default=0)
    window_started_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
    last_sent_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
