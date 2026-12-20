"""Badge: data di sblocco di ogni livello (per il dettaglio in stile GitHub).

Revision ID: slt10badgedates
Revises: slt09challengesrequests
"""
import sqlalchemy as sa
from alembic import op

revision = 'slt10badgedates'
down_revision = 'slt09challengesrequests'
branch_labels = None
depends_on = None


def upgrade():
    # Un elenco di date ISO, una per livello sbloccato. Per i badge che esistono già si parte
    # dalla data dell'ultimo aggiornamento (meglio di niente; i livelli nuovi avranno la data esatta).
    op.add_column('game_badges', sa.Column('level_dates', sa.JSON(), nullable=True))
    op.execute("""
        UPDATE game_badges
        SET level_dates = to_json(array_fill(
            to_char(updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), ARRAY[level]))
        WHERE level > 0
    """)


def downgrade():
    op.drop_column('game_badges', 'level_dates')
