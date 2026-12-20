"""Sfide con avversario offline, badge e «Non ricevere sfide». Regole in services/game_challenges.py."""
import logging
from contextlib import contextmanager

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import func
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_current_user
from models.game import GameChallenge, GamePlayerSettings
from models.user import User
from services import game_challenges as gc
from services.game_scoring import CHALLENGES_ENABLED, badges_for, penalty_for, sync_streak_badge
from services.user_block import is_block_relationship_present

router = APIRouter(prefix='/game', tags=['game-challenges'])
log = logging.getLogger(__name__)


@contextmanager
def _guard(db: Session, what: str):
    try:
        yield
    except HTTPException:
        raise
    except PermissionError as exc:
        db.rollback()
        raise HTTPException(403, str(exc))
    except ValueError as exc:
        db.rollback()
        raise HTTPException(400, str(exc))
    except Exception:
        db.rollback()
        log.exception('Sfide: %s non riuscito', what)
        raise HTTPException(500, 'Le sfide non sono disponibili in questo momento.')


def _enabled():
    if not CHALLENGES_ENABLED:
        raise HTTPException(404, 'Le sfide non sono ancora attive.')


class SubjectIn(BaseModel):
    department: str | None = Field(default=None, max_length=100)
    course: str | None = Field(default=None, max_length=100)
    subject: str | None = Field(default=None, max_length=255)


class ChallengeIn(SubjectIn):
    opponent_id: int = Field(gt=0)


class SettingsIn(BaseModel):
    accept_challenges: bool


def _own(db: Session, challenge_id: int, user: User) -> GameChallenge:
    row = db.get(GameChallenge, challenge_id)
    if row is None or user.id not in (row.challenger_id, row.opponent_id):
        raise HTTPException(404, 'Sfida non trovata.')
    return row


def _one(db: Session, row: GameChallenge, user: User) -> dict:
    users = {u.id: u for u in db.query(User).filter(User.id.in_([row.challenger_id, row.opponent_id])).all()}
    return gc.challenge_data(db, row, user.id, users)


@router.get('/challenges')
def my_challenges(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    with _guard(db, 'elenco'):
        from services.game_pending import process_pending
        process_pending(db, user.id)
        gc.process_due(db)
        items = gc.list_challenges(db, user)
        return {'challenges': items, 'to_play': sum(1 for i in items if i['to_play'] and i['status'] == 'pending')}


@router.get('/challenges/subjects')
def challenge_subjects(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    with _guard(db, 'materie'):
        return {'subjects': gc.subject_options(db, user)}


@router.get('/challenges/culture')
def challenge_culture(user: User = Depends(get_current_user)):
    """Materie di cultura generale con il numero di domande (services/culture_path.py)."""
    _enabled()
    from services import culture_path
    return {'subjects': culture_path.materie()}


@router.get('/challenges/opponents')
def opponents(q: str = Query(min_length=2, max_length=80), db: Session = Depends(get_db),
              user: User = Depends(get_current_user)):
    """Cerca un avversario per nome: solo utenti attivi e verificati che accettano sfide."""
    _enabled()
    from services.community_visibility import visibility_condition
    with _guard(db, 'ricerca avversari'):
        like = f'%{q.strip().lower()}%'
        full = func.lower(func.coalesce(User.first_name, '') + ' ' + func.coalesce(User.last_name, ''))
        refused = db.query(GamePlayerSettings.user_id).filter(GamePlayerSettings.accept_challenges.is_(False))
        rows = (db.query(User).filter(User.id != user.id, User.is_active.is_(True), User.email_verified_at.isnot(None),
                                      full.like(like), visibility_condition(db), ~User.id.in_(refused))
                .order_by(User.first_name, User.last_name).limit(20).all())
        return [{'id': u.id, 'name': gc._name(u), 'course': u.course, 'role': ('teacher' if (getattr(u, 'role', '') or '') == 'teacher' else 'student')} for u in rows
                if not is_block_relationship_present(db, user.id, u.id)]


@router.post('/challenges')
def create(body: ChallengeIn, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    with _guard(db, 'creazione'):
        row, attempt = gc.create_challenge(db, user, body.opponent_id, body.department, body.course, body.subject)
        return {'challenge': _one(db, row, user), 'attempt': attempt}


@router.get('/challenges/{challenge_id}')
def detail(challenge_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    with _guard(db, 'dettaglio'):
        gc.process_due(db)
        row = _own(db, challenge_id, user)
        data = _one(db, row, user)
        data['penalty'] = penalty_for(row.weight)
        return data


@router.post('/challenges/{challenge_id}/play')
def play(challenge_id: int, body: SubjectIn, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Avversario: accetta con la sua materia (vuota = a caso) e riceve il quiz. Chi sfida: riprende il suo."""
    _enabled()
    with _guard(db, 'gioca'):
        row = _own(db, challenge_id, user)
        if row.challenger_id == user.id:
            if row.status != 'playing' or not row.challenger_attempt_id:
                raise ValueError('Hai già giocato questa sfida.')
            from models.quiz_attempt import QuizAttempt
            from services.quiz_attempt_service import _public_attempt
            attempt = db.get(QuizAttempt, row.challenger_attempt_id)
            if attempt is None or attempt.status != 'in_progress':
                raise ValueError('Hai già giocato questa sfida.')
            return {'attempt': _public_attempt(attempt)}
        return {'attempt': gc.accept_challenge(db, row, user, body.department, body.course, body.subject)}


@router.post('/challenges/{challenge_id}/decline')
def decline(challenge_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    with _guard(db, 'rifiuto'):
        row = _own(db, challenge_id, user)
        gc.decline_challenge(db, row, user)
        return _one(db, row, user)


@router.get('/settings')
def get_settings(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    return {'accept_challenges': gc.accepts_challenges(db, user.id)}


@router.put('/settings')
def put_settings(body: SettingsIn, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    with _guard(db, 'impostazioni'):
        row = db.get(GamePlayerSettings, user.id)
        if row is None:
            row = GamePlayerSettings(user_id=user.id)
            db.add(row)
        row.accept_challenges = body.accept_challenges
        row.updated_at = func.now()
        db.commit()
        return {'accept_challenges': body.accept_challenges}


@router.get('/badges/{user_id}')
def badges(user_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Badge di un profilo: tutti e 9, con livello. Niente per utenti bloccati o non attivi."""
    with _guard(db, 'badge'):
        target = db.query(User).filter(User.id == user_id, User.is_active.is_(True)).first()
        if target is None or (user_id != user.id and is_block_relationship_present(db, user.id, user_id)):
            raise HTTPException(404, 'Profilo non disponibile.')
        sync_streak_badge(db, user_id)
        db.commit()
        items = badges_for(db, user_id)
        partner_ids = [b['partner_user_id'] for b in items if b.get('partner_user_id')]
        names = {u.id: gc._name(u) for u in db.query(User).filter(User.id.in_(partner_ids)).all()} if partner_ids else {}
        for b in items:
            b['partner_name'] = names.get(b.pop('partner_user_id', None))
        from services.game_classes import check_class_up, class_info
        level = check_class_up(db, user_id)
        db.commit()
        return {'badges': items, 'class': class_info(level)}
