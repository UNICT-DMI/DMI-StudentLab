"""Modalità delle sfide: come si scelgono le 12 domande di ciascuno sfidante.

Proposta (`GameChallenge.config`), decisa da chi sfida e accettata o cambiata dall'avversario:
    {"mode": "casuale" | "materia",
     "scope": "cultura" | "universita" | "tutti",          # «tutti» solo con «casuale»
     "pick": "stesse" | "pari_peso",                 # solo con «casuale»; «pari_peso» solo con «universita»
     "selections": [{"department", "course", "subject", "arguments": [...]}]}   # solo con «materia»

- casuale: domande di materie diverse mescolate (cultura generale o materie dei percorsi);
  · stesse: l'avversario riceve le stesse domande di chi sfida;
  · pari_peso: l'avversario riceve domande delle sue materie, una per ogni domanda di chi sfida, con lo stesso
    peso; l'argomento conta di più se i due sono dello stesso corso (tabella RELATION_TOPIC_WEIGHT);
- materia: ognuno sceglie una o più materie e gli argomenti; 12 domande a caso, divise tra le materie.
Peso di una domanda = peso della materia (CFU, game_scoring.weight_for) × difficoltà (campo «difficulty» della
domanda, 1 se manca). Il peso decide i punti, non il numero di domande: sono sempre 12.
"""
from __future__ import annotations

import random

from models.user import User, UserAcademicPath
from services import culture_path as cp
from services import game_scoring as gs
from services.quiz_service import arguments as quiz_arguments
from services.quiz_service import shuffle_filter
from services.quiz_service import subjects as quiz_subjects

QUESTIONS = 12
MODES = ('casuale', 'materia')
SCOPES = ('cultura', 'universita', 'tutti')
PICKS = ('stesse', 'pari_peso')
UNIVERSITY_LABEL = 'Materie universitarie'
ALL_LABEL = 'Cultura generale e università'
MAX_SELECTIONS = 8

# Quanto pesa un argomento diverso rispetto a un peso diverso (il peso deve restare uguale quando si può).
RELATION_TOPIC_WEIGHT = {'course': 1.0, 'department': 0.15, 'university': 0.5, 'other': 0.5}
WEIGHT_GAP_COST = 100.0


# ---------------------------------------------------------------- pesi

def difficulty(question: dict) -> float:
    try:
        value = float(question.get('difficulty') or 1)
    except (TypeError, ValueError):
        value = 1.0
    return max(0.5, min(3.0, value))


def question_weight(db, department: str, course: str, subject: str, question: dict, cache: dict) -> float:
    key = (department.lower(), course.lower(), subject.lower())
    if key not in cache:
        cache[key] = gs.weight_for(gs.subject_cfu(db, department, course, subject))
    return round(cache[key] * difficulty(question), 2)


def _tag(db, department: str, course: str, subject: str, questions: list[dict], cache: dict) -> list[dict]:
    """Ogni domanda porta con sé materia e peso: finiscono nello snapshot del tentativo."""
    for q in questions:
        q['challenge_source'] = {'department': department, 'course': course, 'subject': subject}
        q['challenge_weight'] = question_weight(db, department, course, subject, q, cache)
    return questions


def argument_of(question: dict) -> str:
    return str((question.get('metadata') or {}).get('argoment') or '').strip()


# ---------------------------------------------------------------- materie e relazione tra sfidanti

def university_materie(db, user: User | None) -> list[dict]:
    """Materie con domande dei percorsi dell'utente (senza cultura generale), con peso e argomenti."""
    if user is None:
        return []
    paths = db.query(UserAcademicPath.department_code, UserAcademicPath.course_code).filter(
        UserAcademicPath.user_id == user.id).all()
    seen, result = set(), []
    for department, course in paths:
        if not department or not course or cp.is_culture(department, course):
            continue
        for subject in quiz_subjects(department, course):
            key = (department.lower(), course.lower(), subject.lower())
            if key in seen:
                continue
            seen.add(key)
            weight = gs.weight_for(gs.subject_cfu(db, department, course, subject))
            result.append({'department': department, 'course': course, 'subject': subject, 'weight': weight,
                           'arguments': sorted(quiz_arguments(department, course, subject))})
    return result


