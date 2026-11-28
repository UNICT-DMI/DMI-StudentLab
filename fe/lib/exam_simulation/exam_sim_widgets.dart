import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:fe/theme/app_palette.dart';
import 'package:fe/widgets/studentlab_ui/studentlab_ui.dart';

import 'exam_sim_models.dart';

/// Larghezze a cui cambia la disposizione (telefono · tablet · computer).
class ExamSimBreakpoints {
  const ExamSimBreakpoints._();
  static const double tablet = 700;
  static const double desktop = 1000;

  static int gridColumns(double width) {
    if (width < 600) return 1;
    if (width < 900) return 2;
    if (width < 1250) return 3;
    return 4;
  }
}

/// Cronometro ad anello: si riempie con il tempo trascorso.
/// Il colore passa ad ambra negli ultimi 10 minuti e a corallo oltre il limite.
class ExamSimTimerRing extends StatelessWidget {
  final int elapsedSeconds;
  final int durationSeconds;
  final double size;

  const ExamSimTimerRing({
    super.key,
    required this.elapsedSeconds,
    required this.durationSeconds,
    this.size = 140,
  });

  static Color colorFor(AppPalette p, int elapsed, int duration) {
    if (elapsed > duration) return p.adminCoral;
    if (duration - elapsed <= 600) return p.adminAmber;
    return p.skyBlue;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final double progress = durationSeconds <= 0 ? 0 : (elapsedSeconds / durationSeconds).clamp(0.0, 1.0);
    final Color color = colorFor(p, elapsedSeconds, durationSeconds);
    return Semantics(
      label: 'Tempo trascorso ${examSimMinutesLabel(elapsedSeconds)} su ${examSimMinutesLabel(durationSeconds)}',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            progress: progress,
            color: color,
            track: p.pureWhite.withValues(alpha: 0.08),
            stroke: size * 0.072,
          ),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Text(examSimClock(elapsedSeconds),
                  style: SlText.mono(p, size: size * 0.19, color: p.pureWhite, weight: FontWeight.w700)),
              Text('di ${examSimClock(durationSeconds)}', style: SlText.muted(p).copyWith(fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color track;
  final double stroke;

  _RingPainter({required this.progress, required this.color, required this.track, required this.stroke});

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = (math.min(size.width, size.height) - stroke) / 2;
    final Paint base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, base);
    if (progress <= 0) return;
    final Paint arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2, 2 * math.pi * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track || old.stroke != stroke;
}

/// Pillola piccola per temi e file.
class ExamSimChip extends StatelessWidget {
  final String label;
  final SlTone? tone;

  const ExamSimChip(this.label, {super.key, this.tone});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Color? c = tone?.resolve(p);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c == null ? p.pureWhite.withValues(alpha: 0.08) : c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: TextStyle(
              color: c ?? p.pureWhite.withValues(alpha: 0.82), fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

/// Scheda di una prova nell'elenco della materia.
class ExamSimCard extends StatelessWidget {
  final ExamSim sim;
  final VoidCallback onTap;

  const ExamSimCard({super.key, required this.sim, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final String? when = sim.examDate == null
        ? null
        : <String>[
            examSimLongDate(sim.examDate!),
            if (sim.sessionLabel.isNotEmpty) sim.sessionLabel,
          ].join(' · ');
    return Material(
      color: p.eleganceDeepNavy,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.pureWhite.withValues(alpha: 0.08)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Expanded(
                child: Text(sim.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.pureWhite, fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Text('${sim.durationMinutes} min', style: SlText.muted(p)),
            ]),
            if (when != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(when,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: sim.category.tone.resolve(p), fontSize: 12)),
            ],
            if (sim.topics.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(sim.topics.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SlText.body(p).copyWith(fontSize: 12, color: p.pureWhite.withValues(alpha: 0.72))),
            ],
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
              if (sim.hasTrace) const ExamSimChip('Traccia', tone: SlTone.info),
              if (sim.hasSolution) const ExamSimChip('Soluzione', tone: SlTone.success),
              if (sim.outputCount > 0) ExamSimChip(sim.outputCount == 1 ? 'Output' : '${sim.outputCount} output'),
            ]),
          ]),
        ),
      ),
    );
  }
}
