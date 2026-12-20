// Esito di una sfida da rivedere: i punti compaiono una domanda alla volta, poi il totale con i bonus.
// Ogni coppia mostra la tua domanda e quella dell'avversario (stessa posizione, stesso peso nel pari peso),
// le risposte e, aprendo «Spiegazione», le spiegazioni come nell'esercitazione.
// Server: GET /game/challenge-modes/challenges/{id}/result.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../social/news/widgets/private_news_widgets.dart' show PrivateNewsStateView;
import '../../theme/nightTheme.dart';
import 'game_widgets.dart';

class ChallengeResultPage extends StatefulWidget {
  const ChallengeResultPage({super.key, required this.challengeId, this.loader});

  final int challengeId;

  /// Esito letto da un'altra rotta con la stessa forma (sfide degli ospiti: guest_challenges_page.dart).
  final Future<Map<String, dynamic>> Function()? loader;

  @override
  State<ChallengeResultPage> createState() => _ChallengeResultPageState();
}

class _ChallengeResultPageState extends State<ChallengeResultPage> {
  static const Duration _step = Duration(milliseconds: 550);

  final ApiService _api = ApiService();
  Map<String, dynamic>? _data;
  String? _error;
  int _revealed = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  List<Map<String, dynamic>> get _pairs => (_data?['pairs'] as List? ?? const <dynamic>[])
      .whereType<Map>()
      .map((Map item) => Map<String, dynamic>.from(item))
      .toList();

  Future<void> _load() async {
    try {
      final Map<String, dynamic> data =
          widget.loader != null ? await widget.loader!() : await _api.getChallengeResult(widget.challengeId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _revealed = 0;
      });
      _timer?.cancel();
      _timer = Timer.periodic(_step, (Timer timer) {
        if (!mounted || _revealed >= _pairs.length) {
          timer.cancel();
          return;
        }
        setState(() => _revealed += 1);
      });
    } catch (error) {
      if (mounted) setState(() => _error = gameError(error, 'Esito non disponibile'));
    }
  }

  void _skip() {
    _timer?.cancel();
    setState(() => _revealed = _pairs.length);
  }

  int _sum(String side) {
    int total = 0;
    final List<Map<String, dynamic>> pairs = _pairs;
    for (int i = 0; i < _revealed && i < pairs.length; i++) {
      final Map? item = pairs[i][side] as Map?;
      total += (item?['points'] as num?)?.toInt() ?? 0;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? data = _data;
    final Map? challenge = data?['challenge'] as Map?;
    final String name = (challenge?['other'] as Map?)?['name']?.toString() ?? 'Avversario';
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: const Text('Esito'),
        actions: <Widget>[
          if (data != null && _revealed < _pairs.length)
            TextButton(onPressed: _skip, child: Text('Salta', style: TextStyle(color: AppColors.pureWhite))),
        ],
      ),
      body: SafeArea(
        child: _error != null
            ? PrivateNewsStateView(icon: Icons.error_outline_rounded, title: 'Esito non disponibile', message: _error!)
            : data == null
                ? const Center(child: CircularProgressIndicator())
                : gameBody(
                    RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: <Widget>[
                        _scoreboard(data, name),
                        const SizedBox(height: 14),
                        for (int i = 0; i < _pairs.length && i < _revealed; i++) _PairCard(pair: _pairs[i], otherName: name),
                      ]),
                    ),
                    maxWidth: 860,
                  ),
      ),
    );
  }

  Widget _scoreboard(Map<String, dynamic> data, String name) {
    final bool done = _revealed >= _pairs.length;
    final bool otherPlayed = data['other_played'] == true;
    final Map? mine = data['my_score'] as Map?;
    final Map? theirs = data['other_score'] as Map?;
    final Map? challenge = data['challenge'] as Map?;
    final String? result = challenge?['result']?.toString();
    final String headline = !done
        ? ''
        : result == 'win'
            ? 'Hai vinto'
            : result == 'loss'
                ? 'Hai perso'
                : result == 'draw'
                    ? 'Pareggio'
                    : '';
    final int myValue = done ? ((mine?['total'] as num?)?.toInt() ?? _sum('mine')) : _sum('mine');
    final int otherValue = done ? ((theirs?['total'] as num?)?.toInt() ?? _sum('theirs')) : _sum('theirs');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.2)),
      ),
      child: Column(children: <Widget>[
        if (headline.isNotEmpty) ...<Widget>[
          Text(headline,
              style: TextStyle(
                  color: result == 'win'
                      ? AppColors.greenAccent
                      : result == 'loss'
                          ? AppColors.redAccent
                          : AppColors.skyBlue,
                  fontSize: 19,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
        ],
        Row(children: <Widget>[
          Expanded(child: _total('Tu', myValue, myAvatar(radius: 20))),
          Text('VS', style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w900)),
          Expanded(
              child: _total(name.split(' ').first, otherPlayed ? otherValue : null,
                  userAvatar((challenge?['other'] as Map?)?['role'], radius: 20))),
        ]),
        if (done && mine != null) ...<Widget>[
          const SizedBox(height: 10),
          Text(_bonusText(mine),
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 11.5)),
        ],
      ]),
    );
  }

  String _bonusText(Map score) {
    final int speed = (score['speed_bonus'] as num?)?.toInt() ?? 0;
    final int win = (score['win_bonus'] as num?)?.toInt() ?? 0;
    return <String>[
      'Domande ${formatPoints(score['base'] as num? ?? 0)}',
      if (speed > 0) 'Velocità +$speed',
      if (win > 0) 'Bonus +$win',
    ].join(' · ');
  }

  Widget _total(String who, int? value, Widget avatar) {
    return Column(children: <Widget>[
      avatar,
      const SizedBox(height: 6),
      Text(who,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 13)),
      TweenAnimationBuilder<double>(
        tween: Tween<double>(end: (value ?? 0).toDouble()),
        duration: const Duration(milliseconds: 420),
        builder: (BuildContext context, double shown, Widget? child) => Text(
          value == null ? '—' : formatPoints(shown.round()),
          style: TextStyle(color: AppColors.amber, fontSize: 26, fontWeight: FontWeight.w800),
        ),
      ),
    ]);
  }
}

