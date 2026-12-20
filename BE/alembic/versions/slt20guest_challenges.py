"""Sfide degli ospiti: tabella game_guest_challenges (nessuna tabella esistente cambia).

Revision ID: slt20guestchallenges
Revises: slt19challengemodes
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt20guestchallenges'
down_revision = 'slt19challengemodes'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'game_guest_challenges',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('nickname', sa.String(24), nullable=False),
        sa.Column('token_hash', sa.String(64), nullable=False, unique=True),
        sa.Column('ip_hash', sa.String(40), nullable=False),
        sa.Column('opponent_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('config', sa.JSON(), nullable=False),
        sa.Column('questions_snapshot', sa.JSON(), nullable=False),
        sa.Column('guest_answers', sa.JSON(), nullable=True),
        sa.Column('guest_correct', sa.Integer(), nullable=True),
        sa.Column('guest_elapsed_seconds', sa.Integer(), nullable=True),
        sa.Column('guest_completed_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('status', sa.String(20), nullable=False, server_default='playing'),
        sa.Column('opponent_attempt_id', sa.Integer(), sa.ForeignKey('quiz_attempts.id', ondelete='SET NULL'),
                  nullable=True),
        sa.Column('opponent_correct', sa.Integer(), nullable=True),
        sa.Column('opponent_elapsed_seconds', sa.Integer(), nullable=True),
        sa.Column('winner', sa.String(10), nullable=True),
        sa.Column('weight', sa.Float(), nullable=False, server_default='1'),
        sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index('ix_game_guest_challenges_id', 'game_guest_challenges', ['id'])
    op.create_index('ix_game_guest_challenges_ip_hash', 'game_guest_challenges', ['ip_hash'])
    op.create_index('ix_game_guest_challenges_opponent_id', 'game_guest_challenges', ['opponent_id'])
    op.create_index('ix_game_guest_challenges_status', 'game_guest_challenges', ['status'])
    op.create_index('ix_game_guest_challenges_created_at', 'game_guest_challenges', ['created_at'])


def downgrade():
    op.drop_table('game_guest_challenges')
