"""Rotte della promozione a docente.

Utente:  GET/POST/DELETE /me/teacher_promotion
Admin:   GET /admin/teacher_promotions[?status=pending|approved|rejected|cancelled|all]
         GET /admin/teacher_promotions/count
         PATCH /admin/teacher_promotions/{id}   {status: approved|rejected, note}
"""

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user, get_current_user
from models.user import User
from schemas.teacher_promotion import (
    TeacherPromotionCreate,
    TeacherPromotionDecision,
    TeacherPromotionResponse,
)
from services import teacher_promotion as service

router = APIRouter(tags=["teacher-promotion"])

_STATUSES = {"pending", "approved", "rejected", "cancelled", "all"}


@router.get("/me/teacher_promotion", response_model=TeacherPromotionResponse | None)
def api_my_teacher_promotion(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    request = service.latest_for_user(db, current_user)
    return None if request is None else service.serialize(db, request)


@router.post("/me/teacher_promotion", response_model=TeacherPromotionResponse, status_code=201)
def api_request_teacher_promotion(
    body: TeacherPromotionCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    try:
        request = service.create_request(db, current_user, body)
    except PermissionError as exc:
        db.rollback()
        raise HTTPException(status_code=403, detail=str(exc))
    except ValueError as exc:
        db.rollback()
        raise HTTPException(status_code=400, detail=str(exc))
    return service.serialize(db, request)


@router.delete("/me/teacher_promotion", status_code=204)
def api_cancel_teacher_promotion(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    try:
        service.cancel_request(db, current_user)
    except ValueError as exc:
        db.rollback()
        raise HTTPException(status_code=400, detail=str(exc))


@router.get("/admin/teacher_promotions/count")
def api_admin_teacher_promotions_count(
    current_user: User = Depends(get_admin_user),
    db: Session = Depends(get_db),
):
    return {"pending": service.count_pending(db)}


@router.get("/admin/teacher_promotions", response_model=list[TeacherPromotionResponse])
def api_admin_teacher_promotions(
    status: str = Query(default="pending"),
    current_user: User = Depends(get_admin_user),
    db: Session = Depends(get_db),
):
    if status not in _STATUSES:
        raise HTTPException(status_code=400, detail="Stato non valido.")
    rows = service.list_requests(db, None if status == "all" else status)
    return [service.serialize(db, row, include_user=True) for row in rows]


@router.patch("/admin/teacher_promotions/{request_id}", response_model=TeacherPromotionResponse)
def api_admin_decide_teacher_promotion(
    request_id: int,
    body: TeacherPromotionDecision,
    current_user: User = Depends(get_admin_user),
    db: Session = Depends(get_db),
):
    try:
        request = service.decide_request(db, request_id, current_user, body)
    except LookupError as exc:
        db.rollback()
        raise HTTPException(status_code=404, detail=str(exc))
    except PermissionError as exc:
        db.rollback()
        raise HTTPException(status_code=403, detail=str(exc))
    except ValueError as exc:
        db.rollback()
        raise HTTPException(status_code=400, detail=str(exc))
    return service.serialize(db, request, include_user=True)
