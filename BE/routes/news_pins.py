"""Avvisi «In evidenza»: un amministratore fissa in alto un avviso (scadenze, lauree, chiusure).

Vale sia per gli avvisi pubblicati su StudentLab (public_news) sia per quelli ufficiali presi dai siti
dell'ateneo (dmi_external_notices). L'avviso in evidenza resta visibile solo dove lo era già
(stesso ateneo, dipartimento o corso): cambia solo l'ordine, in cima all'elenco.
"""
import logging
from contextlib import contextmanager
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.dmi_external_notice import DmiExternalNotice
from models.public_news import PublicNews
from models.user import User

router = APIRouter(prefix='/news-pins', tags=['news-pins'])
log = logging.getLogger(__name__)


@contextmanager
def _guard(db: Session, action: str, **ids):
    """Dettaglio tecnico nei log di Vercel, all'app una frase semplice."""
    try:
        yield
    except HTTPException:
        raise
    except Exception:
        db.rollback()
        log.exception('In evidenza: %s non riuscito %s', action, ids)
        raise HTTPException(500, 'Non è stato possibile completare l\'operazione. Riprova tra qualche minuto.')


class PinRequest(BaseModel):
    pinned: bool


def pinned_first(rows: list) -> list:
    """Prima gli avvisi in evidenza (il più recente in alto), poi gli altri nell'ordine ricevuto."""
    pinned = sorted((r for r in rows if getattr(r, 'pinned_at', None)), key=lambda r: r.pinned_at, reverse=True)
    return pinned + [r for r in rows if not getattr(r, 'pinned_at', None)]


def apply_pin(row, pinned: bool, now: datetime | None = None) -> dict:
    row.pinned_at = (now or datetime.now(timezone.utc)) if pinned else None
    return {'id': row.id, 'pinned_at': row.pinned_at.isoformat() if row.pinned_at else None}


def _set(db: Session, model, item_id: int, pinned: bool, admin: User, kind: str) -> dict:
    with _guard(db, kind, id=item_id, pinned=pinned):
        row = db.get(model, item_id)
        if row is None or getattr(row, 'status', 'active') != 'active':
            raise HTTPException(404, 'L\'avviso non è più disponibile.')
        data = apply_pin(row, pinned)
        db.commit()
        log.info('In evidenza: %s %s %s da admin %s', kind, item_id, 'fissato' if pinned else 'tolto', admin.id)
        return data


@router.post('/public/{news_id}')
def pin_public_news(news_id: int, body: PinRequest, db: Session = Depends(get_db),
                    admin: User = Depends(get_admin_user)):
    return _set(db, PublicNews, news_id, body.pinned, admin, 'avviso StudentLab')


@router.post('/official/{notice_id}')
def pin_official_notice(notice_id: int, body: PinRequest, db: Session = Depends(get_db),
                        admin: User = Depends(get_admin_user)):
    return _set(db, DmiExternalNotice, notice_id, body.pinned, admin, 'avviso ufficiale')
