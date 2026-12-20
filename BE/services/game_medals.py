"""Medaglie per argomento.

Regola (uguale per medaglie e titoli):
- una medaglia si ottiene quando hai risposto giusto ALMENO UNA VOLTA a TUTTE le domande dei suoi argomenti
  (contano Quiz, Simulazione e Sfide; ogni domanda basta azzeccarla una volta);
- e hai già tutte le medaglie che richiede (le dipendenze: es. Puntatori richiede Funzioni e Array);
- un titolo può non avere argomenti propri: allora basta avere tutte le medaglie richieste.
Una medaglia nascosta (visible=False) non si mostra e non si assegna; senza domande nei suoi argomenti non
si può ottenere. Una volta ottenuta resta, anche se poi si aggiungono domande o si cambia il catalogo.
Il numero di domande di ogni argomento si legge dai file in BE/data/<dipartimento>/<corso>/question/*.json.
"""
import json
import logging
import re
import time
from pathlib import Path

from sqlalchemy.orm import Session

from models.game_medal import GameCorrectAnswer, GameMedal, GameMedalAward

log = logging.getLogger(__name__)

DATA_DIR = Path(__file__).resolve().parent.parent / 'data'
_INDEX: dict | None = None
_INDEX_AT = 0.0
INDEX_TTL = 600


def norm(value) -> str:
    return re.sub(r'[\s\-]+', '_', str(value or '').strip().lower())


def norm_topic(value) -> str:
    return re.sub(r'\s+', ' ', str(value or '').strip().lower())


def topic_key(department, course, subject, topic) -> tuple:
    return (norm(department), norm(course), norm(subject), norm_topic(topic))


def question_index(force: bool = False) -> dict:
    """{(dip, corso, materia, argomento): {'ids': set(id domanda), 'name': nome argomento, 'subject_name': nome materia}}"""
    global _INDEX, _INDEX_AT
    if _INDEX is not None and not force and time.time() - _INDEX_AT < INDEX_TTL:
        return _INDEX
    index: dict = {}
    for path in DATA_DIR.glob('*/*/question/*.json'):
        try:
            questions = json.loads(path.read_text(encoding='utf-8'))
        except Exception:
            log.warning('Medaglie: file domande non leggibile %s', path)
            continue
        if not isinstance(questions, list):
            continue
        department, course, subject = path.parent.parent.parent.name, path.parent.parent.name, path.stem
        for question in questions:
            if not isinstance(question, dict):
                continue
            meta = question.get('metadata') or {}
            topic = meta.get('argoment')
            if not topic or question.get('id_question') is None:
                continue
            entry = index.setdefault(topic_key(department, course, subject, topic),
                                     {'ids': set(), 'name': str(topic).strip(), 'subject_name': meta.get('sub') or subject,
                                      'department': department, 'course': course, 'subject': subject})
            entry['ids'].add(str(question['id_question']))
    _INDEX, _INDEX_AT = index, time.time()
    return index


def all_topics() -> list[dict]:
    """Tutti gli argomenti con domande (per il pannello admin)."""
    return sorted(({'department': e['department'], 'course': e['course'], 'subject': e['subject'],
                    'subject_name': e['subject_name'], 'topic': e['name'], 'questions': len(e['ids'])}
                   for e in question_index().values()),
                  key=lambda t: (t['subject_name'].lower(), t['topic'].lower()))


def medal_topic_keys(medal: GameMedal) -> list[tuple]:
    return [topic_key(t.get('department'), t.get('course'), t.get('subject'), t.get('topic'))
            for t in (medal.topics or []) if isinstance(t, dict)]


def medal_question_count(medal: GameMedal) -> int:
    index = question_index()
    return sum(len(index[k]['ids']) for k in set(medal_topic_keys(medal)) if k in index)


def _subject_name(medal: GameMedal) -> str | None:
    index = question_index()
    for key in medal_topic_keys(medal):
        if key in index:
            return index[key]['subject_name']
    return None


