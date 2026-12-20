"""Autorizzazione dei caricamenti degli utenti, con i file su Google Drive al posto di Vercel Blob.

È la stessa logica di api/blob-upload.ts (che ora inoltra qui): per ogni tipo di file si
chiede al backend la verifica già esistente (group_material_verify_upload, ...), con gli
stessi limiti di dimensione e di tipo; poi invece di firmare un indirizzo Blob si apre su
Drive una sessione di caricamento. La risposta ha la stessa forma di prima (presigned_url),
così anche le versioni dell'app già installate caricano su Drive senza aggiornamenti.
"""
import os
import re
import time

import httpx
from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel

from core.security import get_admin_user, get_current_user
from models.user import User
from services import drive_uploads

router = APIRouter(tags=['uploads'])

MB = 1024 * 1024
GROUP_TYPES = {
    'application/pdf', 'text/plain', 'application/zip', 'application/x-zip-compressed',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
}
QUESTION_TYPES = {
    'image/png', 'image/jpeg', 'image/webp', 'application/pdf', 'text/plain',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
}
TEACHER_TYPES = {
    'application/pdf', 'application/zip', 'application/x-zip-compressed', 'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'text/plain', 'text/csv', 'image/jpeg', 'image/png', 'image/webp',
}
# tipo: (prefisso del percorso, dimensione massima, tipi ammessi)
KINDS = {
    'question_attachment': ('questions/', 50 * MB, QUESTION_TYPES),
    'teacher_material': ('teacher-materials/', 250 * MB, TEACHER_TYPES),
    'material_publication': ('material-publication/', 250 * MB, GROUP_TYPES),
    'personal_material': ('personal-sync/', 250 * MB, TEACHER_TYPES),
    'material_share': ('material-shares/', 250 * MB, TEACHER_TYPES),
    'group_material': ('groups/group_', 250 * MB, GROUP_TYPES),
}
_ORIGINS = {
    'https://studentlab.net', 'https://www.studentlab.net',
    'https://studentlab-487da.web.app', 'https://studentlab-487da.firebaseapp.com',
}


class UploadSessionRequest(BaseModel):
    upload_kind: str | None = None
    group_id: int | None = None
    subject_id: int | None = None
    recipient_user_id: int | None = None
    pathname: str
    content_type: str
    size: int
    file_hash: str
    attachment_id: str | None = None
    upload_token: str | None = None
    origin: str | None = None


def _safe_path(value: str) -> bool:
    return (0 < len(value) <= 1024 and not value.startswith('/') and '..' not in value
            and '\\' not in value and '\x00' not in value)


def _kind(body: UploadSessionRequest, pathname: str) -> str:
    if body.upload_kind:
        return body.upload_kind
    for kind, (prefix, _, _) in KINDS.items():
        if kind != 'group_material' and pathname.startswith(prefix):
            return kind
    return 'group_material'


def _backend(request: Request) -> str:
    value = os.environ.get('STUDENTLAB_API_URL') or os.environ.get('FASTAPI_BASE_URL') or \
        os.environ.get('API_BASE_URL') or str(request.base_url)
    return value.strip().rstrip('/')


def _origin(request: Request, body: UploadSessionRequest) -> str | None:
    value = body.origin or request.headers.get('origin')
    return value if value in _ORIGINS else None


async def _authorize(request: Request, authorization: str, kind: str, body: UploadSessionRequest,
                     pathname: str, content_type: str, file_hash: str) -> dict:
    """Stessa verifica di prima: chiede alla rotta del backend se quel caricamento è permesso."""
    common = {'pathname': pathname, 'mime_type': content_type, 'size': body.size, 'file_hash': file_hash,
              'upload_token': body.upload_token}
    if kind == 'question_attachment':
        if not isinstance(body.attachment_id, str) or not isinstance(body.upload_token, str):
            raise HTTPException(400, 'Autorizzazione upload non valida.')
        url, payload, check = '/question-attachments/verify-upload', {**common, 'attachment_id': body.attachment_id}, {}
    elif kind in ('teacher_material', 'material_publication'):
        if not body.subject_id or body.subject_id <= 0 or not isinstance(body.upload_token, str):
            raise HTTPException(400, 'Autorizzazione upload non valida.')
        url = '/teacher/materials/verify-upload' if kind == 'teacher_material' else '/material_publication/verify-upload'
        payload, check = {**common, 'subject_id': body.subject_id}, {'subject_id': body.subject_id}
    elif kind == 'personal_material':
        if not (body.upload_token or '').strip():
            raise HTTPException(400, 'Autorizzazione upload personale non valida.')
        url, payload, check = '/personal-materials/verify-upload', common, {}
    elif kind == 'material_share':
        if not body.recipient_user_id or body.recipient_user_id <= 0 or not (body.upload_token or '').strip():
            raise HTTPException(400, 'Autorizzazione condivisione non valida.')
        url = '/material-shares/verify-upload'
        payload, check = {**common, 'recipient_user_id': body.recipient_user_id}, {'recipient_user_id': body.recipient_user_id}
    else:
        if not body.group_id or body.group_id <= 0 or not (body.upload_token or '').strip():
            raise HTTPException(400, 'Autorizzazione upload gruppo non valida.')
        url = f'/group_material_verify_upload/{body.group_id}'
        payload, check = {**common, 'group_id': body.group_id}, {'group_id': body.group_id}
    try:
        async with httpx.AsyncClient(timeout=httpx.Timeout(30, connect=10)) as client:
            response = await client.post(_backend(request) + url, json=payload,
                                         headers={'Authorization': authorization, 'Content-Type': 'application/json'})
    except httpx.HTTPError as exc:
        raise HTTPException(503, 'Non è stato possibile autorizzare il caricamento. Riprova.') from exc
    try:
        verified = response.json()
    except ValueError:
        verified = {}
    if not isinstance(verified, dict):
        verified = {}
    ok = response.is_success and verified.get('allowed') is True and verified.get('pathname') == pathname and \
        all(verified.get(k) == v for k, v in check.items())
    if not ok:
        detail = verified.get('detail') if isinstance(verified.get('detail'), str) else 'Caricamento non autorizzato.'
        raise HTTPException(response.status_code if 400 <= response.status_code < 500 else 403, detail)
    return verified


