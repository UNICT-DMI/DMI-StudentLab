"""Admin → Catalogo → Domini email degli atenei.

Un dominio «studenti» (es. studium.unict.it) fa comparire nel profilo la verifica con codice via email;
un dominio «personale» (es. unict.it) serve a riconoscere il personale. Valgono anche i sottodomini.
"""
import logging
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from core.database import get_db
from core.security import get_admin_user
from models.academic_catalog_request import AcademicCatalogCourse
from models.user import User
from models.verification_message import AcademicEmailDomain
from services import student_verification as sv

router = APIRouter(prefix='/admin/email-domains', tags=['admin-email-domains'])
log = logging.getLogger(__name__)


class DomainIn(BaseModel):
    university_code: str = Field(min_length=2, max_length=50)
    university: str = Field(min_length=2, max_length=200)
    domain: str = Field(min_length=4, max_length=255)
    kind: Literal['students', 'staff'] = 'students'


def domain_data(row: AcademicEmailDomain) -> dict:
    return {'id': row.id, 'university_code': row.university_code, 'university': row.university,
            'domain': row.domain, 'kind': row.kind}


@router.get('')
def list_domains(db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    rows = db.query(AcademicEmailDomain).order_by(AcademicEmailDomain.university,
                                                  AcademicEmailDomain.domain).all()
    universities: dict[str, str] = {'UNICT': 'Università degli Studi di Catania'}
    for code, name in db.query(AcademicCatalogCourse.university_code, AcademicCatalogCourse.university).distinct():
        if code:
            universities.setdefault(code.strip().upper(), name)
    for row in rows:
        universities.setdefault(row.university_code.strip().upper(), row.university)
    return {'domains': [domain_data(r) for r in rows],
            'universities': [{'code': c, 'name': n} for c, n in sorted(universities.items(), key=lambda x: x[1])]}


@router.post('')
def add_domain(body: DomainIn, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    try:
        domain = sv.clean_domain(body.domain)
    except ValueError as error:
        raise HTTPException(422, str(error))
    if db.query(AcademicEmailDomain.id).filter(AcademicEmailDomain.domain == domain).first():
        raise HTTPException(409, 'Questo dominio c\'è già.')
    row = AcademicEmailDomain(university_code=body.university_code.strip().upper(),
                              university=body.university.strip(), domain=domain, kind=body.kind,
                              created_by=admin.id)
    db.add(row)
    db.commit()
    log.info('Domini email: %s (%s, %s) aggiunto da admin %s', domain, row.university_code, body.kind, admin.id)
    return domain_data(row)


@router.delete('/{domain_id}')
def remove_domain(domain_id: int, db: Session = Depends(get_db), admin: User = Depends(get_admin_user)):
    row = db.get(AcademicEmailDomain, domain_id)
    if row is None:
        raise HTTPException(404, 'Dominio non trovato.')
    db.delete(row)
    db.commit()
    log.info('Domini email: %s rimosso da admin %s', row.domain, admin.id)
    return {'removed': domain_id}
