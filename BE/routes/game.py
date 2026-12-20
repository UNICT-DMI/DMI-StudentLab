"""Punteggio delle Esercitazioni: riepilogo del giocatore e classifica.
Le sfide hanno già le tabelle (models/game.py) ma le rotte arrivano quando si attivano."""
import logging

import json
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import func
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user, get_current_user
from models.subject import Subject
from models.user import User
from models.user_engagement import UserEngagement
from services.community_visibility import visibility_condition
from services.game_scoring import player_summary, weight_for

router = APIRouter(prefix='/game', tags=['game'])
log = logging.getLogger(__name__)


@router.get('/me')
def me(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    try:
        from services.game_pending import process_pending
        process_pending(db, user.id)
        from services.game_classes import check_class_up
        check_class_up(db, user.id)
        db.commit()
        return player_summary(db, user.id)
    except Exception:
        db.rollback()
        log.exception('Punteggio: riepilogo di %s non disponibile', user.id)
        raise HTTPException(500, 'Il punteggio non è disponibile in questo momento.')


@router.get('/leaderboard')
def leaderboard(limit: int = Query(default=50, ge=1, le=100), scope: str = Query(default='all', pattern='^(all|department|course)$'),
                db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    """Classifica per punti (generale, del tuo dipartimento o del tuo corso): solo nome, iniziale e punti;
    rispetta «Visibilità nella community»."""
    from models.user import UserAcademicPath
    query = (db.query(User.id, User.first_name, User.last_name, UserEngagement.points, User.role)
             .join(UserEngagement, UserEngagement.user_id == User.id)
             .filter(User.is_active.is_(True), User.email_verified_at.isnot(None), UserEngagement.points > 0,
                     visibility_condition(db)))
    if scope != 'all':
        mine = db.query(UserAcademicPath).filter(UserAcademicPath.user_id == user.id).all()
        if not mine:
            return []
        keys = {(p.department_code.lower(), p.course_code.lower()) for p in mine}
        others = db.query(UserAcademicPath.user_id)
        if scope == 'department':
            others = others.filter(func.lower(UserAcademicPath.department_code).in_({k[0] for k in keys}))
        else:
            from sqlalchemy import or_, and_
            others = others.filter(or_(*[and_(func.lower(UserAcademicPath.department_code) == d,
                                              func.lower(UserAcademicPath.course_code) == c) for d, c in keys]))
        query = query.filter(User.id.in_(others))
    # Si vede solo la classifica della propria classe (Matricola con le Matricole, Dottore con i Dottori…).
    from models.game import GamePlayerSettings
    from services.game_classes import check_class_up
    from services.game_pending import process_pending
    process_pending(db, user.id)
    mine = check_class_up(db, user.id)
    db.commit()
    if mine == 0:
        query = query.filter(~User.id.in_(db.query(GamePlayerSettings.user_id)
                                          .filter(GamePlayerSettings.rank_level > 0)))
    else:
        query = query.filter(User.id.in_(db.query(GamePlayerSettings.user_id)
                                         .filter(GamePlayerSettings.rank_level == mine)))
    rows = query.order_by(UserEngagement.points.desc(), User.id.asc()).limit(limit).all()
    return [{'position': i + 1, 'user_id': r[0], 'name': f'{r[1] or ""} {(r[2] or "")[:1]}.'.strip(),
             'points': r[3], 'me': r[0] == user.id,
             'role': 'teacher' if (r[4] or '') == 'teacher' else 'student'} for i, r in enumerate(rows)]


@router.get('/classes')
def classes(user: User = Depends(get_current_user)):
    """Tutte le classi, da Matricola a Dottore di ricerca, con punti, vittorie e badge richiesti."""
    from services.game_classes import ladder
    return {'classes': ladder()}


# ---------------------------------------------------------------- admin: peso delle materie (CFU)

class CfuIn(BaseModel):
    cfu: int | None = Field(default=None, ge=1, le=60)


def cfu_from_data(root: Path) -> dict[str, int]:
    """Codice materia → CFU dai file del catalogo in BE/data (dove ci sono le «offerings» con i CFU)."""
    found: dict[str, int] = {}

    def walk(node):
        if isinstance(node, dict):
            code = str(node.get('code') or '').strip()
            offers = node.get('offerings')
            if code and isinstance(offers, list):
                values = [o.get('cfu') for o in offers if isinstance(o, dict) and isinstance(o.get('cfu'), int)]
                if values:
                    found[code] = max(found.get(code, 0), max(values))
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    for path in sorted(root.rglob('*.json')):
        try:
            walk(json.loads(path.read_text(encoding='utf-8')))
        except (OSError, ValueError):
            continue
    return found


@router.get('/admin/subjects')
def admin_subjects(q: str | None = Query(default=None, max_length=100), missing: bool = False,
                   db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    query = db.query(Subject).filter(Subject.is_active.is_(True))
    if missing:
        query = query.filter(Subject.cfu.is_(None))
    if q and q.strip():
        like = f'%{q.strip().lower()}%'
        query = query.filter(func.lower(Subject.name).like(like) | func.lower(Subject.course).like(like))
    rows = query.order_by(Subject.course, Subject.name).limit(300).all()
    total = db.query(func.count(Subject.id)).filter(Subject.is_active.is_(True)).scalar() or 0
    without = db.query(func.count(Subject.id)).filter(Subject.is_active.is_(True), Subject.cfu.is_(None)).scalar() or 0
    return {'total': total, 'missing': without, 'subjects': [
        {'id': s.id, 'name': s.name, 'course': s.course, 'course_code': s.course_code,
         'department_code': s.department_code, 'cfu': s.cfu, 'weight': weight_for(s.cfu)} for s in rows]}


@router.patch('/admin/subjects/{subject_id}')
def admin_set_cfu(subject_id: int, body: CfuIn, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    row = db.get(Subject, subject_id)
    if row is None:
        raise HTTPException(404, 'Materia non trovata.')
    row.cfu = body.cfu
    db.commit()
    log.info('Punteggio: CFU di %s (%s) = %s da admin %s', row.name, row.id, body.cfu, admin.id)
    return {'id': row.id, 'cfu': row.cfu, 'weight': weight_for(row.cfu)}


@router.post('/admin/subjects/cfu-from-data')
def admin_cfu_from_data(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    """Compila i CFU mancanti dai file del catalogo; non tocca quelli già inseriti."""
    found = cfu_from_data(Path(__file__).resolve().parent.parent / 'data')
    updated = 0
    if found:
        for row in db.query(Subject).filter(Subject.cfu.is_(None), Subject.code.in_(list(found))).all():
            row.cfu = found[row.code]
            updated += 1
        db.commit()
    log.info('Punteggio: CFU compilati dai dati per %s materie (admin %s)', updated, admin.id)
    return {'updated': updated}
