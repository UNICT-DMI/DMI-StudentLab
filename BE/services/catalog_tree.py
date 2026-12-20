"""Struttura del catalogo vista come un albero: ateneo › dipartimento › corso › materia › cartelle › file.

Le cartelle sono logiche (percorso dentro la materia): una cartella esiste se contiene file o se è stata
creata vuota (MaterialCatalogFolder pubblicata, cioè draft_admin_id nullo). Le modifiche fatte qui sono
subito quelle che vedono gli studenti nella sezione Materiale: non passano dalla bozza del Catalogo Drive.
I file restano dove sono su Drive: cambia solo la posizione nel catalogo.
"""
import json
from datetime import datetime, timezone

from sqlalchemy.orm import Session

from models.material_catalog_draft import MaterialCatalogFolder
from models.public_material import PublicMaterial
from models.subject import Subject
from services.admin_material_storage import record_storage_event

MAX_DEPTH = 8


def _now():
    return datetime.now(timezone.utc)


def clean_name(value) -> str:
    name = (value or '').strip() if isinstance(value, str) else ''
    if not name or len(name) > 80 or name in {'.', '..'} or '/' in name or '\\' in name:
        raise ValueError('Nome della cartella non valido (massimo 80 caratteri, senza / e \\).')
    return name


def clean_path(parts, *, allow_empty=False) -> list[str]:
    if not isinstance(parts, list) or len(parts) > MAX_DEPTH:
        raise ValueError('Percorso non valido (massimo otto cartelle).')
    path = [clean_name(part) for part in parts]
    if not path and not allow_empty:
        raise ValueError('Indica una cartella.')
    return path


def under(path: list[str], prefix: list[str]) -> bool:
    return len(path) >= len(prefix) and path[:len(prefix)] == prefix


def renamed(path: list[str], source: list[str], name: str) -> list[str]:
    """Percorso dopo aver rinominato la cartella source (l'ultimo pezzo) in name."""
    return source[:-1] + [name] + path[len(source):]


def moved(path: list[str], source: list[str], target: list[str]) -> list[str]:
    """Percorso dopo aver spostato la cartella source dentro target (tiene il suo nome)."""
    return target + source[-1:] + path[len(source):]


def _subject(db: Session, subject_id: int) -> Subject:
    subject = db.query(Subject).filter(Subject.id == subject_id, Subject.is_active.is_(True)).first()
    if subject is None:
        raise ValueError('Materia non trovata.')
    return subject


def _folders(db: Session, subject_id: int) -> list[MaterialCatalogFolder]:
    return db.query(MaterialCatalogFolder).filter(MaterialCatalogFolder.subject_id == subject_id,
                                                  MaterialCatalogFolder.draft_admin_id.is_(None)).all()


def _files(db: Session, subject_id: int) -> list[PublicMaterial]:
    return db.query(PublicMaterial).filter(PublicMaterial.subject_id == subject_id,
                                           PublicMaterial.status != 'removed').with_for_update().all()


def _subject_row(s: Subject) -> dict:
    return {'id': s.id, 'name': s.name, 'university': s.university, 'university_code': s.university_code,
            'department': s.department, 'department_code': s.department_code, 'course': s.course,
            'course_code': s.course_code}


def tree(db: Session) -> dict:
    subjects = db.query(Subject).filter(Subject.is_active.is_(True)).order_by(Subject.name).all()
    active = {s.id for s in subjects}
    folders = [{'subject_id': f.subject_id, 'path': json.loads(f.path_json or '[]')}
               for f in db.query(MaterialCatalogFolder).filter(MaterialCatalogFolder.draft_admin_id.is_(None)).all()
               if f.subject_id in active]
    files = []
    for m in db.query(PublicMaterial).filter(PublicMaterial.status != 'removed').all():
        if m.subject_id not in active:
            continue
        files.append({'id': m.id, 'subject_id': m.subject_id, 'path': json.loads(m.catalog_path_json or '[]'),
                      'name': m.title or m.original_name, 'original_name': m.original_name,
                      'size': m.size, 'mime_type': m.mime_type, 'status': m.status,
                      'visibility_state': m.visibility_state, 'audience_type': m.audience_type,
                      'source': 'drive' if m.drive_file_id else 'studentlab',
                      'drive_file_id': m.drive_file_id,
                      'updated_at': m.updated_at.isoformat() if m.updated_at else None})
    return {'subjects': [_subject_row(s) for s in subjects], 'folders': folders, 'files': files}


