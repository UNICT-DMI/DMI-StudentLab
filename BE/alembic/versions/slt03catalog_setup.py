"""Corsi aggiunti al catalogo: data in cui l'admin ha scelto «Va bene così» per i passi facoltativi.

Revision ID: slt03catalogsetup
Revises: slt02userengagement
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt03catalogsetup'
down_revision = 'slt02userengagement'
branch_labels = None
depends_on = None


def upgrade():
    columns = {c['name'] for c in sa.inspect(op.get_bind()).get_columns('academic_catalog_courses')}
    if 'setup_done_at' not in columns:
        op.add_column('academic_catalog_courses',
                      sa.Column('setup_done_at', sa.DateTime(timezone=True), nullable=True))


def downgrade():
    columns = {c['name'] for c in sa.inspect(op.get_bind()).get_columns('academic_catalog_courses')}
    if 'setup_done_at' in columns:
        op.drop_column('academic_catalog_courses', 'setup_done_at')
