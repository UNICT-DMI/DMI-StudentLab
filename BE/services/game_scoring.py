"""Punteggio delle Esercitazioni (e, più avanti, delle sfide).

Regole (modificabili qui):
- peso della materia = CFU ÷ 6 (6 CFU = ×1, 9 = ×1,5, 12 = ×2); senza CFU vale ×1;
- ogni domanda a risposta multipla corretta vale POINTS_PER_CORRECT × peso;
- bonus velocità fino a +MAX_SPEED_BONUS: pieno se in media rispondi entro un terzo del tempo
  per domanda, zero se usi tutto il tempo; si usa il tempo di risposta di ogni domanda se c'è,
  altrimenti il tempo totale misurato dal server;
- valgono «Quiz» (la risposta si blocca alla prima scelta) e «Simulazione»; in «Esercitati» la
  risposta giusta si vede subito, quindi non dà punti;
- una stessa domanda dà punti una sola volta al giorno per persona.
Sfide con avversario offline (services/game_challenges.py): BASE_QUESTIONS ÷ peso domande, così il
massimo è uguale per tutti; vittoria +25% dei propri punti, pareggio +10% a testa; chi non gioca entro
CHALLENGE_HOURS ore perde NO_SHOW_PENALTY × peso; rifiutare non costa niente.
Sfida in diretta (serve il socket): LIVE_MULTIPLIER, non attiva.
"""
import logging
from datetime import datetime, timedelta, timezone

from sqlalchemy import distinct, func

from models.game import GameBadge, GameQuestionAward, GameScore
from models.quiz_attempt import QuizAttempt, QuizAttemptAnswer
from models.subject import Subject
from models.user_engagement import UserEngagement, UserPointEvent
from services.user_engagement import today_rome

log = logging.getLogger(__name__)

CHALLENGES_ENABLED = True
LIVE_CHALLENGES_ENABLED = False
POINTS_PER_CORRECT = 10
MAX_SPEED_BONUS = 0.5
DEFAULT_SECONDS_PER_QUESTION = 30
CFU_UNIT = 6
BASE_QUESTIONS = 12
WIN_BONUS_RATE = 0.25
DRAW_BONUS_RATE = 0.10
NO_SHOW_PENALTY = 10
LIVE_MULTIPLIER = 2
CHALLENGE_HOURS = 48
FRIENDSHIP_LEVELS = (1, 5, 25, 100)
SCORED_MODES = ('practice', 'simulation')
PERFECT_MIN_QUESTIONS = 6

# I 9 badge: codice → (nome, soglie dei livelli bronzo/argento/oro/platino).
BADGES = {
    'wins': ('Vittorie', (1, 10, 50, 200)),
    'challenger': ('Sfidante', (1, 10, 50, 200)),
    'fair_play': ('Fair play', (1, 10, 50, 200)),
    'friendship': ('Amicizia', FRIENDSHIP_LEVELS),
    'perfect': ('Perfetto', (1, 5, 25, 100)),
    'lightning': ('Fulmine', (1, 10, 50, 200)),
    'explorer': ('Esploratore', (2, 5, 10, 20)),
    'streak': ('Costanza', (3, 7, 30, 100)),
    'correct': ('Risposte corrette', (100, 500, 1000, 5000)),
}


def weight_for(cfu: int | None) -> float:
    if not cfu or cfu <= 0:
        return 1.0
    return round(max(0.5, min(3.0, cfu / CFU_UNIT)), 2)


def penalty_for(weight: float | None) -> int:
    return round(NO_SHOW_PENALTY * (weight or 1.0))


def is_expired(expires_at: datetime | None) -> bool:
    if expires_at is None:
        return False
    if expires_at.tzinfo is None:
        expires_at = expires_at.replace(tzinfo=timezone.utc)
    return expires_at <= datetime.now(timezone.utc)


def speed_fraction(average_seconds: float | None, seconds_per_question: float) -> float:
    """1 se in media rispondi entro un terzo del tempo, 0 se usi tutto il tempo, lineare in mezzo."""
    if average_seconds is None or seconds_per_question <= 0:
        return 0.0
    fast = seconds_per_question / 3
    if average_seconds <= fast:
        return 1.0
    if average_seconds >= seconds_per_question:
        return 0.0
    return round((seconds_per_question - average_seconds) / (seconds_per_question - fast), 3)


