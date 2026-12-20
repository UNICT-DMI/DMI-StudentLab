// Badge e classifica: i tuoi 9 badge e la classifica generale, del dipartimento o del corso.
// Ora solo la classifica, con il tuo punteggio: i badge si vedono nel profilo. Server: GET /game/leaderboard?scope=all|department|course.
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../social/news/widgets/private_news_widgets.dart' show PrivateNewsStateView;
import '../../theme/nightTheme.dart';
import 'game_score_card.dart';
import 'game_widgets.dart';

class BadgesLeaderboardPage extends StatefulWidget {
  const BadgesLeaderboardPage({super.key});

  @override
  State<BadgesLeaderboardPage> createState() => _BadgesLeaderboardPageState();
}

class _BadgesLeaderboardPageState extends State<BadgesLeaderboardPage> {
  final ApiService _api = ApiService();
  List<Map<String, dynamic>>? _board;
  Map<String, dynamic>? _cls;
  String _scope = 'all';
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBoard();
    _api.getGameSummary().then((Map<String, dynamic> data) {
      if (mounted && data['class'] is Map) setState(() => _cls = Map<String, dynamic>.from(data['class'] as Map));
    }).catchError((Object _) {});
  }

  Future<void> _loadBoard() async {
    setState(() {
      _board = null;
      _error = null;
    });
    try {
      final List<Map<String, dynamic>> rows = await _api.getLeaderboard(scope: _scope);
      if (mounted) setState(() => _board = rows);
    } catch (error) {
      if (mounted) setState(() => _error = gameError(error, 'Classifica non disponibile'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: const Text('Classifica'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Aggiorna',
            onPressed: _loadBoard,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: gameBody(ListView(padding: const EdgeInsets.all(16), children: <Widget>[
          const GameScoreCard(),
          _section('Classifica', Icons.leaderboard_outlined, _boardBody()),
        ]), maxWidth: 760),
      ),
    );
  }

  Widget _section(String title, IconData icon, Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.10)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          if (_cls != null)
            ClassEmblem(code: _cls!['code']?.toString() ?? '', material: _cls!['material']?.toString() ?? '', size: 26)
          else
            Icon(icon, color: AppColors.skyBlue, size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: Text(_cls != null ? '$title · ${_cls!['name']}' : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.pureWhite, fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 14),
        child,
      ]),
    );
  }

  Widget _boardBody() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
      Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
        for (final MapEntry<String, String> e in const <String, String>{
          'all': 'Generale',
          'department': 'Dipartimento',
          'course': 'Corso',
        }.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: _scope == e.key,
            onSelected: (_) {
              if (_scope == e.key) return;
              setState(() => _scope = e.key);
              _loadBoard();
            },
          ),
      ]),
      const SizedBox(height: 12),
      if (_error != null)
        PrivateNewsStateView(icon: Icons.error_outline_rounded, title: 'Classifica non disponibile', message: _error!)
      else if (_board == null)
        const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
      else if (_board!.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Center(
            child: Text('Nessun punteggio', style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55))),
          ),
        )
      else
        for (final Map<String, dynamic> row in _board!) _BoardRow(row: row),
    ]);
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({required this.row});

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final int position = (row['position'] as num? ?? 0).toInt();
    final bool me = row['me'] == true;
    final String name = row['name']?.toString() ?? '';
    final Color medal = position == 1
        ? AppColors.amber
        : position == 2
            ? const Color(0xFFC9D1DB)
            : position == 3
                ? const Color(0xFFCD8A4E)
                : AppColors.pureWhite.withValues(alpha: 0.55);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: me ? AppColors.socialBlue.withValues(alpha: 0.12) : AppColors.brandNightBlue.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
            color: me ? AppColors.socialBlue.withValues(alpha: 0.30) : AppColors.skyBlue.withValues(alpha: 0.06)),
      ),
      child: Row(children: <Widget>[
        SizedBox(
          width: 34,
          child: Text('$position°', style: TextStyle(color: medal, fontWeight: FontWeight.w800, fontSize: 14)),
        ),
        userAvatar(row['role'], radius: 16),
        const SizedBox(width: 10),
        Expanded(
          child: Text(me ? '$name (tu)' : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.pureWhite, fontWeight: me ? FontWeight.w800 : FontWeight.w600, fontSize: 13)),
        ),
        Text(formatPoints(row['points'] as num? ?? 0),
            style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w800, fontSize: 14)),
      ]),
    );
  }
}