# ---------------------------------------------------------------- registrazione delle risposte giuste

def record_correct_answers(db: Session, attempt) -> int:
    """Salva le prime risposte giuste del quiz consegnato (una riga per domanda, per sempre). Niente commit."""
    from models.quiz_attempt import QuizAttemptAnswer
    answers = db.query(QuizAttemptAnswer).filter(QuizAttemptAnswer.attempt_id == attempt.id,
                                                 QuizAttemptAnswer.is_correct.is_(True)).all()
    if not answers:
        return 0
    dep, course, subject = norm(attempt.department), norm(attempt.course), norm(attempt.subject)
    have = {r[0] for r in db.query(GameCorrectAnswer.question_id).filter(
        GameCorrectAnswer.user_id == attempt.user_id, GameCorrectAnswer.department == dep,
        GameCorrectAnswer.course == course, GameCorrectAnswer.subject == subject,
        GameCorrectAnswer.question_id.in_([str(a.question_id) for a in answers]))}
    added = 0
    for answer in answers:
        qid = str(answer.question_id)
        if qid in have:
            continue
        have.add(qid)
        db.add(GameCorrectAnswer(user_id=attempt.user_id, department=dep, course=course, subject=subject,
                                 topic=(answer.argument or None), question_id=qid))
        added += 1
    if added:
        db.flush()
    return added


# ---------------------------------------------------------------- calcolo

def _correct_by_subject(db: Session, user_id: int) -> dict[tuple, set]:
    """{(dip, corso, materia): set(id domande azzeccate)}"""
    result: dict[tuple, set] = {}
    for dep, course, subject, qid in db.query(GameCorrectAnswer.department, GameCorrectAnswer.course,
                                              GameCorrectAnswer.subject, GameCorrectAnswer.question_id).filter(
            GameCorrectAnswer.user_id == user_id):
        result.setdefault((norm(dep), norm(course), norm(subject)), set()).add(str(qid))
    return result


def progress_for(db: Session, user_id: int, medals: list[GameMedal] | None = None) -> dict[str, dict]:
    """{codice: {questions, correct, topics: [{name, questions, correct}], earned, unlocked_now}}"""
    medals = medals if medals is not None else db.query(GameMedal).order_by(GameMedal.sort, GameMedal.code).all()
    index = question_index()
    correct = _correct_by_subject(db, user_id)
    earned = {r[0] for r in db.query(GameMedalAward.medal_code).filter(GameMedalAward.user_id == user_id)}
    result: dict[str, dict] = {}
    for medal in medals:
        topics, total, done = [], 0, 0
        for key in dict.fromkeys(medal_topic_keys(medal)):
            entry = index.get(key)
            ids = entry['ids'] if entry else set()
            hit = len(ids & correct.get(key[:3], set()))
            total += len(ids)
            done += hit
            topics.append({'name': entry['name'] if entry else key[3], 'questions': len(ids), 'correct': hit})
        result[medal.code] = {'questions': total, 'correct': done, 'topics': topics,
                              'earned': medal.code in earned}
    return result


