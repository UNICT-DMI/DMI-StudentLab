"""Sfide con avversario offline (non serve il socket).

Flusso:
1. chi sfida sceglie avversario e materia (o «Casuale») e gioca subito: stato «playing»;
2. alla consegna prende i suoi punti e la sfida passa all'avversario: stato «pending», 48 ore;
3. l'avversario sceglie la sua materia (o «Casuale»), gioca e la sfida si chiude: vince chi ha più punti;
   oppure «Rifiuta» (nessuna penalità) o lascia scadere (perde NO_SHOW_PENALTY × peso, chi sfida vince).
Le domande sono 12 ÷ peso (6 CFU → 12, 9 CFU → 8, 12 CFU → 6): stesso punteggio massimo per tutti.
Scadenze e promemoria (a 24 h e a 2 h) si controllano a ogni lettura delle sfide (process_due).
"""
import logging
import random
from datetime import datetime, timedelta, timezone

from sqlalchemy import func, or_

from models.game import GameChallenge, GamePlayerSettings, GameScore
from models.quiz_attempt import QuizAttempt, QuizAttemptAnswer
from models.user import User, UserAcademicPath
from services import game_scoring as gs
from services.game_classes import check_class_up
from services.notification import create_notification
from services.quiz_attempt_service import _create_quiz_attempt
from services.quiz_service import shuffle_filter
from services.quiz_service import subjects as quiz_subjects
from services import culture_path as cp
from services import challenge_modes as cm
from services.user_block import is_block_relationship_present

log = logging.getLogger(__name__)

MAX_PER_DAY_SAME_OPPONENT = 3
MAX_PENDING_RECEIVED = 10
STALE_PLAYING_HOURS = 24


def now_utc() -> datetime:
    return datetime.now(timezone.utc)


def _aware(value: datetime | None) -> datetime | None:
    if value is None:
        return None
    return value if value.tzinfo else value.replace(tzinfo=timezone.utc)


def question_count_for(weight: float) -> int:
    """Sempre 12 domande: il peso cambia i punti, non il numero di domande."""
    return gs.BASE_QUESTIONS


def outcome(points_a: int, points_b: int) -> tuple[int, int, str]:
    """(bonus A, bonus B, esito per A) con +25% al vincitore e +10% a testa in pareggio."""
    if points_a > points_b:
        return round(points_a * gs.WIN_BONUS_RATE), 0, 'win'
    if points_b > points_a:
        return 0, round(points_b * gs.WIN_BONUS_RATE), 'loss'
    return round(points_a * gs.DRAW_BONUS_RATE), round(points_b * gs.DRAW_BONUS_RATE), 'draw'


def accepts_challenges(db, user_id: int) -> bool:
    row = db.get(GamePlayerSettings, user_id)
    return True if row is None else bool(row.accept_challenges)


def _name(user: User | None) -> str:
    if user is None:
        return 'Utente'
    return f'{user.first_name or ""} {user.last_name or ""}'.strip() or 'Utente'


def _notify(db, user_id: int, title: str, message: str, actor_id: int | None) -> None:
    create_notification(db, user_id=user_id, notification_type='system', title=title, message=message[:500],
                        actor_user_id=actor_id, resource_type='user', resource_id=actor_id or user_id,
                        commit=False)


def _email(user: User | None, subject: str, text: str) -> None:
    if user is None or not user.email:
        return
    try:
        from services.mail_service import send_transactional_email
        send_transactional_email(to_email=user.email, subject=subject, text=text)
    except Exception:
        log.warning('Sfide: email a utente %s non inviata', user.id, exc_info=True)


# ---------------------------------------------------------------- materie

def subject_options(db, user: User) -> list[dict]:
    """Materie con domande dei percorsi dell'utente, con CFU e peso."""
    paths = db.query(UserAcademicPath.department_code, UserAcademicPath.course_code).filter(
        UserAcademicPath.user_id == user.id).all()
    seen, result = set(), []
    for department, course in paths:
        if not department or not course:
            continue
        for subject in quiz_subjects(department, course):
            key = (department.lower(), course.lower(), subject.lower())
            if key in seen:
                continue
            seen.add(key)
            cfu = gs.subject_cfu(db, department, course, subject)
            weight = gs.weight_for(cfu)
            result.append({'department': department, 'course': course, 'subject': subject, 'cfu': cfu,
                           'weight': weight, 'questions': question_count_for(weight)})
    return result


