"""Scena sullo sfondo dell'app: opacità nei temi chiari e in quelli scuri.

GET /app/scene       pubblica: l'app la legge all'avvio (services in fe: StudentLabSceneSettings)
GET/PUT /admin/scene solo amministratori (Admin → Sfondo dell'app)
I valori sono percentuali intere, salvate in app_config (migrazione slt14sceneopacity).
"""
import logging

from fastapi import APIRouter, Depends, HTTPException, Response
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.user import User
from services.app_config import get_app_config

router = APIRouter(tags=['app-scene'])
log = logging.getLogger(__name__)

DEFAULT_LIGHT = 15
DEFAULT_DARK = 3
MAX_OPACITY = 60


class SceneSettings(BaseModel):
    light: int = Field(ge=0, le=MAX_OPACITY)
    dark: int = Field(ge=0, le=MAX_OPACITY)


def _read(db: Session) -> dict:
    config = get_app_config(db)
    light = getattr(config, 'scene_opacity_light', None)
    dark = getattr(config, 'scene_opacity_dark', None)
    return {'light': DEFAULT_LIGHT if light is None else int(light),
            'dark': DEFAULT_DARK if dark is None else int(dark),
            'max': MAX_OPACITY}


@router.get('/app/scene')
def public_scene(response: Response, db: Session = Depends(get_db)):
    response.headers['Cache-Control'] = 'public, max-age=60'
    try:
        return _read(db)
    except Exception:
        db.rollback()
        log.exception('Scena: lettura non riuscita')
        return {'light': DEFAULT_LIGHT, 'dark': DEFAULT_DARK, 'max': MAX_OPACITY}


@router.get('/admin/scene')
def admin_scene(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    return _read(db)


@router.put('/admin/scene')
def save_scene(body: SceneSettings, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    try:
        config = get_app_config(db)
        config.scene_opacity_light = body.light
        config.scene_opacity_dark = body.dark
        db.commit()
    except Exception:
        db.rollback()
        log.exception('Scena: salvataggio non riuscito (admin %s)', admin.id)
        raise HTTPException(500, "Non è stato possibile salvare. Riprova tra qualche minuto.")
    log.info('Scena: opacità %s%% chiari, %s%% scuri (admin %s)', body.light, body.dark, admin.id)
    return _read(db)
