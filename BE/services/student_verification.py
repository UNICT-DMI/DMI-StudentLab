"""Verifica studenti: richieste d'informazioni, risposte con allegati, controlli.

Regole:
- l'admin non può chiedere documenti d'identità (carta d'identità, passaporto, patente, codice fiscale…):
  il controllo è qui e anche nell'app, così la richiesta non parte;
- lo studente non può inviare file che dal nome sono documenti d'identità;
- allegati: PDF, JPG o PNG, massimo 5 MB, massimo 3 per risposta, contenuto controllato dalla firma del file;
- la matricola esiste solo nella risposta (nessun campo nel profilo) e, come gli allegati, viene cancellata
  90 giorni dopo la decisione.
"""
import json
import re
import unicodedata
import uuid
from datetime import datetime, timedelta, timezone

from vercel.blob import AsyncBlobClient

from core.config import settings
from services.private_blob import require_blob_storage

OPEN_STATES = ('pending', 'info_requested', 'answered')
ITEMS = {
    'path': 'Percorso accademico completo (ateneo, dipartimento, corso)',
    'matricola': 'Matricola',
    'certificate': "Certificato d'iscrizione o libretto",
    'institutional_email': "Email istituzionale dell'ateneo",
    'other': 'Altro (descritto nel messaggio)',
}
ALLOWED_FILES = {
    '.pdf': ('application/pdf', (b'%PDF',)),
    '.png': ('image/png', (b'\x89PNG',)),
    '.jpg': ('image/jpeg', (b'\xff\xd8\xff',)),
    '.jpeg': ('image/jpeg', (b'\xff\xd8\xff',)),
}
MAX_FILE_SIZE = 5 * 1024 * 1024
MAX_FILES = 3
RETENTION_DAYS = 90
DEFAULT_DUE_DAYS = 14

# Documenti d'identità e affini: parole cercate nel testo normalizzato (minuscolo, senza accenti e apostrofi).
_IDENTITY_PATTERNS = [
    r'\bcart[ae] (d |di |de )?identita\b', r'\bcartaidentita\b', r'\bcarta id\b',
    r'\bdocument[oi] (d |di )?identita\b', r'\bdocument[oi] (d |di )?riconoscimento\b', r'\bdoc identita\b',
    r'\bpassaport[oi]\b', r'\bpatent[ei]( di guida)?\b', r'\bcodice fiscale\b', r'\bcodicefiscale\b',
    r'\btessera sanitaria\b', r'\bpermesso di soggiorno\b', r'\bcie\b', r'\bspid\b',
    r'\bidentity card\b', r'\bid card\b', r'\bpassport\b', r'\bdriving licen[cs]e\b', r'\bdriver s licen[cs]e\b',
]
_IDENTITY_RE = re.compile('|'.join(_IDENTITY_PATTERNS))
# Codice fiscale scritto per intero (anche con omocodia): 6 lettere, 2 cifre, lettera, 2 cifre, lettera, 3 cifre, lettera.
_D = '[0-9lmnpqrstuv]'
_FISCAL_CODE_RE = re.compile(rf'(?<![a-z0-9])[a-z]{{6}}{_D}{{2}}[a-z]{_D}{{2}}[a-z]{_D}{{3}}[a-z](?![a-z0-9])')
IDENTITY_MESSAGE = ("Non si possono chiedere né inviare documenti d'identità (carta d'identità, passaporto, "
                    "patente, codice fiscale…). Per la verifica basta il certificato d'iscrizione o il libretto.")


def normalize(text: str | None) -> str:
    value = re.sub(r"[’‘'`´_\-.\/\\]+", ' ', text or '')
    value = unicodedata.normalize('NFKD', value).encode('ascii', 'ignore').decode('ascii').lower()
    return re.sub(r'\s+', ' ', value).strip()


def contains_fiscal_code(text: str | None) -> bool:
    return bool(text) and bool(_FISCAL_CODE_RE.search((text or '').lower()))


def mentions_identity_document(*texts: str | None) -> bool:
    """Documenti d'identità nominati o un codice fiscale scritto per intero."""
    return any(_IDENTITY_RE.search(normalize(text)) or contains_fiscal_code(text) for text in texts if text)


def mask_email(email: str | None) -> str | None:
    """Per UNICT la parte prima della @ è il codice fiscale: si tiene solo il dominio."""
    value = (email or '').strip().lower()
    return f'•••@{value.split("@", 1)[1]}' if '@' in value else None