def resolve_subject(db, user: User, department: str | None, course: str | None, subject: str | None,
                    rng: random.Random | None = None) -> dict:
    """Materia scelta o, se manca, una a caso tra quelle dei percorsi dell'utente (o del corso indicato).
    Cultura generale «casuale»: domande di materie diverse mescolate, con il peso medio delle materie. Chi non ha
    un percorso gioca cultura generale «casuale»."""
    rng = rng or random.Random()
    if cp.is_mix(department, course, subject):
        weight = cp.mix_weight(db)
        return {'department': cp.DEPARTMENT, 'course': cp.COURSE, 'subject': cp.MIX_LABEL, 'cfu': None,
                'weight': weight, 'questions': question_count_for(weight), 'mix': True}
    if department and course and subject:
        if subject.strip().lower() not in {s.lower() for s in quiz_subjects(department, course)}:
            raise ValueError('Questa materia non ha domande a risposta multipla.')
        cfu = gs.subject_cfu(db, department, course, subject)
        weight = gs.weight_for(cfu)
        return {'department': department, 'course': course, 'subject': subject, 'cfu': cfu, 'weight': weight,
                'questions': question_count_for(weight)}
    options = subject_options(db, user)
    if department and course:
        options = [o for o in options if o['department'].lower() == department.lower()
                   and o['course'].lower() == course.lower()] or [
            {'department': department, 'course': course, 'subject': s} for s in quiz_subjects(department, course)]
    if not options:
        if not department and cp.materie():
            return resolve_subject(db, user, cp.DEPARTMENT, cp.COURSE, cp.RANDOM, rng)
        raise ValueError('Non ci sono materie con domande nel tuo percorso.')
    picked = rng.choice(options)
    return resolve_subject(db, user, picked['department'], picked['course'], picked['subject'])


def _label_for(questions: list[dict], scope: str) -> tuple[str, str, str]:
    """(materia, dipartimento, corso) del tentativo: una materia sola o l'etichetta del mix."""
    sources = sorted({(q['challenge_source']['department'], q['challenge_source']['course'],
                       q['challenge_source']['subject']) for q in questions if q.get('challenge_source')})
    if len(sources) == 1:
        department, course, subject = sources[0]
        return subject, department, course
    if scope == 'cultura':
        return cp.MIX_LABEL, cp.DEPARTMENT, cp.COURSE
    if scope == 'tutti':
        return cm.ALL_LABEL, cp.DEPARTMENT, cp.COURSE
    department, course, _ = sources[0] if sources else ('', '', '')
    return cm.UNIVERSITY_LABEL, department, course


def _attempt_with(db, user: User, questions: list[dict], scope: str) -> tuple[dict, dict]:
    """Tentativo da 12 domande già pesate (services/challenge_modes.py)."""
    if not questions:
        raise ValueError('Non ci sono domande disponibili per questa modalità.')
    label, department, course = _label_for(questions, scope)
    weights = [float(q.get('challenge_weight') or 1) for q in questions]
    weight = round(sum(weights) / len(weights), 2)
    attempt = _create_quiz_attempt(db, user, department=department, course=course, subject=label,
                                   questions=questions,
                                   time_limit_seconds=len(questions) * gs.DEFAULT_SECONDS_PER_QUESTION,
                                   execution_mode='simulation', external_activity_policy='disabled')
    chosen = {'department': department, 'course': course, 'subject': label, 'cfu': None, 'weight': weight,
              'questions': len(questions), 'scope': scope}
    return chosen, attempt


def _attempt_for_config(db, user: User, config: dict) -> tuple[dict, dict]:
    """Domande di chi propone la sfida."""
    if config['mode'] == 'casuale':
        questions = cm.draw_casual(db, user, config['scope'])
    else:
        questions = cm.draw_selected(db, config['selections'])
    return _attempt_with(db, user, questions, config['scope'])


