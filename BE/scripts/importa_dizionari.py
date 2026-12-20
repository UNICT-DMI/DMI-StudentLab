"""Importa nel Dizionario della Home tutti i dizionari JSON del repository (bozze, oppure pubblicate con --pubblica).

Legge BE/data/*/*/dictionary/*.json (i dizionari scritti a mano, per esempio Reti e Strutture discrete) e
BE/data/*/*/dictionary/argomenti/*.json (le voci per argomento create da scripts/crea_voci_argomenti.py) e
BE/data/*/*/dictionary/libro/*.json (i termini dei glossari dei libri StudentLab).
Con --solo si importano solo i file indicati (percorsi dentro BE/data, anche con *).
Per ogni file trova la materia nel database (codice del corso e del dipartimento, poi il nome) e usa la
stessa importazione del pulsante «Importa» dell'admin (services/dictionary.import_dictionary): le voci
diventano bozze in Moderazione, collegate al file di domande da cui vengono. Le voci già pubblicate e uguali
si saltano, quelle rifiutate prima non tornano. Si può rilanciare senza fare doppioni.

Dalla cartella BE, con il .env del database:
  python scripts/importa_dizionari.py --email tua@email --prova   # mostra le materie trovate, non scrive
  python scripts/importa_dizionari.py --email tua@email           # crea le bozze
  python scripts/importa_dizionari.py --email tua@email --pubblica  # crea e approva subito (firma l'admin)
Senza --pubblica: nell'app Dizionario → Moderazione → approva (anche tutte insieme).
"""
from __future__ import annotations

import argparse
import importlib
import json
import pkgutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from sqlalchemy import func  # noqa: E402

import models  # noqa: E402

# Come alembic/env.py: tutti i modelli, altrimenti le relazioni di User (UserReport, ...) non si risolvono.
for _mod in pkgutil.iter_modules(models.__path__, prefix='models.'):
    importlib.import_module(_mod.name)

from core.database import SessionLocal  # noqa: E402
from models.dictionary import DictionaryDraft  # noqa: E402
from models.user import User  # noqa: E402
from services.dictionary import (DATA_ROOT, SCHEMA, current_academic_year, import_dictionary, is_admin,  # noqa: E402
                                 match_subject, normalize_year, slugify)
from services.dictionary_moderation import ModerationError, approve_draft  # noqa: E402


def files(only: list[str] | None = None) -> list[Path]:
    found = []
    for pattern in ('*/*/dictionary/*.json', '*/*/dictionary/argomenti/*.json', '*/*/dictionary/libro/*.json'):
        found += sorted(DATA_ROOT.glob(pattern))
    if only:
        found = [f for f in found if any(f.relative_to(DATA_ROOT).match(p) for p in only)]
    return [f for f in found if f.is_file()]


def publish(db, data: dict, subject, user) -> tuple[int, int]:
    """Approva le bozze in attesa di questo file (stessa funzione del pulsante «Approva»)."""
    year = normalize_year((data.get('metadata') or {}).get('academic_year')) or current_academic_year()
    slugs = {slugify(e.get('id') or e.get('term') or '') for e in data['entries'] if isinstance(e, dict)}
    slugs.discard('')
    if not slugs:
        return 0, 0
    pending = db.query(DictionaryDraft).filter(DictionaryDraft.subject_id == subject.id,
                                               DictionaryDraft.academic_year == year,
                                               DictionaryDraft.status == 'pending',
                                               DictionaryDraft.slug.in_(slugs)).order_by(DictionaryDraft.id).all()
    ok = ko = 0
    for draft in pending:
        try:
            approve_draft(db, draft, user)
            ok += 1
        except ModerationError as exc:
            db.rollback()
            ko += 1
            print(f'    non pubblicata «{draft.term}»: {exc.message}')
    return ok, ko


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--email', required=True, help="email dell'admin che firma le bozze")
    parser.add_argument('--prova', action='store_true', help='mostra cosa farebbe, senza scrivere')
    parser.add_argument('--pubblica', action='store_true', help='approva subito le voci importate')
    parser.add_argument('--solo', nargs='+', metavar='FILE', help='solo questi file (es. */*/dictionary/libro/*.json)')
    args = parser.parse_args()

    db = SessionLocal()
    try:
        user = db.query(User).filter(func.lower(User.email) == args.email.strip().lower()).first()
        if user is None or not is_admin(user):
            print('ERRORE: serve l\'email di un amministratore esistente.')
            return 1
        totals = {'created': 0, 'updated': 0, 'unchanged': 0, 'already_published': 0, 'rejected_before': 0,
                  'skipped': 0, 'published': 0, 'failed': 0}
        missing = []
        for path in files(args.solo):
            rel = path.relative_to(DATA_ROOT)
            try:
                data = json.loads(path.read_text(encoding='utf-8'))
            except (OSError, json.JSONDecodeError) as exc:
                print(f'  salto {rel}: non leggibile ({exc})')
                continue
            if data.get('schema') not in (SCHEMA, None) or not isinstance(data.get('entries'), list):
                print(f'  salto {rel}: non è un dizionario StudentLab')
                continue
            subject, candidates = match_subject(db, data.get('metadata') or {})
            if subject is None:
                names = ', '.join(f'{c.name} ({c.course_code})' for c in candidates) or 'nessuna'
                missing.append(str(rel))
                print(f'  NON TROVATA la materia di {rel} — candidate: {names}')
                continue
            if args.prova:
                print(f'  {rel} → {subject.name} ({subject.course_code}): {len(data["entries"])} voci')
                continue
            report = import_dictionary(db, data, user, subject, None)
            for key in totals:
                totals[key] += int(report.get(key) or 0)
            line = (f'  {rel} → {subject.name}: {report.get("created", 0)} nuove, '
                    f'{report.get("updated", 0)} aggiornate, {report.get("already_published", 0)} già pubblicate')
            if args.pubblica:
                ok, ko = publish(db, data, subject, user)
                totals['published'] += ok
                totals['failed'] += ko
                line += f', {ok} pubblicate ora' + (f', {ko} non pubblicate' if ko else '')
            print(line)
        if not args.prova:
            print(f'\nNuove: {totals["created"]}, aggiornate: {totals["updated"]}, '
                  f'già pubblicate: {totals["already_published"]}, rifiutate prima: {totals["rejected_before"]}.')
            if args.pubblica:
                print(f'Pubblicate ora: {totals["published"]}' + (f', non pubblicate: {totals["failed"]}' if totals['failed'] else '') + '.')
            else:
                print('Approvale in: Dizionario → Moderazione.')
        if missing:
            print(f'\nMaterie non trovate ({len(missing)}): mandami queste righe.')
        return 0
    finally:
        db.close()


if __name__ == '__main__':
    sys.exit(main())
