"""Fonti degli avvisi: lettura per il sito degli avvisi e gestione dall'admin.

`load_source_map(db)` restituisce lo stesso formato che prima era scritto nel
codice di routes/dmi_external_notice.py:
    {(host, prefisso_percorso): (tipo, dipartimento, corso)}
Se la tabella non esiste ancora (migrazione non lanciata) o è vuota, si usano
le fonti di prima: niente si rompe durante l'aggiornamento.
"""

import re
from urllib.parse import urlsplit

from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from models.notice_source import NoticeSource
from models.user import User
from schemas.notice_source import NoticeSourceIn, NoticeSourceUpdate

_COURSE_RE = re.compile(r"^[A-Za-z]{1,4}-\d{1,3}$")
_DEPT_RE = re.compile(r"^[A-Za-z][A-Za-z0-9]{1,15}$")


def normalize_path(path: str) -> str:
    return path.lower().replace("/it/corsi/", "/corsi/", 1).rstrip("/") + "/"


def validate_listing_url(url: str) -> tuple[str, str]:
    """HTTPS, niente credenziali, porta, query o frammento. Restituisce (host, prefisso)."""
    parts = urlsplit(url.strip())
    if parts.scheme != "https" or not parts.hostname:
        raise ValueError("L'indirizzo deve iniziare con https://")
    if parts.username or parts.password or parts.port not in (None, 443):
        raise ValueError("L'indirizzo non può contenere credenziali o porte.")
    if parts.query or parts.fragment:
        raise ValueError("Usa l'indirizzo della pagina elenco senza parametri (niente «?» o «#»).")
    if not parts.path.strip("/"):
        raise ValueError("Indica la pagina elenco degli avvisi, non la home del sito.")
    return parts.hostname.lower(), normalize_path(parts.path)


def canonical_url(url: str) -> str:
    parts = urlsplit(url.strip())
    return f"https://{parts.hostname.lower()}{parts.path.rstrip('/')}"


def load_source_map(db: Session, fallback: dict) -> dict:
    try:
        rows = db.query(NoticeSource).filter(NoticeSource.is_active.is_(True)).all()
    except SQLAlchemyError:
        db.rollback()
        return fallback
    if not rows:
        return fallback
    result = {}
    for row in rows:
        try:
            host, prefix = validate_listing_url(row.listing_url)
        except ValueError:
            continue
        result[(host, prefix)] = (row.kind, row.department or None, row.course or None)
    return result or fallback


def public_list(db: Session) -> list[dict] | None:
    """Fonti attive per l'app e per lo script di sincronizzazione (None se la tabella non c'è)."""
    try:
        rows = (
            db.query(NoticeSource)
            .filter(NoticeSource.is_active.is_(True))
            .order_by(NoticeSource.university, NoticeSource.department, NoticeSource.course, NoticeSource.kind)
            .all()
        )
    except SQLAlchemyError:
        db.rollback()
        return None
    return [
        {
            "university": row.university,
            "department": row.department,
            "department_name": row.department_name,
            "course": row.course,
            "course_name": row.course_name,
            "kind": row.kind,
            "listing_url": row.listing_url,
        }
        for row in rows
    ] or None


def _check(data: NoticeSourceIn) -> tuple[str | None, str | None]:
    department = (data.department or "").strip().upper() or None
    course = (data.course or "").strip().upper() or None
    if data.kind == "ateneo":
        return None, None
    if not department or not _DEPT_RE.match(department):
        raise ValueError("Indica la sigla del dipartimento (es. DMI).")
    if not course or not _COURSE_RE.match(course):
        raise ValueError("Indica il codice del corso (es. L-31 o LM-18).")
    return department, course


def list_all(db: Session) -> list[NoticeSource]:
    return (
        db.query(NoticeSource)
        .order_by(NoticeSource.university, NoticeSource.department, NoticeSource.course, NoticeSource.kind)
        .all()
    )


def create(db: Session, admin: User, data: NoticeSourceIn) -> NoticeSource:
    validate_listing_url(data.listing_url)
    department, course = _check(data)
    url = canonical_url(data.listing_url)
    if db.query(NoticeSource.id).filter(NoticeSource.listing_url == url).first():
        raise ValueError("Questa pagina elenco è già tra le fonti.")
    row = NoticeSource(
        kind=data.kind,
        university=data.university.strip(),
        department=department,
        department_name=(data.department_name or "").strip() or None,
        course=course,
        course_name=(data.course_name or "").strip() or None,
        listing_url=url,
        is_active=data.is_active,
        created_by=admin.id,
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    return row


def update(db: Session, source_id: int, data: NoticeSourceUpdate) -> NoticeSource:
    row = db.get(NoticeSource, source_id)
    if row is None:
        raise LookupError("Fonte non trovata.")
    if data.department_name is not None:
        row.department_name = data.department_name.strip() or None
    if data.course_name is not None:
        row.course_name = data.course_name.strip() or None
    if data.is_active is not None:
        row.is_active = data.is_active
    db.commit()
    db.refresh(row)
    return row