@router.post('/uploads/session')
async def upload_session(body: UploadSessionRequest, request: Request,
                         current_user: User = Depends(get_current_user)):
    authorization = request.headers.get('authorization') or ''
    if not authorization.lower().startswith('bearer '):
        raise HTTPException(401, 'Autenticazione richiesta.')
    pathname = (body.pathname or '').strip()
    if not _safe_path(pathname):
        raise HTTPException(400, 'Percorso file non valido.')
    content_type = (body.content_type or '').strip().lower()
    file_hash = (body.file_hash or '').strip().lower()
    if not re.fullmatch(r'[a-f0-9]{64}', file_hash):
        raise HTTPException(400, 'Hash SHA-256 non valido.')
    if body.size <= 0:
        raise HTTPException(400, 'Dimensione file non valida.')
    kind = _kind(body, pathname)
    if kind not in KINDS:
        raise HTTPException(400, 'Tipo di caricamento non valido.')
    prefix, max_size, types = KINDS[kind]
    if not pathname.startswith(prefix):
        raise HTTPException(400, 'Percorso file non valido.')
    if body.size > max_size:
        raise HTTPException(413, f'Il file supera la dimensione massima consentita di {max_size // MB} MB.')
    if content_type not in types:
        raise HTTPException(400, 'Tipo di file non supportato.')
    await _authorize(request, authorization.strip(), kind, body, pathname, content_type, file_hash)
    url = await drive_uploads.create_session(kind=kind, pathname=pathname, mime_type=content_type, size=body.size,
                                             sha256=file_hash, owner_id=current_user.id,
                                             origin=_origin(request, body))
    with_subject = kind in ('teacher_material', 'material_publication', 'personal_material', 'material_share')
    return {
        'allowed': True, 'upload_kind': kind, 'pathname': pathname, 'storage': 'drive',
        'attachment_id': body.attachment_id,
        'subject_id': body.subject_id if with_subject else None,
        'recipient_user_id': body.recipient_user_id if kind == 'material_share' else None,
        'presigned_url': url, 'content_type': content_type, 'size': body.size, 'file_hash': file_hash,
        'valid_until': int(time.time() * 1000) + 7 * 24 * 3600 * 1000,
    }


class TransferSessionRequest(BaseModel):
    job_id: str
    scope: str | None = None
    origin: str | None = None


@router.post('/uploads/transfer-session')
async def transfer_session(body: TransferSessionRequest, request: Request,
                           current_user: User = Depends(get_current_user)):
    """Trasferimenti temporanei (file fino a 50 MB verso Drive o MEGA, copiati dal programma su GitHub
    Actions): il file va in cartella dei caricamenti › Trasferimenti invece che su Blob.
    Stessa autorizzazione di prima: /{admin|student}/temporary-transfers/{id}/authorize."""
    from core.database import SessionLocal
    from models.temporary_transfer import TemporaryTransfer

    authorization = (request.headers.get('authorization') or '').strip()
    if not authorization.lower().startswith('bearer ') or not re.fullmatch(r'[a-f0-9-]{36}', body.job_id or ''):
        raise HTTPException(403, 'Caricamento non autorizzato.')
    scope = 'student' if body.scope == 'student' else 'admin'
    try:
        async with httpx.AsyncClient(timeout=httpx.Timeout(20, connect=10)) as client:
            check = await client.post(f'{_backend(request)}/{scope}/temporary-transfers/{body.job_id}/authorize',
                                      headers={'Authorization': authorization})
    except httpx.HTTPError as exc:
        raise HTTPException(503, 'Caricamento temporaneamente non disponibile.') from exc
    if not check.is_success:
        raise HTTPException(check.status_code if 400 <= check.status_code < 500 else 403,
                            'Caricamento non autorizzato o scaduto.')
    job = check.json() if check.content else {}
    pathname = str(job.get('pathname') or '')
    if job.get('allowed') is not True or not re.fullmatch(r'temporary-transfers/\d+/[a-f0-9-]{36}/file', pathname):
        raise HTTPException(403, 'Caricamento non autorizzato.')
    db = SessionLocal()
    try:
        row = db.query(TemporaryTransfer).filter(TemporaryTransfer.id == body.job_id).first()
        if row is None or row.blob_path != pathname or row.actor_id != current_user.id:
            raise HTTPException(403, 'Caricamento non autorizzato.')
        size, mime, sha = int(row.size), row.mime_type, row.sha256
    finally:
        db.close()
    if size <= 0 or size > 50 * MB or not re.fullmatch(r'[a-f0-9]{64}', sha or ''):
        raise HTTPException(400, 'File non valido.')
    url = await drive_uploads.create_session(kind='temporary_transfer', pathname=pathname, mime_type=mime, size=size,
                                             sha256=sha, owner_id=current_user.id, origin=_origin(request, body))
    return {'upload_url': url, 'storage': 'drive'}


@router.get('/admin/uploads/status')
async def uploads_status(current_user: User = Depends(get_admin_user)):
    """Prova della cartella Drive dei caricamenti: esiste, di chi è, l'account può scriverci."""
    return await drive_uploads.status()
