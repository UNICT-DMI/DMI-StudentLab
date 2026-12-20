"""Visibilità nella community (Admin → Sicurezza).

1. users: eccezione per persona
   - community_visibility: 'auto' (segue le regole del ruolo), 'visible' (sempre visibile), 'hidden' (sempre nascosto)
   - community_visibility_note / _by / _at: motivo, amministratore e data della scelta
2. app_config: regole per ruolo (docenti, tutor, creator, amministratori) e come compare lo staff visibile.
   Valori di partenza = comportamento di oggi: docenti e tutor visibili, creator e amministratori nascosti.

Revision ID: slt06communityvisibility
Revises: slt05newspinned
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt06communityvisibility'
down_revision = 'slt05newspinned'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('users', sa.Column('community_visibility', sa.String(10), nullable=False, server_default='auto'))
    op.add_column('users', sa.Column('community_visibility_note', sa.String(300), nullable=True))
    op.add_column('users', sa.Column('community_visibility_by', sa.Integer(), nullable=True))
    op.add_column('users', sa.Column('community_visibility_at', sa.DateTime(timezone=True), nullable=True))
    op.create_check_constraint('chk_users_community_visibility', 'users',
                               "community_visibility IN ('auto', 'visible', 'hidden')")
    op.create_index('ix_users_community_visibility', 'users', ['community_visibility'])
    op.add_column('app_config', sa.Column('community_show_teachers', sa.Boolean(), nullable=False, server_default=sa.true()))
    op.add_column('app_config', sa.Column('community_show_tutors', sa.Boolean(), nullable=False, server_default=sa.true()))
    op.add_column('app_config', sa.Column('community_show_creators', sa.Boolean(), nullable=False, server_default=sa.false()))
    op.add_column('app_config', sa.Column('community_show_admins', sa.Boolean(), nullable=False, server_default=sa.false()))
    op.add_column('app_config', sa.Column('community_staff_label', sa.String(10), nullable=False, server_default='staff'))


def downgrade():
    for column in ('community_staff_label', 'community_show_admins', 'community_show_creators',
                   'community_show_tutors', 'community_show_teachers'):
        op.drop_column('app_config', column)
    op.drop_index('ix_users_community_visibility', table_name='users')
    op.drop_constraint('chk_users_community_visibility', 'users', type_='check')
    for column in ('community_visibility_at', 'community_visibility_by', 'community_visibility_note',
                   'community_visibility'):
        op.drop_column('users', column)
