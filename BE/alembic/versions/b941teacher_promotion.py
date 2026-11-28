"""Richieste di promozione a docente. Solo una tabella nuova.

Revision ID: b941teacherpromo
Revises: slt01blob_transfers
"""
from alembic import op
import sqlalchemy as sa

revision = 'b941teacherpromo'
down_revision = 'slt01blob_transfers'
branch_labels = None
depends_on = None


def upgrade():
    tables = set(sa.inspect(op.get_bind()).get_table_names())
    if 'teacher_promotion_requests' in tables:
        return
    op.create_table(
        'teacher_promotion_requests',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('status', sa.String(20), nullable=False, server_default='pending'),
        sa.Column('institutional_email', sa.String(255), nullable=True),
        sa.Column('note', sa.Text(), nullable=True),
        sa.Column('subjects_json', sa.Text(), nullable=False, server_default='[]'),
        sa.Column('decided_by', sa.Integer(), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
        sa.Column('decided_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('decision_note', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_teacher_promotion_requests_id', 'teacher_promotion_requests', ['id'])
    op.create_index('ix_teacher_promotion_requests_user_id', 'teacher_promotion_requests', ['user_id'])
    op.create_index('ix_teacher_promotion_requests_status', 'teacher_promotion_requests', ['status'])
    op.create_index('ix_teacher_promotion_requests_user_status', 'teacher_promotion_requests', ['user_id', 'status'])


def downgrade():
    op.drop_table('teacher_promotion_requests')
