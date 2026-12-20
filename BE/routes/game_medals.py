"""Medaglie per argomento: profilo, avanzamento e catalogo admin (Catalogo → Medaglie). Regole in services/game_medals.py."""
import logging
import re
from contextlib import contextmanager
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user, get_current_user
from models.game_medal import GameMedal, GameMedalAward
from models.user import User
from services import game_medals as gm
from services.user_block import is_block_relationship_present

router = APIRouter(prefix='/game', tags=['game-medals'])
log = logging.getLogger(__name__)

CODE_RE = re.compile(r'^[a-z0-9_]{2,60}$')
COLOR_RE = re.compile(r'^#[0-9A-Fa-f]{6}$')


@contextmanager
def _guard(db: Session, what: str):
    try:
        yield
    except HTTPException:
        raise
    except ValueError as exc:
        db.rollback()
        raise HTTPException(400, str(exc))
    except Exception:
        db.rollback()
        log.exception('Medaglie: %s non riuscito', what)
        raise HTTPException(500, 'Le medaglie non sono disponibili in questo momento.')


# ---------------------------------------------------------------- profilo e avanzamento

@router.get('/medals/user/{user_id}')
def user_medals(user_id: int, db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Medaglie ottenute e classe di un profilo."""
    with _guard(db, 'medaglie del profilo'):
        target = db.query(User).filter(User.id == user_id, User.is_active.is_(True)).first()
        if target is None or (user_id != user.id and is_block_relationship_present(db, user.id, user_id)):
            raise HTTPException(404, 'Profilo non disponibile.')
        if user_id == user.id:
            from services.game_pending import process_pending
            process_pending(db, user_id)
            if gm.check_medals(db, user_id):
                db.commit()
        from services.game_classes import check_class_up, class_info
        level = check_class_up(db, user_id)
        db.commit()
        return {'medals': gm.earned_medals(db, user_id), 'class': class_info(level)}


@router.get('/medals/me/progress')
def my_progress(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Tutte le medaglie visibili con quante domande hai azzeccato (per vedere a che punto sei)."""
    with _guard(db, 'avanzamento'):
        medals = (db.query(GameMedal).filter(GameMedal.visible.is_(True))
                  .order_by(GameMedal.sort, GameMedal.code).all())
        by_code = {m.code: m for m in medals}
        progress = gm.progress_for(db, user.id, medals)
        return {'medals': [{**gm.medal_data(m, by_code, progress[m.code]), 'earned': progress[m.code]['earned']}
                           for m in medals]}


# ---------------------------------------------------------------- admin: catalogo

class TopicIn(BaseModel):
    department: str = Field(min_length=1, max_length=100)
    course: str = Field(min_length=1, max_length=100)
    subject: str = Field(min_length=1, max_length=255)
    topic: str = Field(min_length=1, max_length=255)


class MedalIn(BaseModel):
    code: str | None = Field(default=None, max_length=60)
    name: str = Field(min_length=1, max_length=120)
    icon: str = Field(default='workspace_premium', min_length=1, max_length=60)
    color: str = Field(default='#2F64F0', max_length=9)
    is_title: bool = False
    visible: bool = True
    sort: int = 0
    note: str | None = Field(default=None, max_length=500)
    topics: list[TopicIn] = Field(default_factory=list, max_length=400)
    requires: list[str] = Field(default_factory=list, max_length=60)


def _admin_row(medal: GameMedal, by_code: dict, earned: dict) -> dict:
    index = gm.question_index()
    topics = []
    for t in medal.topics or []:
        if not isinstance(t, dict):
            continue
        entry = index.get(gm.topic_key(t.get('department'), t.get('course'), t.get('subject'), t.get('topic')))
        topics.append({**{k: t.get(k) for k in ('department', 'course', 'subject', 'topic')},
                       'subject_name': entry['subject_name'] if entry else t.get('subject'),
                       'questions': len(entry['ids']) if entry else 0})
    return {'code': medal.code, 'name': medal.name, 'icon': medal.icon, 'color': medal.color,
            'is_title': medal.is_title, 'visible': medal.visible, 'sort': medal.sort, 'note': medal.note,
            'topics': topics, 'requires': [r for r in (medal.requires or [])],
            'requires_names': [by_code[r].name if r in by_code else r for r in (medal.requires or [])],
            'required_by': [m.name for m in by_code.values() if medal.code in (m.requires or [])],
            'questions': sum(t['questions'] for t in topics), 'earned': earned.get(medal.code, 0)}


@router.get('/admin/medals')
def admin_list(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'elenco admin'):
        medals = db.query(GameMedal).order_by(GameMedal.sort, GameMedal.code).all()
        by_code = {m.code: m for m in medals}
        earned = dict(db.query(GameMedalAward.medal_code, func.count(GameMedalAward.id))
                      .group_by(GameMedalAward.medal_code).all())
        used = {gm.topic_key(t.get('department'), t.get('course'), t.get('subject'), t.get('topic'))
                for m in medals for t in (m.topics or []) if isinstance(t, dict)}
        free = [t for t in gm.all_topics()
                if gm.topic_key(t['department'], t['course'], t['subject'], t['topic']) not in used]
        return {'medals': [_admin_row(m, by_code, earned) for m in medals], 'topics_without_medal': free}


@router.get('/admin/medals/topics')
def admin_topics(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    """Tutti gli argomenti con domande, con le medaglie che li usano."""
    with _guard(db, 'argomenti'):
        medals = db.query(GameMedal).all()
        users: dict[tuple, list[str]] = {}
        for m in medals:
            for t in m.topics or []:
                if isinstance(t, dict):
                    users.setdefault(gm.topic_key(t.get('department'), t.get('course'), t.get('subject'),
                                                  t.get('topic')), []).append(m.name)
        return {'topics': [{**t, 'medals': users.get(gm.topic_key(t['department'], t['course'], t['subject'],
                                                                   t['topic']), [])} for t in gm.all_topics()]}


def _validate(db: Session, body: MedalIn, code: str):
    if not COLOR_RE.match(body.color):
        raise ValueError('Colore non valido: usa il formato #RRGGBB.')
    all_medals = {m.code: list(m.requires or []) for m in db.query(GameMedal).all()}
    missing = [r for r in body.requires if r not in all_medals and r != code]
    if missing:
        raise ValueError('Medaglie richieste inesistenti: ' + ', '.join(missing))
    if code in body.requires:
        raise ValueError('Una medaglia non può richiedere sé stessa.')
    all_medals[code] = list(body.requires)
    if gm.has_cycle(all_medals):
        raise ValueError('Queste dipendenze formano un giro (A richiede B che richiede A).')
    if not body.topics and not body.requires:
        raise ValueError('Aggiungi almeno un argomento o una medaglia richiesta.')


def _apply(medal: GameMedal, body: MedalIn):
    medal.name = body.name.strip()
    medal.icon = body.icon.strip()
    medal.color = body.color.upper()
    medal.is_title = body.is_title
    medal.visible = body.visible
    medal.sort = body.sort
    medal.note = (body.note or '').strip() or None
    seen, topics = set(), []
    for t in body.topics:
        key = gm.topic_key(t.department, t.course, t.subject, t.topic)
        if key in seen:
            continue
        seen.add(key)
        topics.append({'department': gm.norm(t.department), 'course': gm.norm(t.course),
                       'subject': gm.norm(t.subject), 'topic': t.topic.strip()})
    medal.topics = topics
    medal.requires = list(dict.fromkeys(body.requires))
    medal.updated_at = datetime.now(timezone.utc)


@router.post('/admin/medals')
def admin_create(body: MedalIn, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'creazione'):
        code = (body.code or '').strip().lower() or re.sub(r'[^a-z0-9]+', '_', gm.norm(body.name)).strip('_')[:60]
        if not CODE_RE.match(code):
            raise ValueError('Codice non valido: usa lettere minuscole, numeri e _.')
        if db.get(GameMedal, code) is not None:
            raise ValueError('Esiste già una medaglia con questo codice.')
        _validate(db, body, code)
        medal = GameMedal(code=code)
        _apply(medal, body)
        db.add(medal)
        db.commit()
        log.info('Medaglie: %s creata da admin %s', code, admin.id)
        return {'code': code}


@router.put('/admin/medals/{code}')
def admin_update(code: str, body: MedalIn, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'modifica'):
        medal = db.get(GameMedal, code)
        if medal is None:
            raise HTTPException(404, 'Medaglia non trovata.')
        _validate(db, body, code)
        _apply(medal, body)
        db.commit()
        log.info('Medaglie: %s modificata da admin %s', code, admin.id)
        return {'code': code}


@router.delete('/admin/medals/{code}')
def admin_delete(code: str, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    """Elimina la medaglia dal catalogo e dalle dipendenze delle altre. Chi l'aveva la perde."""
    with _guard(db, 'eliminazione'):
        medal = db.get(GameMedal, code)
        if medal is None:
            raise HTTPException(404, 'Medaglia non trovata.')
        for other in db.query(GameMedal).all():
            if code in (other.requires or []):
                other.requires = [r for r in other.requires if r != code]
        db.query(GameMedalAward).filter(GameMedalAward.medal_code == code).delete(synchronize_session=False)
        db.delete(medal)
        db.commit()
        log.info('Medaglie: %s eliminata da admin %s', code, admin.id)
        return {'deleted': code}