def _attempt_for_reply(db, challenge: GameChallenge, user: User, selections: list[dict] | None) -> tuple[dict, dict]:
    """Domande di chi accetta: le stesse di chi ha sfidato (anche con «materia»: dal 7/12 le domande sono uguali
    per tutti e due). Resta il pari peso, che l'app per ora non propone."""
    config = challenge.config or {}
    scope = config.get('scope', 'cultura')
    source = db.get(QuizAttempt, challenge.challenger_attempt_id) if challenge.challenger_attempt_id else None
    snapshot = (source.questions_snapshot or []) if source is not None else []
    if config.get('mode') == 'casuale':
        if config.get('pick') == 'pari_peso':
            challenger = db.get(User, challenge.challenger_id)
            questions = cm.draw_matched(db, user, snapshot, cm.relation(db, challenger, user))
        else:
            questions = cm.draw_same(snapshot)
    else:
        questions = cm.draw_same(snapshot)
    if not questions:                    # tentativo di chi sfida non trovato: si estrae come proposto
        chosen = config.get('selections') or []
        questions = cm.draw_selected(db, chosen) if chosen else cm.draw_casual(db, user, scope)
    return _attempt_with(db, user, questions, scope)


def _new_attempt(db, user: User, chosen: dict) -> dict:
    if chosen.get('mix'):
        questions = cp.mixed_questions(chosen['questions'])
    else:
        questions = shuffle_filter(department=chosen['department'], course=chosen['course'],
                                   subject=chosen['subject'], selected_arguments=[],
                                   number_of_questions=chosen['questions'])
    if not questions:
        raise ValueError('Non ci sono domande disponibili per questa materia.')
    return _create_quiz_attempt(db, user, department=chosen['department'], course=chosen['course'],
                                subject=chosen['subject'], questions=questions,
                                time_limit_seconds=len(questions) * gs.DEFAULT_SECONDS_PER_QUESTION,
                                execution_mode='simulation', external_activity_policy='disabled')


# ---------------------------------------------------------------- creazione e risposta

def create_challenge(db, challenger: User, opponent_id: int, department: str | None, course: str | None,
                     subject: str | None, config: dict | None = None,
                     reply_to_id: int | None = None) -> tuple[GameChallenge, dict]:
    if opponent_id == challenger.id:
        raise ValueError('Non puoi sfidare te stesso.')
    opponent = db.query(User).filter(User.id == opponent_id, User.is_active.is_(True),
                                      User.email_verified_at.isnot(None)).first()
    if opponent is None:
        raise ValueError('L\'utente non è disponibile.')
    if is_block_relationship_present(db, challenger.id, opponent.id):
        raise PermissionError('Non puoi sfidare questo utente.')
    if not accepts_challenges(db, opponent.id):
        raise PermissionError('Questo utente non riceve sfide.')
    since = now_utc() - timedelta(days=1)
    same = db.query(func.count(GameChallenge.id)).filter(GameChallenge.challenger_id == challenger.id,
                                                         GameChallenge.opponent_id == opponent.id,
                                                         GameChallenge.created_at >= since).scalar() or 0
    if same >= MAX_PER_DAY_SAME_OPPONENT:
        raise PermissionError('Hai già sfidato questo utente 3 volte oggi: riprova domani.')
    waiting = db.query(func.count(GameChallenge.id)).filter(GameChallenge.opponent_id == opponent.id,
                                                            GameChallenge.status == 'pending').scalar() or 0
    if waiting >= MAX_PENDING_RECEIVED:
        raise PermissionError('Questo utente ha già molte sfide da giocare: riprova più tardi.')
    if config is not None:
        config = cm.normalize(config)
        if config.get('pick') == 'pari_peso' and not cm.pari_peso_possible(db, challenger, opponent):
            config['pick'] = 'stesse'          # nessuna materia con lo stesso peso: stesse domande
        chosen, attempt = _attempt_for_config(db, challenger, config)
    else:
        chosen = resolve_subject(db, challenger, department, course, subject)
        attempt = _new_attempt(db, challenger, chosen)
    challenge = GameChallenge(mode='async', challenger_id=challenger.id, opponent_id=opponent.id,
                              subjects=[{'player': 'challenger', **chosen}], weight=chosen['weight'],
                              question_ids=[], question_count=chosen['questions'],
                              seconds_per_question=gs.DEFAULT_SECONDS_PER_QUESTION, status='playing',
                              challenger_attempt_id=attempt['attempt_id'], config=config, reply_to_id=reply_to_id)
    db.add(challenge)
    db.commit()
    log.info('Sfide: %s sfida %s (%s, sfida %s)', challenger.id, opponent.id, chosen['subject'], challenge.id)
    return challenge, attempt


