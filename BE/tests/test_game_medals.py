"""Medaglie: indice delle domande, dipendenze senza giri, normalizzazione dei nomi."""
from services import game_medals as gm


def test_norm():
    assert gm.norm(' Programmazione 1 ') == 'programmazione_1'
    assert gm.norm('L-31') == 'l_31' and gm.norm('l-31') == gm.norm('L-31')
    assert gm.topic_key('DMI', 'L-31', 'Programmazione 1', ' Puntatori ') == ('dmi', 'l_31', 'programmazione_1', 'puntatori')


def test_cycles():
    assert not gm.has_cycle({'a': [], 'b': ['a'], 'c': ['a', 'b']})
    assert gm.has_cycle({'a': ['c'], 'b': ['a'], 'c': ['b']})
    assert gm.has_cycle({'a': ['a']})


def test_index_reads_question_files():
    index = gm.question_index(force=True)
    if not index:
        return                       # senza file delle domande (es. in CI) non c'è niente da controllare
    assert all(e['ids'] for e in index.values())
    assert sum(len(e['ids']) for e in index.values()) > 0