def check_medals(db: Session, user_id: int, notify: bool = True) -> list[str]:
    """Assegna le medaglie appena completate (rispettando le dipendenze). Niente commit. Ritorna i codici nuovi."""
    medals = db.query(GameMedal).filter(GameMedal.visible.is_(True)).order_by(GameMedal.sort, GameMedal.code).all()
    by_code = {m.code: m for m in medals}
    progress = progress_for(db, user_id, medals)
    have = {c for c, p in progress.items() if p['earned']}
    new: list[str] = []
    changed = True
    while changed:                       # più giri: una medaglia nuova può sbloccare un titolo
        changed = False
        for medal in medals:
            if medal.code in have:
                continue
            p = progress[medal.code]
            own_ok = p['questions'] > 0 and p['correct'] >= p['questions'] if medal_topic_keys(medal) else True
            if not medal_topic_keys(medal) and not medal.requires:
                own_ok = False           # medaglia vuota: non si assegna
            reqs = [r for r in (medal.requires or [])]
            reqs_ok = all(r in have for r in reqs) and all(r in by_code for r in reqs)
            if own_ok and reqs_ok:
                have.add(medal.code)
                new.append(medal.code)
                db.add(GameMedalAward(user_id=user_id, medal_code=medal.code))
                changed = True
    if new and notify:
        try:
            from services.notification import create_notification
            for code in new:
                medal = by_code[code]
                create_notification(db, user_id=user_id, notification_type='system',
                                    title=('Nuovo titolo: ' if medal.is_title else 'Nuova medaglia: ') + medal.name,
                                    message=medal.name, actor_user_id=None, resource_type='user',
                                    resource_id=user_id, commit=False)
        except Exception:
            log.warning('Medaglie: notifica per %s non creata', user_id, exc_info=True)
    if new:
        log.info('Medaglie: utente %s ottiene %s', user_id, ', '.join(new))
    return new


def after_attempt(db: Session, attempt) -> list[str]:
    """Da chiamare alla consegna di un quiz che dà punti (Quiz, Simulazione, Sfida). Niente commit."""
    try:
        record_correct_answers(db, attempt)
        return check_medals(db, attempt.user_id)
    except Exception:
        log.warning('Medaglie: aggiornamento per il quiz %s non riuscito', getattr(attempt, 'id', None), exc_info=True)
        return []


# ---------------------------------------------------------------- dati per l'app

def medal_data(medal: GameMedal, by_code: dict, progress: dict | None = None, awarded_at=None) -> dict:
    p = progress or {}
    return {
        'code': medal.code, 'name': medal.name, 'icon': medal.icon, 'color': medal.color,
        'is_title': medal.is_title, 'subject': _subject_name(medal),
        'requires': [{'code': r, 'name': by_code[r].name if r in by_code else r} for r in (medal.requires or [])],
        'topics': p.get('topics') or [{'name': t.get('topic'), 'questions': None, 'correct': None}
                                      for t in (medal.topics or []) if isinstance(t, dict)],
        'questions': p.get('questions'), 'correct': p.get('correct'),
        'awarded_at': awarded_at.isoformat() if awarded_at else None,
    }


def earned_medals(db: Session, user_id: int) -> list[dict]:
    """Medaglie ottenute (solo quelle visibili), prima i titoli e le più recenti."""
    medals = {m.code: m for m in db.query(GameMedal).all()}
    awards = (db.query(GameMedalAward).filter(GameMedalAward.user_id == user_id)
              .order_by(GameMedalAward.awarded_at.desc()).all())
    rows = [(medals[a.medal_code], a.awarded_at) for a in awards
            if a.medal_code in medals and medals[a.medal_code].visible]
    rows.sort(key=lambda r: (not r[0].is_title,))
    return [medal_data(m, medals, None, at) for m, at in rows]


def counts(db: Session, user_id: int) -> tuple[int, int]:
    """(medaglie ottenute, titoli ottenuti), solo visibili."""
    visible = {m.code: m.is_title for m in db.query(GameMedal).filter(GameMedal.visible.is_(True))}
    codes = [r[0] for r in db.query(GameMedalAward.medal_code).filter(GameMedalAward.user_id == user_id)]
    titles = sum(1 for c in codes if visible.get(c) is True)
    medals = sum(1 for c in codes if visible.get(c) is False)
    return medals, titles


def has_cycle(codes: dict[str, list[str]]) -> bool:
    """True se le dipendenze formano un giro (A richiede B che richiede A)."""
    state: dict[str, int] = {}

    def visit(code: str) -> bool:
        if state.get(code) == 1:
            return True
        if state.get(code) == 2:
            return False
        state[code] = 1
        for req in codes.get(code, []):
            if req in codes and visit(req):
                return True
        state[code] = 2
        return False

    return any(visit(c) for c in codes)
