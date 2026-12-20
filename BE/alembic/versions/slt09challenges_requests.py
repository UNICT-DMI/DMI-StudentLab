"""Sfide con avversario offline (promemoria) e Richieste tra utenti (Contatta con risposta).

- game_challenges.reminders_sent: quanti promemoria ha già ricevuto l'avversario (a 24 h e a 2 h).
- contact_threads / contact_messages: la richiesta di «Contatta» diventa una conversazione;
  chi la riceve risponde nell'app, l'altro vede la risposta nell'app e per email.
Si aggiungono solo tabelle e una colonna: nessun dato esistente viene cancellato o cambiato.

Revision ID: slt09challengesrequests
Revises: slt08gamification
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt09challengesrequests'
down_revision = 'slt08gamification'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('game_challenges', sa.Column('reminders_sent', sa.Integer(), nullable=False, server_default='0'))
    op.create_table(
        'contact_threads',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('sender_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('recipient_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('request_type', sa.String(30), nullable=False),
        sa.Column('subject_id', sa.Integer(), nullable=True),
        sa.Column('subject', sa.String(200), nullable=False),
        sa.Column('status', sa.String(10), nullable=False, server_default='open'),
        sa.Column('sender_unread', sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column('recipient_unread', sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('last_message_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.CheckConstraint("status IN ('open', 'answered', 'closed')", name='chk_contact_thread_status'),
    )
    op.create_index('ix_contact_threads_id', 'contact_threads', ['id'])
    op.create_index('ix_contact_threads_sender_id', 'contact_threads', ['sender_id'])
    op.create_index('ix_contact_threads_recipient_id', 'contact_threads', ['recipient_id'])
    op.create_table(
        'contact_messages',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('thread_id', sa.Integer(), sa.ForeignKey('contact_threads.id', ondelete='CASCADE'), nullable=False),
        sa.Column('author_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='SET NULL'), nullable=True),
        sa.Column('body', sa.Text(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_contact_messages_id', 'contact_messages', ['id'])
    op.create_index('ix_contact_messages_thread_id', 'contact_messages', ['thread_id'])


def downgrade():
    op.drop_table('contact_messages')
    op.drop_table('contact_threads')
    op.drop_column('game_challenges', 'reminders_sent')
