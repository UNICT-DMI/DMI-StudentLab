"""Admin → «Aggiornamenti dell'app»: versione più recente, versione minima e link.

GET /admin/app-config     legge la configurazione (solo admin)
PUT /admin/app-config     la cambia (solo admin)

L'app la legge da GET /app_version (pubblico) a ogni avvio e mostra l'avviso:
- chi ha installato da Google Play viene mandato su Google Play;
- chi ha installato l'APK a mano viene mandato alla pagina di download del sito.
"""
import re

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.user import User
from schemas.app_config import AppConfigResponse, AppConfigUpdate
from services.app_config import get_app_config, update_app_config

router = APIRouter(prefix='/admin/app-config', tags=['admin-app-config'])

# 1.0.0 oppure 1.0.0+3 (nome della versione + numero di build)
_VERSION = re.compile(r'^\d{1,4}(\.\d{1,4}){0,3}(\+\d{1,9})?$')
_URL_FIELDS = ('android_url', 'ios_url', 'windows_url', 'linux_url', 'macos_url')


@router.get('', response_model=AppConfigResponse)
def read_app_config(admin: User = Depends(get_admin_user), db: Session = Depends(get_db)):
    return get_app_config(db)


@router.put('', response_model=AppConfigResponse)
def write_app_config(request: AppConfigUpdate, admin: User = Depends(get_admin_user),
                     db: Session = Depends(get_db)):
    data = request.model_dump(exclude_unset=True)
    for field in ('latest_version', 'minimum_version'):
        if field in data and data[field] is not None:
            value = data[field].strip()
            if not _VERSION.match(value):
                raise HTTPException(status_code=422,
                                    detail='Versione non valida: usa per esempio 1.0.0 oppure 1.0.0+3.')
            data[field] = value
    for field in _URL_FIELDS:
        if field in data and data[field] is not None:
            value = data[field].strip()
            if value and not value.startswith('https://'):
                raise HTTPException(status_code=422, detail='I link devono iniziare con https://')
            if len(value) > 500:
                raise HTTPException(status_code=422, detail='Link troppo lungo.')
            data[field] = value
    if 'message' in data and data['message'] is not None:
        data['message'] = data['message'].strip()[:500]
    return update_app_config(db, AppConfigUpdate(**data))
