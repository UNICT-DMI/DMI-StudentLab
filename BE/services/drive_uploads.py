"""File degli utenti su Google Drive, al posto di Vercel Blob.

Flusso (uguale a prima per l'app, cambia solo dove finiscono i byte):
1. /api/blob-upload (o /uploads/session) autorizza il caricamento con le stesse regole di
   prima e qui si apre su Drive una «sessione di caricamento» per quel solo file, nella
   cartella StudentLab_UPLOADS_FOLDER_ID › <tipo> (Gruppi, Personale, Condivisi, ...).
2. L'app invia il file direttamente a Google con un PUT sull'indirizzo della sessione,
   come faceva con l'indirizzo firmato di Blob: i byte non passano da Vercel.
3. Alla conferma (group_material_complete, personal-materials/complete, ...) il backend
   chiama verify_private_blob come sempre: qui si trova il file su Drive dalla sua
   etichetta, si controllano dimensione, tipo e impronta SHA-256 e la riga diventa «stored».
Download e cancellazioni passano da services/private_blob.py, che usa questo modulo
quando il percorso ha una riga in stored_files e Blob negli altri casi (file vecchi).
"""
import hashlib
import hmac
import logging
from datetime import datetime, timezone

import httpx
from fastapi import HTTPException

from core.config import settings
from core.database import SessionLocal
from models.stored_file import StoredFile

API = 'https://www.googleapis.com/drive/v3'
UPLOAD = 'https://www.googleapis.com/upload/drive/v3/files'
TOKEN = 'https://oauth2.googleapis.com/token'
FOLDER_MIME = 'application/vnd.google-apps.folder'
KIND_FOLDERS = {
    'group_material': 'Gruppi', 'personal_material': 'Personale', 'material_share': 'Condivisi',
    'teacher_material': 'Docenti', 'material_publication': 'Proposte', 'question_attachment': 'Allegati',
    'faq_answer': 'FAQ', 'verification': 'Verifiche', 'temporary_transfer': 'Trasferimenti',
}
logger = logging.getLogger(__name__)
_folders: dict[str, str] = {}


def _now():
    return datetime.now(timezone.utc)


ZIP = {'application/zip', 'application/x-zip-compressed'}


def _same_type(actual: str | None, expected: str) -> bool:
    a = (actual or '').split(';', 1)[0].strip().lower()
    e = (expected or '').split(';', 1)[0].strip().lower()
    return a == e or (a in ZIP and e in ZIP)


def key_of(pathname: str) -> str:
    return hashlib.sha256(pathname.strip().encode('utf-8')).hexdigest()


def find_row(stored_name: str | None) -> StoredFile | None:
    """Riga del file su Drive (in attesa o salvato); None = file su Blob."""
    if not stored_name or not stored_name.strip():
        return None
    db = SessionLocal()
    try:
        row = db.query(StoredFile).filter(StoredFile.key == key_of(stored_name)).first()
        if row is None or row.status == 'deleted':
            return None
        db.expunge(row)
        return row
    finally:
        db.close()


def _update(key: str, **values) -> None:
    db = SessionLocal()
    try:
        db.query(StoredFile).filter(StoredFile.key == key).update(values)
        db.commit()
    finally:
        db.close()


async def _client_and_headers():
    from services.drive_material_storage import _access_token, _session
    client = await _session()
    try:
        token = await _access_token(client)
    except Exception:
        await client.aclose()
        raise
    return client, {'Authorization': f'Bearer {token}'}


async def _kind_folder(client, headers, kind: str) -> str:
    name = KIND_FOLDERS.get(kind, 'Altro')
    if name in _folders:
        return _folders[name]
    root = settings.drive_uploads_folder_id
    query = f"'{root}' in parents and name = '{name}' and mimeType = '{FOLDER_MIME}' and trashed = false"
    response = await client.get(f'{API}/files', headers=headers, params={
        'q': query, 'fields': 'files(id)', 'supportsAllDrives': 'true', 'includeItemsFromAllDrives': 'true'})
    response.raise_for_status()
    found = response.json().get('files') or []
    if found:
        folder = found[0]['id']
    else:
        response = await client.post(f'{API}/files', headers=headers, params={'fields': 'id', 'supportsAllDrives': 'true'},
                                     json={'name': name, 'mimeType': FOLDER_MIME, 'parents': [root]})
        response.raise_for_status()
        folder = response.json()['id']
    _folders[name] = folder
    return folder


