"""Modalità delle sfide: proposta, estrazione delle 12 domande, pari peso, punti e liste per categoria."""
import random
import types

import pytest

from services import challenge_modes as cm


def _q(qid, arg='A', sub='S', weight=None, diff=None):
    q = {'id_question': qid, 'metadata': {'argoment': arg, 'sub': sub}, 'text': f't{qid}', 'option': [], 'id_correct': 'a'}
    if diff is not None:
        q['difficulty'] = diff
    if weight is not None:
        q['challenge_weight'] = weight
    return q


@pytest.fixture
def bank(monkeypatch):
    data = {('D', 'C', 'Alg'): [_q(f'a{i}', 'Grafi' if i % 2 else 'Ordinamento', 'Alg') for i in range(20)],
            ('D', 'C', 'Ana'): [_q(f'n{i}', 'Limiti', 'Ana', diff=2 if i < 5 else None) for i in range(20)],
            ('D', 'C', 'Fis'): [_q(f'f{i}', 'Moto', 'Fis') for i in range(3)]}
    cfu = {'alg': 9, 'ana': 6, 'fis': 12}

    def shuffle_filter(department, course, subject, selected_arguments=None, **_):
        rows = [dict(q) for q in data[(department, course, subject)]]
        if selected_arguments:
            rows = [q for q in rows if q['metadata']['argoment'] in selected_arguments]
        return rows
    monkeypatch.setattr(cm, 'shuffle_filter', shuffle_filter)
    monkeypatch.setattr(cm, 'quiz_subjects', lambda d, c: [k[2] for k in data if k[:2] == (d, c)])
    monkeypatch.setattr(cm.gs, 'subject_cfu', lambda db, d, c, s: cfu[s.lower()])
    monkeypatch.setattr(cm.gs, 'weight_for', lambda value: round(max(0.5, min(3.0, value / 6)), 2))
    monkeypatch.setattr(cm.cp, 'is_culture', lambda d, c: (d or '').upper() == 'CULTURA')
    return data


def _sel(*subjects, args=None):
    return [{'department': 'D', 'course': 'C', 'subject': s, 'arguments': args or []} for s in subjects]


def test_normalize(bank):
    assert cm.normalize({'mode': 'casuale', 'scope': 'cultura', 'pick': 'pari_peso'})['pick'] == 'stesse'
    assert cm.normalize({'mode': 'casuale', 'scope': 'universita', 'pick': 'pari_peso'})['pick'] == 'pari_peso'
    config = cm.normalize({'mode': 'materia', 'scope': 'universita', 'selections': _sel('Alg', 'Ana')})
    assert [s['subject'] for s in config['selections']] == ['Alg', 'Ana']
    with pytest.raises(ValueError):
        cm.normalize({'mode': 'materia', 'scope': 'universita', 'selections': []})
    with pytest.raises(ValueError):
        cm.normalize({'mode': 'boh', 'scope': 'cultura'})
    with pytest.raises(ValueError):
        cm.normalize({'mode': 'materia', 'scope': 'universita', 'selections': _sel('Chimica')})


def test_twelve_questions_split_between_subjects(bank):
    rng = random.Random(1)
    questions = cm.draw_selected(None, _sel('Alg', 'Ana', 'Fis'), rng)
    assert len(questions) == 12 and len({q['id_question'] for q in questions}) == 12
    subs = [q['challenge_source']['subject'] for q in questions]
    assert subs.count('Fis') == 3 and subs.count('Alg') >= 4 and subs.count('Ana') >= 4  # Fis ne ha solo 3
    two = cm.draw_selected(None, _sel('Alg', 'Ana'), rng)
    assert sorted(q['challenge_source']['subject'] for q in two).count('Alg') == 6


def test_weight_is_subject_times_difficulty(bank):
    questions = cm.draw_selected(None, _sel('Ana'), random.Random(2))
    weights = {q['id_question']: q['challenge_weight'] for q in questions}
    for qid, w in weights.items():
        assert w == (2.0 if int(qid[1:]) < 5 else 1.0)
    alg = cm.draw_selected(None, _sel('Alg', args=['Grafi']), random.Random(3))
    assert {q['challenge_weight'] for q in alg} == {1.5} and {cm.argument_of(q) for q in alg} == {'Grafi'}


def test_same_questions(bank):
    ref = cm.draw_selected(None, _sel('Alg'), random.Random(4))
    copy = cm.draw_same(ref)
    assert [q['id_question'] for q in copy] == [q['id_question'] for q in ref]
    assert all('challenge_weight' in q for q in copy)


def test_matched_by_weight_and_topic(bank, monkeypatch):
    monkeypatch.setattr(cm, 'university_materie',
                        lambda db, user: [{'department': 'D', 'course': 'C', 'subject': 'Ana', 'weight': 1.0}])
    ref = [_q('r1', 'Limiti', weight=2.0), _q('r2', 'Altro', weight=1.0), _q('r3', 'Limiti', weight=1.0)]
    out = cm.draw_matched(None, object(), ref, 'course', random.Random(5))
    assert [q['challenge_weight'] for q in out] == [2.0, 1.0, 1.0]
    assert len({q['id_question'] for q in out}) == 3


def test_points_use_each_question_weight():
    snapshot = [_q('1', weight=2.0), _q('2', weight=1.0), _q('3', weight=1.5)]
    answers = [types.SimpleNamespace(question_id='1', is_correct=True),
               types.SimpleNamespace(question_id='2', is_correct=False),
               types.SimpleNamespace(question_id='3', is_correct=True)]
    base, correct, average = cm.points(snapshot, answers)
    assert (base, correct, average) == (35.0, 2, 1.5)
    assert cm.points([_q('1')], answers) is None      # sfide vecchie: si usa il calcolo di prima


def test_category_lists_merge_small_ones():
    from routes.game_challenge_modes import display_levels
    assert display_levels([0] * 10 + [1] * 6 + [2] * 3 + [3]) == {0: 0, 1: 1, 2: 1, 3: 1}
    assert display_levels([0, 0, 1, 1, 1, 2] + [2] * 6) == {0: 0, 1: 0, 2: 2}
