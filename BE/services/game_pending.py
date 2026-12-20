"""Punti, badge, medaglie, classe e sfide calcolati DOPO la consegna, non durante.

La consegna di un quiz salva e corregge soltanto, così risponde subito. Il resto si calcola qui, la prima
volta che lo studente apre il punteggio, la classifica, le sfide o il profilo (o un altro quiz dopo).
È sicuro farlo più volte: ogni quiz dà punti una sola volta.
"""
import logging
from datetime import datetime, timedelta, timezone

from sqlalchemy.orm import Session

log = logging.getLogger(__name__)

LOOKBACK_DAYS = 3
MAX_PER_CALL = 10


def process_pending(db: Session, user_id: int) -> int:
    """Calcola i quiz consegnati dell'utente che non hanno ancora i punti. Ritorna quanti ne ha fatti."""
    from models.game import GameScore
    from models.quiz_attempt import QuizAttempt
    from services.game_challenges import challenge_for_attempt, on_attempt_completed
    from services.game_scoring import SCORED_MODES, award_practice
    since = datetime.now(timezone.utc) - timedelta(days=LOOKBACK_DAYS)
    scored = db.query(GameScore.attempt_id).filter(GameScore.user_id == user_id, GameScore.attempt_id.isnot(None))
    attempts = (db.query(QuizAttempt)
                .filter(QuizAttempt.user_id == user_id, QuizAttempt.status == 'completed',
                        QuizAttempt.execution_mode.in_(SCORED_MODES), QuizAttempt.completed_at >= since,
                        ~QuizAttempt.id.in_(scored))
                .order_by(QuizAttempt.completed_at.asc()).limit(MAX_PER_CALL).all())
    done = 0
    for attempt in attempts:
        try:
            if challenge_for_attempt(db, attempt.id) is not None:
                on_attempt_completed(db, attempt)
            else:
                if award_practice(db, attempt) is None:
                    # niente punti da dare (es. nessuna risposta a scelta multipla): segno comunque il quiz
                    db.add(GameScore(user_id=user_id, source='practice', attempt_id=attempt.id, total=0))
                    db.commit()
            done += 1
        except Exception:
            db.rollback()
            log.exception('Punteggio: quiz %s non calcolato (riprovo alla prossima apertura)', attempt.id)
    return done