async def create_session(*, kind: str, pathname: str, mime_type: str, size: int, sha256: str,
                         owner_id: int | None, origin: str | None) -> str:
    """Apre su Drive la sessione di caricamento per un solo file e registra la riga «pending»."""
    key = key_of(pathname)
    base = pathname.rsplit('/', 1)[-1].strip()[:120] or 'file'
    client, headers = await _client_and_headers()
    try:
        folder = await _kind_folder(client, headers, kind)
        response = await client.post(UPLOAD, headers={
            **headers, **({'Origin': origin} if origin else {}),
            'Content-Type': 'application/json; charset=UTF-8',
            'X-Upload-Content-Type': mime_type, 'X-Upload-Content-Length': str(size)},
            params={'uploadType': 'resumable', 'supportsAllDrives': 'true', 'fields': 'id,size'},
            json={'name': f'{key[:10]}-{base}', 'parents': [folder], 'mimeType': mime_type,
                  'appProperties': {'slkey': key[:40], 'sha256': sha256}})
        response.raise_for_status()
        url = response.headers.get('Location') or ''
    except httpx.HTTPError as exc:
        code = exc.response.status_code if isinstance(exc, httpx.HTTPStatusError) else None
        logger.error('drive_upload_session_failed kind=%s status=%s', kind, code)
        if code in (403, 429):
            raise HTTPException(503, 'Lo spazio o il limite di Google Drive è esaurito. Riprova più tardi.') from exc
        raise HTTPException(503, 'Non è stato possibile preparare il caricamento. Riprova tra poco.') from exc
    finally:
        await client.aclose()
    if not url.startswith('https://'):
        raise HTTPException(503, 'Non è stato possibile preparare il caricamento. Riprova tra poco.')
    db = SessionLocal()
    try:
        row = db.query(StoredFile).filter(StoredFile.key == key).first()
        if row is None:
            row = StoredFile(key=key)
            db.add(row)
        row.pathname, row.kind, row.owner_id = pathname, kind, owner_id
        row.size, row.sha256, row.mime_type = size, sha256, mime_type
        row.status, row.drive_file_id, row.created_at = 'pending', None, _now()
        row.stored_at = row.deleted_at = None
        db.commit()
    finally:
        db.close()
    return url


async def upload_bytes(*, kind: str, pathname: str, content: bytes, mime_type: str,
                       owner_id: int | None = None) -> str:
    """File piccoli che arrivano già al backend (allegati delle FAQ, documenti di verifica,
    al massimo pochi MB): li mette su Drive con un solo invio e registra la riga «stored»."""
    import json as _json
    import uuid

    key = key_of(pathname)
    digest = hashlib.sha256(content).hexdigest()
    base = pathname.rsplit('/', 1)[-1].strip()[:120] or 'file'
    boundary = f'studentlab-{uuid.uuid4().hex}'
    metadata = {'name': f'{key[:10]}-{base}', 'mimeType': mime_type,
                'appProperties': {'slkey': key[:40], 'sha256': digest}}
    client, headers = await _client_and_headers()
    try:
        metadata['parents'] = [await _kind_folder(client, headers, kind)]
        body = (f'--{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n'
                f'{_json.dumps(metadata)}\r\n--{boundary}\r\nContent-Type: {mime_type}\r\n\r\n').encode() \
            + content + f'\r\n--{boundary}--\r\n'.encode()
        response = await client.post(UPLOAD, headers={**headers, 'Content-Type': f'multipart/related; boundary={boundary}'},
                                     params={'uploadType': 'multipart', 'supportsAllDrives': 'true',
                                             'fields': 'id,size'}, content=body)
        response.raise_for_status()
        data = response.json()
    except httpx.HTTPError as exc:
        raise HTTPException(503, 'Non è stato possibile salvare il file. Riprova tra poco.') from exc
    finally:
        await client.aclose()
    if int(data.get('size') or -1) != len(content):
        raise HTTPException(503, 'Il file salvato non è integro. Riprova.')
    db = SessionLocal()
    try:
        row = db.query(StoredFile).filter(StoredFile.key == key).first()
        if row is None:
            row = StoredFile(key=key)
            db.add(row)
        row.pathname, row.kind, row.owner_id = pathname, kind, owner_id
        row.size, row.sha256, row.mime_type = len(content), digest, mime_type
        row.status, row.drive_file_id, row.created_at, row.stored_at = 'stored', data['id'], _now(), _now()
        row.deleted_at = None
        db.commit()
    finally:
        db.close()
    return pathname


