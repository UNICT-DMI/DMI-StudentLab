"""Visibilità nella community: regole per ruolo, eccezioni e motivi mostrati all'admin."""
from datetime import datetime, timezone
from types import SimpleNamespace

from routes.admin_community_visibility import counts, person_data
from services.community_visibility import DEFAULT_RULES, community_label, role_visible, rules_from, status


def _user(uid=1, role='student', mode='auto', note=None, active=True, verified=True, tutor='none'):
    return SimpleNamespace(id=uid, first_name='Anna', last_name='Rossi', email='anna@example.org', role=role,
                           course='L-31', is_active=active, institutional_tutor_status=tutor,
                           email_verified_at=datetime(2026, 1, 1, tzinfo=timezone.utc) if verified else None,
                           community_visibility=mode, community_visibility_note=note,
                           community_visibility_by=9 if mode != 'auto' else None,
                           community_visibility_at=datetime(2026, 11, 28, tzinfo=timezone.utc) if mode != 'auto' else None)


def test_default_rules_match_today():
    rules = rules_from(None)
    assert rules == DEFAULT_RULES
    assert role_visible('student', 'none', rules) and role_visible('teacher', 'none', rules)
    assert not role_visible('creator', 'none', rules) and not role_visible('admin', 'none', rules)


def test_rules_from_config_and_tutor_rule():
    config = SimpleNamespace(community_show_teachers=False, community_show_tutors=False,
                             community_show_creators=True, community_show_admins=None, community_staff_label='x')
    rules = rules_from(config)
    assert rules == {'teachers': False, 'tutors': False, 'creators': True, 'admins': False, 'staff_label': 'staff'}
    assert not role_visible('student', 'verified', rules) and role_visible('student', 'none', rules)
    assert role_visible('creator', 'none', rules) and not role_visible('teacher', 'none', rules)


def test_status_reasons():
    rules = dict(DEFAULT_RULES)
    assert status(_user(role='creator'), rules) == {'visible': False, 'kind': 'rule',
                                                    'why': 'Nascosto dalla regola dei creator'}
    assert status(_user(mode='hidden', note=' ha chiesto ', ), rules)['why'] == 'ha chiesto'
    assert status(_user(role='admin', mode='visible', note='referente'), rules)['visible'] is True
    assert status(_user(active=False, mode='visible'), rules)['why'] == 'Account disattivato'
    assert status(_user(verified=False), rules)['kind'] == 'account'


def test_person_data_and_counts():
    rules = dict(DEFAULT_RULES)
    people = [person_data(_user(1, role='creator'), rules, {}),
              person_data(_user(2, mode='hidden', note='privacy'), rules, {9: 'Franz Amoroso'}),
              person_data(_user(3, role='admin', mode='visible', note='supporto'), rules, {9: 'Franz Amoroso'}),
              person_data(_user(4), rules, {})]
    assert people[1]['changed_by'] == 'Franz Amoroso' and people[1]['changed_at'].startswith('2026-11-28')
    assert people[0]['changed_by'] is None
    assert counts(people) == {'hidden': 2, 'rule': 1, 'manual': 1, 'account': 0, 'exceptions': 2, 'all': 4}


def test_staff_label():
    rules = dict(DEFAULT_RULES)
    assert community_label(_user(role='creator'), rules) == 'Staff StudentLab'
    assert community_label(_user(role='teacher'), rules) is None
    assert community_label(_user(role='admin'), dict(rules, staff_label='role')) is None
