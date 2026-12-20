"""Sfide con le modalità: proposta (config) e controproposta (reply_to_id).

Revision ID: slt19challengemodes
Revises: slt18teoriagiochi
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt19challengemodes'
down_revision = 'slt18teoriagiochi'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('game_challenges', sa.Column('config', sa.JSON(), nullable=True))
    op.add_column('game_challenges', sa.Column('reply_to_id', sa.Integer(), nullable=True))
    op.create_foreign_key('fk_game_challenges_reply_to', 'game_challenges', 'game_challenges',
                          ['reply_to_id'], ['id'], ondelete='SET NULL')


def downgrade():
    op.drop_constraint('fk_game_challenges_reply_to', 'game_challenges', type_='foreignkey')
    op.drop_column('game_challenges', 'reply_to_id')
    op.drop_column('game_challenges', 'config')
