"""Punteggio: peso CFU, bonus velocità, livelli dei badge."""
from services import game_scoring as gs


def test_weight_from_cfu():
    assert gs.weight_for(None) == 1.0 and gs.weight_for(0) == 1.0
    assert gs.weight_for(6) == 1.0 and gs.weight_for(9) == 1.5 and gs.weight_for(12) == 2.0
    assert gs.weight_for(1) == 0.5 and gs.weight_for(60) == 3.0


def test_speed_fraction():
    assert gs.speed_fraction(None, 30) == 0.0
    assert gs.speed_fraction(5, 30) == 1.0 and gs.speed_fraction(10, 30) == 1.0
    assert gs.speed_fraction(30, 30) == 0.0 and gs.speed_fraction(45, 30) == 0.0
    assert gs.speed_fraction(20, 30) == 0.5


def test_points():
    assert gs.points_for(8, 1.5, 1.0) == (120, 60)
    assert gs.points_for(8, 1.5, 0.0) == (120, 0)
    assert gs.points_for(0, 2.0, 1.0) == (0, 0)
    assert gs.points_for(3, 1.0, 0.5) == (30, 8)


def test_levels():
    assert [gs.level_for(n) for n in (0, 1, 4, 5, 25, 100, 400)] == [0, 1, 1, 2, 3, 4, 4]


def test_cfu_from_data(tmp_path):
    from routes.game import cfu_from_data
    (tmp_path / 'a').mkdir()
    (tmp_path / 'a' / 'x.json').write_text('{"subjects":[{"code":"123","offerings":[{"cfu":9},{"cfu":9}]},'
                                           '{"code":"456","offerings":[{"cfu":6},{"cfu":12}]},{"code":"789"}]}')
    (tmp_path / 'rotto.json').write_text('{non json')
    assert cfu_from_data(tmp_path) == {'123': 9, '456': 12}
