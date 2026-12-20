"""Strumenti dell'admin per i percorsi dichiarati e per i corsi aggiunti al catalogo.

- Scheda «Verifica percorsi»: stato nel catalogo, associazione guidata, correzione dei dati,
  richiesta di correzione all'utente.
- «Corsi da associare → Da completare»: passi facoltativi dei corsi aggiunti (news, calendario, materie).
La verifica del titolo (laureato o no) resta separata e non cambia qui.
"""
import logging
import time
from contextlib import contextmanager

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.academic_catalog_request import AcademicCatalogCourse, AcademicCatalogRequest
from models.subject import Subject
from models.user import User, UserAcademicPath
from routes.academic_catalog import Decision, decide
from services.academic_catalog import classify_path, course_options, key, request_data
from services.academic_catalog_setup import (clean, course_setup, course_subjects, needs_setup, now,
                                             propose_code, subject_data)
from services.notification import create_notification

router = APIRouter(prefix='/academic-catalog', tags=['academic-catalog-setup'])
log = logging.getLogger(__name__)


@contextmanager
def _guard(db: Session, action: str, **ids):
    """Errori imprevisti: il dettaglio tecnico va nei log (Vercel → Logs), all'app una frase semplice.

    Un HTTPException lanciato qui dentro passa da FastAPI e quindi la risposta ha le intestazioni CORS:
    il browser la legge invece di segnalare un errore di rete."""
    started = time.monotonic()
    try:
        yield
    except HTTPException:
        raise
    except Exception:
        db.rollback()
        log.exception('Catalogo accademico: %s non riuscito %s', action, ids)
        raise HTTPException(500, 'Non è stato possibile completare l\'operazione. Riprova tra qualche minuto.')
    finally:
        elapsed = time.monotonic() - started
        if elapsed > 3:
            log.warning('Catalogo accademico: %s lento (%.1f s) %s', action, elapsed, ids)


class Association(BaseModel):
    university: str = Field(min_length=2, max_length=200)
    university_code: str = Field(min_length=2, max_length=50)
    department: str = Field(min_length=2, max_length=200)
    department_code: str = Field(min_length=2, max_length=50)
    course: str = Field(min_length=2, max_length=200)
    course_code: str = Field(min_length=1, max_length=50)
    degree_type: str | None = Field(default=None, max_length=50)


class PathCorrection(BaseModel):
    university: str = Field(min_length=2, max_length=200)
    department: str = Field(min_length=2, max_length=200)
    course: str = Field(min_length=2, max_length=200)
    degree_type: str | None = Field(default=None, max_length=50)
    start_year: int | None = Field(default=None, ge=1950, le=2100)
    graduation_year: int | None = Field(default=None, ge=1950, le=2100)
    note: str | None = Field(default=None, max_length=1000)


class CorrectionNote(BaseModel):
    note: str = Field(min_length=3, max_length=1000)


class NewSubject(BaseModel):
    name: str = Field(min_length=2, max_length=200)
    study_year: int | None = Field(default=None, ge=1, le=6)


def _path_and_user(db: Session, path_id: int) -> tuple[UserAcademicPath, User]:
    path = db.query(UserAcademicPath).filter(UserAcademicPath.id == path_id).first()
    user = db.query(User).filter(User.id == path.user_id).first() if path else None
    if path is None or user is None:
        raise HTTPException(404, 'Percorso accademico non trovato.')
    return path, user


def _path_status(db: Session, path: UserAcademicPath, user: User) -> dict:
    row = (db.query(AcademicCatalogRequest)
           .filter(AcademicCatalogRequest.academic_path_id == path.id)
           .order_by(AcademicCatalogRequest.id.desc()).first())
    return {
        'path_id': path.id,
        'in_catalog': bool((path.course_code or '').strip()),
        'university': path.university, 'department': path.department, 'course': path.course,
        'degree_type': path.degree_type, 'start_year': path.start_year,
        'graduation_year': path.graduation_year,
        'request': request_data(row, user, path, db, True) if row else None,
        'proposed_codes': {'university_code': propose_code(path.university, 'university'),
                           'department_code': propose_code(path.department, 'department')},
    }


