// Esercitazioni: il punteggio dello studente (totale, posizione, punti della settimana).
// I punti arrivano dai quiz in modalità «Quiz» (correzione alla consegna) e dagli accessi giornalieri.
// Server: BE/routes/game.py (GET /game/me), regole in BE/services/game_scoring.py.
import 'package:flutter/material.dart';

import 'package:fe/theme/app_palette.dart';

import '../../services/api_service.dart';
import 'game_widgets.dart';

class GameScoreCard extends StatefulWidget {
  const GameScoreCard({super.key});

  @override
  State<GameScoreCard> createState() => _GameScoreCardState();
}

class _GameScoreCardState extends State<GameScoreCard> {
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic> data = await ApiService().getGameSummary();
      if (mounted) setState(() => _data = data);
    } catch (_) {
      // Senza punteggio la sezione funziona lo stesso.
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? data = _data;
    if (data == null) return const SizedBox.shrink();
    final p = context.palette;
    final int week = (data['week_points'] as num? ?? 0).toInt();
    final Map<String, dynamic>? cls = data['class'] is Map ? Map<String, dynamic>.from(data['class'] as Map) : null;
    final Widget score = Row(children: <Widget>[
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text('Il tuo punteggio', style: TextStyle(color: p.pureWhite.withValues(alpha: 0.6), fontSize: 12)),
        Text(formatPoints(data['points'] as num? ?? 0),
            style: TextStyle(color: p.adminAmber, fontSize: 30, fontWeight: FontWeight.w800)),
      ]),
      const Spacer(),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[
        Text('${data['rank'] ?? '-'}° in classifica',
            style: TextStyle(color: p.pureWhite, fontSize: 14, fontWeight: FontWeight.w600)),
        if (week > 0) Text('+$week questa settimana', style: TextStyle(color: p.adminGreen, fontSize: 12)),
      ]),
    ]);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.eleganceMidnight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.skyBlue.withValues(alpha: 0.2)),
      ),
      child: cls == null
          ? score
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              GestureDetector(
                onTap: () => showClassLadder(context, (cls['level'] as num? ?? 0).toInt()),
                child: ClassEmblem(
                    code: cls['code']?.toString() ?? '', material: cls['material']?.toString() ?? '', size: 64),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  score,
                  const SizedBox(height: 6),
                  _ClassProgress(cls: cls),
                ]),
              ),
            ]),
    );
  }
}

/// Classe attuale e cosa manca per la prossima: punti (barra), sfide vinte e badge.
class _ClassProgress extends StatelessWidget {
  const _ClassProgress({required this.cls});

  final Map<String, dynamic> cls;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final String material = cls['material']?.toString() ?? '';
    final Map<String, dynamic>? next = cls['next'] is Map ? Map<String, dynamic>.from(cls['next'] as Map) : null;
    final List<Widget> children = <Widget>[
      Text('${cls['name'] ?? ''}',
          style: TextStyle(color: materialColors(material)[0], fontSize: 14, fontWeight: FontWeight.w800)),
    ];
    if (next != null) {
      final String nextMaterial = next['material']?.toString() ?? '';
      final double progress = (next['progress'] as num? ?? 0).toDouble();
      final int pointsMissing = (next['points_missing'] as num? ?? 0).toInt();
      final int winsMissing = (next['wins_missing'] as num? ?? 0).toInt();
      final int wins = (next['wins'] as num? ?? 0).toInt();
      children.addAll(<Widget>[
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: Container(
            height: 8,
            color: p.pureWhite.withValues(alpha: 0.08),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: progress.clamp(0.0, 1.0).toDouble(),
              child: Container(
                decoration: BoxDecoration(gradient: LinearGradient(colors: materialColors(nextMaterial))),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
            pointsMissing > 0
                ? '${formatPoints(pointsMissing)} punti a ${next['name']}'
                : 'Punti raggiunti per ${next['name']}',
            style: TextStyle(color: p.pureWhite.withValues(alpha: 0.6), fontSize: 12)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
          if (wins > 0) _Need(ok: winsMissing == 0, text: 'Sfide vinte ${wins - winsMissing}/$wins'),
          for (final dynamic b in (next['badges'] as List? ?? const <dynamic>[]))
            if (b is Map) _Need(ok: b['ok'] == true, text: classRequirementText(b, progress: true)),
        ]),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}

class _Need extends StatelessWidget {
  const _Need({required this.ok, required this.text});

  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: p.brandNightBlue,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: ok ? p.adminGreen.withValues(alpha: 0.5) : p.skyBlue.withValues(alpha: 0.15)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
        Icon(ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
            size: 13, color: ok ? p.adminGreen : p.pureWhite.withValues(alpha: 0.6)),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(color: ok ? p.adminGreen : p.pureWhite.withValues(alpha: 0.85), fontSize: 11.5)),
      ]),
    );
  }
}