def create_folder(db: Session, actor, subject_id: int, path) -> dict:
    _subject(db, subject_id)
    path = clean_path(path)
    encoded = json.dumps(path, ensure_ascii=False)
    existing = db.query(MaterialCatalogFolder).filter(MaterialCatalogFolder.subject_id == subject_id,
                                                      MaterialCatalogFolder.path_json == encoded).first()
    if existing is not None:
        if existing.draft_admin_id is None:
            raise ValueError('Esiste già una cartella con questo nome.')
        existing.draft_admin_id = None   # era in una bozza: diventa subito della struttura
        existing.updated_at = _now()
    else:
        db.add(MaterialCatalogFolder(subject_id=subject_id, path_json=encoded, visibility_state='visible',
                                     draft_admin_id=None, updated_at=_now()))
    db.commit()
    return {'subject_id': subject_id, 'path': path}


def _apply(db: Session, actor, *, subject_id: int, source: list[str], dest_subject: Subject, new_path, action: str,
           details: dict) -> dict:
    """Cambia il percorso di tutti i file e le cartelle sotto source (stessa transazione)."""
    files = [(m, new_path(json.loads(m.catalog_path_json or '[]'))) for m in _files(db, subject_id)
             if under(json.loads(m.catalog_path_json or '[]'), source)]
    folders = [(f, new_path(json.loads(f.path_json or '[]'))) for f in _folders(db, subject_id)
               if under(json.loads(f.path_json or '[]'), source)]
    if not files and not folders:
        raise ValueError('Cartella non trovata.')
    if any(len(p) > MAX_DEPTH for _, p in files + folders):
        raise ValueError('Il percorso risultante è troppo profondo (massimo otto cartelle).')
    if dest_subject.id != subject_id and any(m.audience_type == 'group' for m, _ in files):
        raise ValueError('Nella cartella ci sono file di un gruppo: cambia prima i destinatari.')
    taken = {f.path_json for f in _folders(db, dest_subject.id)} - {f.path_json for f, _ in folders}
    now = _now()
    for folder, path in folders:
        encoded = json.dumps(path, ensure_ascii=False)
        if encoded in taken:
            db.delete(folder)   # la cartella di arrivo esiste già: le due si uniscono
            continue
        folder.path_json = encoded
        folder.subject_id = dest_subject.id
        folder.updated_at = now
    for material, path in files:
        material.catalog_path_json = json.dumps(path, ensure_ascii=False)
        if dest_subject.id != material.subject_id:
            material.subject_id = dest_subject.id
            material.university = dest_subject.university
            material.university_code = dest_subject.university_code
            material.department = dest_subject.department
            material.department_code = dest_subject.department_code or ''
            material.course = dest_subject.course
            material.course_code = dest_subject.course_code or ''
        material.version = (material.version or 1) + 1
        material.updated_at = now
        record_storage_event(db, source='public', material_id=material.id, action=action, actor_id=actor.id,
                             blob_path=material.stored_name, original_name=material.original_name,
                             size=material.size, details={**details, 'path_segments': path}, commit=False)
    try:
        db.commit()
    except Exception:
        db.rollback()
        raise
    return {'files': len(files), 'folders': len(folders)}


def rename_folder(db: Session, actor, subject_id: int, path, name) -> dict:
    subject = _subject(db, subject_id)
    source = clean_path(path)
    name = clean_name(name)
    if name == source[-1]:
        return {'files': 0, 'folders': 0, 'path': source}
    target = source[:-1] + [name]
    result = _apply(db, actor, subject_id=subject_id, source=source, dest_subject=subject,
                    new_path=lambda p: renamed(p, source, name), action='folder_renamed',
                    details={'subject_id': subject_id, 'from': source, 'to': target})
    return {**result, 'path': target}


def move_folder(db: Session, actor, subject_id: int, path, destination_subject_id: int, destination_path) -> dict:
    _subject(db, subject_id)
    dest = _subject(db, destination_subject_id)
    source = clean_path(path)
    target = clean_path(destination_path, allow_empty=True)
    if destination_subject_id == subject_id and under(target, source):
        raise ValueError('Non puoi spostare una cartella dentro sé stessa.')
    if destination_subject_id == subject_id and target == source[:-1]:
        return {'files': 0, 'folders': 0, 'path': source}
    result = _apply(db, actor, subject_id=subject_id, source=source, dest_subject=dest,
                    new_path=lambda p: moved(p, source, target), action='folder_moved',
                    details={'source_subject_id': subject_id, 'source_path': source,
                             'destination_subject_id': dest.id, 'destination_path': target})
    return {**result, 'subject_id': dest.id, 'path': target + source[-1:]}


def delete_empty_folder(db: Session, subject_id: int, path) -> dict:
    """Toglie una cartella senza file (con le sue sottocartelle vuote)."""
    source = clean_path(path)
    if any(under(json.loads(m.catalog_path_json or '[]'), source) for m in _files(db, subject_id)):
        raise ValueError('La cartella contiene file: toglili prima dalla struttura.')
    removed = 0
    for folder in _folders(db, subject_id):
        if under(json.loads(folder.path_json or '[]'), source):
            db.delete(folder)
            removed += 1
    db.commit()
    return {'folders': removed}
