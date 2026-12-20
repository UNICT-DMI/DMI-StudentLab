"""Corsi aggiunti al catalogo dall'admin: passi facoltativi e strumenti di verifica dei percorsi.

Un corso aggiunto al catalogo (tabella academic_catalog_courses) può avere tre passi facoltativi:
- Avvisi e news: una fonte degli avvisi (NoticeSource) del corso, oppure le news di tutto l'ateneo;
- Calendario: almeno un evento del calendario accademico del corso;
- Materie: le materie del corso, con l'anno, che servono a materiali e quiz.
Lo stato «fatto / da fare» si calcola da quello che c'è già nel sistema: non si salva a parte.
Il corso resta tra quelli «da completare» finché i passi non sono fatti o l'admin non sceglie «Va bene così».
"""
import re
from datetime import datetime, timezone

from sqlalchemy import func, or_
from sqlalchemy.orm import Session

from models.academic_calendar import CalendarEvent
from models.academic_catalog_request import AcademicCatalogCourse
from models.notice_source import NoticeSource
from models.subject import Subject
from models.user import UserAcademicPath
from services.academic_catalog import key

# Parole che non contano per proporre una sigla.
_STOP = {'di', 'del', 'della', 'dei', 'degli', 'delle', 'e', 'ed', 'in', 'per', 'la', 'il', 'lo', 'le',
         'gli', 'a', 'al', 'alla', 'studi', 'universita', 'dipartimento', 'scuola', 'facolta'}


def clean(value: str | None, limit: int = 200) -> str:
    """Testo su una riga, senza spazi doppi, tagliato al limite della colonna."""
    return re.sub(r'\s+', ' ', (value or '').strip())[:limit]


def propose_code(name: str | None, level: str) -> str:
    """Sigla proposta all'admin (che la può sempre correggere).

    ateneo: «Università di Palermo» → UNIPA, «Università Niccolò Cusano» → UNINC
    dipartimento: «Ingegneria» → ING, «Matematica e Informatica» → DMI
    corso: nessuna proposta (serve la classe ufficiale, es. L-9)."""
    words = [w for w in re.findall(r'[0-9A-Za-zÀ-ÖØ-öø-ÿ]+', name or '') if key(w) not in _STOP]
    if level == 'course' or not words:
        return ''
    plain = [key(w).replace(' ', '').upper() for w in words]
    if level == 'university':
        return 'UNI' + (plain[0][:2] if len(plain) == 1 else ''.join(w[0] for w in plain))[:6]
    return plain[0][:3] if len(plain) == 1 else ('D' + ''.join(w[0] for w in plain))[:6]


def _same(column, value: str | None):
    return func.upper(func.coalesce(column, '')) == (value or '').strip().upper()


def _same_university(stored: str | None, course: AcademicCatalogCourse) -> bool:
    """Un dato senza ateneo vale per tutti; altrimenti nome o sigla devono coincidere."""
    if not (stored or '').strip():
        return True
    return key(stored) in (key(course.university), key(course.university_code))


def course_subjects(db: Session, course: AcademicCatalogCourse) -> list[Subject]:
    return (db.query(Subject)
            .filter(Subject.is_active.is_(True),
                    _same(Subject.university_code, course.university_code),
                    _same(Subject.department_code, course.department_code),
                    _same(Subject.course_code, course.course_code))
            .order_by(Subject.study_year.asc().nullslast(), Subject.name.asc())
            .all())


def _news_count(db: Session, course: AcademicCatalogCourse) -> int:
    """Fonti degli avvisi del corso, oppure le news di tutto l'ateneo."""
    rows = (db.query(NoticeSource)
            .filter(NoticeSource.is_active.is_(True),
                    or_(_same(NoticeSource.course, course.course_code), NoticeSource.kind == 'ateneo'))
            .limit(300).all())
    found = 0
    for row in rows:
        if row.kind == 'ateneo':
            found += key(row.university) in (key(course.university), key(course.university_code))
        elif key(row.course) == key(course.course_code) and key(row.department) == key(course.department_code):
            found += _same_university(row.university, course)
    return found


def _calendar_count(db: Session, course: AcademicCatalogCourse, subject_ids: list[int]) -> int:
    names = {(course.course_code or '').strip().lower(), (course.course or '').strip().lower()} - {''}
    conditions = [func.lower(func.coalesce(CalendarEvent.course, '')).in_(names)] if names else []
    if subject_ids:
        conditions.append(CalendarEvent.subject_id.in_(subject_ids))
    if not conditions:
        return 0
    rows = db.query(CalendarEvent.university, CalendarEvent.subject_id).filter(or_(*conditions)).limit(500).all()
    return sum(1 for university, subject_id in rows
               if subject_id in subject_ids or _same_university(university, course))


def setup_steps(news: int, calendar: int, subjects: list[dict]) -> dict:
    """Stato dei tre passi facoltativi a partire da quello che c'è nel sistema."""
    by_year: dict[str, int] = {}
    for subject in subjects:
        label = str(subject.get('study_year') or 'altro')
        by_year[label] = by_year.get(label, 0) + 1
    steps = {
        'news': {'done': news > 0, 'count': news},
        'calendar': {'done': calendar > 0, 'count': calendar},
        'subjects': {'done': len(subjects) > 0, 'count': len(subjects), 'by_year': by_year},
    }
    return steps


def subject_data(subject: Subject) -> dict:
    return {'id': subject.id, 'name': subject.name, 'study_year': subject.study_year}


def course_setup(db: Session, course: AcademicCatalogCourse) -> dict:
    subjects = [subject_data(s) for s in course_subjects(db, course)]
    steps = setup_steps(_news_count(db, course), _calendar_count(db, course, [s['id'] for s in subjects]),
                        subjects)
    users = (db.query(func.count(UserAcademicPath.id))
             .filter(_same(UserAcademicPath.university_code, course.university_code),
                     _same(UserAcademicPath.department_code, course.department_code),
                     _same(UserAcademicPath.course_code, course.course_code))
             .scalar() or 0)
    done_at = course.setup_done_at
    return {
        'id': course.id,
        'university': course.university, 'university_code': course.university_code,
        'department': course.department, 'department_code': course.department_code,
        'course': course.course, 'course_code': course.course_code, 'degree_type': course.degree_type,
        'created_at': course.created_at.isoformat() if course.created_at else None,
        'setup_done_at': done_at.isoformat() if done_at else None,
        'users': users,
        'steps': steps,
        'complete': all(step['done'] for step in steps.values()),
    }


def needs_setup(data: dict) -> bool:
    """Resta «da completare» finché manca un passo e l'admin non ha scelto «Va bene così»."""
    return not data['complete'] and not data['setup_done_at']


def now() -> datetime:
    return datetime.now(timezone.utc)
