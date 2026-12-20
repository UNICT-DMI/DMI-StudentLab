"""Corsi aggiunti al catalogo: sigle proposte e stato dei passi facoltativi."""
from services import academic_catalog_setup as setup


def test_proposed_codes_follow_the_existing_style():
    assert setup.propose_code('Università di Palermo', 'university') == 'UNIPA'
    assert setup.propose_code('Università Niccolò Cusano', 'university') == 'UNINC'
    assert setup.propose_code('Ingegneria', 'department') == 'ING'
    assert setup.propose_code('Dipartimento di Matematica e Informatica', 'department') == 'DMI'
    assert setup.propose_code('Ingegneria meccanica', 'course') == ''
    assert setup.propose_code('', 'university') == ''


def test_steps_are_done_only_when_something_exists():
    steps = setup.setup_steps(0, 2, [{'study_year': 1}, {'study_year': 1}, {'study_year': None}])
    assert steps['news'] == {'done': False, 'count': 0}
    assert steps['calendar'] == {'done': True, 'count': 2}
    assert steps['subjects']['count'] == 3
    assert steps['subjects']['by_year'] == {'1': 2, 'altro': 1}


def test_course_stays_to_complete_until_done_or_dismissed():
    assert setup.needs_setup({'complete': False, 'setup_done_at': None})
    assert not setup.needs_setup({'complete': True, 'setup_done_at': None})
    assert not setup.needs_setup({'complete': False, 'setup_done_at': '2026-11-30T10:00:00+00:00'})


def test_clean_keeps_one_line_within_the_limit():
    assert setup.clean('  Ingegneria \n  meccanica ') == 'Ingegneria meccanica'
    assert len(setup.clean('x' * 300)) == 200
