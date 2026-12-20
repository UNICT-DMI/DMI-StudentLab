"""Sfide con le modalità (services/challenge_modes.py): giocatori della stessa categoria, proposta, risposta,
controproposta ed esito con il confronto. Prefisso separato da /game/challenges/{id} per non confondere le rotte."""
import logging
import random

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import func
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_current_user
from models.game import GameChallenge, GamePlayerSettings
from models.user import User
from routes.game_challenges import _enabled, _guard, _one, _own
from services import challenge_modes as cm
from services import game_challenges as gc
from services.game_classes import class_info
from services.user_block import is_block_relationship_present

router = APIRouter(prefix='/game/challenge-modes', tags=['game-challenge-modes'])
log = logging.getLogger(__name__)

MIN_PER_CATEGORY = 5
MAX_PLAYERS = 2000


class SelectionIn(BaseModel):
    department: str | None = Field(default=None, max_length=100)
    course: str | None = Field(default=None, max_length=100)
    subject: str = Field(min_length=1, max_length=255)
    arguments: list[str] = Field(default_factory=list, max_length=40)


class ConfigIn(BaseModel):
    mode: str = Field(max_length=20)
    scope: str = Field(max_length=20)
    pick: str | None = Field(default=None, max_length=20)
    selections: list[SelectionIn] = Field(default_factory=list, max_length=cm.MAX_SELECTIONS)

    def as_dict(self) -> dict:
        return {'mode': self.mode, 'scope': self.scope, 'pick': self.pick,
                'selections': [s.model_dump() for s in self.selections]}


class CreateIn(BaseModel):
    opponent_id: int = Field(gt=0)
    config: ConfigIn


class AcceptIn(BaseModel):
    selections: list[SelectionIn] = Field(default_factory=list, max_length=cm.MAX_SELECTIONS)


class CounterIn(BaseModel):
    config: ConfigIn


# ---------------------------------------------------------------- giocatori per categoria

def _eligible(db: Session, viewer: User) -> list[tuple[User, int]]:
    from services.community_visibility import visibility_condition
    refused = db.query(GamePlayerSettings.user_id).filter(GamePlayerSettings.accept_challenges.is_(False))
    rows = (db.query(User, GamePlayerSettings.rank_level)
            .outerjoin(GamePlayerSettings, GamePlayerSettings.user_id == User.id)
            .filter(User.is_active.is_(True), User.email_verified_at.isnot(None), visibility_condition(db),
                    ~User.id.in_(refused))
            .limit(MAX_PLAYERS).all())
    return [(u, int(level or 0)) for u, level in rows]


def display_levels(levels: list[int]) -> dict[int, int]:
    """Categoria → lista in cui si vede. Una categoria con meno di 5 persone si vede nella lista della categoria
    precedente: cambia solo la lista, non la categoria né il punteggio di nessuno."""
    counts: dict[int, int] = {}
    for level in levels:
        counts[level] = counts.get(level, 0) + 1
    groups = [[level] for level in sorted(counts)]
    index = len(groups) - 1
    while index > 0:
        if sum(counts[level] for level in groups[index]) < MIN_PER_CATEGORY:
            groups[index - 1].extend(groups.pop(index))
        index -= 1
    return {level: min(group) for group in groups for level in group}


def _player(user: User, level: int) -> dict:
    info = class_info(level)
    return {'id': user.id, 'name': gc._name(user), 'course': user.course,
            'role': 'teacher' if (getattr(user, 'role', '') or '') == 'teacher' else 'student',
            'class_name': info.get('name'), 'class_level': level}


def _category_players(db: Session, viewer: User) -> list[dict]:
    rows = _eligible(db, viewer)
    mapping = display_levels([level for _, level in rows])
    mine = next((level for u, level in rows if u.id == viewer.id), 0)
    target = mapping.get(mine, mine)
    result = [(u, level) for u, level in rows
              if u.id != viewer.id and mapping.get(level, level) == target
              and not is_block_relationship_present(db, viewer.id, u.id)]
    result.sort(key=lambda item: (-item[1], gc._name(item[0]).lower()))
    return [_player(u, level) for u, level in result]


@router.get('/players')
def players(q: str = Query(default='', max_length=80), db: Session = Depends(get_db),
            user: User = Depends(get_current_user)):
    """Giocatori della tua categoria (con le categorie piccole unite alla precedente); con la ricerca, tutti."""
    _enabled()
    with _guard(db, 'giocatori'):
        items = _category_players(db, user)
        text = q.strip().lower()
        if len(text) >= 2:
            items = [p for p in items if text in p['name'].lower()]
        return {'players': items[:80]}


@router.get('/players/random')
def random_player(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    with _guard(db, 'avversario casuale'):
        items = _category_players(db, user)
        if not items:
            raise ValueError('Non ci sono avversari disponibili in questo momento.')
        return random.choice(items)


# ---------------------------------------------------------------- proposta

@router.get('/setup')
def setup(opponent_id: int = Query(gt=0), db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Che cosa si può proporre a questo avversario."""
    _enabled()
    with _guard(db, 'preparazione'):
        opponent = db.query(User).filter(User.id == opponent_id, User.is_active.is_(True)).first()
        if opponent is None or is_block_relationship_present(db, user.id, opponent_id):
            raise HTTPException(404, 'Utente non disponibile.')
        mine = cm.university_materie(db, user)
        return {
            'relation': cm.relation(db, user, opponent),
            'scopes': {'cultura': True, 'universita': bool(mine)},
            'pari_peso': cm.pari_peso_possible(db, user, opponent),
            'university_materie': mine,
            'culture_materie': cm.culture_materie(),
            'questions': cm.QUESTIONS,
        }


@router.post('/challenges')
def create(body: CreateIn, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    _enabled()
    with _guard(db, 'creazione'):
        row, attempt = gc.create_challenge(db, user, body.opponent_id, None, None, None, config=body.config.as_dict())
        return {'challenge': _one(db, row, user), 'attempt': attempt}


@router.post('/challenges/{challenge_id}/accept')
def accept(challenge_id: int, body: AcceptIn, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Accetta la proposta; con «materia» può giocare con le sue materie e i suoi argomenti."""
    _enabled()
    with _guard(db, 'accetta'):
        row = _own(db, challenge_id, user)
        selections = [s.model_dump() for s in body.selections]
        return {'attempt': gc.accept_challenge(db, row, user, None, None, None, selections=selections or None)}


@router.post('/challenges/{challenge_id}/counter')
def counter(challenge_id: int, body: CounterIn, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Cambia proposta: la sfida torna indietro con la nuova modalità, e chi la propone gioca per primo."""
    _enabled()
    with _guard(db, 'controproposta'):
        row = _own(db, challenge_id, user)
        new_row, attempt = gc.counter_challenge(db, row, user, body.config.as_dict())
        return {'challenge': _one(db, new_row, user), 'attempt': attempt}


@router.get('/challenges/{challenge_id}/result')
def result(challenge_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Esito da rivedere: le tue domande con le spiegazioni e, se ha giocato, quelle dell'avversario a coppie."""
    _enabled()
    with _guard(db, 'esito'):
        gc.process_due(db)
        row = _own(db, challenge_id, user)
        return gc.challenge_result(db, row, user)
