"""Richieste tra utenti: «Contatta» dal profilo con conversazione e risposte (app + email)."""
from datetime import datetime, timezone

from sqlalchemy import Boolean, Column, DateTime, ForeignKey, Integer, String, Text

from core.database import Base


def utc_now():
    return datetime.now(timezone.utc)


class ContactThread(Base):
    __tablename__ = 'contact_threads'

    id = Column(Integer, primary_key=True, index=True)
    sender_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    recipient_id = Column(Integer, ForeignKey('users.id', ondelete='CASCADE'), nullable=False, index=True)
    request_type = Column(String(30), nullable=False)       # general | help | private_lesson | institutional_tutoring
    subject_id = Column(Integer, nullable=True)
    subject = Column(String(200), nullable=False)            # oggetto scritto nel modulo Contatta
    status = Column(String(10), nullable=False, default='open')   # open | answered | closed
    sender_unread = Column(Boolean, nullable=False, default=False)
    recipient_unread = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
    last_message_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)


class ContactMessage(Base):
    __tablename__ = 'contact_messages'

    id = Column(Integer, primary_key=True, index=True)
    thread_id = Column(Integer, ForeignKey('contact_threads.id', ondelete='CASCADE'), nullable=False, index=True)
    author_id = Column(Integer, ForeignKey('users.id', ondelete='SET NULL'), nullable=True)
    body = Column(Text, nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
