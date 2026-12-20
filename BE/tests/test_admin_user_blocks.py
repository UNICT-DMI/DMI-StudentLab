"""Blocchi tra utenti visti dall'admin: dati restituiti all'app."""
from datetime import datetime, timezone
from types import SimpleNamespace

from routes.admin_user_blocks import block_data


def _user(uid, first, last, active=True):
    return SimpleNamespace(id=uid, first_name=first, last_name=last, email=f'{first.lower()}@example.org',
                           role='student', is_active=active)


def test_block_data_shows_who_when_and_why():
    row = SimpleNamespace(id=7, blocker_user_id=1, blocked_user_id=2, reason='  messaggi offensivi ',
                          created_at=datetime(2026, 12, 1, 10, 0, tzinfo=timezone.utc))
    data = block_data(row, {1: _user(1, 'Anna', 'Rossi'), 2: _user(2, 'Luca', 'Bianchi', active=False)})
    assert data['blocker']['name'] == 'Anna Rossi'
    assert data['blocked'] == {'id': 2, 'name': 'Luca Bianchi', 'email': 'luca@example.org',
                               'role': 'student', 'is_active': False}
    assert data['reason'] == 'messaggi offensivi'
    assert data['created_at'].startswith('2026-12-01T10:00')


def test_block_without_reason_or_deleted_user():
    row = SimpleNamespace(id=8, blocker_user_id=1, blocked_user_id=99, reason='   ', created_at=None)
    data = block_data(row, {1: _user(1, 'Anna', 'Rossi')})
    assert data['reason'] is None and data['blocked'] is None and data['created_at'] is None