def _course(db: Session, course_id: int) -> AcademicCatalogCourse:
    course = db.query(AcademicCatalogCourse).filter(AcademicCatalogCourse.id == course_id).first()
    if course is None:
        raise HTTPException(404, 'Corso del catalogo non trovato.')
    return course


@router.get('/admin/options')
def catalog_options(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    """Atenei, dipartimenti e corsi già nel catalogo, per la scelta guidata."""
    with _guard(db, 'catalog_options'):
        courses = sorted(course_options(db), key=lambda c: (key(c['university']), key(c['department']),
                                                           key(c['course'])))
        return {'courses': courses}


@router.get('/admin/paths/{path_id}')
def path_catalog_status(path_id: int, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'path_catalog_status', path_id=path_id):
        path, user = _path_and_user(db, path_id)
        return _path_status(db, path, user)


@router.post('/admin/paths/{path_id}/associate')
def associate_path(path_id: int, body: Association, db: Session = Depends(get_db),
                   admin: User = Depends(get_admin_user)):
    """Associa il percorso a un corso del catalogo; se il corso non c'è, lo aggiunge."""
    with _guard(db, 'associate_path', path_id=path_id):
        path, user = _path_and_user(db, path_id)
        row = (db.query(AcademicCatalogRequest)
               .filter(AcademicCatalogRequest.academic_path_id == path.id)
               .order_by(AcademicCatalogRequest.id.desc()).first())
        if row is None:
            row = AcademicCatalogRequest(user_id=user.id, academic_path_id=path.id,
                                         university=path.university, university_code=path.university_code or '',
                                         department=path.department, department_code=path.department_code or '',
                                         course=path.course, course_code=path.course_code or '')
            db.add(row)
        elif row.status != 'pending':
            row.status, row.decided_at, row.decided_by, row.admin_note = 'pending', None, None, None
        try:
            db.flush()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, 'Richiesta già presente per questo percorso: aggiorna la pagina.')
        values = {field: clean(getattr(body, field), 50 if field.endswith('_code') else 200)
                  for field in ('university', 'university_code', 'department', 'department_code',
                                'course', 'course_code')}
        values['university_code'] = values['university_code'].upper()
        values['department_code'] = values['department_code'].upper()
        values['course_code'] = values['course_code'].upper()
        decide(row.id, Decision(status='assigned', degree_type=clean(body.degree_type, 50) or None, **values),
               db, admin)
        db.refresh(path)
        return _path_status(db, path, user)


@router.patch('/admin/paths/{path_id}')
def correct_path(path_id: int, body: PathCorrection, db: Session = Depends(get_db),
                 admin: User = Depends(get_admin_user)):
    """L'admin corregge i dati dichiarati; il percorso viene poi riconfrontato con il catalogo."""
    with _guard(db, 'correct_path', path_id=path_id):
        path, user = _path_and_user(db, path_id)
        university, department, course = clean(body.university), clean(body.department), clean(body.course)
        if key(university) != key(path.university):
            path.university_code = path.department_code = path.course_code = ''
        elif key(department) != key(path.department):
            path.department_code = path.course_code = ''
        elif key(course) != key(path.course):
            path.course_code = ''
        path.university, path.department, path.course = university, department, course
        path.degree_type = clean(body.degree_type, 50) or None
        path.start_year, path.graduation_year = body.start_year, body.graduation_year
        classify_path(db, user, path)
        if path.is_primary:
            user.university, user.department, user.course = path.university, path.department, path.course
        note = clean(body.note, 1000)
        create_notification(db, user_id=user.id, notification_type='system',
                            title='Percorso universitario corretto',
                            message=(f'Un amministratore ha aggiornato il tuo percorso: {path.course} · '
                                     f'{path.department} · {path.university}.' + (f' {note}' if note else '')),
                            actor_user_id=admin.id, resource_type='academic_path', resource_id=path.id,
                            commit=False)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, 'Non è stato possibile salvare la correzione.')
        db.refresh(path)
        return _path_status(db, path, user)