class _PairCard extends StatelessWidget {
  const _PairCard({required this.pair, required this.otherName});

  final Map<String, dynamic> pair;
  final String otherName;

  @override
  Widget build(BuildContext context) {
    final Map? mine = pair['mine'] as Map?;
    final Map? theirs = pair['theirs'] as Map?;
    final num weight = (mine?['weight'] as num?) ?? 1;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      builder: (BuildContext context, double t, Widget? child) =>
          Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child)),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.eleganceMidnight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.12)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Row(children: <Widget>[
            Text('Domanda ${pair['index']}',
                style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 12)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('peso ${weightLabel(weight).replaceFirst('×', '')}',
                  style: TextStyle(color: AppColors.amber, fontSize: 11.5, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (BuildContext context, BoxConstraints box) {
            final Widget left = _side('Tu', mine);
            final Widget right = _side(otherName.split(' ').first, theirs);
            if (box.maxWidth < 420) {
              return Column(children: <Widget>[left, const SizedBox(height: 8), right]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Expanded(child: left),
              const SizedBox(width: 8),
              Expanded(child: right),
            ]);
          }),
        ]),
      ),
    );
  }

  Widget _side(String who, Map? item) {
    if (item == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: AppColors.brandNightBlue, borderRadius: BorderRadius.circular(12)),
        child: Text('$who · —', style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.5), fontSize: 12)),
      );
    }
    final bool correct = item['correct'] == true;
    final bool answered = item['answered'] == true;
    final int points = (item['points'] as num?)?.toInt() ?? 0;
    final String meta = <String>[
      subjectLabel(item['subject']),
      if ((item['argument']?.toString() ?? '').isNotEmpty) item['argument'].toString(),
    ].join(' · ');
    final Color color = correct ? AppColors.greenAccent : AppColors.redAccent;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.brandNightBlue, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          Expanded(
            child: Text('$who · $meta',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 10.5)),
          ),
          Text(correct ? '+$points' : '0', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
        ]),
        const SizedBox(height: 4),
        Text(item['text']?.toString() ?? '', style: TextStyle(color: AppColors.pureWhite, fontSize: 12.5, height: 1.35)),
        const SizedBox(height: 6),
        Text(
          answered ? '${correct ? '✓' : '✗'} ${item['selected'] ?? ''}' : '✗ Nessuna risposta',
          style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
        ),
        if (!correct && (item['right']?.toString() ?? '').isNotEmpty)
          Text('✓ ${item['right']}',
              style: TextStyle(color: AppColors.greenAccent.withValues(alpha: 0.85), fontSize: 11.5)),
        Theme(
          data: ThemeData(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 4),
            iconColor: AppColors.skyBlue,
            collapsedIconColor: AppColors.skyBlue,
            title: Text('Spiegazione', style: TextStyle(color: AppColors.skyBlue, fontSize: 12, fontWeight: FontWeight.w700)),
            children: <Widget>[
              _explanation('Definizione formale', item['formal_explanation']),
              _explanation('In parole semplici', item['informal_explanation']),
              _explanation('Perché', item['response_explanation'] ?? item['correct_explanation']),
              if (!correct) _explanation('La tua risposta', item['selected_explanation']),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _explanation(String title, Object? text) {
    final String value = text?.toString().trim() ?? '';
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text(title, style: TextStyle(color: AppColors.amber, fontSize: 11.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.85), fontSize: 12, height: 1.4)),
      ]),
    );
  }
}
