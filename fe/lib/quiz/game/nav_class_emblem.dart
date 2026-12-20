// Barra in alto: lo stemma della tua classe, a destra della foto profilo. Toccandolo si apre la Classifica
// (solo quella della tua classe). Server: GET /game/me (BE/routes/game.py).
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import 'badges_leaderboard_page.dart';
import 'game_widgets.dart';

class NavClassEmblem extends StatefulWidget {
  const NavClassEmblem({super.key, this.size = 34});

  final double size;

  @override
  State<NavClassEmblem> createState() => _NavClassEmblemState();
}

class _NavClassEmblemState extends State<NavClassEmblem> {
  Map<String, dynamic>? _cls;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic> data = await ApiService().getGameSummary();
      if (mounted && data['class'] is Map) {
        setState(() => _cls = Map<String, dynamic>.from(data['class'] as Map));
      }
    } catch (_) {
      // Senza punteggio la barra resta com'è.
    }
  }

  Future<void> _open() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BadgesLeaderboardPage()));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? cls = _cls;
    if (cls == null) return const SizedBox.shrink();
    return Tooltip(
      message: '${cls['name'] ?? ''} · Classifica',
      child: InkWell(
        onTap: _open,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: ClassEmblem(
            code: cls['code']?.toString() ?? '',
            material: cls['material']?.toString() ?? '',
            size: widget.size,
          ),
        ),
      ),
    );
  }
}
