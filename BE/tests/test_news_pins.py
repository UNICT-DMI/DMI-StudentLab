"""Avvisi in evidenza: ordine e valori salvati."""
from datetime import datetime, timezone
from types import SimpleNamespace

from routes.news_pins import apply_pin, pinned_first


def _row(i, pinned=None):
    return SimpleNamespace(id=i, pinned_at=pinned)


def test_pinned_first_keeps_order_of_the_others():
    old = datetime(2026, 11, 1, tzinfo=timezone.utc)
    new = datetime(2026, 11, 20, tzinfo=timezone.utc)
    rows = [_row(1), _row(2, old), _row(3), _row(4, new), _row(5)]
    assert [r.id for r in pinned_first(rows)] == [4, 2, 1, 3, 5]


def test_rows_without_column_are_not_pinned():
    rows = [SimpleNamespace(id=1), SimpleNamespace(id=2)]
    assert [r.id for r in pinned_first(rows)] == [1, 2]


def test_apply_pin_sets_and_clears():
    row = _row(9)
    now = datetime(2026, 12, 1, 9, 0, tzinfo=timezone.utc)
    assert apply_pin(row, True, now) == {'id': 9, 'pinned_at': '2026-12-01T09:00:00+00:00'}
    assert apply_pin(row, False) == {'id': 9, 'pinned_at': None} and row.pinned_at is None
