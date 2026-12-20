"""Cultura generale: le materie delle scuole superiori, aperte a tutti.

Aggiunge al catalogo: ateneo StudentLab (STUDENTLAB) → dipartimento Cultura generale (CULTURA) → corso Scuole
superiori (SUPERIORI) → le materie con domande (Storia, Geografia, Scienze, Letteratura, Filosofia, Arte, Cinema, Teatro, Musica) e la voce
«Cultura generale» per il libro intero nelle Dispense (non ha domande sue). Le domande sono in
BE/data/cultura/superiori/question/<materia>.json.
Le righe che ci sono già non si toccano; il downgrade toglie solo quelle che nessuno usa.

Revision ID: slt16culturagenerale
Revises: slt15adminpermissions
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt16culturagenerale'
down_revision = 'slt15adminpermissions'
branch_labels = None
depends_on = None

BASE = {'university': 'StudentLab', 'university_code': 'STUDENTLAB', 'department': 'Cultura generale',
        'department_code': 'CULTURA', 'course': 'Scuole superiori', 'course_code': 'SUPERIORI',
        'degree_type': 'Cultura generale', 'study_year': 1, 'cfu': 6, 'is_active': True}
SUBJECTS = [('CG-LIBRO', 'Cultura generale'), ('CG-STO', 'Storia'), ('CG-GEO', 'Geografia'), ('CG-SCI', 'Scienze'),
            ('CG-LET', 'Letteratura'), ('CG-FIL', 'Filosofia'), ('CG-ART', 'Arte'), ('CG-CIN', 'Cinema'),
            ('CG-TEA', 'Teatro'), ('CG-MUS', 'Musica')]


def upgrade():
    bind = op.get_bind()
    for code, name in SUBJECTS:
        found = bind.execute(sa.text(
            "SELECT id FROM subjects WHERE upper(university_code) = 'STUDENTLAB' AND upper(course_code) = 'SUPERIORI' "
            "AND lower(name) = lower(:name)"), {'name': name}).first()
        if found is None:
            bind.execute(sa.text(
                "INSERT INTO subjects (code, name, university, university_code, department, department_code, course, "
                "course_code, degree_type, study_year, cfu, is_active) VALUES (:code, :name, :university, "
                ":university_code, :department, :department_code, :course, :course_code, :degree_type, :study_year, "
                ":cfu, :is_active)"), {**BASE, 'code': code, 'name': name})


def downgrade():
    bind = op.get_bind()
    for code, name in SUBJECTS:
        row = bind.execute(sa.text(
            "SELECT id FROM subjects WHERE upper(university_code) = 'STUDENTLAB' AND upper(course_code) = 'SUPERIORI' "
            "AND code = :code"), {'code': code}).first()
        if row is None:
            continue
        used = bind.execute(sa.text("SELECT 1 FROM user_subjects WHERE subject_id = :id LIMIT 1"),
                            {'id': row[0]}).first()
        if used is None:
            bind.execute(sa.text("DELETE FROM subjects WHERE id = :id"), {'id': row[0]})