def accept_challenge(db, challenge: GameChallenge, user: User, department: str | None, course: str | None,
                     subject: str | None, selections: list[dict] | None = None) -> dict:
    if challenge.opponent_id != user.id or challenge.status != 'pending':
        raise ValueError('Questa sfida non è da giocare.')
    if challenge.opponent_attempt_id:
        attempt = db.get(QuizAttempt, challenge.opponent_attempt_id)
        if attempt is not None and attempt.status == 'in_progress':
            from services.quiz_attempt_service import _public_attempt
            return _public_attempt(attempt)
        raise ValueError('Hai già giocato questa sfida.')
    if gs.is_expired(challenge.expires_at):
        raise ValueError('La sfida è scaduta.')
    if challenge.config:
        chosen, attempt = _attempt_for_reply(db, challenge, user, selections)
    else:
        chosen = resolve_subject(db, user, department, course, subject)
        attempt = _new_attempt(db, user, chosen)
    challenge.subjects = [s for s in (challenge.subjects or []) if s.get('player') != 'opponent'] + [
        {'player': 'opponent', **chosen}]
    challenge.opponent_attempt_id = attempt['attempt_id']
    db.commit()
    return attempt


def counter_challenge(db, challenge: GameChallenge, user: User, config: dict) -> tuple[GameChallenge, dict]:
    """Cambia proposta: la sfida si chiude senza penalità e ne parte una nuova verso chi aveva sfidato, con la
    modalità proposta; chi la propone gioca per primo."""
    if challenge.opponent_id != user.id or challenge.status != 'pending' or challenge.opponent_attempt_id:
        raise ValueError('Questa sfida non si può più cambiare.')
    if gs.is_expired(challenge.expires_at):
        raise ValueError('La sfida è scaduta.')
    challenge.status = 'countered'
    challenge.completed_at = now_utc()
    _notify(db, challenge.challenger_id, 'Nuova proposta di sfida',
            f'{_name(user)} ha proposto un\'altra modalità.', user.id)
    db.flush()
    return create_challenge(db, user, challenge.challenger_id, None, None, None, config=config,
                            reply_to_id=challenge.id)


def decline_challenge(db, challenge: GameChallenge, user: User) -> None:
    if challenge.opponent_id != user.id or challenge.status != 'pending' or challenge.opponent_attempt_id:
        raise ValueError('Questa sfida non si può più rifiutare.')
    challenge.status = 'declined'
    challenge.completed_at = now_utc()
    _notify(db, challenge.challenger_id, 'Sfida rifiutata', f'{_name(user)} ha rifiutato la tua sfida.', user.id)
    db.commit()


# ---------------------------------------------------------------- consegna e risultato

def challenge_for_attempt(db, attempt_id: int) -> GameChallenge | None:
    return db.query(GameChallenge).filter(or_(GameChallenge.challenger_attempt_id == attempt_id,
                                              GameChallenge.opponent_attempt_id == attempt_id)).first()


