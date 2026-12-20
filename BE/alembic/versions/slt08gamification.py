"""Punteggio, sfide e badge: tutte le tabelle, anche quelle delle sfide che si attivano più avanti.

- subjects.cfu: peso della materia (CFU ÷ 6; vuoto = ×1).
- game_scores: ogni assegnazione di punti con il dettaglio (corrette, peso, bonus velocità, vittoria, ×2).
- game_question_awards: una domanda dà punti una sola volta al giorno per persona.
- game_challenges: sfide (avversario offline o in diretta). Per ora non usate dall'app.
- game_badges: badge stile GitHub (amicizia per coppia di giocatori, vittorie, corrette, giorni di fila).
- game_player_settings: «Non ricevere sfide».
Si aggiungono solo tabelle e una colonna: nessun dato esistente viene cancellato o cambiato.

Revision ID: slt08gamification
Revises: slt07verificationrequests
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt08gamification'
down_revision = 'slt07verificationrequests'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('subjects', sa.Column('cfu', sa.Integer(), nullable=True))
    op.create_table(
        'game_challenges',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('mode', sa.String(10), nullable=False),
        sa.Column('challenger_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('opponent_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('subjects', sa.JSON(), nullable=False),
        sa.Column('weight', sa.Float(), nullable=False, server_default='1'),
        sa.Column('question_ids', sa.JSON(), nullable=False),
        sa.Column('question_count', sa.Integer(), nullable=False),
        sa.Column('seconds_per_question', sa.Integer(), nullable=False, server_default='30'),
        sa.Column('status', sa.String(20), nullable=False, server_default='pending'),
        sa.Column('challenger_attempt_id', sa.Integer(), sa.ForeignKey('quiz_attempts.id', ondelete='SET NULL')),
        sa.Column('opponent_attempt_id', sa.Integer(), sa.ForeignKey('quiz_attempts.id', ondelete='SET NULL')),
        sa.Column('winner_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='SET NULL')),
        sa.Column('expires_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('reminded_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("mode IN ('async', 'live')", name='chk_game_challenge_mode'),
        sa.CheckConstraint("status IN ('pending', 'playing', 'declined', 'expired', 'completed', 'cancelled')",
                           name='chk_game_challenge_status'),
        sa.CheckConstraint('challenger_id <> opponent_id', name='chk_game_challenge_players'),
    )
    op.create_index('ix_game_challenges_id', 'game_challenges', ['id'])
    op.create_index('ix_game_challenges_challenger_id', 'game_challenges', ['challenger_id'])
    op.create_index('ix_game_challenges_opponent_id', 'game_challenges', ['opponent_id'])
    op.create_index('ix_game_challenges_status', 'game_challenges', ['status'])
    op.create_table(
        'game_scores',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('source', sa.String(20), nullable=False),
        sa.Column('attempt_id', sa.Integer(), sa.ForeignKey('quiz_attempts.id', ondelete='SET NULL'), nullable=True),
        sa.Column('challenge_id', sa.Integer(), sa.ForeignKey('game_challenges.id', ondelete='SET NULL'),
                  nullable=True),
        sa.Column('subject', sa.String(255), nullable=True),
        sa.Column('cfu', sa.Integer(), nullable=True),
        sa.Column('weight', sa.Float(), nullable=False, server_default='1'),
        sa.Column('correct', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('scored_questions', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('base_points', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('speed_bonus', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('win_bonus', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('multiplier', sa.Integer(), nullable=False, server_default='1'),
        sa.Column('total', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.CheckConstraint("source IN ('practice', 'challenge', 'challenge_penalty')", name='chk_game_score_source'),
        sa.UniqueConstraint('user_id', 'attempt_id', 'source', name='uq_game_score_attempt'),
    )
    op.create_index('ix_game_scores_id', 'game_scores', ['id'])
    op.create_index('ix_game_scores_user_id', 'game_scores', ['user_id'])
    op.create_index('ix_game_scores_created_at', 'game_scores', ['created_at'])
    op.create_table(
        'game_question_awards',
        sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), primary_key=True),
        sa.Column('question_key', sa.String(400), primary_key=True),
        sa.Column('day', sa.Date(), primary_key=True),
    )
    op.create_table(
        'game_badges',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('code', sa.String(30), nullable=False),
        sa.Column('partner_user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=True),
        sa.Column('count', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('level', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('first_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.UniqueConstraint('user_id', 'code', 'partner_user_id', name='uq_game_badge'),
    )
    op.create_index('ix_game_badges_id', 'game_badges', ['id'])
    op.create_index('ix_game_badges_user_id', 'game_badges', ['user_id'])
    op.create_table(
        'game_player_settings',
        sa.Column('user_id', sa.Integer(), sa.ForeignKey('users.id', ondelete='CASCADE'), primary_key=True),
        sa.Column('accept_challenges', sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )


def downgrade():
    op.drop_table('game_player_settings')
    op.drop_table('game_badges')
    op.drop_table('game_question_awards')
    op.drop_table('game_scores')
    op.drop_table('game_challenges')
    op.drop_column('subjects', 'cfu')
