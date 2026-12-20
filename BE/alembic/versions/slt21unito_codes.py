"""UniTO: sigle come gli altri percorsi (dipartimento MANAGEMENT → FAMF, corso 1104M21 → LM-77).

Il quiz cerca le domande in data/<dipartimento>/<corso>/question/ con i codici del database:
dopo questa migrazione la cartella è data/famf/lm-77/. Cambia il valore in ogni colonna
department / department_code / course / course_code di ogni tabella, mantenendo
maiuscole o minuscole come erano. I vecchi codici sono usati solo da UniTO.

Revision ID: slt21unitocodes
Revises: slt20guestchallenges
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt21unitocodes'
down_revision = 'slt20guestchallenges'
branch_labels = None
depends_on = None

COLUMNS = {'department', 'department_code', 'course', 'course_code'}
CHANGES = [('department', 'MANAGEMENT', 'FAMF'), ('course', '1104M21', 'LM-77')]


def _rename(pairs):
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    for table in inspector.get_table_names():
        for column in inspector.get_columns(table):
            name = column['name']
            if name not in COLUMNS or not isinstance(column['type'], sa.String):
                continue
            for kind, old, new in pairs:
                if not name.startswith(kind):
                    continue
                for before, after in ((old, new), (old.lower(), new.lower())):
                    bind.execute(sa.text(f'UPDATE "{table}" SET "{name}" = :after WHERE "{name}" = :before'),
                                 {'before': before, 'after': after})


def upgrade():
    _rename(CHANGES)


def downgrade():
    """LM-77 esiste anche in altri atenei: il corso torna 1104M21 solo dove il dipartimento è FAMF."""
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    for table in inspector.get_table_names():
        names = {c['name'] for c in inspector.get_columns(table)}
        for dep, course in (('department_code', 'course_code'), ('department', 'course')):
            if dep in names and course in names:
                for d, before, after in (('FAMF', 'LM-77', '1104M21'), ('famf', 'lm-77', '1104m21')):
                    bind.execute(sa.text(f'UPDATE "{table}" SET "{course}" = :after '
                                         f'WHERE "{course}" = :before AND "{dep}" = :d'),
                                 {'before': before, 'after': after, 'd': d})
    _rename([('department', 'FAMF', 'MANAGEMENT')])
