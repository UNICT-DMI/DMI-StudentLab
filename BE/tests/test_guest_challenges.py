"""Sfide degli ospiti: nickname, vincitore, nome breve, revisione e domande senza soluzioni."""
import types

import pytest

from services import guest_challenges as gg


def test_nickname_rules():
    assert gg.clean_nickname('  Volpe   42 ') == 'Volpe 42'
    assert gg.clean_nickname("D'Angelo") == "D'Angelo"
    for bad in ('a', 'x' * 25, '<script>', 'nome@mail.it', ''):
        with pytest.raises(ValueError):
            gg.clean_nickname(bad)


def test_winner():
    assert gg.winner(8, 100, 7, 50) == 'guest'
    assert gg.winner(6, 100, 7, 500) == 'opponent'
    assert gg.winner(7, 90, 7, 120) == 'guest'          # a parità di giuste vince il più veloce
    assert gg.winner(7, 90, 7, 90) == 'pari'
    assert gg.winner(7, None, 7, 90) == 'pari'


def test_short_name_hides_surname():
    user = types.SimpleNamespace(first_name='Giulia', last_name='Rossi')
    assert gg.short_name(user) == 'Giulia R.'
    assert gg.short_name(types.SimpleNamespace(first_name='', last_name='')) == 'Utente'


def _row():
    questions = [{'id_question': '1', 'text': 'Q1', 'option': [{'id': 'a', 'text': 'A'}, {'id': 'b', 'text': 'B'}],
                  'id_correct': 'a', 'formal_explanation': 'F', 'informal_explanation': 'I',
                  'question_response_explanation': {'a': 'perché A'}, 'metadata': {'argoment': 'X'},
                  'challenge_weight': 2.0, 'challenge_source': {'subject': 'Storia'}},
                 {'id_question': '2', 'text': 'Q2', 'option': [{'id': 'a', 'text': 'A'}], 'id_correct': 'a'}]
    return types.SimpleNamespace(questions_snapshot=questions, guest_answers={'1': 'b', '2': None})


def test_public_questions_have_no_solutions():
    items = gg.public_questions(_row())
    assert [q['id_question'] for q in items] == ['1', '2']
    for q in items:
        assert 'id_correct' not in q and 'formal_explanation' not in q and 'challenge_weight' not in q


def test_review_after_delivery():
    items = gg.review(_row())
    assert items[0]['selected_option_text'] == 'B' and items[0]['correct_option_text'] == 'A'
    assert items[0]['is_correct'] is False and items[0]['correct_answer_explanation'] == 'perché A'
    assert items[1]['selected_option_id'] is None and items[1]['is_correct'] is False


def test_token_and_ip_are_hashed():
    assert gg.hash_token('abc') != 'abc' and len(gg.hash_token('abc')) == 64
    assert gg.hash_ip('1.2.3.4') != gg.hash_ip('1.2.3.5')


def test_guest_items_like_challenge_result():
    row = _row()
    row.weight = 1.0
    items = gg.guest_items(row)
    assert items[0]['selected'] == 'B' and items[0]['right'] == 'A' and items[0]['correct'] is False
    assert items[0]['points'] == 0 and items[0]['weight'] == 2.0 and items[0]['subject'] == 'Storia'
    assert set(items[0]) >= {'question_id', 'text', 'argument', 'answered', 'formal_explanation',
                             'informal_explanation', 'correct_explanation', 'response_explanation'}
    row.guest_answers = {'1': 'a', '2': 'a'}
    assert gg.points_of(gg.guest_items(row)) > 0
