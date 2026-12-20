"""Avvisi: «In evidenza».

pinned_at in public_news (avvisi pubblicati su StudentLab) e dmi_external_notices (avvisi ufficiali presi
dai siti dell'ateneo). Vuoto = avviso normale; con una data = fissato in alto da un amministratore.
La sincronizzazione degli avvisi ufficiali non tocca questa colonna.

Revision ID: slt05newspinned
Revises: slt04userblockreason
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt05newspinned'
down_revision = 'slt04userblockreason'
branch_labels = None
depends_on = None

TABLES = ('public_news', 'dmi_external_notices')


def upgrade():
    for table in TABLES:
        op.add_column(table, sa.Column('pinned_at', sa.DateTime(timezone=True), nullable=True))
        op.create_index(f'ix_{table}_pinned_at', table, ['pinned_at'])


def downgrade():
    for table in TABLES:
        op.drop_index(f'ix_{table}_pinned_at', table_name=table)
        op.drop_column(table, 'pinned_at')