def _attempt_points(db, attempt: QuizAttempt) -> tuple[int, int, int, float, int | None]:
    """(base, bonus velocità, corrette, peso, cfu) del tentativo di una sfida (tutte le corrette valgono)."""
    answers = db.query(QuizAttemptAnswer).filter(QuizAttemptAnswer.attempt_id == attempt.id).all()
    correct = sum(1 for a in answers if a.is_correct)
    weighted = cm.points(attempt.questions_snapshot or [], answers)
    if weighted is not None:
        # Modalità nuove: ogni domanda vale il suo peso (materia × difficoltà).
        base_value, correct, weight = weighted
        count = max(1, attempt.question_count or len(answers))
        per_question = (attempt.time_limit_seconds / count) if attempt.time_limit_seconds else gs.DEFAULT_SECONDS_PER_QUESTION
        speed = gs.speed_fraction(gs.average_seconds(answers, attempt.elapsed_seconds, count), per_question)
        base = round(base_value)
        return base, round(base * gs.MAX_SPEED_BONUS * max(0.0, min(1.0, speed))), correct, weight, None
    if cp.is_mix(attempt.department, attempt.course, attempt.subject):
        # «Casuale» di cultura generale: peso medio delle materie delle domande uscite.
        cfu, weight = None, cp.mix_weight(db, attempt.questions_snapshot or [])
    else:
        cfu = gs.subject_cfu(db, attempt.department, attempt.course, attempt.subject)
        weight = gs.weight_for(cfu)
    count = max(1, attempt.question_count or len(answers))
    per_question = (attempt.time_limit_seconds / count) if attempt.time_limit_seconds else gs.DEFAULT_SECONDS_PER_QUESTION
    average = gs.average_seconds(answers, attempt.elapsed_seconds, count)
    base, bonus = gs.points_for(correct, weight, gs.speed_fraction(average, per_question))
    return base, bonus, correct, weight, cfu


def _score_row(db, challenge: GameChallenge, user_id: int) -> GameScore | None:
    return (db.query(GameScore).filter(GameScore.challenge_id == challenge.id, GameScore.user_id == user_id,
                                       GameScore.source == 'challenge').first())


def on_attempt_completed(db, attempt: QuizAttempt) -> dict | None:
    """Chiamata alla consegna di un quiz: se fa parte di una sfida assegna i punti e, se serve, chiude la sfida."""
    challenge = challenge_for_attempt(db, attempt.id)
    if challenge is None or attempt.status != 'completed':
        return None
    existing = _score_row(db, challenge, attempt.user_id)
    if existing is None:
        base, bonus, correct, weight, cfu = _attempt_points(db, attempt)
        existing = GameScore(user_id=attempt.user_id, source='challenge', attempt_id=attempt.id,
                             challenge_id=challenge.id, subject=attempt.subject, cfu=cfu, weight=weight,
                             correct=correct, scored_questions=correct, base_points=base, speed_bonus=bonus,
                             multiplier=1, total=base + bonus)
        db.add(existing)
        gs.add_points(db, attempt.user_id, existing.total, 'challenge', f'sfida {challenge.id}')
        gs.after_quiz_badges(db, attempt, correct, weight, existing.speed_bonus, existing.base_points)
        from services.game_medals import after_attempt
        after_attempt(db, attempt)
        db.flush()
    if attempt.id == challenge.challenger_attempt_id and challenge.status == 'playing':
        challenge.status = 'pending'
        gs.bump_badge(db, challenge.challenger_id, 'challenger', 1)
        challenge.expires_at = now_utc() + timedelta(hours=gs.CHALLENGE_HOURS)
        challenger = db.get(User, challenge.challenger_id)
        opponent = db.get(User, challenge.opponent_id)
        _notify(db, challenge.opponent_id, f'{_name(challenger)} ti ha sfidato',
                f'Hai {gs.CHALLENGE_HOURS} ore per giocare: Esercitazione → Sfide.', challenge.challenger_id)
        db.commit()
        _email(opponent, f'StudentLab: {_name(challenger)} ti ha sfidato',
               f'{_name(challenger)} ti ha lanciato una sfida su StudentLab.\n'
               f'Hai {gs.CHALLENGE_HOURS} ore per giocare: apri StudentLab → Esercitazione → Sfide.')
    elif attempt.id == challenge.opponent_attempt_id and challenge.status == 'pending':
        _finish(db, challenge, fair_play=True)
    else:
        db.commit()
    return gs.score_data(existing)


