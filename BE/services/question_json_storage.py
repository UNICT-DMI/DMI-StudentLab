"""Durable JSON question files for Vercel's read-only function filesystem."""
import json
from time import monotonic
from threading import RLock
from copy import deepcopy
from collections import OrderedDict
from pathlib import Path

from core.config import settings

MAX_BANK_BYTES = 8 * 1024 * 1024

# Spento dal 6/12/2026 (piano Vercel limitato): domande ed esercizi si leggono SOLO dai file del repository
# (BE/data/...). Su Vercel le modifiche dall'app (admin, moderazione) non si salvano: si cambiano i file e si
# pubblica. Per riaccendere lo storage online: True (servono BLOB_READ_WRITE_TOKEN e quota su Vercel).
BLOB_STORAGE = False

CACHE_TTL = 60
NEGATIVE_CACHE_TTL = 300
CACHE_MAX_ENTRIES = 32

_question_cache = OrderedDict()
_cache_lock = RLock()



def _pathname(path: Path) -> str:
    parts = path.parts
    if not parts or parts[0] != 'data' or '..' in parts or path.suffix != '.json':
        raise ValueError('Percorso archivio domande non valido.')
    return 'quiz-question-banks/v1/' + '/'.join(parts[1:])


def _read_question_json_uncached(path: Path):
    """Return None only when no saved JSON exists; do not hide storage errors."""
    if not settings.is_vercel or not settings.blob_read_write_token:
        return None
    from vercel.blob import BlobClient, BlobNotFoundError
    try:
        with BlobClient(token=settings.blob_read_write_token) as client:
            response = client.get(_pathname(path), access='private', use_cache=False)
    except BlobNotFoundError:
        return None
    except Exception as exc:
        raise ValueError('Impossibile leggere le domande archiviate in questo momento.') from exc
    if response is None or response.status_code == 404:
        return None
    if response.status_code != 200 or not isinstance(response.content, bytes):
        raise ValueError('Impossibile leggere le domande archiviate in questo momento.')
    if len(response.content) > MAX_BANK_BYTES:
        raise ValueError('Archivio domande troppo grande.')
    try:
        data = json.loads(response.content)
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValueError('L’archivio delle domande salvato non è valido.') from exc
    if not isinstance(data, list) or any(not isinstance(q, dict) for q in data):
        raise ValueError('L’archivio delle domande salvato non è valido.')
    return data


def read_question_json(path: Path):
    if not BLOB_STORAGE or not settings.is_vercel or not settings.blob_read_write_token:
        return None

    key = _pathname(path)

    with _cache_lock:
        now = monotonic()
        entry = _question_cache.get(key)

        if entry is not None:
            expires_at, data = entry

            if now < expires_at:
                _question_cache.move_to_end(key)
                return deepcopy(data)

            _question_cache.pop(key, None)

        data = _read_question_json_uncached(path)

        ttl = (
            NEGATIVE_CACHE_TTL
            if data is None
            else CACHE_TTL
        )

        _question_cache[key] = (
            monotonic() + ttl,
            deepcopy(data),
        )

        _question_cache.move_to_end(key)

        while len(_question_cache) > CACHE_MAX_ENTRIES:
            _question_cache.popitem(last=False)

        return data


# Campi che i JSON del repository possono avere più aggiornati della copia su Blob (es. le spiegazioni
# aggiunte dopo che una copia era già stata salvata da una modifica dell'admin).
LOCAL_FILL_FIELDS = ('formal_explanation', 'informal_explanation', 'question_response_explanation',
                     'explanation', 'difficulty')


def fill_from_local(archived: list[dict], path: Path) -> list[dict]:
    """Completa la copia su Blob con i campi mancanti presi dal JSON locale (stessa domanda: stesso id e testo).
    Non aggiunge né toglie domande: quelle restano come le ha salvate l'admin."""
    if not archived or not path.is_file():
        return archived
    try:
        with path.open('r', encoding='utf-8') as file:
            local = json.load(file)
    except (OSError, json.JSONDecodeError):
        return archived
    if not isinstance(local, list):
        return archived
    by_id = {str(q.get('id_question')): q for q in local if isinstance(q, dict)}
    for question in archived:
        source = by_id.get(str(question.get('id_question')))
        if source is None or str(source.get('text', '')).strip() != str(question.get('text', '')).strip():
            continue
        for field in LOCAL_FILL_FIELDS:
            if not question.get(field) and source.get(field):
                question[field] = deepcopy(source[field])
    return archived


def write_question_json(path: Path, questions: list[dict]) -> bool:
    """Store the *entire JSON file* under a stable, private Blob pathname."""
    if not settings.is_vercel:
        return False
    if not BLOB_STORAGE:
        raise ValueError('Online le domande non si modificano dall\'app: cambia il JSON in BE/data e pubblica.')
    if not settings.blob_read_write_token:
        raise ValueError('Lo storage delle domande non è configurato.')
    content = json.dumps(questions, ensure_ascii=False, indent=2).encode('utf-8')
    if len(content) > MAX_BANK_BYTES:
        raise ValueError('Archivio domande troppo grande.')
    from vercel.blob import BlobClient
    try:
        with BlobClient(token=settings.blob_read_write_token) as client:
            client.put(_pathname(path), content, access='private',
                       content_type='application/json', add_random_suffix=False,
                       overwrite=True, cache_control_max_age=60)
    except Exception as exc:
        raise ValueError('Impossibile salvare le domande nello storage in questo momento.') from exc
    with _cache_lock:
        _question_cache.pop(_pathname(path), None)

    return True