def clean_items(items: list[str] | None) -> list[str]:
    seen = []
    for item in items or []:
        if item in ITEMS and item not in seen:
            seen.append(item)
    return seen


def clean_matricola(value: str | None) -> str | None:
    text = (value or '').strip()
    if not text:
        return None
    if not re.fullmatch(r'[A-Za-z0-9]{4,20}', text):
        raise ValueError('La matricola può contenere solo lettere e numeri (da 4 a 20).')
    return text.upper()


def check_file(name: str, content: bytes) -> tuple[str, str]:
    """Estensione, tipo e firma del file. Restituisce (estensione, mime)."""
    if mentions_identity_document(name):
        raise ValueError(IDENTITY_MESSAGE)
    lower = (name or '').strip().lower()
    extension = next((ext for ext in ALLOWED_FILES if lower.endswith(ext)), None)
    if extension is None:
        raise ValueError('Formato non ammesso: puoi allegare PDF, JPG o PNG.')
    if not content:
        raise ValueError('Il file è vuoto.')
    if len(content) > MAX_FILE_SIZE:
        raise ValueError('Ogni file può essere al massimo di 5 MB.')
    mime, signatures = ALLOWED_FILES[extension]
    if not any(content.startswith(sig) for sig in signatures):
        raise ValueError('Il contenuto del file non corrisponde al formato.')
    return extension, mime


async def store_file(user_id: int, content: bytes, extension: str, mime: str) -> str:
    """Documento di verifica su Google Drive (cartella dei caricamenti › Verifiche)."""
    from services.drive_uploads import upload_bytes
    stored = f'verifications/{user_id}/{uuid.uuid4().hex}{extension}'
    return await upload_bytes(kind='verification', pathname=stored, content=content, mime_type=mime,
                              owner_id=user_id)


def due_date(days: int | None, now: datetime | None = None) -> datetime:
    days = DEFAULT_DUE_DAYS if days is None else max(3, min(int(days), 60))
    return (now or datetime.now(timezone.utc)) + timedelta(days=days)


def is_expired(due_at: datetime | None, now: datetime | None = None) -> bool:
    if due_at is None:
        return False
    if due_at.tzinfo is None:
        due_at = due_at.replace(tzinfo=timezone.utc)
    return due_at < (now or datetime.now(timezone.utc))


def loads(value: str | None, default):
    try:
        data = json.loads(value) if value else default
    except (TypeError, ValueError):
        return default
    return data if isinstance(data, type(default)) else default


def dumps(value) -> str:
    return json.dumps(value, ensure_ascii=False)


# ---------------------------------------------------------------- email dell'ateneo

CODE_TTL_MINUTES = 15
CODE_MAX_ATTEMPTS = 5
SENDS_PER_HOUR = 3
RESEND_SECONDS = 45
_LOCAL_PART_RE = re.compile(r"[a-z0-9][a-z0-9._%+\-]{0,63}")
_DOMAIN_RE = re.compile(r"(?=.{4,255}$)([a-z0-9](?:[a-z0-9\-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}")


def clean_domain(value: str | None) -> str:
    domain = (value or '').strip().lower().lstrip('@').rstrip('.')
    if not _DOMAIN_RE.fullmatch(domain):
        raise ValueError('Dominio non valido (es. studium.unict.it).')
    return domain


def build_email(local_part: str | None, domain: str) -> str:
    local = (local_part or '').strip().lower()
    if '@' in local:
        local, _, typed = local.partition('@')
        if typed and typed != domain:
            raise ValueError(f'L\'email deve finire con @{domain}.')
    if not _LOCAL_PART_RE.fullmatch(local):
        raise ValueError('Scrivi la parte prima della @ (lettere, numeri, punto, trattino).')
    return f'{local}@{domain}'


def domain_matches(email_domain: str, allowed: str) -> bool:
    """studium.unict.it vale per studium.unict.it e per i suoi sottodomini."""
    return email_domain == allowed or email_domain.endswith('.' + allowed)


def keyed_hash(secret: str, *parts: object) -> str:
    import hashlib
    import hmac
    message = '|'.join(str(p) for p in parts).encode('utf-8')
    return hmac.new((secret or '').encode('utf-8'), message, hashlib.sha256).hexdigest()


def new_code() -> str:
    import secrets
    return f'{secrets.randbelow(1_000_000):06d}'


def university_keys(*values: str | None) -> set[str]:
    """Chiavi per riconoscere l'ateneo: codice (UNICT) e nome normalizzato."""
    keys = set()
    for value in values:
        text = normalize(value)
        if text:
            keys.add(text)
    return keys
