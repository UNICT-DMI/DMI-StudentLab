"""Ruolo admin con permessi per area (Admin → Ruoli e permessi).

users.admin_permissions: aree concesse, separate da virgola (vuoto = nessuna); il creator non ne ha bisogno.
users.admin_previous_role: ruolo da ridare quando un admin viene revocato (vuoto: studente).
users.admin_permissions_by / _at: chi ha cambiato i permessi e quando.
Gli admin che esistono già partono senza aree: le concede il creator dal pannello.

Revision ID: slt15adminpermissions
Revises: slt14sceneopacity
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt15adminpermissions'
down_revision = 'slt14sceneopacity'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('users', sa.Column('admin_permissions', sa.Text(), nullable=True))
    op.add_column('users', sa.Column('admin_previous_role', sa.String(20), nullable=True))
    op.add_column('users', sa.Column('admin_permissions_by', sa.Integer(), nullable=True))
    op.add_column('users', sa.Column('admin_permissions_at', sa.DateTime(timezone=True), nullable=True))


def downgrade():
    for column in ('admin_permissions_at', 'admin_permissions_by', 'admin_previous_role', 'admin_permissions'):
        op.drop_column('users', column)