async def cleanup_pending(older_than_hours: int = 48, limit: int = 50) -> dict:
    """Pulizia giornaliera: caricamenti aperti e mai confermati da più di due giorni.
    Se il file è arrivato su Drive lo toglie; in ogni caso la riga diventa «deleted»."""
    from datetime import timedelta
    limit_time = _now() - timedelta(hours=older_than_hours)
    db = SessionLocal()
    try:
        # I trasferimenti temporanei li pulisce il loro programma (GitHub Actions), con le loro scadenze.
        rows = db.query(StoredFile).filter(StoredFile.status == 'pending', StoredFile.created_at < limit_time,
                                           StoredFile.kind != 'temporary_transfer') \
            .order_by(StoredFile.id).limit(limit).all()
        for row in rows:
            db.expunge(row)
    finally:
        db.close()
    removed = 0
    if rows:
        client, headers = await _client_and_headers()
        try:
            for row in rows:
                try:
                    found = await _locate(client, headers, row)
                    if found:
                        await client.delete(f'{API}/files/{found["id"]}', headers=headers,
                                            params={'supportsAllDrives': 'true'})
                        removed += 1
                except httpx.HTTPError:
                    continue
                _update(row.key, status='deleted', deleted_at=_now())
        finally:
            await client.aclose()
    return {'pending_checked': len(rows), 'drive_files_removed': removed}


async def probe(row: StoredFile):
    """Il file c'è su Drive (anche se non ancora confermato)? Oggetto con .size e .pathname, oppure None."""
    from types import SimpleNamespace
    client, headers = await _client_and_headers()
    try:
        data = await _locate(client, headers, row)
    except httpx.HTTPError as exc:
        raise HTTPException(503, 'Drive non raggiungibile.') from exc
    finally:
        await client.aclose()
    if not data:
        return None
    return SimpleNamespace(pathname=row.pathname, size=int(data.get('size') or 0), drive_file_id=data['id'])


def mark_deleted(stored_name: str) -> None:
    """Il file è stato tolto da un altro programma (es. il runner dei trasferimenti)."""
    row = find_row(stored_name)
    if row is not None:
        _update(row.key, status='deleted', deleted_at=_now())


async def delete_located(row: StoredFile) -> bool:
    """Come delete(), anche per i file mai confermati (si cercano su Drive dall'etichetta)."""
    if not row.drive_file_id:
        found = await probe(row)
        if found is not None:
            row.drive_file_id = found.drive_file_id
    return await delete(row)


async def _locate(client, headers, row: StoredFile) -> dict | None:
    query = f"appProperties has {{ key='slkey' and value='{row.key[:40]}' }} and trashed = false"
    response = await client.get(f'{API}/files', headers=headers, params={
        'q': query, 'fields': 'files(id,size,mimeType,sha256Checksum,appProperties,createdTime)',
        'orderBy': 'createdTime desc', 'supportsAllDrives': 'true', 'includeItemsFromAllDrives': 'true'})
    response.raise_for_status()
    files = response.json().get('files') or []
    return files[0] if files else None


async def verify(row: StoredFile, *, expected_size: int, expected_mime_type: str,
                 expected_sha256: str | None) -> dict:
    """Il file dichiarato è davvero su Drive, integro? Se sì la riga diventa «stored»."""
    client, headers = await _client_and_headers()
    try:
        try:
            data = await _locate(client, headers, row)
        except httpx.HTTPError as exc:
            raise HTTPException(503, 'Non è stato possibile verificare il file su Drive. Riprova.') from exc
        if not data:
            raise HTTPException(400, 'Il file non risulta caricato correttamente.')
        problem = None
        if int(data.get('size') or -1) != int(expected_size) or int(expected_size) != int(row.size):
            problem = 'La dimensione del file caricato non corrisponde alla richiesta.'
        elif _same_type(data.get('mimeType'), expected_mime_type) is False:
            problem = 'Il tipo del file caricato non corrisponde alla richiesta.'
        else:
            declared = (expected_sha256 or row.sha256 or '').strip().lower()
            props = data.get('appProperties') or {}
            actual = (data.get('sha256Checksum') or '').lower()
            if props.get('sha256') != row.sha256 or (declared and declared != row.sha256) or \
                    (actual and not hmac.compare_digest(actual, row.sha256)):
                problem = 'Il contenuto del file non corrisponde a quello dichiarato.'
        if problem:
            try:
                await client.patch(f'{API}/files/{data["id"]}', headers=headers,
                                   params={'supportsAllDrives': 'true'}, json={'trashed': True})
            except httpx.HTTPError:
                pass
            raise HTTPException(400, problem)
    finally:
        await client.aclose()
    _update(row.key, status='stored', drive_file_id=data['id'], stored_at=_now())
    return data


