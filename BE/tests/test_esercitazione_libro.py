"""Libro del quiz e sfide «tutti»: copia su Blob completata dal JSON locale, proposta «tutti» solo casuale."""
import json

import pytest

from services import challenge_modes as cm
from services.question_json_storage import fill_from_local


def test_fill_from_local_adds_missing_explanations(tmp_path):
    local = [{'id_question': '1', 'text': 'Domanda', 'formal_explanation': 'F', 'informal_explanation': 'I'},
             {'id_question': '2', 'text': 'Altra', 'formal_explanation': 'F2'}]
    path = tmp_path / 'storia.json'
    path.write_text(json.dumps(local), encoding='utf-8')
    archived = [{'id_question': '1', 'text': 'Domanda'},
                {'id_question': '2', 'text': 'Testo cambiato dall\'admin'},
                {'id_question': '3', 'text': 'Solo su Blob'}]
    result = fill_from_local(archived, path)
    assert result[0]['formal_explanation'] == 'F' and result[0]['informal_explanation'] == 'I'
    assert 'formal_explanation' not in result[1]          # testo diverso: non è la stessa domanda
    assert [q['id_question'] for q in result] == ['1', '2', '3']   # nessuna domanda aggiunta o tolta


def test_fill_from_local_keeps_admin_text(tmp_path):
    path = tmp_path / 'x.json'
    path.write_text(json.dumps([{'id_question': '1', 'text': 'D', 'formal_explanation': 'locale'}]), encoding='utf-8')
    archived = [{'id_question': '1', 'text': 'D', 'formal_explanation': 'admin'}]
    assert fill_from_local(archived, path)[0]['formal_explanation'] == 'admin'


def test_fill_from_local_without_file(tmp_path):
    archived = [{'id_question': '1', 'text': 'D'}]
    assert fill_from_local(archived, tmp_path / 'manca.json') == archived


def test_scope_tutti_only_casual():
    assert cm.normalize({'mode': 'casuale', 'scope': 'tutti'})['scope'] == 'tutti'
    assert cm.normalize({'mode': 'casuale', 'scope': 'tutti', 'pick': 'pari_peso'})['pick'] == 'stesse'
    with pytest.raises(ValueError):
        cm.normalize({'mode': 'materia', 'scope': 'tutti', 'selections': []})
