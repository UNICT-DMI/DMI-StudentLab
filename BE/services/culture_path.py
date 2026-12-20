"""Cultura generale: le materie delle scuole superiori, aperte a tutti (anche a chi non ha un percorso e agli
ospiti).

Flusso:
- nel catalogo: ateneo StudentLab → dipartimento Cultura generale (CULTURA) → corso Scuole superiori (SUPERIORI)
  → materie (migrazione slt16culturagenerale); più la voce «Cultura generale» con il libro intero nelle Dispense;
- le domande sono in BE/data/cultura/superiori/question/<materia>.json, una per materia, come nei dipartimenti:
  gli argomenti sono i paragrafi del capitolo del libro «Cultura generale»; l'admin ne aggiunge altre dalla
  Banca domande;
- nelle sfide (services/game_challenges.py) «Cultura generale» gioca una materia; «Casuale» di cultura generale
  mescola domande di materie diverse (mixed_questions) e il punteggio usa il peso medio delle materie delle domande
  uscite (mix_weight); chi non ha un percorso gioca sempre cultura generale.
"""
from __future__ import annotations

import random

from services.quiz_service import _is_question_available, load_questions
from services.quiz_service import subjects as quiz_subjects

DEPARTMENT = 'CULTURA'
COURSE = 'SUPERIORI'
RANDOM = 'casuale'
MIX_LABEL = 'Cultura generale'
# Valori con cui l'app chiede il «Casuale» di cultura generale (anche quelli delle versioni precedenti).
MIX_VALUES = ('', RANDOM, 'tutte', 'tutte le materie', MIX_LABEL.lower())


def is_mix(department: str | None, course: str | None, subject: str | None) -> bool:
    return is_culture(department, course) and (subject or '').strip().lower() in MIX_VALUES


def is_culture(department: str | None, course: str | None) -> bool:
    return (department or '').strip().upper() == DEPARTMENT and (course or '').strip().upper() == COURSE


def _available(subject: str) -> list[dict]:
    return [q for q in load_questions(department=DEPARTMENT, course=COURSE, subject=subject)
            if isinstance(q, dict) and _is_question_available(q)]


def materie() -> list[dict]:
    """Materie di cultura generale con il numero di domande, in ordine alfabetico."""
    rows = [{'subject': s, 'questions': len(_available(s))} for s in quiz_subjects(DEPARTMENT, COURSE)]
    return sorted([r for r in rows if r['questions']], key=lambda r: r['subject'].casefold())


def mixed_questions(count: int, rng: random.Random | None = None) -> list[dict]:
    """«Casuale»: domande di materie diverse mescolate, a turno tra le materie (senza id ripetuti)."""
    rng = rng or random.Random()
    pools, seen = [], set()
    for row in materie():
        pool = []
        for question in _available(row['subject']):
            qid = str(question.get('id_question'))
            if qid not in seen:
                seen.add(qid)
                pool.append(question)
        rng.shuffle(pool)
        if pool:
            pools.append(pool)
    picked = []
    while pools and len(picked) < count:
        rng.shuffle(pools)
        for pool in list(pools):
            if len(picked) >= count:
                break
            picked.append(pool.pop())
            if not pool:
                pools.remove(pool)
    rng.shuffle(picked)
    return picked


def _subject_weight(db, subject: str, cache: dict) -> float:
    from services import game_scoring as gs
    key = subject.strip().lower()
    if key not in cache:
        cache[key] = gs.weight_for(gs.subject_cfu(db, DEPARTMENT, COURSE, subject))
    return cache[key]


def mix_weight(db, questions: list | None = None) -> float:
    """Peso del «Casuale»: media dei pesi delle materie delle domande (senza domande: di tutte le materie)."""
    cache: dict = {}
    subjects = [str((q.get('metadata') or {}).get('sub') or '') for q in (questions or []) if isinstance(q, dict)]
    subjects = [s for s in subjects if s.strip()] or [r['subject'] for r in materie()]
    if not subjects:
        return 1.0
    return round(sum(_subject_weight(db, s, cache) for s in subjects) / len(subjects), 2)
