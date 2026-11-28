"""Continuità di accesso e punteggio: tre tabelle nuove.

Revision ID: slt02userengagement
Revises: b942noticesources
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt02userengagement'
down_revision = 'b942noticesources'
branch_labels = None
depends_on = None


def upgrade():
    tables = set(sa.inspect(op.get_bind()).get_table_names())
    if 'user_activity_days' not in tables:
        op.create_table(
            'user_activity_days',
            sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), primary_key=True),
            sa.Column('day', sa.Date(), primary_key=True),
            sa.Column('first_seen_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        )
        op.create_index('ix_user_activity_days_day', 'user_activity_days', ['day'])
    if 'user_engagement' not in tables:
        op.create_table(
            'user_engagement',
            sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), primary_key=True),
            sa.Column('current_streak', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('longest_streak', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('longest_streak_end', sa.Date(), nullable=True),
            sa.Column('first_active_day', sa.Date(), nullable=True),
            sa.Column('last_active_day', sa.Date(), nullable=True),
            sa.Column('active_days', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('points', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        )
        op.create_index('ix_user_engagement_longest_streak', 'user_engagement', ['longest_streak'])
        op.create_index('ix_user_engagement_last_active_day', 'user_engagement', ['last_active_day'])
        op.create_index('ix_user_engagement_points', 'user_engagement', ['points'])
    if 'user_point_events' not in tables:
        op.create_table(
            'user_point_events',
            sa.Column('id', sa.Integer(), primary_key=True),
            sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
            sa.Column('kind', sa.String(40), nullable=False),
            sa.Column('points', sa.Integer(), nullable=False),
            sa.Column('day', sa.Date(), nullable=True),
            sa.Column('note', sa.String(200), nullable=True),
            sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        )
        op.create_index('ix_user_point_events_id', 'user_point_events', ['id'])
        op.create_index('ix_user_point_events_user_id', 'user_point_events', ['user_id'])
        op.create_index('ix_user_point_events_kind', 'user_point_events', ['kind'])
        op.create_index('ix_user_point_events_created_at', 'user_point_events', ['created_at'])


def downgrade():
    op.drop_table('user_point_events')
    op.drop_table('user_engagement')
    op.drop_table('user_activity_days')
