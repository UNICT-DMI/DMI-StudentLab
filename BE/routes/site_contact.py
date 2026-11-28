"""Moduli «Contattaci» e «Segnala un contenuto» del sito studentlab.net.

POST /contact  (pubblico, dal sito)
Il messaggio arriva per email a studentlabdmi@gmail.com (o a StudentLab_CONTACT_EMAIL).
Non si salva nel database e non si manda nessuna email a chi scrive: così il
modulo non può essere usato per spedire email a terzi.

Protezioni contro lo spam: campo trappola invisibile, tempo minimo di
compilazione, lunghezze massime, limite di invii per indirizzo IP.
"""
import hashlib
import logging
import os
import re
import threading
import time
from collections import deque
from typing import Literal

from fastapi import APIRouter, HTTPException, Request
from pydantic import BaseModel, Field

from services.mail_service import send_transactional_email

log = logging.getLogger(__name__)
router = APIRouter(tags=['site-contact'])

CONTACT_EMAIL = os.getenv('StudentLab_CONTACT_EMAIL', 'studentlabdmi@gmail.com')
_EMAIL = re.compile(r'^[^@\s]{1,64}@[^@\s]{1,190}\.[A-Za-z]{2,24}$')
_MAX_PER_HOUR = 5
_hits: dict[str, deque] = {}
_lock = threading.Lock()

_REASONS = {
    'copyright': 'Viola il diritto d’autore',
    'personal_data': 'Contiene dati personali di altre persone',
    'offensive': 'Offensivo, molesto o d’odio',
    'spam': 'Spam o pubblicità',
    'fake': 'Profilo falso o che finge di essere un altro',
    'other': 'Altro',
}


class ContactRequest(BaseModel):
    kind: Literal['contatto', 'segnalazione']
    name: str = Field(min_length=1, max_length=80)
    email: str = Field(min_length=5, max_length=254)
    subject: str = Field(default='', max_length=120)
    reason: str = Field(default='', max_length=30)
    link: str = Field(default='', max_length=500)
    message: str = Field(min_length=10, max_length=4000)
    consent: bool
    website: str = Field(default='', max_length=200)   # campo trappola: le persone lo lasciano vuoto
    elapsed_ms: int = Field(default=0, ge=0)


def _client_ip(request: Request) -> str:
    forwarded = request.headers.get('x-forwarded-for', '')
    return (forwarded.split(',')[0].strip() if forwarded else '') or (request.client.host if request.client else '')


def _too_many(ip: str) -> bool:
    key = hashlib.sha256(ip.encode()).hexdigest()
    now = time.time()
    with _lock:
        if len(_hits) > 20000:
            _hits.clear()
        q = _hits.setdefault(key, deque())
        while q and now - q[0] > 3600:
            q.popleft()
        if len(q) >= _MAX_PER_HOUR:
            return True
        q.append(now)
        return False


def _clean(value: str) -> str:
    return re.sub(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]', '', value).strip()


def _one_line(value: str) -> str:
    # Nome, argomento e link finiscono nell'oggetto o in righe singole: niente a capo (niente intestazioni aggiunte).
    return re.sub(r'\s+', ' ', _clean(value)).strip()


@router.post('/site/contact')
def send_contact(body: ContactRequest, request: Request):
    # Spam: rispondiamo «ok» senza inviare, così i programmi automatici non capiscono.
    if body.website.strip() or body.elapsed_ms < 3000:
        return {'ok': True}
    if not body.consent:
        raise HTTPException(status_code=422, detail='Conferma di aver letto l’informativa privacy.')
    email = _one_line(body.email).lower()
    if not _EMAIL.match(email):
        raise HTTPException(status_code=422, detail='Indirizzo email non valido.')
    link = _one_line(body.link)
    if link and not link.startswith('https://'):
        raise HTTPException(status_code=422, detail='Il link deve iniziare con https://')
    if _too_many(_client_ip(request)):
        raise HTTPException(status_code=429, detail='Hai inviato troppi messaggi. Riprova tra un’ora.')

    name = _one_line(body.name)
    message = _clean(body.message)
    if not name or len(message) < 10:
        raise HTTPException(status_code=422, detail='Scrivi il nome e un messaggio di almeno 10 caratteri.')
    if body.kind == 'segnalazione':
        reason = _REASONS.get(body.reason, 'Altro')
        subject = f'[StudentLab] Segnalazione: {reason}'
        lines = [f'Motivo: {reason}', f'Contenuto: {link or "(nessun link)"}']
    else:
        topic = _one_line(body.subject) or 'Messaggio dal sito'
        subject = f'[StudentLab] Contatto: {topic}'
        lines = [f'Argomento: {topic}']
    text = '\n'.join([
        f'Da: {name} <{email}>',
        *lines,
        '',
        message,
        '',
        '—',
        'Inviato dal modulo di studentlab.net. Per rispondere scrivi all’indirizzo indicato in «Da».',
    ])
    try:
        send_transactional_email(to_email=CONTACT_EMAIL, subject=subject[:150], text=text)
    except Exception:
        log.exception('modulo contatti: invio non riuscito (%s)', body.kind)
        raise HTTPException(status_code=503,
                            detail=f'Non siamo riusciti a inviare il messaggio. Riprova più tardi o scrivi a {CONTACT_EMAIL}.')
    return {'ok': True}
