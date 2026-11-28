"""Test dell'estrazione dei termini (scripts/estrazione_termini.py).

    cd BE && python -m pytest tests/test_estrazione_termini.py -q
Senza pytest:  cd BE && python tests/test_estrazione_termini.py
"""
import shutil
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'scripts'))

import estrazione_termini as et  # noqa: E402

LIBRO = """Prefazione
Questo libro è rivolto agli studenti del primo anno dei corsi di studio in Matematica.
L'autore: professore ordinario di geometria presso l'Università.

Indice
1 Insiemi ................................ 3
1.1 Operazioni tra insiemi ................. 5
2 Spazi vettoriali ........................ 12
3 Applicazioni lineari .................... 30
4 Matrici ................................. 44
5 Determinanti ............................ 57
\f1.2 Applicazioni tra insiemi

Definizione 1.2.1 Diremo applicazione (o funzione) da un insieme A ad un
insieme B una legge f che associa ad ogni elemento a di A uno ed un solo ele-
mento di B.

Definizione 1.2.6 Un'applicazione f: A → B si dice iniettiva se per ogni
x, y di A da f(x) = f(y) segue x = y. Dimostriamo ora che la composizione di
applicazioni iniettive è iniettiva.

Una relazione R su A si dice di equivalenza se gode delle proprietà riflessiva,
simmetrica e transitiva.

Il vettore individuato da un segmento orientato (A, A) si chiama vettore nullo:
esso ha lunghezza nulla.

Tali grandezze si dicono grandezze scalari. Ci sono altre grandezze, quali le forze.
Per ora non diamo nessuna interpretazione geometrica; la diremo più tardi.
Esempio 1.2.2 Si ottiene: x = 2y + 1.
\f
Glossario
Rango: numero massimo di colonne linearmente indipendenti di una matrice.
Traccia: somma degli elementi della diagonale principale di una matrice quadrata.
Nucleo: insieme dei vettori che una applicazione lineare manda nel vettore nullo.
"""


def terms_of(text):
    return {t.term.lower(): t for t in et.extract_terms(et.text_pages(text))}


def test_definition_spanning_lines_is_complete():
    found = terms_of(LIBRO)
    term = found['applicazione']
    assert 'uno ed un solo elemento di B.' in term.definition          # riga dopo + sillabazione riunita
    assert term.confidence >= 0.85 and not term.incomplete
    assert 'funzione' in term.aliases


def test_adjective_gets_its_noun_and_proof_is_left_out():
    found = terms_of(LIBRO)
    assert 'applicazione iniettiva' in found
    assert 'Dimostriamo' not in found['applicazione iniettiva'].definition


def test_other_cues():
    found = terms_of(LIBRO)
    assert 'relazione di equivalenza' in found
    assert 'vettore nullo' in found
    # "Tali grandezze si dicono…": la frase prima dà il contesto
    assert 'grandezze scalari' in found


def test_no_sentences_taken_as_terms():
    found = terms_of(LIBRO)
    for bad in ('questo libro', "l'autore", 'più tardi', 'interpretazione geometrica', 'si ottiene', 'insiemi'):
        assert bad not in found, bad


def test_glossary_rows():
    found = terms_of(LIBRO)
    assert {'rango', 'traccia', 'nucleo'} <= set(found)
    assert found['traccia'].method == 'glossario'


def test_topic_from_heading_and_toc_skipped():
    found = terms_of(LIBRO)
    assert found['applicazione iniettiva'].topic == 'Applicazioni tra insiemi'


def test_ocr_cues_and_hyphenation():
    assert et.clean_line('Sia A una matrice; st chiama trasposta di A la matrice') .startswith('Sia A una matrice; si chiama')
    assert 'se esiste' in et.clean_line('si dicono simili sc esiste una matrice')
    assert et.clean_line('una ma- trice diagonale') == 'una matrice diagonale'
    assert et.clean_line('perch ́e') == 'perché'
    assert et.clean_line("definito") == 'definito'                     # parole vere non si toccano


def test_term_shapes():
    cases = {
        'Un punto P si dice improprio quando le sue coordinate': 'punto improprio',
        'Una matrice A si chiama trasposta di B se': 'matrice trasposta',
        'Se m = n la matrice A si dice quadrata di ordine n.': 'matrice quadrata di ordine n',
        'Gli angoli sono detti angoli di Eulero della rotazione R, e sono': 'angoli di eulero',
        'Due polinomi si dicono relativamente primi se': 'relativamente primi',
        'Una conica irriducibile si dice: iperbole se ha due punti; parabola se ha un punto': 'iperbole',
        'Siano K un campo e V un insieme. Diremo che V è un K-spazio vettoriale se': 'spazio vettoriale',
    }
    for sentence, expected in cases.items():
        got = [t for _, t, _ in et.term_in_sentence(sentence)]
        assert expected in [g.lower() for g in got], (sentence, got)


def test_analytic_index():
    pages = et.text_pages('\f' * 9 + 'Indice analitico\nAutovalore, 163\nVettore(i):\napplicato, 13\n'
                          'di direzione di una retta, 93\nBase (finita), 56\n')
    index = et.analytic_index(pages)
    assert 'autovalore' in index and 'vettore applicato' in index and 'vettore di direzione' in ' '.join(index)


def test_two_page_scan_is_split_in_reading_order():
    if not shutil.which('pdftotext'):
        return
    try:
        from reportlab.lib.pagesizes import A4, landscape
        from reportlab.pdfgen import canvas
    except ImportError:
        return
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'doppia.pdf'
        c = canvas.Canvas(str(path), pagesize=landscape(A4))
        width, height = landscape(A4)
        left = ['Definizione 1 Un insieme di vettori si dice', 'linearmente indipendente se nessuno è',
                'combinazione lineare degli altri.'] + [f'Testo di riempimento numero {i} a sinistra.' for i in range(20)]
        right = ['Definizione 2 Una base di uno spazio vettoriale è', 'un insieme di generatori linearmente',
                 'indipendenti.'] + [f'Testo di riempimento numero {i} a destra.' for i in range(20)]
        for i, (a, b) in enumerate(zip(left, right)):
            c.drawString(40, height - 60 - i * 16, a)
            c.drawString(width / 2 + 30, height - 60 - i * 16, b)
        c.save()
        pages = et.pdf_pages(path.read_bytes(), path)
        assert len(pages) == 2                                         # due facciate
        found = {t.term.lower(): t for t in et.extract_terms(pages)}
        assert 'combinazione lineare degli altri.' in found['insieme linearmente indipendente'].definition \
            or 'combinazione lineare degli altri.' in next(t.definition for k, t in found.items() if 'indipendent' in k)
        assert 'base' in found and found['base'].definition.endswith('indipendenti.')


if __name__ == '__main__':
    ok = 0
    for name, fn in list(globals().items()):
        if name.startswith('test_'):
            fn()
            ok += 1
    print(f'{ok} test superati')
