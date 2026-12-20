"""Sfide degli ospiti (services/guest_challenges.py).

Ospite, senza account: /players, /players/random, POST /challenges, POST /challenges/{id}/complete,
GET /challenges/{id} con il codice segreto nell'intestazione «X-Guest-Token» (mai nell'indirizzo).
Utente sfidato, con account: /received, /received/{id}/accept, /received/{id}/decline."""
from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_current_user
from models.user import User
from routes.game_challenge_modes import ConfigIn
from routes.game_challenges import _enabled, _guard
from services import guest_challenges as gg

router = APIRouter(prefix='/game/guest-challenges', tags=['game-guest-challenges'])


class GuestCreateIn(BaseModel):
    nickname: str = Field(min_length=2, max_length=24)
    opponent_id: int = Field(gt=0)
    config: ConfigIn


class GuestAnswerIn(BaseModel):
    question_id: str = Field(min_length=1, max_length=100)
    selected_option_id: str | None = Field(default=None, max_length=100)


class GuestCompleteIn(BaseModel):
    answers: list[GuestAnswerIn] = Field(default_factory=list, max_length=40)


def _ip(request: Request) -> str:
    forwarded = (request.headers.get('x-forwarded-for') or '').split(',')[0].strip()
    return forwarded or (request.client.host if request.client else '')


def _guest_row(db: Session, challenge_id: int, token: str | None):
    try:
        return gg.by_token(db, challenge_id, token)
    except LookupError as exc:
        raise HTTPException(404, str(exc))


# ---------------------------------------------------------------- ospite

@router.get('/players')
def players(q: str = Query(default='', max_length=80), db: Session = Depends(get_db)):
    _enabled()
    with _guard(db, 'giocatori per ospiti'):
        return {'players': gg.players(db, q)}


@router.get('/players/random')
def random_player(db: Session = Depends(get_db)):
    _enabled()
    with _guard(db, 'avversario casuale per ospiti'):
        return gg.random_player(db)


@router.post('/challenges')
def create(body: GuestCreateIn, request: Request, db: Session = Depends(get_db)):
    """L'ospite lancia la sfida: riceve le 12 domande (senza soluzioni) e il codice, da tenere sul dispositivo."""
    _enabled()
    with _guard(db, 'sfida da ospite'):
        row, token = gg.create(db, body.nickname, body.opponent_id, body.config.as_dict(), _ip(request))
        return {'id': row.id, 'token': token, 'questions': gg.public_questions(row),
                'expires_at': gg._aware(row.expires_at).isoformat(), 'opponent': gg.guest_view(db, row)['opponent']}


@router.post('/challenges/{challenge_id}/complete')
def complete(challenge_id: int, body: GuestCompleteIn, db: Session = Depends(get_db),
             x_guest_token: str | None = Header(default=None, max_length=200)):
    _enabled()
    row = _guest_row(db, challenge_id, x_guest_token)
    with _guard(db, 'consegna da ospite'):
        gg.complete(db, row, {a.question_id: a.selected_option_id for a in body.answers})
        return gg.guest_view(db, row)


@router.get('/challenges/{challenge_id}')
def view(challenge_id: int, db: Session = Depends(get_db),
         x_guest_token: str | None = Header(default=None, max_length=200)):
    _enabled()
    row = _guest_row(db, challenge_id, x_guest_token)
    with _guard(db, 'sfida da ospite'):
        return gg.guest_view(db, row)


@router.get('/challenges/{challenge_id}/result')
def guest_result(challenge_id: int, db: Session = Depends(get_db),
                 x_guest_token: str | None = Header(default=None, max_length=200)):
    """Esito per l'ospite, nella stessa forma dell'esito delle sfide tra utenti."""
    _enabled()
    row = _guest_row(db, challenge_id, x_guest_token)
    with _guard(db, 'esito da ospite'):
        return gg.guest_result(db, row)


# ---------------------------------------------------------------- utente sfidato

def _own(db: Session, challenge_id: int, user: User):
    try:
        return gg.own(db, challenge_id, user)
    except LookupError as exc:
        raise HTTPException(404, str(exc))


@router.get('/received')
def received(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    with _guard(db, 'sfide degli ospiti'):
        return {'challenges': gg.received(db, user)}


@router.post('/received/{challenge_id}/accept')
def accept(challenge_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    row = _own(db, challenge_id, user)
    with _guard(db, 'accetta sfida da ospite'):
        return {'attempt': gg.accept(db, row, user)}


@router.post('/received/{challenge_id}/decline')
def decline(challenge_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    row = _own(db, challenge_id, user)
    with _guard(db, 'rifiuta sfida da ospite'):
        gg.decline(db, row)
        return {'ok': True}


@router.get('/received/{challenge_id}')
def received_one(challenge_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    row = _own(db, challenge_id, user)
    with _guard(db, 'sfida da ospite'):
        return gg.user_view(db, row)


@router.get('/received/{challenge_id}/result')
def received_result(challenge_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    row = _own(db, challenge_id, user)
    with _guard(db, 'esito sfida da ospite'):
        return gg.user_result(db, row)
