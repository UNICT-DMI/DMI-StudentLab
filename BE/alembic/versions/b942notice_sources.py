"""Fonti degli avvisi come dati (prima scritte nel codice). Tabella nuova con le fonti di oggi.

Revision ID: b942noticesources
Revises: b941teacherpromo
"""
from alembic import op
import sqlalchemy as sa

revision = 'b942noticesources'
down_revision = 'b941teacherpromo'
branch_labels = None
depends_on = None

UNICT = 'Università di Catania'
DMI = ('DMI', 'Dipartimento di Matematica e Informatica')
DSBGA = ('DSBGA', 'Dipartimento di Scienze Biologiche, Geologiche e Ambientali')
COURSES = [
    (DMI, 'L-31', 'Informatica L-31', 'https://web.dmi.unict.it/corsi/l-31'),
    (DMI, 'L-35', 'Matematica L-35', 'https://web.dmi.unict.it/corsi/l-35'),
    (DMI, 'LM-40', 'Matematica magistrale (LM-40)', 'https://web.dmi.unict.it/corsi/lm-40'),
    (DMI, 'LM-18', 'Informatica magistrale (LM-18)', 'https://web.dmi.unict.it/corsi/lm-18'),
    (DSBGA, 'L-13', 'Scienze Biologiche L-13', 'https://www.dsbga.unict.it/corsi/l-13'),
]


def upgrade():
    tables = set(sa.inspect(op.get_bind()).get_table_names())
    if 'notice_sources' in tables:
        return
    table = op.create_table(
        'notice_sources',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('kind', sa.String(16), nullable=False),
        sa.Column('university', sa.String(255), nullable=False, server_default=UNICT),
        sa.Column('department', sa.String(64), nullable=True),
        sa.Column('department_name', sa.String(255), nullable=True),
        sa.Column('course', sa.String(32), nullable=True),
        sa.Column('course_name', sa.String(255), nullable=True),
        sa.Column('listing_url', sa.Text(), nullable=False, unique=True),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column('created_by', sa.Integer(), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_notice_sources_id', 'notice_sources', ['id'])
    op.create_index('ix_notice_sources_is_active', 'notice_sources', ['is_active'])
    rows = [dict(kind='ateneo', university=UNICT, department=None, department_name=None,
                 course=None, course_name=None, listing_url='https://www.unict.it/it/news', is_active=True)]
    for (dept, dept_name), course, course_name, base in COURSES:
        for kind, suffix in (('corso', 'avvisi'), ('docente', 'avvisi-docente')):
            rows.append(dict(kind=kind, university=UNICT, department=dept, department_name=dept_name,
                             course=course, course_name=course_name, listing_url=f'{base}/{suffix}', is_active=True))
    op.bulk_insert(table, rows)


def downgrade():
    op.drop_table('notice_sources')
