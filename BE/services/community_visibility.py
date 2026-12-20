"""Chi compare agli altri utenti (Colleghi, ricerca persone, profilo).

Un solo punto per le regole, usato da get_available_users e get_available_user_by_id:
- account disattivati o con l'email da confermare non compaiono mai (filtri già presenti);
- eccezione per persona: 'visible' compare sempre, 'hidden' mai;
- altrimenti decide il ruolo: studenti sempre, docenti / tutor / creator / amministratori secondo
  Admin → Sicurezza → Visibilità nella community.
"""
from sqlalchemy import and_, or_

from models.app_config import AppConfig
from models.user import User

DEFAULT_RULES = {'teachers': True, 'tutors': True, 'creators': False, 'admins': False, 'staff_label': 'staff'}
STAFF_ROLES = ('creator', 'admin')
STAFF_LABEL = 'Staff StudentLab'
MODES = ('auto', 'visible', 'hidden')


def rules_from(config) -> dict:
    if config is None:
        return dict(DEFAULT_RULES)
    def value(name, default):
        current = getattr(config, name, None)
        return default if current is None else current
    label = value('community_staff_label', 'staff')
    return {
        'teachers': bool(value('community_show_teachers', True)),
        'tutors': bool(value('community_show_tutors', True)),
        'creators': bool(value('community_show_creators', False)),
        'admins': bool(value('community_show_admins', False)),
        'staff_label': label if label in ('staff', 'role') else 'staff',
    }


def load_rules(db) -> dict:
    try:
        return rules_from(db.query(AppConfig).filter(AppConfig.id == 1).first())
    except Exception:
        db.rollback()
        return dict(DEFAULT_RULES)


def visible_roles(rules: dict) -> list[str]:
    roles = ['student']
    if rules['teachers']:
        roles.append('teacher')
    if rules['creators']:
        roles.append('creator')
    if rules['admins']:
        roles.append('admin')
    return roles


def role_visible(role: str | None, tutor_status: str | None, rules: dict) -> bool:
    role = (role or '').strip().lower()
    if role not in visible_roles(rules):
        return False
    return rules['tutors'] or not (role == 'student' and tutor_status == 'verified')


def visibility_condition(db):
    """Condizione SQL da aggiungere alle query degli utenti visibili."""
    rules = load_rules(db)
    by_role = User.role.in_(visible_roles(rules))
    if not rules['tutors']:
        by_role = and_(by_role, or_(User.role != 'student', User.institutional_tutor_status != 'verified'))
    return or_(User.community_visibility == 'visible',
               and_(User.community_visibility != 'hidden', by_role))


def community_label(user, rules: dict) -> str | None:
    """Etichetta mostrata agli altri per creator e amministratori visibili («Staff StudentLab»)."""
    if (user.role or '').strip().lower() in STAFF_ROLES and rules['staff_label'] == 'staff':
        return STAFF_LABEL
    return None


def add_labels(db, users):
    rules = load_rules(db)
    for user in users:
        user.community_label = community_label(user, rules)
    return users


def status(user, rules: dict) -> dict:
    """Perché una persona è visibile o nascosta, per l'elenco dell'admin."""
    mode = getattr(user, 'community_visibility', None) or 'auto'
    role = (user.role or '').strip().lower()
    if not user.is_active:
        return {'visible': False, 'kind': 'account', 'why': 'Account disattivato'}
    if user.email_verified_at is None:
        return {'visible': False, 'kind': 'account', 'why': 'Email non verificata'}
    if mode == 'hidden':
        return {'visible': False, 'kind': 'manual', 'why': (user.community_visibility_note or '').strip()}
    if mode == 'visible':
        return {'visible': True, 'kind': 'manual', 'why': (user.community_visibility_note or '').strip()}
    if role_visible(role, user.institutional_tutor_status, rules):
        return {'visible': True, 'kind': 'rule', 'why': 'Visibile secondo le regole del ruolo'}
    names = {'teacher': 'dei docenti', 'creator': 'dei creator', 'admin': 'degli amministratori'}
    if role == 'student':
        why = 'Nascosto dalla regola dei tutor'
    elif role in names:
        why = f'Nascosto dalla regola {names[role]}'
    else:
        why = 'Ruolo non mostrato agli altri utenti'
    return {'visible': False, 'kind': 'rule', 'why': why}
