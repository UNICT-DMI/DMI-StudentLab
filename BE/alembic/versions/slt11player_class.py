"""Classi: la classe raggiunta da ogni studente (per la classifica della propria classe).

Revision ID: slt11playerclass
Revises: slt10badgedates
"""
import sqlalchemy as sa
from alembic import op

revision = 'slt11playerclass'
down_revision = 'slt10badgedates'
branch_labels = None
depends_on = None


def upgrade():
    # 0 = Matricola. Si aggiorna da sola quando lo studente apre il punteggio o guadagna punti.
    op.add_column('game_player_settings',
                  sa.Column('rank_level', sa.Integer(), nullable=False, server_default='0'))


def downgrade():
    op.drop_column('game_player_settings', 'rank_level')
