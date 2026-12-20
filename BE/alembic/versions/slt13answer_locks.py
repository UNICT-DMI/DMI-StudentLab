"""Risposte bloccate: la prima risposta a ogni domanda vale (per tentativo o sessione ospite).

Revision ID: slt13answerlocks
Revises: slt12medals
"""
import sqlalchemy as sa
from alembic import op

revision = 'slt13answerlocks'
down_revision = 'slt12medals'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'quiz_answer_locks',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('scope', sa.String(80), nullable=False),
        sa.Column('question_id', sa.String(160), nullable=False),
        sa.Column('selected_option_id', sa.String(100)),
        sa.Column('response_time_seconds', sa.Integer()),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.UniqueConstraint('scope', 'question_id', name='uq_quiz_answer_lock'),
    )
    op.create_index('ix_quiz_answer_locks_scope', 'quiz_answer_locks', ['scope'])
    op.create_index('ix_quiz_answer_locks_created_at', 'quiz_answer_locks', ['created_at'])


def downgrade():
    op.drop_table('quiz_answer_locks')
