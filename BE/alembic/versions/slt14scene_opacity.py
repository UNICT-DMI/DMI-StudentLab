"""Opacità della scena sullo sfondo dell'app (Admin → Sfondo dell'app).

app_config.scene_opacity_light / scene_opacity_dark: percentuali intere (0–60).
Valori di partenza: 15% nei temi chiari, 3% in quelli scuri.

Revision ID: slt14sceneopacity
Revises: slt13answerlocks
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt14sceneopacity'
down_revision = 'slt13answerlocks'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('app_config', sa.Column('scene_opacity_light', sa.Integer(), nullable=False, server_default='15'))
    op.add_column('app_config', sa.Column('scene_opacity_dark', sa.Integer(), nullable=False, server_default='3'))


def downgrade():
    op.drop_column('app_config', 'scene_opacity_dark')
    op.drop_column('app_config', 'scene_opacity_light')