def _finish(db, challenge: GameChallenge, fair_play: bool) -> None:
    a = _score_row(db, challenge, challenge.challenger_id)
    b = _score_row(db, challenge, challenge.opponent_id)
    points_a, points_b = (a.total if a else 0), (b.total if b else 0)
    bonus_a, bonus_b, result = outcome(points_a, points_b)
    for row, bonus in ((a, bonus_a), (b, bonus_b)):
        if row is not None and bonus:
            row.win_bonus = bonus
            row.total += bonus
            gs.add_points(db, row.user_id, bonus, 'challenge_bonus', f'sfida {challenge.id}')
    challenge.status = 'completed'
    challenge.completed_at = now_utc()
    challenge.winner_id = (challenge.challenger_id if result == 'win'
                           else challenge.opponent_id if result == 'loss' else None)
    if challenge.winner_id:
        gs.bump_badge(db, challenge.winner_id, 'wins', 1)
    if fair_play:
        gs.bump_badge(db, challenge.opponent_id, 'fair_play', 1)
    gs.bump_badge(db, challenge.challenger_id, 'friendship', 1, partner_id=challenge.opponent_id)
    gs.bump_badge(db, challenge.opponent_id, 'friendship', 1, partner_id=challenge.challenger_id)
    challenger, opponent = db.get(User, challenge.challenger_id), db.get(User, challenge.opponent_id)
    text = {'win': f'Ha vinto {_name(challenger)}', 'loss': f'Ha vinto {_name(opponent)}', 'draw': 'Pareggio'}[result]
    for user_id, actor in ((challenge.challenger_id, challenge.opponent_id),
                           (challenge.opponent_id, challenge.challenger_id)):
        _notify(db, user_id, 'Sfida conclusa', f'{text} ({points_a} – {points_b}).', actor)
    check_class_up(db, challenge.challenger_id)
    check_class_up(db, challenge.opponent_id)
    db.commit()


def _expire(db, challenge: GameChallenge) -> None:
    """Scaduta senza risposta: chi sfida vince con il bonus, l'avversario perde 10 × peso."""
    a = _score_row(db, challenge, challenge.challenger_id)
    if a is not None:
        bonus = round(a.total * gs.WIN_BONUS_RATE)
        a.win_bonus, a.total = bonus, a.total + bonus
        gs.add_points(db, challenge.challenger_id, bonus, 'challenge_bonus', f'sfida {challenge.id}')
    penalty = gs.penalty_for(challenge.weight)
    db.add(GameScore(user_id=challenge.opponent_id, source='challenge_penalty', challenge_id=challenge.id,
                     weight=challenge.weight, total=-penalty))
    gs.add_points(db, challenge.opponent_id, -penalty, 'challenge_penalty', f'sfida {challenge.id}')
    challenge.status = 'expired'
    challenge.completed_at = now_utc()
    challenge.winner_id = challenge.challenger_id
    gs.bump_badge(db, challenge.challenger_id, 'wins', 1)
    _notify(db, challenge.opponent_id, 'Sfida scaduta',
            f'Non hai giocato in tempo: −{penalty} punti.', challenge.challenger_id)
    _notify(db, challenge.challenger_id, 'Sfida vinta', 'L\'avversario non ha giocato in tempo.', challenge.opponent_id)
    check_class_up(db, challenge.challenger_id)
    check_class_up(db, challenge.opponent_id)


