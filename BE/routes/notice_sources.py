"""Admin → Istituzione → Fonti degli avvisi.

GET   /admin/notice-sources            tutte le fonti (anche disattivate)
POST  /admin/notice-sources            nuova fonte
PATCH /admin/notice-sources/{id}       nomi visibili, attiva/disattiva

Le fonti attive sono pubbliche in GET /institutional-notices/sources (usata
dall'app per i filtri e dallo script orario che legge i siti).
Una fonte non si cancella: si disattiva, così gli avvisi già importati restano
collegati alla loro provenienza.
"""

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.user import User
from schemas.notice_source import NoticeSourceIn, NoticeSourceResponse, NoticeSourceUpdate
from services import notice_sources as service

router = APIRouter(prefix="/admin/notice-sources", tags=["notice-sources"])


@router.get("", response_model=list[NoticeSourceResponse])
def api_list_notice_sources(
    current_user: User = Depends(get_admin_user),
    db: Session = Depends(get_db),
):
    return service.list_all(db)


@router.post("", response_model=NoticeSourceResponse, status_code=201)
def api_create_notice_source(
    body: NoticeSourceIn,
    current_user: User = Depends(get_admin_user),
    db: Session = Depends(get_db),
):
    try:
        return service.create(db, current_user, body)
    except ValueError as exc:
        db.rollback()
        raise HTTPException(status_code=400, detail=str(exc))


@router.patch("/{source_id}", response_model=NoticeSourceResponse)
def api_update_notice_source(
    source_id: int,
    body: NoticeSourceUpdate,
    current_user: User = Depends(get_admin_user),
    db: Session = Depends(get_db),
):
    try:
        return service.update(db, source_id, body)
    except LookupError as exc:
        db.rollback()
        raise HTTPException(status_code=404, detail=str(exc))
