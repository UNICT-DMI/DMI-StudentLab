"""File degli utenti su Google Drive al posto di Blob: tabella stored_files (nessuna tabella esistente cambia).

Revision ID: slt22storedfiles
Revises: slt21unitocodes
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt22storedfiles'
down_revision = 'slt21unitocodes'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'stored_files',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('key', sa.String(64), nullable=False),
        sa.Column('pathname', sa.Text(), nullable=False),
        sa.Column('kind', sa.String(32), nullable=False),
        sa.Column('owner_id', sa.Integer(), nullable=True),
        sa.Column('drive_file_id', sa.String(128), nullable=True),
        sa.Column('size', sa.BigInteger(), nullable=False, server_default='0'),
        sa.Column('sha256', sa.String(64), nullable=False),
        sa.Column('mime_type', sa.String(150), nullable=False),
        sa.Column('status', sa.String(16), nullable=False, server_default='pending'),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('stored_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('deleted_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('last_access_at', sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index('ix_stored_files_key', 'stored_files', ['key'], unique=True)
    op.create_index('ix_stored_files_owner_id', 'stored_files', ['owner_id'])
    op.create_index('ix_stored_files_drive_file_id', 'stored_files', ['drive_file_id'])
    op.create_index('ix_stored_files_status', 'stored_files', ['status'])


def downgrade():
    op.drop_table('stored_files')
