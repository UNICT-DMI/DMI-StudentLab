"""Sfide: numero di domande pesato, esito, penalità, media dei tempi di risposta."""
from types import SimpleNamespace

from services import game_challenges as gc
from services import game_scoring as gs


def test_always_twelve_questions():
    """Sempre 12 domande: il peso cambia i punti (una materia da 9 CFU vale di più di una da 6)."""
    for weight in (0.5, 1.0, 1.5, 2.0, 3.0):
        assert gc.question_count_for(weight) == 12
    assert gs.points_for(12, 1.5, 0)[0] > gs.points_for(12, 1.0, 0)[0]


def test_outcome_bonus():
    assert gc.outcome(100, 80) == (25, 0, 'win')
    assert gc.outcome(80, 100) == (0, 25, 'loss')
    assert gc.outcome(90, 90) == (9, 9, 'draw')
    assert gc.outcome(0, 0) == (0, 0, 'draw')


def test_penalty():
    assert gs.penalty_for(1.0) == 10 and gs.penalty_for(1.5) == 15 and gs.penalty_for(None) == 10


def test_average_seconds():
    answers = [SimpleNamespace(is_answered=True, response_time_seconds=s) for s in (4, 6, 8, 10)]
    assert gs.average_seconds(answers, 400, 4) == 7
    assert gs.average_seconds([], 120, 4) == 30
    assert gs.average_seconds([], None, 4) is None


def test_nine_badges():
    assert len(gs.BADGES) == 9
    assert gs.level_for(7, gs.BADGES['streak'][1]) == 2
