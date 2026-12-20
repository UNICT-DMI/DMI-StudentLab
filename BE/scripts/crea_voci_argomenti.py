"""Crea le voci del Dizionario per argomento dalle spiegazioni delle domande dei quiz.

Per ogni file di domande (BE/data/<dipartimento>/<corso>/question/*.json) raggruppa le domande per argomento
(metadata.argoment) e, per ogni argomento che nel dizionario di quella materia non ha ancora voci, crea una voce:
  - termine = nome dell'argomento;
  - definizione formale = le spiegazioni formali delle sue domande, una per paragrafo;
  - spiegazione informale = le spiegazioni informali, una per paragrafo;
  - collegamento alle domande (quiz_question_ids) e al file da cui vengono (metadata.source).
Le spiegazioni che citano le alternative («risposta», «opzione», «A)»…) si saltano: hanno senso solo vicino
alla domanda. Il risultato va in BE/data/<dipartimento>/<corso>/dictionary/argomenti/<materia>.json, nel
formato studentlab.dictionary/1, e si importa con scripts/importa_dizionari.py come BOZZE da approvare.

Uso (dalla cartella BE):  python scripts/crea_voci_argomenti.py
"""
from __future__ import annotations

import json
import re
import sys
import unicodedata
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / 'data'
SCHEMA = 'studentlab.dictionary/1'
MAX_CHARS = 7800                      # il Dizionario tiene fino a 8000 caratteri per definizione
CITES_OPTIONS = re.compile(r'\b(rispost[ae]|opzion[ei]|alternativ[ae])\b|(^|\s)[A-D]\)', re.I)

# Dove i file di domande non hanno un dizionario accanto: dati per trovare la materia nel database.
COURSES = {
    ('dmi', 'l-31'): {'university': 'unict', 'department': 'DMI', 'department_code': 'DMI',
                      'course': 'L-31', 'course_code': 'L-31', 'academic_year': '2025'},
    ('cultura', 'superiori'): {'university': 'StudentLab', 'department': 'Cultura generale',
                               'department_code': 'CULTURA', 'course': 'Scuole superiori',
                               'course_code': 'SUPERIORI', 'academic_year': '2025'},
}
SUBJECT_NAMES = {
    'algebra_lineare_e_geometria_analitica': 'Algebra lineare e geometria analitica',
    'teoria_dei_giochi': 'Teoria dei giochi',
}


def slugify(text: str) -> str:
    value = unicodedata.normalize('NFKD', text or '').encode('ascii', 'ignore').decode().lower()
    return re.sub(r'[^a-z0-9]+', '-', value).strip('-')[:110] or 'argomento'


def joined(parts: list[str]) -> str:
    out, size = [], 0
    for part in parts:
        if size + len(part) + 2 > MAX_CHARS:
            break
        out.append(part)
        size += len(part) + 2
    return '\n\n'.join(out)


def build(question_file: Path) -> dict | None:
    department, course = question_file.parts[-4], question_file.parts[-3]
    base = COURSES.get((department, course))
    if base is None:
        return None
    questions = json.loads(question_file.read_text(encoding='utf-8'))
    existing_file = question_file.parent.parent / 'dictionary' / question_file.name
    existing = json.loads(existing_file.read_text(encoding='utf-8')) if existing_file.exists() else {}
    covered = {slugify(t.get('title', '')) for t in existing.get('topics') or []}
    covered |= {slugify(t.get('id', '')) for t in existing.get('topics') or []}
    metadata = {**base, **(existing.get('metadata') or {})}
    metadata['subject'] = (existing.get('metadata') or {}).get('subject') or SUBJECT_NAMES.get(
        question_file.stem, question_file.stem.replace('_', ' ').capitalize())
    metadata['source'] = f'{department}/{course}/question/{question_file.name}'
    metadata['generated_from'] = 'spiegazioni delle domande (scripts/crea_voci_argomenti.py)'

    groups: dict[str, list[dict]] = {}
    for q in questions:
        if isinstance(q, dict) and not q.get('is_hidden'):
            argument = str((q.get('metadata') or {}).get('argoment') or '').strip()
            if argument:
                groups.setdefault(argument, []).append(q)

    topics, entries = [], []
    for order, (argument, items) in enumerate(groups.items(), start=1):
        slug = slugify(argument)
        if slug in covered:
            continue
        formal, informal, ids, seen = [], [], [], set()
        for q in items:
            f = ' '.join(str(q.get('formal_explanation') or '').split())
            i = ' '.join(str(q.get('informal_explanation') or '').split())
            if not f or CITES_OPTIONS.search(f) or CITES_OPTIONS.search(i) or f in seen:
                continue
            seen.add(f)
            formal.append(f)
            if i:
                informal.append(i)
            ids.append(q.get('id_question'))
        if not formal:
            continue
        topics.append({'id': slug, 'title': argument, 'order': order})
        entries.append({
            'id': f'argomento-{slug}', 'term': argument, 'aliases': [], 'topic': slug,
            'formal_definition': joined(formal), 'informal_definition': joined(informal),
            'examples': [], 'exercises': [], 'exam_questions': [], 'related': [], 'resources': [],
            'quiz_question_ids': ids,
        })
    if not entries:
        return None
    return {'schema': SCHEMA, 'metadata': metadata, 'topics': topics, 'entries': entries}


def main() -> int:
    total = 0
    for question_file in sorted(DATA.glob('*/*/question/*.json')):
        result = build(question_file)
        if result is None:
            continue
        target = question_file.parent.parent / 'dictionary' / 'argomenti' / question_file.name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        total += len(result['entries'])
        print(f"{target.relative_to(DATA)}: {len(result['entries'])} voci")
    print(f'Totale: {total} voci per argomento.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
