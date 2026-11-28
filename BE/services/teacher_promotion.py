"""Promozione da studente a docente (richiesta dal profilo, decisione dell'admin).

Regole:
- solo un account con ruolo «student» può chiederla (admin/creator/teacher no);
- una sola richiesta in attesa per volta;
- per ogni materia si è docente o studente, mai entrambi: le materie che
  l'utente sta studiando (user_subjects) non si possono chiedere;
- finché la richiesta è in attesa l'utente resta studente; il suo
  teacher_verification_status è «pending», così nome, email e password restano
  bloccati durante la verifica (services/verification_lock.py);
- se approvata: ruolo «teacher», docente verificato, e gli insegnamenti
  richiesti vengono creati già verificati.
"""

import json
from datetime import datetime, timezone

from sqlalchemy.orm import Session

from models.subject import Subject, SubjectOffering, UserSubject
from models.teacher_assignment import TeacherAssignment
from models.teacher_promotion_request import TeacherPromotionRequest
from models.user import User
from schemas.teacher_promotion import TeacherPromotionCreate, TeacherPromotionDecision

PENDING = "pending"
APPROVED = "approved"
REJECTED = "rejected"
CANCELLED = "cancelled"


def _now():
    return datetime.now(timezone.utc)


def _subjects_of(request: TeacherPromotionRequest) -> list[dict]:
    try:
        data = json.loads(request.subjects_json or "[]")
    except (TypeError, ValueError):
        return []
    return [item for item in data if isinstance(item, dict) and isinstance(item.get("subject_id"), int)]


def serialize(db: Session, request: TeacherPromotionRequest, include_user: bool = False) -> dict:
    items = _subjects_of(request)
    ids = [item["subject_id"] for item in items]
    subjects = {s.id: s for s in db.query(Subject).filter(Subject.id.in_(ids)).all()} if ids else {}
    out_subjects = []
    for item in items:
        subject = subjects.get(item["subject_id"])
        if subject is None:
            continue
        out_subjects.append({
            "subject_id": subject.id,
            "offering_id": item.get("offering_id"),
            "subject_name": subject.name,
            "course": subject.course,
            "department": subject.department,
            "university": subject.university,
            "study_year": subject.study_year,
        })
    data = {
        "id": request.id,
        "user_id": request.user_id,
        "status": request.status,
        "institutional_email": request.institutional_email,
        "note": request.note,
        "subjects": out_subjects,
        "decision_note": request.decision_note,
        "decided_at": request.decided_at,
        "created_at": request.created_at,
    }
    if include_user:
        user = db.get(User, request.user_id)
        if user is not None:
            data["user_name"] = f"{user.first_name or ''} {user.last_name or ''}".strip()
            data["user_email"] = user.email
    return data


def latest_for_user(db: Session, user: User) -> TeacherPromotionRequest | None:
    return (
        db.query(TeacherPromotionRequest)
        .filter(TeacherPromotionRequest.user_id == user.id)
        .order_by(TeacherPromotionRequest.created_at.desc(), TeacherPromotionRequest.id.desc())
        .first()
    )


def _pending_for_user(db: Session, user_id: int) -> TeacherPromotionRequest | None:
    return (
        db.query(TeacherPromotionRequest)
        .filter(TeacherPromotionRequest.user_id == user_id, TeacherPromotionRequest.status == PENDING)
        .first()
    )