def average_seconds(answers, elapsed_seconds: int | None, count: int) -> float | None:
    """Media dei tempi di risposta delle domande; se mancano, tempo totale ÷ domande."""
    times = [a.response_time_seconds for a in answers
             if getattr(a, 'is_answered', True) and isinstance(a.response_time_seconds, int)
             and a.response_time_seconds >= 0]
    if times and len(times) >= max(1, count // 2):
        return sum(times) / len(times)
    if elapsed_seconds is not None and count > 0:
        return elapsed_seconds / count
    return None


def points_for(correct: int, weight: float, speed: float) -> tuple[int, int]:
    """(punti base, bonus velocità)."""
    base = round(correct * POINTS_PER_CORRECT * weight)
    return base, round(base * MAX_SPEED_BONUS * max(0.0, min(1.0, speed)))


def level_for(count: int, levels: tuple[int, ...] = FRIENDSHIP_LEVELS) -> int:
    return sum(1 for threshold in levels if count >= threshold)


def question_key(attempt: QuizAttempt, question_id: str) -> str:
    return '/'.join(str(v or '').strip().lower() for v in
                    (attempt.department, attempt.course, attempt.subject, question_id))[:400]


def subject_cfu(db, department: str, course: str, subject: str) -> int | None:
    names = {subject.strip().lower(), subject.strip().lower().replace('_', ' ')}
    row = (db.query(Subject.cfu)
           .filter(func.lower(Subject.department_code) == department.strip().lower(),
                   func.lower(Subject.course_code) == course.strip().lower(),
                   func.lower(Subject.name).in_(names))
           .first())
    return row[0] if row else None


def add_points(db, user_id: int, points: int, kind: str, note: str | None = None, day=None) -> None:
    """Somma i punti al totale che c'è già (accessi giornalieri + esercitazioni + sfide). Mai sotto zero."""
    if points == 0:
        return
    row = db.get(UserEngagement, user_id)
    if row is None:
        row = UserEngagement(user_id=user_id, points=0)
        db.add(row)
        db.flush()
    before = row.points or 0
    row.points = max(0, before + points)
    applied = row.points - before
    if applied:
        db.add(UserPointEvent(user_id=user_id, kind=kind, points=applied, day=day or today_rome(),
                              note=(note or '')[:200] or None))


_add_points = add_points  # nome usato dal pacchetto precedente


def score_data(row: GameScore | None) -> dict | None:
    if row is None:
        return None
    return {'total': row.total, 'base': row.base_points, 'speed_bonus': row.speed_bonus,
            'win_bonus': row.win_bonus, 'multiplier': row.multiplier, 'correct': row.correct,
            'scored_questions': row.scored_questions, 'weight': row.weight, 'cfu': row.cfu}


def award_practice(db, attempt: QuizAttempt) -> dict | None:
    """Punti di un quiz consegnato (Quiz o Simulazione). Sicuro da chiamare più volte: assegna una volta sola."""
    if attempt is None or attempt.status != 'completed' or attempt.execution_mode not in SCORED_MODES:
        return None
    existing = (db.query(GameScore).filter(GameScore.user_id == attempt.user_id,
                                           GameScore.attempt_id == attempt.id,
                                           GameScore.source == 'practice').first())
    if existing is not None:
        return score_data(existing)
    answers = (db.query(QuizAttemptAnswer)
               .filter(QuizAttemptAnswer.attempt_id == attempt.id,
                       QuizAttemptAnswer.question_type == 'multiple_choice').all())
    if not answers:
        return None
    day = today_rome()
    # Libro aperto prima di rispondere: la domanda resta giusta nella correzione ma non dà punti.
    from services.answer_guard import book_questions
    helped = book_questions(db, attempt.id)
    keys = {a.question_id: question_key(attempt, a.question_id) for a in answers
            if a.is_correct and str(a.question_id) not in helped}
    already = set()
    if keys:
        already = {r[0] for r in db.query(GameQuestionAward.question_key)
                   .filter(GameQuestionAward.user_id == attempt.user_id, GameQuestionAward.day == day,
                           GameQuestionAward.question_key.in_(list(keys.values())))}
    new_keys = [k for k in dict.fromkeys(keys.values()) if k not in already]

    cfu = subject_cfu(db, attempt.department, attempt.course, attempt.subject)
    weight = weight_for(cfu)
    count = max(1, attempt.question_count or len(answers))
    per_question = (attempt.time_limit_seconds / count) if attempt.time_limit_seconds else DEFAULT_SECONDS_PER_QUESTION
    average = average_seconds(answers, attempt.elapsed_seconds, count)
    base, bonus = points_for(len(new_keys), weight, speed_fraction(average, per_question))

    row = GameScore(user_id=attempt.user_id, source='practice', attempt_id=attempt.id, subject=attempt.subject,
                    cfu=cfu, weight=weight, correct=len(keys), scored_questions=len(new_keys),
                    base_points=base, speed_bonus=bonus, multiplier=1, total=base + bonus)
    db.add(row)
    for key in new_keys:
        db.add(GameQuestionAward(user_id=attempt.user_id, question_key=key, day=day))
    add_points(db, attempt.user_id, row.total, 'practice', attempt.subject, day)
    db.flush()
    after_quiz_badges(db, attempt, len(new_keys), weight, bonus, base, correct_all=len(keys))
    from services.game_medals import after_attempt
    after_attempt(db, attempt)
    from services.game_classes import check_class_up
    check_class_up(db, attempt.user_id)
    db.commit()
    log.info('Punteggio: utente %s +%s (quiz %s, peso %s)', attempt.user_id, row.total, attempt.id, weight)
    return score_data(row)


def _record_levels(badge: GameBadge, new_level: int) -> None:
    """Segna la data di ogni livello appena sbloccato (per il dettaglio del badge)."""
    dates = list(badge.level_dates or [])
    now = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
    while len(dates) < new_level:
        dates.append(now)
    badge.level_dates = dates


def bump_badge(db, user_id: int, code: str, amount: int = 1, partner_id: int | None = None) -> None:
    if amount <= 0 or code not in BADGES:
        return
    levels = BADGES[code][1]
    badge = (db.query(GameBadge).filter(GameBadge.user_id == user_id, GameBadge.code == code,
                                        GameBadge.partner_user_id.is_(None) if partner_id is None
                                        else GameBadge.partner_user_id == partner_id).first())
    if badge is None:
        badge = GameBadge(user_id=user_id, code=code, partner_user_id=partner_id, count=0, level=0)
        db.add(badge)
    badge.count = (badge.count or 0) + amount
    new_level = level_for(badge.count, levels)
    if new_level > (badge.level or 0):
        _record_levels(badge, new_level)
    badge.level = new_level
    badge.updated_at = func.now()


def set_badge(db, user_id: int, code: str, count: int) -> None:
    """Badge che misurano un valore (materie diverse, giorni di fila): tiene il massimo raggiunto."""
    if count <= 0 or code not in BADGES:
        return
    badge = (db.query(GameBadge).filter(GameBadge.user_id == user_id, GameBadge.code == code,
                                        GameBadge.partner_user_id.is_(None)).first())
    if badge is None:
        badge = GameBadge(user_id=user_id, code=code, count=0, level=0)
        db.add(badge)
    if count > (badge.count or 0):
        badge.count = count
        new_level = level_for(count, BADGES[code][1])
        if new_level > (badge.level or 0):
            _record_levels(badge, new_level)
        badge.level = max(new_level, badge.level or 0)
        badge.updated_at = func.now()


def _bump_badge(db, user_id: int, code: str, amount: int, levels=None, partner_id: int | None = None) -> None:
    bump_badge(db, user_id, code, amount, partner_id)  # nome usato dal pacchetto precedente


def after_quiz_badges(db, attempt: QuizAttempt, scored: int, weight: float, speed_bonus: int, base: int,
                      correct_all: int | None = None) -> None:
    """Badge legati a un quiz consegnato: corrette, perfetto, fulmine, esploratore."""
    user_id = attempt.user_id
    correct_all = scored if correct_all is None else correct_all
    bump_badge(db, user_id, 'correct', scored)
    count = attempt.question_count or 0
    if count >= PERFECT_MIN_QUESTIONS and correct_all >= count:
        bump_badge(db, user_id, 'perfect', 1)
    if base > 0 and speed_bonus >= round(base * MAX_SPEED_BONUS) and correct_all >= max(1, count // 2):
        bump_badge(db, user_id, 'lightning', 1)
    subjects = (db.query(func.count(distinct(func.lower(GameScore.subject))))
                .filter(GameScore.user_id == user_id, GameScore.subject.isnot(None), GameScore.total > 0)
                .scalar() or 0)
    set_badge(db, user_id, 'explorer', int(subjects))


def sync_streak_badge(db, user_id: int) -> None:
    """Costanza: salva il record di giorni di fila, così ogni livello ha la sua data."""
    engagement = db.get(UserEngagement, user_id)
    if engagement is not None:
        set_badge(db, user_id, 'streak', max(engagement.longest_streak or 0, engagement.current_streak or 0))


def badges_for(db, user_id: int) -> list[dict]:
    """Tutti e 9 i badge con livello (0 = da sbloccare), prossima soglia e date dei livelli.
    Amicizia = amico più sfidato."""
    rows = db.query(GameBadge).filter(GameBadge.user_id == user_id).all()
    by_code: dict[str, GameBadge] = {}
    for row in rows:
        current = by_code.get(row.code)
        if current is None or (row.count or 0) > (current.count or 0):
            by_code[row.code] = row
    engagement = db.get(UserEngagement, user_id)
    streak = max((engagement.longest_streak or 0), (engagement.current_streak or 0)) if engagement else 0
    result = []
    for code, (name, levels) in BADGES.items():
        row = by_code.get(code)
        count = streak if code == 'streak' else (row.count if row else 0) or 0
        level = level_for(count, levels)
        dates = [str(d) for d in (row.level_dates or [])][:level] if row is not None else []
        result.append({'code': code, 'name': name, 'level': level, 'count': count, 'levels': list(levels),
                       'next': levels[level] if level < len(levels) else None,
                       'level_dates': dates, 'last_unlocked_at': dates[-1] if dates else None,
                       'partner_user_id': row.partner_user_id if row and code == 'friendship' else None})
    return result


def _class_summary(db, user_id: int) -> dict | None:
    from services.game_classes import class_summary
    try:
        return class_summary(db, user_id)
    except Exception:
        log.warning('Classi: riepilogo di %s non disponibile', user_id, exc_info=True)
        return None


def player_summary(db, user_id: int) -> dict:
    row = db.get(UserEngagement, user_id)
    points = (row.points if row else 0) or 0
    # Posizione nella classifica della propria classe (si vede solo quella).
    from models.game import GamePlayerSettings
    mine = db.query(GamePlayerSettings.rank_level).filter(GamePlayerSettings.user_id == user_id).scalar() or 0
    higher = db.query(GamePlayerSettings.user_id).filter(GamePlayerSettings.rank_level > 0)
    same = db.query(GamePlayerSettings.user_id).filter(GamePlayerSettings.rank_level == mine)
    better = (db.query(func.count(UserEngagement.user_id))
              .filter(UserEngagement.points > points,
                      ~UserEngagement.user_id.in_(higher) if mine == 0 else UserEngagement.user_id.in_(same))
              .scalar() or 0)
    since = today_rome() - timedelta(days=7)
    week = (db.query(func.coalesce(func.sum(UserPointEvent.points), 0))
            .filter(UserPointEvent.user_id == user_id, UserPointEvent.day > since).scalar() or 0)
    return {
        'points': points, 'rank': better + 1, 'week_points': int(week),
        'streak': (row.current_streak if row else 0) or 0,
        'badges': [b for b in badges_for(db, user_id) if b['level'] > 0],
        'class': _class_summary(db, user_id),
        'challenges_enabled': CHALLENGES_ENABLED,
        'live_challenges_enabled': LIVE_CHALLENGES_ENABLED,
    }
