"""Badge: la data di ogni livello sbloccato."""
from types import SimpleNamespace

from services import game_scoring as gs


def test_record_levels_adds_one_date_per_new_level():
    badge = SimpleNamespace(level_dates=None)
    gs._record_levels(badge, 2)
    assert len(badge.level_dates) == 2
    first = list(badge.level_dates)
    gs._record_levels(badge, 3)
    assert badge.level_dates[:2] == first and len(badge.level_dates) == 3
    gs._record_levels(badge, 3)
    assert len(badge.level_dates) == 3