def culture_materie() -> list[dict]:
    return [{'department': cp.DEPARTMENT, 'course': cp.COURSE, 'subject': row['subject'],
             'arguments': sorted(quiz_arguments(cp.DEPARTMENT, cp.COURSE, row['subject']))}
            for row in cp.materie()]


def _primary_path(db, user: User | None):
    if user is None:
        return None
    rows = db.query(UserAcademicPath).filter(UserAcademicPath.user_id == user.id).all()
    rows = [r for r in rows if not cp.is_culture(r.department_code, r.course_code)]
    rows.sort(key=lambda r: (not getattr(r, 'is_primary', False), r.id))
    return rows[0] if rows else None


def relation(db, a: User | None, b: User | None) -> str:
    """course | department | university | other: decide quanto conta l'argomento nel pari peso."""
    pa, pb = _primary_path(db, a), _primary_path(db, b)
    if pa is None or pb is None:
        return 'other'
    same = lambda x, y: (x or '').strip().lower() == (y or '').strip().lower() and (x or '').strip() != ''  # noqa: E731
    if same(pa.university_code or pa.university, pb.university_code or pb.university):
        if same(pa.department_code, pb.department_code):
            return 'course' if same(pa.course_code, pb.course_code) else 'department'
        return 'university'
    return 'other'


def pari_peso_possible(db, a: User | None, b: User | None) -> bool:
    """Serve almeno un peso di materia in comune; altrimenti resta «stesse domande»."""
    weights_a = {m['weight'] for m in university_materie(db, a)}
    weights_b = {m['weight'] for m in university_materie(db, b)}
    return bool(weights_a & weights_b)


# ---------------------------------------------------------------- validazione della proposta

def normalize(config: dict | None) -> dict:
    data = dict(config or {})
    mode = str(data.get('mode') or 'casuale').strip().lower()
    scope = str(data.get('scope') or 'cultura').strip().lower()
    if mode not in MODES or scope not in SCOPES or (mode == 'materia' and scope == 'tutti'):
        raise ValueError('Modalità della sfida non valida.')
    result = {'mode': mode, 'scope': scope}
    if mode == 'casuale':
        pick = str(data.get('pick') or 'stesse').strip().lower()
        if pick not in PICKS:
            raise ValueError('Modalità della sfida non valida.')
        if pick == 'pari_peso' and scope != 'universita':
            pick = 'stesse'
        result['pick'] = pick
    else:
        result['selections'] = normalize_selections(data.get('selections'), scope)
    return result


def normalize_selections(raw, scope: str) -> list[dict]:
    items = []
    for item in (raw or [])[:MAX_SELECTIONS]:
        if not isinstance(item, dict):
            continue
        department = str(item.get('department') or '').strip()
        course = str(item.get('course') or '').strip()
        subject = str(item.get('subject') or '').strip()
        if scope == 'cultura':
            department, course = cp.DEPARTMENT, cp.COURSE
        if not (department and course and subject):
            continue
        if scope == 'universita' and cp.is_culture(department, course):
            continue
        if subject.lower() not in {s.lower() for s in quiz_subjects(department, course)}:
            raise ValueError(f'«{subject}» non ha domande a risposta multipla.')
        args = [str(a).strip()[:255] for a in (item.get('arguments') or []) if str(a).strip()][:40]
        items.append({'department': department, 'course': course, 'subject': subject, 'arguments': args})
    if not items:
        raise ValueError('Scegli almeno una materia.')
    return items


# ---------------------------------------------------------------- estrazione delle domande

def _round_robin(pools: list[list[dict]], count: int, rng: random.Random) -> list[dict]:
    pools = [p for p in pools if p]
    picked, seen = [], set()
    while pools and len(picked) < count:
        rng.shuffle(pools)
        for pool in list(pools):
            if len(picked) >= count:
                break
            q = pool.pop()
            key = (q.get('challenge_source', {}).get('subject'), str(q.get('id_question')))
            if key not in seen:
                seen.add(key)
                picked.append(q)
            if not pool:
                pools.remove(pool)
    rng.shuffle(picked)
    return picked


