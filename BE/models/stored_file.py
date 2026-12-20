"""File caricati dagli utenti e conservati su Google Drive al posto di Vercel Blob.

La riga fa da indice e da cache: dal percorso usato dall'app (stored_name, per esempio
groups/group_3/...) si ricava subito il file su Drive, senza chiedere elenchi a Google.
Un percorso senza riga qui è un file vecchio rimasto su Blob.
"""
from datetime import datetime, timezone

from sqlalchemy import BigInteger, Column, DateTime, Integer, String, Text

from core.database import Base


def utc_now():
    return datetime.now(timezone.utc)


class StoredFile(Base):
    __tablename__ = 'stored_files'

    id = Column(Integer, primary_key=True)
    key = Column(String(64), nullable=False, unique=True, index=True)   # sha256 del percorso
    pathname = Column(Text, nullable=False)
    kind = Column(String(32), nullable=False)
    owner_id = Column(Integer, nullable=True, index=True)
    drive_file_id = Column(String(128), nullable=True, index=True)
    size = Column(BigInteger, nullable=False, default=0)
    sha256 = Column(String(64), nullable=False)
    mime_type = Column(String(150), nullable=False)
    status = Column(String(16), nullable=False, default='pending', index=True)   # pending, stored, deleted
    created_at = Column(DateTime(timezone=True), nullable=False, default=utc_now)
    stored_at = Column(DateTime(timezone=True), nullable=True)
    deleted_at = Column(DateTime(timezone=True), nullable=True)
    last_access_at = Column(DateTime(timezone=True), nullable=True)
