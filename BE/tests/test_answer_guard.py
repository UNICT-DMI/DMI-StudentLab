"""Risposte protette: niente soluzioni nelle domande date all'app, sessione firmata non falsificabile."""
import time
from types import SimpleNamespace

from services import answer_guard as guard


def _key(monkeypatch):
    monkeypatch.setattr(guard, 'settings', SimpleNamespace(secret_key='chiave-di-prova'))


def test_public_question_has_no_solution():
    q = {'id_question': '7', 'text': 'Quanto fa 2+2?', 'option': [{'id': 'a', 'text': '4'}], 'id_correct': 'a',
         'question_response_explanation': {'a': 'giusta'}, 'formal_explanation': 'x', 'informal_explanation': 'y',
         'answer_explanations': {'a': 'z'}}
    pub = guard.public_question(q)
    assert pub['id_question'] == '7' and pub['option'] == q['option']
    assert not set(guard.SECRET_FIELDS) & set(pub)
    assert 'id_correct' in q                          # l'originale sul server resta intatto


def test_session_roundtrip(monkeypatch):
    _key(monkeypatch)
    token = guard.issue_session(['1', '2'], 'DMI', 'L-31', 'Programmazione 1')
    data = guard.read_session(token)
    assert data['q'] == ['1', '2'] and data['s'] == 'programmazione 1'


def test_session_cannot_be_forged(monkeypatch):
    _key(monkeypatch)
    token = guard.issue_session(['1'], 'DMI', 'L-31', 'Analisi')
    body, sig = token.rsplit('.', 1)
    other = guard.issue_session(['1', '2', '3'], 'DMI', 'L-31', 'Analisi')
    assert guard.read_session(other.rsplit('.', 1)[0] + '.' + sig) is None      # domande aggiunte
    assert guard.read_session(body + '.' + '0' * len(sig)) is None               # firma inventata
    assert guard.read_session('niente') is None and guard.read_session(None) is None
    monkeypatch.setattr(guard, 'settings', SimpleNamespace(secret_key='altra-chiave'))
    assert guard.read_session(token) is None                                     # firmata da altri


def test_session_expires(monkeypatch):
    _key(monkeypatch)
    token = guard.issue_session(['1'], 'DMI', 'L-31', 'Analisi')
    now = time.time()
    monkeypatch.setattr(guard.time, 'time', lambda: now + guard.SESSION_HOURS * 3600 + 5)
    assert guard.read_session(token) is None
