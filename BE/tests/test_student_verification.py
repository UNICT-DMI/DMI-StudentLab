"""Verifica studenti: controllo documenti d'identità, file, matricola, scadenze; modifica account."""
from datetime import datetime, timedelta, timezone
from types import SimpleNamespace

import pytest

from services import student_verification as sv


@pytest.mark.parametrize('text', [
    "Mandaci la carta d'identità", 'Carta di Identità fronte e retro', 'documento di riconoscimento',
    'una foto del PASSAPORTO', 'patente di guida', 'il codice fiscale', 'Tessera sanitaria', 'CIE',
    'permesso di soggiorno', 'identity card', 'carta_identita_fronte.jpg', 'cartaidentita.pdf',
    "documento d’identità",
])
def test_identity_documents_are_blocked(text):
    assert sv.mentions_identity_document(text)


@pytest.mark.parametrize('text', [
    "Certificato d'iscrizione", 'libretto universitario', 'percorso accademico completo',
    'Scienze della comunicazione', 'specie', 'patentino', 'carta di credito per la mensa',
])
def test_normal_requests_pass(text):
    assert not sv.mentions_identity_document(text)


def test_check_file():
    assert sv.check_file('certificato.pdf', b'%PDF-1.7 ...') == ('.pdf', 'application/pdf')
    assert sv.check_file('foto.JPG', b'\xff\xd8\xff\xe0') == ('.jpg', 'image/jpeg')
    for name, content in (('a.exe', b'MZ'), ('a.pdf', b'<html>'), ('a.png', b''),
                          ('carta_identita.pdf', b'%PDF')):
        with pytest.raises(ValueError):
            sv.check_file(name, content)
    with pytest.raises(ValueError):
        sv.check_file('grande.pdf', b'%PDF' + b'0' * sv.MAX_FILE_SIZE)


def test_matricola_and_items():
    assert sv.clean_matricola(' 0312004561 ') == '0312004561'
    assert sv.clean_matricola('x12ab') == 'X12AB'
    assert sv.clean_matricola('') is None
    for bad in ('12', 'abc def', '1234;drop'):
        with pytest.raises(ValueError):
            sv.clean_matricola(bad)
    assert sv.clean_items(['matricola', 'xx', 'matricola', 'path']) == ['matricola', 'path']


def test_due_dates():
    now = datetime(2026, 12, 1, tzinfo=timezone.utc)
    assert sv.due_date(None, now) == now + timedelta(days=14)
    assert sv.due_date(1, now) == now + timedelta(days=3)
    assert sv.is_expired(now - timedelta(minutes=1), now) and not sv.is_expired(now + timedelta(days=1), now)
    assert sv.is_expired(datetime(2026, 11, 1), now)
    assert not sv.is_expired(None, now)


def test_account_changes_only_real_differences():
    from routes.admin_account_edit import AccountEdit, changes_for
    user = SimpleNamespace(first_name='Marco', last_name='Valentini', email='m@x.it', university=None,
                           department=None, course=None, student_verification_status='pending')
    body = AccountEdit(first_name='Marco', last_name=' Valenti ', email='M@X.IT', course='L-9',
                       reason='Corretto il cognome')
    assert changes_for(user, body) == [('last_name', 'Valentini', 'Valenti'), ('course', None, 'L-9')]
    with pytest.raises(ValueError):
        changes_for(user, AccountEdit(first_name='  ', reason='prova'))


def test_fiscal_code_is_blocked_and_email_masked():
    assert sv.mentions_identity_document('il mio codice è MRARSS80A01C351O')
    assert sv.mentions_identity_document('MRARSS80A01C351O@studium.unict.it')
    assert sv.mentions_identity_document('mrarssLMa01c351o')  # omocodia
    assert not sv.mentions_identity_document('matricola 0312004561')
    assert sv.mask_email('MRARSS80A01C351O@studium.unict.it') == '•••@studium.unict.it'
    assert sv.mask_email('senza-chiocciola') is None


def test_institutional_email_helpers():
    assert sv.clean_domain('@Studium.UNICT.it') == 'studium.unict.it'
    with pytest.raises(ValueError):
        sv.clean_domain('unict')
    assert sv.build_email(' MRARSS80A01C351O ', 'studium.unict.it') == 'mrarss80a01c351o@studium.unict.it'
    assert sv.build_email('nome.cognome@studium.unict.it', 'studium.unict.it') == 'nome.cognome@studium.unict.it'
    for bad in ('', 'a b', 'x@gmail.com'):
        with pytest.raises(ValueError):
            sv.build_email(bad, 'studium.unict.it')
    assert sv.domain_matches('studium.unict.it', 'studium.unict.it')
    assert sv.domain_matches('mail.studium.unict.it', 'studium.unict.it')
    assert not sv.domain_matches('notunict.it', 'unict.it')
    assert sv.university_keys('UNICT', 'Università degli Studi di Catania') & sv.university_keys('unict')
    code = sv.new_code()
    assert len(code) == 6 and code.isdigit()
    assert sv.keyed_hash('k', 1, code) == sv.keyed_hash('k', 1, code) != sv.keyed_hash('j', 1, code)