@router.post('/admin/paths/{path_id}/correction')
def ask_correction(path_id: int, body: CorrectionNote, db: Session = Depends(get_db),
                   admin: User = Depends(get_admin_user)):
    """Chiede all'utente di sistemare il percorso, senza rifiutare il titolo."""
    with _guard(db, 'ask_correction', path_id=path_id):
        path, user = _path_and_user(db, path_id)
        note = clean(body.note, 1000)
        row = (db.query(AcademicCatalogRequest)
               .filter(AcademicCatalogRequest.academic_path_id == path.id,
                       AcademicCatalogRequest.status == 'pending').first())
        if row is not None:
            row.status, row.decided_by, row.decided_at, row.admin_note = 'rejected', admin.id, now(), note
        create_notification(db, user_id=user.id, notification_type='system',
                            title='Correggi il tuo percorso universitario',
                            message=f'{path.course} · {path.university}: {note}',
                            actor_user_id=admin.id, resource_type='academic_path', resource_id=path.id,
                            commit=False)
        db.commit()
        return _path_status(db, path, user)


@router.get('/admin/courses/setup')
def courses_setup(include_done: bool = False, db: Session = Depends(get_db),
                  admin: User = Depends(get_admin_user)):
    """Corsi aggiunti al catalogo con i passi facoltativi; di base solo quelli da completare."""
    with _guard(db, 'courses_setup'):
        courses = (db.query(AcademicCatalogCourse)
                   .order_by(AcademicCatalogCourse.created_at.desc()).limit(300).all())
        result = [course_setup(db, course) for course in courses]
        return result if include_done else [item for item in result if needs_setup(item)]


@router.post('/admin/courses/{course_id}/done')
def course_setup_done(course_id: int, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    """«Va bene così»: il corso esce da «Da completare» anche se manca qualche passo."""
    with _guard(db, 'course_setup_done', course_id=course_id):
        course = _course(db, course_id)
        course.setup_done_at = now()
        db.commit()
        return course_setup(db, course)


@router.post('/admin/courses/{course_id}/reopen')
def course_setup_reopen(course_id: int, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'course_setup_reopen', course_id=course_id):
        course = _course(db, course_id)
        course.setup_done_at = None
        db.commit()
        return course_setup(db, course)


@router.get('/admin/courses/{course_id}/subjects')
def list_course_subjects(course_id: int, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    with _guard(db, 'list_course_subjects', course_id=course_id):
        return [subject_data(s) for s in course_subjects(db, _course(db, course_id))]


@router.post('/admin/courses/{course_id}/subjects', status_code=201)
def add_course_subject(course_id: int, body: NewSubject, db: Session = Depends(get_db),
                       admin: User = Depends(get_admin_user)):
    """Aggiunge una materia al corso (con l'anno), così materiali e quiz la trovano."""
    with _guard(db, 'add_course_subject', course_id=course_id):
        course = _course(db, course_id)
        name = clean(body.name)
        if any(key(s.name) == key(name) for s in course_subjects(db, course)):
            raise HTTPException(409, 'Questa materia è già nel corso.')
        subject = Subject(name=name, university=course.university, university_code=course.university_code,
                          department=course.department, department_code=course.department_code,
                          course=course.course, course_code=course.course_code, degree_type=course.degree_type,
                          study_year=body.study_year, is_active=True)
        db.add(subject)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, 'Questa materia è già nel catalogo.')
        return subject_data(subject)


@router.delete('/admin/courses/{course_id}/subjects/{subject_id}')
def remove_course_subject(course_id: int, subject_id: int, db: Session = Depends(get_db),
                          admin: User = Depends(get_admin_user)):
    """Toglie una materia aggiunta per sbaglio (resta nel database, ma non è più attiva)."""
    with _guard(db, 'remove_course_subject', course_id=course_id, subject_id=subject_id):
        course = _course(db, course_id)
        subject = next((s for s in course_subjects(db, course) if s.id == subject_id), None)
        if subject is None:
            raise HTTPException(404, 'Materia non trovata in questo corso.')
        subject.is_active = False
        db.commit()
        return {'ok': True}
