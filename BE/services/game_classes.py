"""Classi dello studente: da Matricola a Dottore di ricerca, nei materiali dal più fragile al più duro.

Per entrare in una classe servono tre cose insieme:
- i punti totali (soglia sotto);
- le sfide vinte: una ogni WIN_EVERY_POINTS punti di soglia (il «peso» della classe);
- per Dottorando e Dottore di ricerca anche un numero di medaglie e di titoli (services/game_medals.py).
Si sale una classe alla volta, senza saltarne. La classe raggiunta si salva in
game_player_settings.rank_level, così la classifica mostra solo chi è nella tua stessa classe.
Le soglie stanno solo qui: cambiarle non tocca i punti di nessuno.
"""
import logging

from sqlalchemy.orm import Session

from models.game import GameBadge, GamePlayerSettings
from models.user_engagement import UserEngagement

log = logging.getLogger(__name__)

WIN_EVERY_POINTS = 10_000

# codice, nome, materiale, punti, richieste extra {'medals': quante medaglie, 'titles': quanti titoli}
CLASSES = (
    ('matricola', 'Matricola', 'Argilla', 0, {}),
    ('primo_anno', 'Studente del primo anno', 'Legno', 50_000, {}),
    ('secondo_anno', 'Studente del secondo anno', 'Rame', 150_000, {}),
    ('laureando', 'Laureando', 'Bronzo', 300_000, {}),
    ('dottore', 'Dottore', 'Ferro', 320_000, {}),
    ('magistrale', 'Studente magistrale', 'Acciaio', 420_000, {}),
    ('dottore_magistrale', 'Dottore magistrale', 'Titanio', 570_000, {}),
    ('dottorando', 'Dottorando', 'Zaffiro', 770_000, {'medals': 10, 'titles': 1}),
    ('dottore_ricerca', 'Dottore di ricerca', 'Diamante', 1_020_000, {'medals': 25, 'titles': 3}),
)


def wins_for(points: int) -> int:
    return points // WIN_EVERY_POINTS


EXTRA_NAMES = {'medals': 'Medaglie', 'titles': 'Titoli'}


def class_info(index: int) -> dict:
    code, name, material, points, extra = CLASSES[index]
    return {'level': index, 'code': code, 'name': name, 'material': material, 'points': points,
            'wins': wins_for(points),
            'badges': [{'code': c, 'name': EXTRA_NAMES.get(c, c), 'level': 1, 'level_name': '', 'count': n}
                       for c, n in extra.items()]}


def ladder() -> list[dict]:
    return [class_info(i) for i in range(len(CLASSES))]


def _player(db: Session, user_id: int, counts: dict | None = None) -> tuple[int, int, dict[str, int]]:
    """(punti, sfide vinte, {'medals': medaglie ottenute, 'titles': titoli ottenuti})."""
    from services.game_medals import counts as medal_counts
    engagement = db.get(UserEngagement, user_id)
    points = (engagement.points if engagement else 0) or 0
    medals, titles = medal_counts(db, user_id)
    levels = {'medals': medals, 'titles': titles}
    if counts is not None:
        counts.update(levels)
    wins = db.query(GameBadge.count).filter(GameBadge.user_id == user_id, GameBadge.code == 'wins',
                                            GameBadge.partner_user_id.is_(None)).scalar() or 0
    return points, int(wins), levels


def _meets(index: int, points: int, wins: int, levels: dict[str, int]) -> bool:
    _, _, _, need_points, badges = CLASSES[index]
    return (points >= need_points and wins >= wins_for(need_points)
            and all(levels.get(code, 0) >= lv for code, lv in badges.items()))


def level_for(points: int, wins: int, levels: dict[str, int]) -> int:
    level = 0
    while level + 1 < len(CLASSES) and _meets(level + 1, points, wins, levels):
        level += 1
    return level


def class_summary(db: Session, user_id: int) -> dict:
    """Classe attuale e cosa manca per la prossima (punti, vittorie, badge)."""
    counts: dict[str, int] = {}
    points, wins, levels = _player(db, user_id, counts)
    level = level_for(points, wins, levels)
    data = class_info(level)
    if level + 1 < len(CLASSES):
        nxt = class_info(level + 1)
        prev_points = CLASSES[level][3]
        span = max(1, nxt['points'] - prev_points)
        nxt['points_missing'] = max(0, nxt['points'] - points)
        nxt['wins_missing'] = max(0, nxt['wins'] - wins)
        nxt['progress'] = round(max(0.0, min(1.0, (points - prev_points) / span)), 3)
        for badge in nxt['badges']:
            badge['have_count'] = counts.get(badge['code'], 0)
            badge['have'] = badge['have_count']
            badge['ok'] = badge['have_count'] >= badge['count']
        data['next'] = nxt
    else:
        data['next'] = None
    data['my_points'] = points
    data['my_wins'] = wins
    return data


def stored_level(db: Session, user_id: int) -> int:
    row = db.get(GamePlayerSettings, user_id)
    return (row.rank_level or 0) if row else 0


def check_class_up(db: Session, user_id: int) -> int:
    """Aggiorna la classe salvata; se sale manda la notifica. Non fa commit (lo fa chi chiama)."""
    points, wins, levels = _player(db, user_id)
    level = level_for(points, wins, levels)
    row = db.get(GamePlayerSettings, user_id)
    if row is None:
        row = GamePlayerSettings(user_id=user_id, accept_challenges=True, rank_level=0)
        db.add(row)
        db.flush()
    before = row.rank_level or 0
    if level != before:
        row.rank_level = level
        if level > before:
            try:
                from services.notification import create_notification
                create_notification(db, user_id=user_id, notification_type='system',
                                    title=f'Sei diventato {CLASSES[level][1]} 🎓',
                                    message=f'Nuova classe: {CLASSES[level][1]}.',
                                    actor_user_id=None, resource_type='user', resource_id=user_id, commit=False)
            except Exception:
                log.warning('Classi: notifica per %s non creata', user_id, exc_info=True)
    return level