async def response_for(row: StoredFile, *, original_name: str, mime_type: str, inline: bool = False):
    """Scarica il file da Drive passando dal backend (risposta a flusso, nessun limite di 4,5 MB)."""
    from services.drive_material_storage import public_drive_response
    if row.status != 'stored' or not row.drive_file_id:
        raise HTTPException(404, 'File non disponibile.')
    _update(row.key, last_access_at=_now())
    return await public_drive_response(drive_file_id=row.drive_file_id, original_name=original_name,
                                       mime_type=mime_type or row.mime_type, inline=inline)


async def delete(row: StoredFile) -> bool:
    if row.drive_file_id:
        client, headers = await _client_and_headers()
        try:
            response = await client.delete(f'{API}/files/{row.drive_file_id}', headers=headers,
                                           params={'supportsAllDrives': 'true'})
            if response.status_code not in (200, 204, 404):
                response.raise_for_status()
        except httpx.HTTPError as exc:
            raise HTTPException(503, 'Impossibile eliminare il file da Drive.') from exc
        finally:
            await client.aclose()
    _update(row.key, status='deleted', deleted_at=_now())
    return True


def delete_sync(row: StoredFile) -> bool:
    """Versione sincrona (chiamata da funzioni non async): stesso risultato di delete()."""
    if row.drive_file_id:
        try:
            with httpx.Client(timeout=httpx.Timeout(60, connect=10)) as client:
                token = client.post(TOKEN, data={
                    'grant_type': 'refresh_token', 'client_id': settings.drive_client_id,
                    'client_secret': settings.drive_client_secret,
                    'refresh_token': settings.drive_refresh_token})
                token.raise_for_status()
                response = client.delete(f'{API}/files/{row.drive_file_id}',
                                         headers={'Authorization': f'Bearer {token.json()["access_token"]}'},
                                         params={'supportsAllDrives': 'true'})
                if response.status_code not in (200, 204, 404):
                    response.raise_for_status()
        except (httpx.HTTPError, KeyError, ValueError) as exc:
            raise HTTPException(503, 'Impossibile eliminare il file da Drive.') from exc
    _update(row.key, status='deleted', deleted_at=_now())
    return True


async def copy_to(row: StoredFile, *, folder_id: str, name: str, app_properties: dict) -> str:
    """Copia lato Google (nessun byte passa da Vercel): usata quando una proposta viene approvata."""
    if row.status != 'stored' or not row.drive_file_id:
        raise HTTPException(409, 'Il file della proposta non è ancora disponibile su Drive.')
    client, headers = await _client_and_headers()
    try:
        response = await client.post(f'{API}/files/{row.drive_file_id}/copy', headers=headers,
                                     params={'supportsAllDrives': 'true', 'fields': 'id,size,sha256Checksum'},
                                     json={'name': name, 'parents': [folder_id], 'appProperties': app_properties})
        response.raise_for_status()
        data = response.json()
    except httpx.HTTPError as exc:
        raise HTTPException(503, 'Copia su Drive non riuscita. Il file originale è conservato; riprova.') from exc
    finally:
        await client.aclose()
    if int(data.get('size') or -1) != int(row.size) or \
            (data.get('sha256Checksum') and data['sha256Checksum'].lower() != row.sha256):
        raise HTTPException(503, 'Verifica della copia su Drive non riuscita.')
    return data['id']


async def status() -> dict:
    """Controllo per l'admin: la cartella esiste, di chi è e se l'account può scriverci."""
    client, headers = await _client_and_headers()
    try:
        response = await client.get(f'{API}/files/{settings.drive_uploads_folder_id}', headers=headers, params={
            'fields': 'id,name,mimeType,trashed,owners(emailAddress),capabilities(canAddChildren)',
            'supportsAllDrives': 'true'})
        about = await client.get(f'{API}/about', headers=headers, params={'fields': 'user(emailAddress),storageQuota'})
    finally:
        await client.aclose()
    if response.status_code != 200:
        return {'ok': False, 'folder_id': settings.drive_uploads_folder_id, 'http_status': response.status_code,
                'detail': 'La cartella non è raggiungibile con l\'account Drive di StudentLab.'}
    folder = response.json()
    quota = (about.json() if about.status_code == 200 else {}).get('storageQuota') or {}
    return {'ok': folder.get('mimeType') == FOLDER_MIME and not folder.get('trashed')
            and bool((folder.get('capabilities') or {}).get('canAddChildren')),
            'folder_id': folder.get('id'), 'name': folder.get('name'),
            'owners': [o.get('emailAddress') for o in folder.get('owners') or []],
            'account': ((about.json() if about.status_code == 200 else {}).get('user') or {}).get('emailAddress'),
            'can_add_children': bool((folder.get('capabilities') or {}).get('canAddChildren')),
            'quota_limit': quota.get('limit'), 'quota_usage': quota.get('usage')}
