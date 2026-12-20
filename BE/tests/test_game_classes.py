"""Classi: soglie, sfide vinte richieste, badge per le ultime due, niente salti."""
# (ora per le ultime due classi servono medaglie e titoli: services/game_medals.py)
from services import game_classes as gcl


def test_thresholds_and_wins():
    points = [c[3] for c in gcl.CLASSES]
    assert points == [0, 50_000, 150_000, 300_000, 320_000, 420_000, 570_000, 770_000, 1_020_000]
    assert [gcl.wins_for(p) for p in points] == [0, 5, 15, 30, 32, 42, 57, 77, 102]


def test_level_needs_points_and_wins():
    assert gcl.level_for(49_999, 100, {}) == 0
    assert gcl.level_for(60_000, 4, {}) == 0
    assert gcl.level_for(60_000, 5, {}) == 1
    assert gcl.level_for(310_000, 30, {}) == 3
    assert gcl.level_for(310_000, 14, {}) == 1


def test_last_classes_need_medals_and_titles():
    many = 10_000
    assert gcl.level_for(800_000, many, {}) == 6
    assert gcl.level_for(800_000, many, {'medals': 10, 'titles': 0}) == 6
    assert gcl.level_for(800_000, many, {'medals': 10, 'titles': 1}) == 7
    assert gcl.level_for(2_000_000, many, {'medals': 25, 'titles': 3}) == 8
    assert gcl.level_for(2_000_000, many, {'medals': 24, 'titles': 3}) == 7


def test_requirements_are_counts():
    assert {b['code']: b['count'] for b in gcl.class_info(8)['badges']} == {'medals': 25, 'titles': 3}