def process_due(db, limit: int = 50) -> None:
    """Scadenze e promemoria (24 h e 2 h prima). Si chiama quando qualcuno apre le sfide o il punteggio."""
    now = now_utc()
    due = (db.query(GameChallenge).filter(GameChallenge.status == 'pending', GameChallenge.expires_at.isnot(None),
                                          GameChallenge.expires_at <= now + timedelta(hours=24))
           .order_by(GameChallenge.expires_at).limit(limit).all())
    changed = False
    for challenge in due:
        expires = _aware(challenge.expires_at)
        if challenge.opponent_attempt_id:
            attempt = db.get(QuizAttempt, challenge.opponent_attempt_id)
            if attempt is not None and attempt.status == 'in_progress' and expires > now - timedelta(hours=1):
                continue          # sta giocando: tempo per finire
            if attempt is not None and attempt.status == 'completed':
                continue
        if expires <= now:
            _expire(db, challenge)
            changed = True
            continue
        left = expires - now
        sent = challenge.reminders_sent or 0
        if (sent < 1 and left <= timedelta(hours=24)) or (sent < 2 and left <= timedelta(hours=2)):
            hours = max(1, round(left.total_seconds() / 3600))
            opponent = db.get(User, challenge.opponent_id)
            _notify(db, challenge.opponent_id, 'Sfida in scadenza',
                    f'Ti restano circa {hours} ore per giocare la sfida.', challenge.challenger_id)
            challenge.reminders_sent = 2 if left <= timedelta(hours=2) else 1
            changed = True
            _email(opponent, 'StudentLab: la tua sfida sta per scadere',
                   f'Ti restano circa {hours} ore per giocare: StudentLab → Esercitazione → Sfide.')
    stale = (db.query(GameChallenge).filter(GameChallenge.status == 'playing',
                                            GameChallenge.created_at <= now - timedelta(hours=STALE_PLAYING_HOURS))
             .limit(limit).all())
    for challenge in stale:
        challenge.status = 'cancelled'
        challenge.completed_at = now
        changed = True
    if changed:
        db.commit()


# ---------------------------------------------------------------- elenco (stile chess.com)

def challenge_data(db, challenge: GameChallenge, viewer_id: int, users: dict[int, User]) -> dict:
    mine_is_challenger = challenge.challenger_id == viewer_id
    other_id = challenge.opponent_id if mine_is_challenger else challenge.challenger_id
    other = users.get(other_id)
    rows = {r.user_id: r for r in db.query(GameScore).filter(GameScore.challenge_id == challenge.id).all()}
    mine, theirs = rows.get(viewer_id), rows.get(other_id)
    subjects = {s.get('player'): s for s in (challenge.subjects or []) if isinstance(s, dict)}
    my_subject = subjects.get('challenger' if mine_is_challenger else 'opponent')
    other_subject = subjects.get('opponent' if mine_is_challenger else 'challenger')
    if challenge.status in ('completed', 'expired'):
        result = 'win' if challenge.winner_id == viewer_id else 'loss' if challenge.winner_id else 'draw'
    else:
        result = None
    to_play = (not mine_is_challenger and challenge.status == 'pending') or \
        (mine_is_challenger and challenge.status == 'playing')
    return {
        'id': challenge.id, 'mode': challenge.mode, 'status': challenge.status, 'result': result,
        'role': 'challenger' if mine_is_challenger else 'opponent', 'to_play': to_play,
        'other': {'id': other_id, 'name': _name(other), 'role': ('teacher' if (getattr(other, 'role', '') or '') == 'teacher' else 'student')},
        'my_subject': my_subject, 'other_subject': other_subject,
        'my_points': mine.total if mine else None, 'other_points': theirs.total if theirs else None,
        'my_correct': mine.correct if mine and mine.source == 'challenge' else None,
        'other_correct': theirs.correct if theirs and theirs.source == 'challenge' else None,
        'my_attempt_id': challenge.challenger_attempt_id if mine_is_challenger else challenge.opponent_attempt_id,
        'config': challenge.config, 'reply_to_id': challenge.reply_to_id,
        'can_review': mine is not None,
        'expires_at': challenge.expires_at.isoformat() if challenge.expires_at else None,
        'created_at': challenge.created_at.isoformat() if challenge.created_at else None,
        'completed_at': challenge.completed_at.isoformat() if challenge.completed_at else None,
    }


