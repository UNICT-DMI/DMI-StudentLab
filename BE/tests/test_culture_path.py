"""Cultura generale: domande ben formate, materie e scelte delle sfide."""
import glob
import json
import os
import random

from services import culture_path as cp

FOLDER = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                      'data', 'cultura', 'superiori', 'question')


def _files():
    return {os.path.splitext(os.path.basename(f))[0]: json.load(open(f, encoding='utf-8'))
            for f in glob.glob(os.path.join(FOLDER, '*.json'))}


def test_questions_are_well_formed():
    files = _files()
    assert {'storia', 'geografia', 'scienze', 'letteratura', 'filosofia', 'arte', 'cinema', 'teatro', 'musica',
            'matematica', 'logica', 'fisica', 'teoria_dei_giochi'} <= set(files)
    every_id = []
    for name, data in files.items():
        assert len(data) >= 12, name
        for q in data:
            every_id.append(str(q['id_question']))
            options = [o['id'] for o in q['option']]
            assert q['id_correct'] in options, q['id_question']
            assert len(set(o['text'].lower() for o in q['option'])) == len(options), q['id_question']
            assert q['metadata']['argoment'], q['id_question']
    assert len(every_id) == len(set(every_id)), 'id ripetuti tra le materie'


def test_answers_are_spread_over_letters():
    letters = [q['id_correct'] for data in _files().values() for q in data]
    assert max(letters.count(x) for x in 'abcd') < len(letters) * 0.5


def test_materie_and_mix(monkeypatch):
    files = _files()
    monkeypatch.setattr(cp, 'quiz_subjects', lambda d, c: list(files))
    monkeypatch.setattr(cp, 'load_questions', lambda department, course, subject: files[subject])
    names = [m['subject'] for m in cp.materie()]
    assert names == sorted(names)
    mix = cp.mixed_questions(12, random.Random(1))
    assert len(mix) == 12 and len({q['id_question'] for q in mix}) == 12
    # Materie diverse: a turno, nessuna materia più di due volte su 12.
    subs = [q['metadata']['sub'] for q in mix]
    assert len(set(subs)) >= 6 and max(subs.count(s) for s in subs) <= 2


def test_mix_weight_is_average_of_subjects(monkeypatch):
    from services import game_scoring as gs
    cfu = {'storia': 6, 'cinema': 12}
    monkeypatch.setattr(gs, 'subject_cfu', lambda db, d, c, s: cfu.get(s.lower()))
    questions = [{'metadata': {'sub': 'Storia'}}, {'metadata': {'sub': 'Cinema'}}]
    expected = round((gs.weight_for(6) + gs.weight_for(12)) / 2, 2)
    assert cp.mix_weight(None, questions) == expected
    assert cp.mix_weight(None, [{'metadata': {'sub': 'Storia'}}]) == gs.weight_for(6)


def test_is_mix():
    for value in (None, '', 'casuale', 'Casuale', 'tutte', 'tutte le materie', 'Cultura generale'):
        assert cp.is_mix('CULTURA', 'SUPERIORI', value)
    assert not cp.is_mix('CULTURA', 'SUPERIORI', 'Storia')
    assert not cp.is_mix('DMI', 'L-31', 'casuale')


def test_is_culture():
    assert cp.is_culture('cultura', 'superiori') and cp.is_culture('CULTURA', 'SUPERIORI')
    assert not cp.is_culture('DMI', 'L-31')


def test_paradoxes_are_extra_sections():
    """I paradossi sono argomenti in più: ogni materia ha il paragrafo 11 con le sue domande."""
    for name, data in _files().items():
        sources = [q['metadata'].get('source', '') for q in data]
        sections = {s.rsplit('.', 1)[-1] for s in sources if s.startswith('Libro')}
        assert '11' in sections, name


def test_book_questions_have_three_explanations():
    """Come le domande universitarie: formale, informale e perché ogni risposta è giusta o sbagliata."""
    for name, data in _files().items():
        for q in data:
            if not q['metadata'].get('source', '').startswith('Libro'):
                continue  # domande aggiunte dall'admin
            assert q.get('formal_explanation') and q.get('informal_explanation'), q['id_question']
            response = q.get('question_response_explanation', '')
            for option in q['option']:
                assert f"«{option['text']}»" in response, (name, q['id_question'], option['id'])