def _pool(db, department: str, course: str, subject: str, arguments: list[str] | None, cache: dict,
          rng: random.Random) -> list[dict]:
    questions = shuffle_filter(department=department, course=course, subject=subject,
                               selected_arguments=arguments or [])
    rng.shuffle(questions)
    return _tag(db, department, course, subject, questions, cache)


def draw_casual(db, user: User | None, scope: str, rng: random.Random | None = None) -> list[dict]:
    rng = rng or random.Random()
    cache: dict = {}
    if scope == 'tutti':
        sources = culture_materie() + university_materie(db, user)
    else:
        sources = culture_materie() if scope == 'cultura' else university_materie(db, user)
    if not sources:
        raise ValueError('Non ci sono materie universitarie nel tuo percorso: scegli Cultura generale.'
                         if scope == 'universita' else 'Non ci sono domande di cultura generale.')
    pools = [_pool(db, s['department'], s['course'], s['subject'], None, cache, rng) for s in sources]
    return _round_robin(pools, QUESTIONS, rng)


def draw_selected(db, selections: list[dict], rng: random.Random | None = None) -> list[dict]:
    """12 domande a caso divise tra le materie scelte (3 materie → 4+4+4; 5 → 3+3+2+2+2)."""
    rng = rng or random.Random()
    cache: dict = {}
    pools = [_pool(db, s['department'], s['course'], s['subject'], s.get('arguments'), cache, rng)
             for s in selections]
    return _round_robin(pools, QUESTIONS, rng)


def draw_same(snapshot: list[dict]) -> list[dict]:
    keep = ('id_question', 'estimed_time', 'metadata', 'text', 'option', 'id_correct', 'attachments',
            'formal_explanation', 'informal_explanation', 'question_response_explanation', 'difficulty',
            'challenge_source', 'challenge_weight')
    return [{k: q[k] for k in keep if k in q} for q in snapshot or [] if isinstance(q, dict)]


def draw_matched(db, opponent: User | None, reference: list[dict], rel: str,
                 rng: random.Random | None = None) -> list[dict]:
    """Pari peso: per ogni domanda di chi sfida, una dell'avversario con lo stesso peso (o il più vicino);
    a parità di peso vince l'argomento uguale, più importante se sono dello stesso corso."""
    rng = rng or random.Random()
    cache: dict = {}
    candidates = []
    for s in university_materie(db, opponent):
        candidates.extend(_pool(db, s['department'], s['course'], s['subject'], None, cache, rng))
    if not candidates:
        raise ValueError('Non hai materie universitarie con domande: scegli un\'altra modalità.')
    topic_weight = RELATION_TOPIC_WEIGHT.get(rel, 0.5)
    used, result = set(), []
    for ref in reference:
        target = float(ref.get('challenge_weight') or 1)
        topic = argument_of(ref).lower()
        best, best_cost = None, None
        for index, q in enumerate(candidates):
            if index in used:
                continue
            cost = abs(float(q.get('challenge_weight') or 1) - target) * WEIGHT_GAP_COST
            if topic and argument_of(q).lower() != topic:
                cost += topic_weight
            cost += rng.random() * 0.01            # a parità, una a caso
            if best_cost is None or cost < best_cost:
                best, best_cost = index, cost
        if best is None:
            break
        used.add(best)
        result.append(candidates[best])
    if len(result) < len(reference):
        raise ValueError('Non ci sono abbastanza domande per il pari peso.')
    return result


def points(snapshot: list[dict], answers) -> tuple[float, int, float] | None:
    """(punti base, corrette, peso medio) con il peso di ogni domanda; None se le domande non hanno il peso."""
    weights = {str(q.get('id_question')): float(q.get('challenge_weight'))
               for q in snapshot or [] if isinstance(q, dict) and q.get('challenge_weight') is not None}
    if not weights:
        return None
    correct = [a for a in answers if a.is_correct]
    base = sum(gs.POINTS_PER_CORRECT * weights.get(str(a.question_id), 1.0) for a in correct)
    average = sum(weights.values()) / len(weights)
    return base, len(correct), round(average, 2)
