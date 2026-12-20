// Profilo: badge delle Esercitazioni e delle sfide (stile GitHub). Sul tuo profilo anche quelli da
// sbloccare (versione precedente). Ora: la classe (stemma nel suo materiale) e sotto i badge ottenuti,
// in fila sotto l'intestazione, senza titolo né linee.
// Tocca un badge per il dettaglio. Server: GET /game/badges/{user_id} (BE/routes/game_challenges.py).
// Qui c'è anche il pulsante «Sfida» che sta accanto a «Contatta» sul profilo degli altri.
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'game_widgets.dart';
import 'challenge_setup_page.dart';

class GameBadgesSection extends StatefulWidget {
  const GameBadgesSection({super.key, required this.userId});

  final int userId;

  @override
  State<GameBadgesSection> createState() => _GameBadgesSectionState();
}

class _GameBadgesSectionState extends State<GameBadgesSection> {
  List<Map<String, dynamic>> _badges = <Map<String, dynamic>>[];
  Map<String, dynamic>? _class;

  @override
  void initState() {
    super.initState();
    ApiService().getGameBadgeProfile(widget.userId).then((Map<String, dynamic> data) {
      final List<Map<String, dynamic>> earned = (data['badges'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((Map item) => Map<String, dynamic>.from(item))
          .where((Map<String, dynamic> b) => (b['level'] as num? ?? 0) > 0)
          .toList()
        ..sort((Map<String, dynamic> a, Map<String, dynamic> b) {
          final int byLevel = (b['level'] as num).compareTo(a['level'] as num);
          return byLevel != 0 ? byLevel : (b['count'] as num? ?? 0).compareTo(a['count'] as num? ?? 0);
        });
      if (!mounted) return;
      setState(() {
        _badges = earned;
        _class = data['class'] is Map ? Map<String, dynamic>.from(data['class'] as Map) : null;
      });
    }).catchError((Object _) {
      // Senza badge il profilo funziona lo stesso.
    });
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? cls = _class;
    if (_badges.isEmpty && cls == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        if (cls != null) ClassPill(data: cls),
        if (_badges.isNotEmpty) ...<Widget>[
          if (cls != null) const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            for (final Map<String, dynamic> badge in _badges) GameBadgeMedal(badge: badge, size: 52),
          ]),
        ],
      ]),
    );
  }
}

/// «Sfida» accanto a «Contatta»: stessa forma, contorno invece del pieno.
class ChallengeUserButton extends StatelessWidget {
  const ChallengeUserButton({super.key, required this.userId, required this.userName, this.userRole});

  final int userId;
  final String userName;
  final String? userRole;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ChallengeSetupPage(opponentId: userId, opponentName: userName, opponentRole: userRole),
      )),
      icon: const Icon(Icons.sports_kabaddi_outlined),
      label: const Text('Sfida'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.pureWhite,
        side: BorderSide(color: AppColors.socialBlue),
        padding: const EdgeInsets.symmetric(vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    );
  }
}
