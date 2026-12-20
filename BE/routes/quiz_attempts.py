from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_current_user
from models.user import User
from schemas.quiz_attempt import (
    QuizAttemptDetailResponse,
    QuizAttemptHistoryResponse,
    QuizAttemptResponse,
    QuizAttemptStart,
    QuizAttemptSubmit,
)
from services.quiz_attempt_service import (
    complete_quiz_attempt,
    delete_quiz_attempt,
    get_quiz_attempt_by_id,
    get_student_quiz_history,
    hide_quiz_attempt_from_history,
    register_attempt_interruption,
    restore_quiz_attempt_to_history,
    resume_quiz_attempt,
    start_assigned_quiz_attempt,
    start_quiz_attempt,
)


router = APIRouter(prefix="/quiz-attempts", tags=["quiz-attempts"])


def _raise(exc: Exception):
    if isinstance(exc, PermissionError):
        raise HTTPException(status_code=403, detail=str(exc)) from exc
    raise HTTPException(status_code=400, detail=str(exc)) from exc


def _raise_internal(db: Session, message: str):
    db.rollback()
    raise HTTPException(status_code=500, detail=message)


@router.post("/start")
def api_start_quiz_attempt(
    data: QuizAttemptStart,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    try:
        return start_quiz_attempt(db, current_user, data)
    except (ValueError, PermissionError) as exc:
        _raise(exc)
    except Exception:
        _raise_internal(db, "Non è stato possibile avviare il quiz.")


@router.post("/assignments/{assignment_id}/start")
def api_start_assigned_quiz_attempt(
    assignment_id: int,
    supported_types: str | None = Query(default=None, max_length=400),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    # v18: l'app dichiara quali tipi di esercizio sa mostrare (es. "ordina,abbina,grafo").
    # Le versioni precedenti non lo mandano e ricevono solo domande a risposta multipla.
    supported = {value.strip() for value in (supported_types or "").split(",") if value.strip()}
    try:
        return start_assigned_quiz_attempt(db, current_user, assignment_id, supported)
    except (ValueError, PermissionError) as exc:
        _raise(exc)
    except Exception:
        _raise_internal(db, "Non è stato possibile avviare il quiz assegnato.")


@router.get("/{attempt_id}/resume")
def api_resume_quiz_attempt(
    attempt_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    try:
        return resume_quiz_attempt(db, current_user, attempt_id)
    except (ValueError, PermissionError) as exc:
        _raise(exc)
    except Exception:
        _raise_internal(db, "Non è stato possibile riprendere il quiz.")


@router.post("/{attempt_id}/interruption", response_model=QuizAttemptResponse)
def api_register_quiz_interruption(
    attempt_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    try:
        return register_attempt_interruption(db, current_user, attempt_id)
    except (ValueError, PermissionError) as exc:
        _raise(exc)
    except Exception:
        _raise_internal(db, "Non è stato possibile registrare l'interruzione del quiz.")


@router.post("/{attempt_id}/complete", response_model=QuizAttemptDetailResponse)
def api_complete_quiz_attempt(
    attempt_id: int,
    data: QuizAttemptSubmit,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    try:
        _use_locked_answers(db, current_user, attempt_id, data)
        attempt = complete_quiz_attempt(db, current_user, attempt_id, data)
    except (ValueError, PermissionError) as exc:
        _raise(exc)
    except Exception:
        _raise_internal(db, "Non è stato possibile completare il quiz.")
    # Sfide: lo stato della sfida e l'avviso all'avversario non possono aspettare.
    try:
        from services.game_challenges import challenge_for_attempt, on_attempt_completed
        if challenge_for_attempt(db, attempt.id) is not None:
            attempt.points = on_attempt_completed(db, attempt)
    except Exception:
        db.rollback()
        import logging
        logging.getLogger(__name__).exception("Sfida non aggiornata per il quiz %s", attempt_id)
    # Punti, badge, medaglie e classe dei quiz normali si calcolano dopo (services/game_pending.py),
    # così la consegna risponde subito con la correzione.
    return attempt


def _use_locked_answers(db: Session, user: User, attempt_id: int, data: QuizAttemptSubmit) -> None:
    """Nei «Quiz» la risposta vale quella data la prima volta (bloccata sul server), non quella rimandata."""
    from models.quiz_attempt import QuizAttempt
    from schemas.quiz_attempt import QuizAnswerSubmit
    from services.answer_guard import OLD_APPS_ALLOWED, attempt_locks
    attempt = db.get(QuizAttempt, attempt_id)
    if attempt is None or attempt.user_id != user.id or attempt.execution_mode != "practice":
        return
    locks = attempt_locks(db, attempt_id)
    if not locks and OLD_APPS_ALLOWED:      # app vecchia: non blocca le risposte
        return
    sent = {str(a.question_id): a for a in data.answers}
    answers = []
    for qid in [str(q) for q in (attempt.question_ids or [])]:
        lock = locks.get(qid)
        payload = sent[qid].answer_payload if qid in sent else None     # esercizi (ordine, codice…): come prima
        answers.append(QuizAnswerSubmit(question_id=qid,
                                        selected_option_id=lock.selected_option_id if lock else None,
                                        response_time_seconds=(lock.response_time_seconds if lock else
                                                               sent[qid].response_time_seconds if qid in sent
                                                               else None),
                                        answer_payload=payload))
    data.answers = answers


class _AnswerIn(BaseModel):
    question_id: str = Field(min_length=1, max_length=100)
    selected_option_id: str = Field(min_length=1, max_length=100)
    response_time_seconds: int | None = Field(default=None, ge=0)


@router.post("/{attempt_id}/answer")
def api_answer_question(
    attempt_id: int,
    data: _AnswerIn,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """«Quiz»: verifica una risposta del tentativo. Vale la prima: le volte dopo torna sempre quella."""
    from models.quiz_attempt import QuizAttempt
    from services.answer_guard import lock_answer
    from services.quiz_service import validate_answer
    attempt = db.get(QuizAttempt, attempt_id)
    if attempt is None or attempt.user_id != current_user.id or attempt.is_deleted:
        raise HTTPException(status_code=404, detail="Tentativo non trovato.")
    if attempt.status != "in_progress":
        raise HTTPException(status_code=409, detail="Il quiz è già stato consegnato.")
    if attempt.execution_mode != "practice":
        raise HTTPException(status_code=403, detail="In questa modalità le risposte si vedono alla consegna.")
    if data.question_id not in {str(q) for q in (attempt.question_ids or [])}:
        raise HTTPException(status_code=404, detail="La domanda non fa parte del quiz.")
    def check(choice: str):
        return validate_answer(id_question=data.question_id, id_choice=choice, department=attempt.department,
                               course=attempt.course, subject=attempt.subject)

    result = check(data.selected_option_id)
    if result is None:
        raise HTTPException(status_code=404, detail="Domanda o risposta non valida.")
    choice = lock_answer(db, f"a:{attempt_id}", data.question_id, data.selected_option_id,
                         data.response_time_seconds) or data.selected_option_id
    if choice != data.selected_option_id:
        result = check(choice) or result
    return {**result, "selected_option_id": choice}


class _BookIn(BaseModel):
    question_id: str = Field(min_length=1, max_length=100)


@router.post("/{attempt_id}/explanation")
def api_question_explanation(
    attempt_id: int,
    data: _BookIn,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Il libro del quiz: definizione formale e spiegazione informale della domanda. Aperto prima di rispondere,
    la domanda vale 0 punti (services/answer_guard.open_book); dopo la risposta non cambia nulla."""
    from models.quiz_attempt import QuizAttempt
    from services.answer_guard import open_book
    from services.quiz_service import find_question
    attempt = db.get(QuizAttempt, attempt_id)
    if attempt is None or attempt.user_id != current_user.id or attempt.is_deleted:
        raise HTTPException(status_code=404, detail="Tentativo non trovato.")
    if attempt.execution_mode != "practice":
        raise HTTPException(status_code=403, detail="In questa modalità le spiegazioni si vedono alla consegna.")
    qid = str(data.question_id)
    if qid not in {str(q) for q in (attempt.question_ids or [])}:
        raise HTTPException(status_code=404, detail="La domanda non fa parte del quiz.")
    question = next((q for q in (attempt.questions_snapshot or [])
                     if isinstance(q, dict) and str(q.get("id_question")) == qid), None)
    if question is None or not (question.get("formal_explanation") or question.get("informal_explanation")):
        question = find_question(id_question=qid, department=attempt.department, course=attempt.course,
                                 subject=attempt.subject) or question or {}
    counts = True
    if attempt.status == "in_progress":
        counts = open_book(db, attempt.id, qid)
    return {
        "question_id": qid,
        "formal_explanation": question.get("formal_explanation") or question.get("explanation") or "",
        "informal_explanation": question.get("informal_explanation") or "",
        "counts_for_points": counts,
    }


@router.get("/me", response_model=QuizAttemptHistoryResponse)
def api_my_quiz_history(
    include_hidden: bool = Query(False),
    limit: int = Query(50, ge=1, le=100),
    offset: int = Query(0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    try:
        return get_student_quiz_history(
            db,
            current_user.id,
            include_hidden=include_hidden,
            limit=limit,
            offset=offset,
        )
    except Exception:
        _raise_internal(db, "Non è stato possibile caricare lo storico dei quiz.")


@router.get("/{attempt_id}", response_model=QuizAttemptDetailResponse)
def api_get_quiz_attempt(
    attempt_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    try:
        attempt = get_quiz_attempt_by_id(db, attempt_id)
        if attempt is None or attempt.is_deleted:
            raise HTTPException(status_code=404, detail="Tentativo non trovato.")
        if attempt.user_id != current_user.id and current_user.role not in {"admin", "creator", "teacher"}:
            raise HTTPException(status_code=403, detail="Non puoi visualizzare questo tentativo.")
        return attempt
    except HTTPException:
        raise
    except Exception:
        _raise_internal(db, "Non è stato possibile caricare il tentativo.")


@router.post("/{attempt_id}/hide", response_model=QuizAttemptResponse)
def api_hide_quiz_attempt(
    attempt_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    attempt = get_quiz_attempt_by_id(db, attempt_id)
    if attempt is None or attempt.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Tentativo non trovato.")
    try:
        return hide_quiz_attempt_from_history(db, attempt, current_user)
    except (ValueError, PermissionError) as exc:
        _raise(exc)
    except Exception:
        _raise_internal(db, "Non è stato possibile nascondere il tentativo.")


@router.post("/{attempt_id}/restore", response_model=QuizAttemptResponse)
def api_restore_quiz_attempt(
    attempt_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    attempt = get_quiz_attempt_by_id(db, attempt_id)
    if attempt is None or attempt.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Tentativo non trovato.")
    try:
        return restore_quiz_attempt_to_history(db, attempt)
    except (ValueError, PermissionError) as exc:
        _raise(exc)
    except Exception:
        _raise_internal(db, "Non è stato possibile ripristinare il tentativo.")


@router.delete("/{attempt_id}")
def api_delete_quiz_attempt(
    attempt_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    attempt = get_quiz_attempt_by_id(db, attempt_id)
    if attempt is None or attempt.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="Tentativo non trovato.")
    try:
        delete_quiz_attempt(db, attempt, current_user)
    except (ValueError, PermissionError) as exc:
        _raise(exc)
    except Exception:
        _raise_internal(db, "Non è stato possibile eliminare il tentativo.")
    return {"success": True}
