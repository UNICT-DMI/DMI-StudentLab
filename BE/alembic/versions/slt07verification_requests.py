"""Verifica studenti: richieste d'informazioni, risposte con allegati, registro modifiche account,
verifica con l'email dell'ateneo (domini per ateneo, codici, dominio confermato sull'utente).
Dati: si aggiungono solo tabelle e colonne, nessun dato esistente viene cancellato o cambiato.

Revision ID: slt07verificationrequests
Revises: slt06communityvisibility
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt07verificationrequests'
down_revision = 'slt06communityvisibility'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'verification_messages',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('author_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
        sa.Column('kind', sa.String(20), nullable=False),
        sa.Column('body', sa.Text(), nullable=True),
        sa.Column('requested_items', sa.Text(), nullable=True),
        sa.Column('answers', sa.Text(), nullable=True),
        sa.Column('due_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.CheckConstraint("kind IN ('request', 'reply', 'decision', 'system')", name='chk_verification_message_kind'),
    )
    op.create_index('ix_verification_messages_id', 'verification_messages', ['id'])
    op.create_index('ix_verification_messages_user_id', 'verification_messages', ['user_id'])
    op.create_table(
        'verification_attachments',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('message_id', sa.Integer(), sa.ForeignKey('verification_messages.id', ondelete='CASCADE'),
                  nullable=False),
        sa.Column('stored_name', sa.String(300), nullable=False),
        sa.Column('original_name', sa.String(200), nullable=False),
        sa.Column('content_type', sa.String(80), nullable=False),
        sa.Column('size', sa.Integer(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('deleted_at', sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index('ix_verification_attachments_id', 'verification_attachments', ['id'])
    op.create_index('ix_verification_attachments_message_id', 'verification_attachments', ['message_id'])
    op.create_table(
        'admin_account_changes',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('admin_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
        sa.Column('field', sa.String(40), nullable=False),
        sa.Column('old_value', sa.Text(), nullable=True),
        sa.Column('new_value', sa.Text(), nullable=True),
        sa.Column('reason', sa.String(300), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_admin_account_changes_id', 'admin_account_changes', ['id'])
    op.create_index('ix_admin_account_changes_user_id', 'admin_account_changes', ['user_id'])

    domains = op.create_table(
        'academic_email_domains',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('university_code', sa.String(50), nullable=False),
        sa.Column('university', sa.String(200), nullable=False),
        sa.Column('domain', sa.String(255), nullable=False, unique=True),
        sa.Column('kind', sa.String(10), nullable=False, server_default='students'),
        sa.Column('created_by', sa.Integer(), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.CheckConstraint("kind IN ('students', 'staff')", name='chk_academic_email_domain_kind'),
    )
    op.create_index('ix_academic_email_domains_id', 'academic_email_domains', ['id'])
    op.create_index('ix_academic_email_domains_university_code', 'academic_email_domains', ['university_code'])
    op.bulk_insert(domains, [
        {'university_code': 'UNICT', 'university': 'Università degli Studi di Catania',
         'domain': 'studium.unict.it', 'kind': 'students'},
        {'university_code': 'UNICT', 'university': 'Università degli Studi di Catania',
         'domain': 'unict.it', 'kind': 'staff'},
    ])
    op.create_table(
        'institutional_email_codes',
        sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), primary_key=True),
        sa.Column('email_hash', sa.String(64), nullable=False),
        sa.Column('domain', sa.String(255), nullable=False),
        sa.Column('code_hash', sa.String(64), nullable=False),
        sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('attempts', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('sends', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('window_started_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('last_sent_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.add_column('users', sa.Column('institutional_email_domain', sa.String(255), nullable=True))
    op.add_column('users', sa.Column('institutional_email_verified_at', sa.DateTime(timezone=True), nullable=True))
    op.add_column('users', sa.Column('institutional_email_hash', sa.String(64), nullable=True))
    op.create_index('ix_users_institutional_email_hash', 'users', ['institutional_email_hash'])


def downgrade():
    op.drop_index('ix_users_institutional_email_hash', table_name='users')
    for column in ('institutional_email_hash', 'institutional_email_verified_at', 'institutional_email_domain'):
        op.drop_column('users', column)
    op.drop_table('institutional_email_codes')
    op.drop_table('academic_email_domains')
    op.drop_table('admin_account_changes')
    op.drop_table('verification_attachments')
    op.drop_table('verification_messages')
