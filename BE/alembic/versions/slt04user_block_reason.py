"""Blocchi tra utenti: motivo facoltativo. Notifiche: valori mancanti nelle regole del database.

1. user_blocks.reason: motivo facoltativo scritto da chi blocca (lo vedono solo gli admin).
2. notifications: le regole CHECK accettavano solo un elenco fisso di valori, ma il codice usa anche
   - tipo di risorsa «academic_catalog_request» (corsi da associare: registrazione, correzione, associazione)
   - tipo di risorsa «personal_material», tipo «personal_storage_retention» e
     azione «personal_material_retention» (avvisi di scadenza dell'archivio personale).
   Quelle notifiche facevano fallire il salvataggio. Le regole vengono ricreate con tutti i valori di prima
   più quelli mancanti: le righe già presenti restano valide.

Revision ID: slt04userblockreason
Revises: slt03catalogsetup
"""
from alembic import op
import sqlalchemy as sa

revision = 'slt04userblockreason'
down_revision = 'slt03catalogsetup'
branch_labels = None
depends_on = None

TYPES = (
    'group_ownership_transfer', 'group_join_request', 'group_join_accepted', 'group_join_rejected',
    'group_deleted', 'group_report_update', 'profile_report_update', 'profile_error_update',
    'teacher_verification_update', 'teacher_assignment_update', 'academic_path_verification_update',
    'grade_verification_update', 'material_publication_request', 'material_publication_approved',
    'material_publication_rejected', 'quiz_assignment', 'teacher_material_request',
    'teacher_material_request_resolved', 'student_material_request', 'student_material_request_resolved',
    'student_material_request_cancelled', 'material_share', 'system',
)
RESOURCE_TYPES = (
    'user', 'group', 'group_join_request', 'group_ownership_transfer', 'teacher_assignment', 'academic_path',
    'subject', 'material', 'profile_report', 'profile_error_report', 'quiz_assignment',
    'teacher_material_request', 'student_material_request', 'material_share',
)
ACTION_TYPES = (
    'accept_reject_group_ownership', 'accept_reject_group_join', 'open_profile', 'open_group', 'open_material',
    'open_admin_review', 'quiz_assignment', 'teacher_material_request', 'student_material_request',
    'material_share',
)
NEW_TYPES = ('personal_storage_retention',)
NEW_RESOURCE_TYPES = ('academic_catalog_request', 'personal_material')
NEW_ACTION_TYPES = ('personal_material_retention',)


def _list(values) -> str:
    return ', '.join("'" + v + "'" for v in values)


def _constraints(types, resources, actions):
    bind = op.get_bind()
    names = {c['name'] for c in sa.inspect(bind).get_check_constraints('notifications')}
    for name in ('chk_notification_type', 'chk_notification_resource_type', 'chk_notification_action_type'):
        if name in names:
            op.drop_constraint(name, 'notifications', type_='check')
    op.create_check_constraint('chk_notification_type', 'notifications', f'type IN ({_list(types)})')
    op.create_check_constraint('chk_notification_resource_type', 'notifications',
                               f'resource_type IS NULL OR resource_type IN ({_list(resources)})')
    op.create_check_constraint('chk_notification_action_type', 'notifications',
                               f'action_type IS NULL OR action_type IN ({_list(actions)})')


def upgrade():
    columns = {c['name'] for c in sa.inspect(op.get_bind()).get_columns('user_blocks')}
    if 'reason' not in columns:
        op.add_column('user_blocks', sa.Column('reason', sa.String(300), nullable=True))
    _constraints(TYPES + NEW_TYPES, RESOURCE_TYPES + NEW_RESOURCE_TYPES, ACTION_TYPES + NEW_ACTION_TYPES)


def downgrade():
    # Le notifiche con i valori nuovi vanno tolte, altrimenti le regole vecchie non si possono ricreare.
    op.execute(f"DELETE FROM notifications WHERE type IN ({_list(NEW_TYPES)}) "
               f"OR resource_type IN ({_list(NEW_RESOURCE_TYPES)}) OR action_type IN ({_list(NEW_ACTION_TYPES)})")
    _constraints(TYPES, RESOURCE_TYPES, ACTION_TYPES)
    columns = {c['name'] for c in sa.inspect(op.get_bind()).get_columns('user_blocks')}
    if 'reason' in columns:
        op.drop_column('user_blocks', 'reason')
