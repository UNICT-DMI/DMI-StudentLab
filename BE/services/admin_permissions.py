"""Ruoli dell'amministrazione: il creator può tutto, l'admin solo le aree che il creator gli concede.

Flusso:
- core/security.get_admin_user: dopo il controllo del ruolo chiama check_request(user, path); per un admin
  cerca l'area dell'indirizzo in PATH_AREAS e la confronta con users.admin_permissions. Un indirizzo che non
  è in tabella resta del solo creator (se si aggiunge una rotta admin e ci si dimentica di mapparla, l'admin
  non ci entra).
- I controlli sparsi nel codice («è admin?») usano staff_can(user, area).
- Le aree si concedono da Admin → Ruoli e permessi (routes/admin_permissions.py), solo il creator. Dal pannello
  non si nomina nessun admin.
"""
from __future__ import annotations

CREATOR = 'creator'
ADMIN = 'admin'

# chiave → (nome, cosa comprende)
AREAS: dict[str, tuple[str, str]] = {
    'utenti': ('Utenti e account', 'Elenco utenti, blocchi, sospensioni, eliminazioni, continuità di accesso, '
                                   'verifiche degli studenti, voti e percorsi.'),
    'moderazione': ('Moderazione', 'Segnalazioni di utenti, gruppi, contenuti e news, recensioni, errori nei '
                                   'profili, visibilità nella community.'),
    'docenti': ('Docenti e tutor', 'Promozioni a docente, verifiche, insegnamenti, tutor, richieste di materiale.'),
    'domande': ('Domande ed esercizi', 'Banca domande, domande proposte e segnalate, esercizi, assegnazioni, '
                                       'simulazioni.'),
    'contenuti': ('Dizionario e domande della community', 'Revisione del dizionario e delle domande frequenti.'),
    'didattica': ('Catalogo e calendario', 'Atenei, corsi e materie, peso delle materie, domini email, '
                                           'calendario accademico.'),
    'materiale': ('Materiale', 'Archivio, pubblicazioni, materiale pubblico e ciclo di vita dei file.'),
    'notizie': ('News e avvisi', 'Pubblicazione e gestione delle news, avvisi fissati, fonti degli avvisi.'),
    'gioco': ('Sfide e medaglie', 'Medaglie per argomento, argomenti e dipendenze.'),
    'supporto': ('Assistenza', 'Sessioni di assistenza agli utenti.'),
    'app': ('Aggiornamenti e aspetto dell\'app', 'Versioni dell\'app, avvisi di aggiornamento, sfondo.'),
}

# prefisso dell'indirizzo → area (il più lungo che combacia vince). None = qualunque admin.
PATH_AREAS: list[tuple[str, str | None]] = [
    ('/admin/access', None),
    ('/admin/permissions/me', None),
    # utenti
    ('/admin/users', 'utenti'),
    ('/admin/accounts', 'utenti'),
    ('/admin/user-blocks', 'utenti'),
    ('/admin/account-deletions', 'utenti'),
    ('/admin/temporary-transfers', 'utenti'),
    ('/admin/engagement', 'utenti'),
    ('/admin/academic_paths', 'utenti'),
    ('/admin/grades', 'utenti'),
    ('/student-verifications/admin', 'utenti'),
    # moderazione
    ('/admin/user-reports', 'moderazione'),
    ('/admin/group-reports', 'moderazione'),
    ('/admin/group-content-reports', 'moderazione'),
    ('/admin/group-materials', 'moderazione'),
    ('/admin/news-reports', 'moderazione'),
    ('/public-news-reports/admin', 'moderazione'),
    ('/admin/profile-error-reports', 'moderazione'),
    ('/admin/community-visibility', 'moderazione'),
    ('/admin/reviews', 'moderazione'),
    # docenti
    ('/admin/teachers', 'docenti'),
    ('/admin/teacher_promotions', 'docenti'),
    ('/admin/teacher_assignments', 'docenti'),
    ('/admin/teacher-materials', 'docenti'),
    ('/institutional-tutors/admin', 'docenti'),
    ('/teacher-material-requests', 'docenti'),
    # contenuti
    ('/dictionary', 'contenuti'),
    ('/faq/moderation', 'contenuti'),
    # didattica
    ('/academic-catalog/admin', 'didattica'),
    ('/admin/email-domains', 'didattica'),
    ('/materials/course-proposals/admin', 'didattica'),
    ('/create_subject', 'didattica'),
    ('/game/admin/subjects', 'didattica'),
    # materiale
    ('/admin/material-storage', 'materiale'),
    ('/admin/material_publications', 'materiale'),
    ('/admin/public_materials', 'materiale'),
    ('/admin/material-lifecycle', 'materiale'),
    # notizie
    ('/news/avvisi', 'notizie'),
    ('/news-pins', 'notizie'),
    ('/admin/notice-sources', 'notizie'),
    # gioco
    ('/game/admin/medals', 'gioco'),
    # assistenza
    ('/support/admin', 'supporto'),
    # app
    ('/admin/app-config', 'app'),
    ('/admin/scene', 'app'),
]
_BY_LENGTH = sorted(PATH_AREAS, key=lambda item: len(item[0]), reverse=True)
_CREATOR_ONLY = object()


def role_of(user) -> str:
    return str(getattr(user, 'role', '') or '').strip().lower()


def areas_of(user) -> set[str]:
    """Aree concesse (vuoto per chi non è admin)."""
    raw = getattr(user, 'admin_permissions', None) or ''
    return {a for a in (p.strip() for p in str(raw).split(',')) if a in AREAS}


def encode(areas) -> str:
    return ','.join(sorted({a for a in areas if a in AREAS}))


def staff_can(user, area: str) -> bool:
    """Creator sempre; admin solo con l'area concessa; gli altri mai."""
    if user is None or getattr(user, 'is_active', True) is False:
        return False
    role = role_of(user)
    if role == CREATOR:
        return True
    return role == ADMIN and area in areas_of(user)


def area_for_path(path: str):
    """Area di un indirizzo, None se basta essere admin, _CREATOR_ONLY se non è in tabella."""
    clean = '/' + (path or '').split('?', 1)[0].strip('/')
    for prefix, area in _BY_LENGTH:
        if clean == prefix or clean.startswith(prefix + '/'):
            return area
    return _CREATOR_ONLY


def check_request(user, path: str) -> str | None:
    """Messaggio d'errore se un admin non può usare questo indirizzo, altrimenti None."""
    role = role_of(user)
    if role == CREATOR:
        return None
    area = area_for_path(path)
    if area is None:
        return None
    if area is _CREATOR_ONLY:
        return 'Questa sezione è riservata al creator.'
    if area in areas_of(user):
        return None
    return f'Non hai il permesso per «{AREAS[area][0]}». Chiedilo al creator.'


def me(user) -> dict:
    role = role_of(user)
    return {'role': role, 'creator': role == CREATOR,
            'areas': sorted(AREAS) if role == CREATOR else sorted(areas_of(user))}


def catalog() -> list[dict]:
    return [{'key': k, 'label': v[0], 'description': v[1]} for k, v in AREAS.items()]