def list_challenges(db, user: User, limit: int = 100) -> list[dict]:
    rows = (db.query(GameChallenge).filter(or_(GameChallenge.challenger_id == user.id,
                                               GameChallenge.opponent_id == user.id),
                                           ~((GameChallenge.opponent_id == user.id) &
                                             (GameChallenge.status == 'playing')))
            .order_by(GameChallenge.created_at.desc()).limit(limit).all())
    ids = {r.challenger_id for r in rows} | {r.opponent_id for r in rows}
    users = {u.id: u for u in db.query(User).filter(User.id.in_(ids)).all()} if ids else {}
    return [challenge_data(db, r, user.id, users) for r in rows]


# ---------------------------------------------------------------- esito da rivedere

def _answers_for(db, attempt_id: int | None, fallback_weight: float) -> list[dict] | None:
    """Le domande di un tentativo concluso, nell'ordine in cui sono state date, con peso, punti e spiegazioni."""
    attempt = db.get(QuizAttempt, attempt_id) if attempt_id else None
    if attempt is None or attempt.status != 'completed':
        return None
    snapshot = [q for q in (attempt.questions_snapshot or []) if isinstance(q, dict)]
    rows = {str(a.question_id): a for a in
            db.query(QuizAttemptAnswer).filter(QuizAttemptAnswer.attempt_id == attempt.id).all()}
    items = []
    for q in snapshot:
        qid = str(q.get('id_question'))
        a = rows.get(qid)
        source = q.get('challenge_source') or {}
        weight = float(q.get('challenge_weight') or fallback_weight or 1)
        correct = bool(a is not None and a.is_correct)
        items.append({
            'question_id': qid,
            'text': (a.question_text if a is not None else q.get('text')) or '',
            'subject': source.get('subject') or attempt.subject,
            'argument': (a.argument if a is not None else None) or cm.argument_of(q),
            'weight': weight,
            'points': round(gs.POINTS_PER_CORRECT * weight) if correct else 0,
            'answered': bool(a is not None and a.is_answered),
            'correct': correct,
            'selected': a.selected_option_text if a is not None else None,
            'right': a.correct_option_text if a is not None else None,
            'formal_explanation': a.formal_explanation if a is not None else None,
            'informal_explanation': a.informal_explanation if a is not None else None,
            'selected_explanation': a.selected_answer_explanation if a is not None else None,
            'correct_explanation': a.correct_answer_explanation if a is not None else None,
            'response_explanation': q.get('question_response_explanation'),
        })
    return items


def challenge_result(db, challenge: GameChallenge, viewer: User) -> dict:
    """Esito da rivedere. Le domande dell'altro si vedono solo dopo aver giocato la propria parte."""
    mine_is_challenger = challenge.challenger_id == viewer.id
    other_id = challenge.opponent_id if mine_is_challenger else challenge.challenger_id
    my_attempt = challenge.challenger_attempt_id if mine_is_challenger else challenge.opponent_attempt_id
    their_attempt = challenge.opponent_attempt_id if mine_is_challenger else challenge.challenger_attempt_id
    mine = _answers_for(db, my_attempt, challenge.weight)
    if mine is None:
        raise ValueError('Gioca la sfida per vedere l\'esito.')
    theirs = _answers_for(db, their_attempt, challenge.weight)
    users = {u.id: u for u in db.query(User).filter(User.id.in_([challenge.challenger_id, challenge.opponent_id])).all()}
    rows = {r.user_id: r for r in db.query(GameScore).filter(GameScore.challenge_id == challenge.id,
                                                            GameScore.source == 'challenge').all()}

    def score(user_id: int) -> dict | None:
        row = rows.get(user_id)
        if row is None:
            return None
        return {'base': row.base_points, 'speed_bonus': row.speed_bonus, 'win_bonus': row.win_bonus,
                'total': row.total, 'correct': row.correct}

    pairs = [{'index': i + 1, 'mine': item, 'theirs': theirs[i] if theirs and i < len(theirs) else None}
             for i, item in enumerate(mine)]
    return {'challenge': challenge_data(db, challenge, viewer.id, users), 'pairs': pairs,
            'my_score': score(viewer.id), 'other_score': score(other_id), 'other_played': theirs is not None}