def create_request(db: Session, user: User, data: TeacherPromotionCreate) -> TeacherPromotionRequest:
    role = (user.role or "").strip().lower()
    if role != "student":
        raise PermissionError("La promozione a docente si richiede da un profilo studente.")
    if _pending_for_user(db, user.id) is not None:
        raise ValueError("Hai già una richiesta in verifica.")

    studied = {
        row.subject_id
        for row in db.query(UserSubject.subject_id).filter(UserSubject.user_id == user.id).all()
    }
    seen: set[tuple[int, int | None]] = set()
    clean: list[dict] = []
    for item in data.subjects:
        key = (item.subject_id, item.offering_id)
        if key in seen:
            continue
        seen.add(key)
        subject = (
            db.query(Subject)
            .filter(Subject.id == item.subject_id, Subject.is_active.is_(True))
            .first()
        )
        if subject is None:
            raise ValueError("Una delle materie scelte non esiste più.")
        if item.offering_id is not None:
            offering = (
                db.query(SubjectOffering)
                .filter(
                    SubjectOffering.id == item.offering_id,
                    SubjectOffering.subject_id == item.subject_id,
                    SubjectOffering.is_active.is_(True),
                )
                .first()
            )
            if offering is None:
                raise ValueError(f"L'edizione scelta per «{subject.name}» non esiste più.")
        if subject.id in studied:
            raise ValueError(
                f"«{subject.name}» è tra le materie che studi: per una materia si è docente "
                "o studente, non entrambi. Toglila dalle tue materie o scegline un'altra."
            )
        clean.append({"subject_id": item.subject_id, "offering_id": item.offering_id})

    request = TeacherPromotionRequest(
        user_id=user.id,
        status=PENDING,
        institutional_email=data.institutional_email,
        note=data.note,
        subjects_json=json.dumps(clean),
    )
    db.add(request)
    user.teacher_verification_status = "pending"
    db.commit()
    db.refresh(request)
    return request


def cancel_request(db: Session, user: User) -> None:
    request = _pending_for_user(db, user.id)
    if request is None:
        raise ValueError("Non hai richieste in verifica.")
    request.status = CANCELLED
    request.decided_at = _now()
    if (user.role or "").strip().lower() == "student":
        user.teacher_verification_status = "not_required"
    db.commit()


def list_requests(db: Session, status: str | None = PENDING) -> list[TeacherPromotionRequest]:
    query = db.query(TeacherPromotionRequest)
    if status:
        query = query.filter(TeacherPromotionRequest.status == status)
    return query.order_by(TeacherPromotionRequest.created_at.asc()).limit(200).all()


def count_pending(db: Session) -> int:
    return db.query(TeacherPromotionRequest).filter(TeacherPromotionRequest.status == PENDING).count()


def decide_request(db: Session, request_id: int, admin: User, decision: TeacherPromotionDecision) -> TeacherPromotionRequest:
    request = db.get(TeacherPromotionRequest, request_id)
    if request is None:
        raise LookupError("Richiesta non trovata.")
    if request.status != PENDING:
        raise ValueError("Questa richiesta è già stata decisa.")
    user = db.get(User, request.user_id)
    if user is None or not user.is_active:
        raise ValueError("L'account non è più attivo.")
    if request.user_id == admin.id:
        raise PermissionError("Non puoi decidere una tua richiesta.")

    now = _now()
    request.decided_by = admin.id
    request.decided_at = now
    request.decision_note = (decision.note or "").strip() or None

    if decision.status == REJECTED:
        request.status = REJECTED
        if (user.role or "").strip().lower() == "student":
            user.teacher_verification_status = "rejected"
        db.commit()
        db.refresh(request)
        return request

    role = (user.role or "").strip().lower()
    if role != "student":
        raise ValueError("L'account non è più uno studente: la promozione non si può applicare.")

    user.role = "teacher"
    user.teacher_verification_status = "verified"
    user.teacher_verified_by = admin.id
    user.teacher_verified_at = now

    for item in _subjects_of(request):
        query = db.query(TeacherAssignment).filter(
            TeacherAssignment.user_id == user.id,
            TeacherAssignment.subject_id == item["subject_id"],
        )
        if item.get("offering_id") is None:
            query = query.filter(TeacherAssignment.offering_id.is_(None))
        else:
            query = query.filter(TeacherAssignment.offering_id == item["offering_id"])
        assignment = query.first()
        if assignment is None:
            assignment = TeacherAssignment(
                user_id=user.id,
                subject_id=item["subject_id"],
                offering_id=item.get("offering_id"),
                is_current=True,
            )
            db.add(assignment)
        assignment.verification_status = "verified"
        assignment.verified_by = admin.id
        assignment.verified_at = now

    request.status = APPROVED
    db.commit()
    db.refresh(request)
    return request
