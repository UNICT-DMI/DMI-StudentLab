// StudentLab · scena del caricamento su tutta l'app.
//
// Flusso: MaterialApp.builder (main.dart) mette questo widget sopra le schermate; resta
// nascosto durante caricamento, introduzione e accesso e compare (in dissolvenza) quando
// si apre la Home (HomePage chiama StudentLabSceneSettings.show()).
// Disegna la scena finale di web/index.html, con gli elementi nelle stesse posizioni:
// cielo, sole (luna nei temi scuri), Etna in eruzione con neve, lava e fumo, colline,
// università, 'U Liotru, mare con i Faraglioni e la barca. I colori sono quelli del tema
// scelto, calcolati come in index.html.
// Si adatta come preserveAspectRatio="xMidYMax slice": copre tutto lo schermo,
// appoggiata in basso. Sul telefono si vede la parte centrale (l'Etna resta dietro
// l'università e il mare non c'è), su tablet e PC la scena intera.
// Opacità: la decide l'amministratore (Admin → Sfondo dell'app), uguale per tutti; gli utenti
// non possono cambiarla. Nei temi chiari si fonde con «moltiplica» (i testi scuri restano scuri).
// Finché non arriva il valore dal server valgono 15% (chiari) e 3% (scuri).
// Non riceve tocchi, non si anima e viene ridisegnata solo quando cambiano finestra, tema o opacità.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/app_palette.dart';
import '../../theme/nightTheme.dart';
import '../../theme/studentlab_brand.dart';

/// Opacità della scena (percentuali), letta da GET /app/scene una volta all'avvio.
class StudentLabSceneSettings {
  StudentLabSceneSettings._();

  static const int defaultLight = 15;
  static const int defaultDark = 3;

  /// [chiari, scuri] in percentuale.
  static final ValueNotifier<List<int>> opacity = ValueNotifier<List<int>>(<int>[defaultLight, defaultDark]);
  static bool _loading = false;

  /// Diventa vero quando si apre la Home: prima la scena non si vede.
  static final ValueNotifier<bool> shown = ValueNotifier<bool>(false);

  static void show() {
    if (!shown.value) shown.value = true;
  }

  static Future<void> load() async {
    if (_loading) return;
    _loading = true;
    try {
      final Map<String, dynamic> data = await ApiService().getSceneSettings();
      apply(data);
    } catch (_) {
      _loading = false;   // riprova al prossimo avvio della scena
    }
  }

  static void apply(Map<String, dynamic> data) {
    int read(Object? v, int fallback) => (v is num ? v.round() : int.tryParse('$v') ?? fallback).clamp(0, 60).toInt();
    opacity.value = <int>[read(data['light'], defaultLight), read(data['dark'], defaultDark)];
  }
}

class StudentLabSceneBackdrop extends StatefulWidget {
  const StudentLabSceneBackdrop({super.key, this.previewPercent});

  /// Solo per l'anteprima nell'admin: opacità da usare al posto di quella salvata.
  final int? previewPercent;

  @override
  State<StudentLabSceneBackdrop> createState() => _StudentLabSceneBackdropState();
}

class _StudentLabSceneBackdropState extends State<StudentLabSceneBackdrop> {
  @override
  void initState() {
    super.initState();
    if (widget.previewPercent == null) StudentLabSceneSettings.load();
  }

  @override
  Widget build(BuildContext context) {
    final bool light = AppPalette.currentIsLight;
    final Widget scene = ValueListenableBuilder<List<int>>(
        valueListenable: StudentLabSceneSettings.opacity,
        builder: (BuildContext context, List<int> saved, Widget? child) {
          final int percent = widget.previewPercent ?? (light ? saved[0] : saved[1]);
          if (percent <= 0) return const SizedBox.expand();
          return RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _ScenePainter(
                light: light,
                opacity: percent / 100,
                bg: AppColors.darkElegance,
                lab: List<Color>.of(StudentLabBrand.labGradient),
                glow: List<Color>.of(StudentLabBrand.glow),
              ),
            ),
          );
        },
      );
    if (widget.previewPercent != null) return IgnorePointer(child: scene);
    return IgnorePointer(
      child: ValueListenableBuilder<bool>(
        valueListenable: StudentLabSceneSettings.shown,
        builder: (BuildContext context, bool shown, Widget? child) => AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOut,
          child: shown ? child : const SizedBox.expand(),
        ),
        child: scene,
      ),
    );
  }
}

const Color _navy = Color(0xFF0B1124);
const Color _white = Color(0xFFFFFFFF);

class _ScenePainter extends CustomPainter {
  _ScenePainter({required this.light, required this.opacity, required this.bg, required this.lab, required this.glow});

  final bool light;
  final double opacity;
  final Color bg;
  final List<Color> lab;
  final List<Color> glow;

  Color _lab(int i) => lab.isEmpty ? _navy : lab[i.clamp(0, lab.length - 1)];
  Color _glow(int i) => glow.isEmpty ? const Color(0xFFF2D28F) : glow[i.clamp(0, glow.length - 1)];
  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  static Paint _fill(Color c, [double opacity = 1]) => Paint()
    ..isAntiAlias = true
    ..color = c.withValues(alpha: c.a * opacity);
  static Paint _stroke(Color c, double w, [double opacity = 1]) => _fill(c, opacity)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bool night = !light;
    final Color g0 = _glow(0), g1 = _glow(1);

    // xMidYMax slice della scena 1600×900
    final double k = math.max(size.width / 1600, size.height / 900);
    final double vis = size.width / k;
    final double x0 = 800 - vis / 2;
    final bool wide = vis >= 1000;

    canvas.saveLayer(
      Offset.zero & size,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, opacity)
        ..blendMode = light ? BlendMode.multiply : BlendMode.srcOver,
    );
    canvas.translate(size.width / 2 - 800 * k, size.height - 900 * k);
    canvas.scale(k);
    // la parte visibile della scena (in coordinate 1600×900), con un margine
    final Rect area = Rect.fromLTRB(x0 - 10, (900 - size.height / k) - 10, x0 + vis + 10, 910);

    // ---- colori (come in web/index.html)
    final Color sky0, sky1, sky2, halo, orb, far, near, front, uni, win, cone, pit, rim, snowC, smoke, lio, lio2,
        shadow, gly, sea, wave, rock, hull, stripe;
    final double lakeOp, snowOp, smokeOp, vskyOp;
    if (night) {
      sky0 = const Color(0xFF060914);
      sky1 = _mix(const Color(0xFF1B1E3D), g1, .06);
      sky2 = _mix(const Color(0xFF3E2F45), g1, .18);
      halo = _mix(const Color(0xFFF3E6D6), g0, .25);
      orb = _mix(const Color(0xFFE9DCCB), g0, .15);
      far = const Color(0xFF121A33);
      near = const Color(0xFF0D1428);
      front = const Color(0xFF080D1C);
      uni = const Color(0xFF070B17);
      win = g0;
      cone = const Color(0xFF161C36);
      pit = const Color(0xFF0A0E1E);
      rim = const Color(0xFF232A48);
      snowC = const Color(0xFFB9C0DA);
      lakeOp = .55;
      snowOp = .42;
      smoke = const Color(0xFF2C2740);
      smokeOp = .55;
      vskyOp = .45;
      lio = const Color(0xFF070B17);
      lio2 = const Color(0xFF1A2240);
      shadow = const Color(0xFF02040A);
      gly = g0;
      sea = const Color(0xFF0E1736);
      wave = _mix(const Color(0xFFF3E6D6), g0, .25);
      rock = const Color(0xFF060A15);
      hull = const Color(0xFF070B17);
      stripe = _mix(const Color(0xFF070B17), g1, .25);
    } else {
      sky0 = _mix(bg, _white, .4);
      sky1 = _mix(bg, g0, .18);
      sky2 = _mix(bg, g0, .45);
      halo = g0;
      orb = g0;
      far = _mix(_lab(0), bg, .45);
      near = _mix(_lab(2), bg, .3);
      front = _mix(_lab(3), _navy, .25);
      uni = _mix(_navy, bg, .15);
      win = const Color(0xFF9CCBEA);
      cone = _mix(_mix(_lab(1), _navy, .2), bg, .55);
      pit = _mix(cone, _navy, .55);
      rim = _mix(cone, _white, .35);
      snowC = _white;
      lakeOp = .7;
      snowOp = .92;
      smoke = _mix(const Color(0xFF9A928A), bg, .25);
      smokeOp = .6;
      vskyOp = .22;
      lio = _mix(_navy, bg, .15);
      lio2 = _mix(_navy, bg, .4);
      shadow = _mix(_navy, _lab(3), .3);
      gly = const Color(0xFF9CCBEA);
      sea = _mix(const Color(0xFF6FA8CF), bg, .25);
      wave = _white;
      rock = _mix(_navy, bg, .25);
      hull = _mix(_navy, bg, .15);
      stripe = g1;
    }

    // ---- cielo
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[sky0, sky1, sky2],
          stops: const <double>[0, .62, 1],
        ).createShader(const Rect.fromLTWH(0, 0, 1600, 900)),
    );
    if (night) {
      final Paint star = _fill(const Color(0xFFFFF6E0));
      for (final List<double> s in _stars) {
        canvas.drawCircle(Offset(s[0], s[1]), s[2], star);
      }
    }

    // ---- sole (luna) arrivato in cima
    canvas.save();
    canvas.translate(905, 390);
    canvas.drawCircle(
      Offset.zero,
      190,
      Paint()
        ..shader = RadialGradient(colors: <Color>[halo.withValues(alpha: .35), halo.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: Offset.zero, radius: 190)),
    );
    canvas.drawCircle(Offset.zero, 78, _fill(orb));
    if (night) {
      final Paint cr = _fill(const Color(0xFF8A7A6A), .28);
      canvas.drawCircle(const Offset(-26, -22), 12, cr);
      canvas.drawCircle(const Offset(22, -34), 7, cr);
      canvas.drawCircle(const Offset(20, 22), 16, cr);
      canvas.drawCircle(const Offset(-30, 30), 7, cr);
    }
    canvas.restore();

    // ---- Etna in eruzione
    final double cx = wide ? x0 + vis * .24 : x0 + vis * .5;
    canvas.save();
    canvas.translate(cx - 346, -18);
    Shader lavag(Offset c, double r) => const RadialGradient(
          colors: <Color>[Color(0xFFFFE29A), Color(0xFFFF7A1F), Color(0x00FF3D00)],
          stops: <double>[0, .45, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(const Offset(346, 512), 170, Paint()
      ..shader = lavag(const Offset(346, 512), 170)
      ..color = Color.fromRGBO(0, 0, 0, vskyOp));
    for (final double u in const <double>[.12, .32, .52, .72]) {
      canvas.drawCircle(Offset(346 - 70 * u + 8 * math.sin(u * 6), 512 - 210 * u), 12 + 52 * u,
          _fill(smoke, smokeOp * math.sin(math.pi * u)));
    }
    canvas.drawPath(_path(_coneD), _fill(cone));
    canvas.drawPath(_path(_snowD), _fill(snowC, snowOp));
    canvas.drawOval(Rect.fromCenter(center: const Offset(346, 522), width: 68, height: 16), _fill(pit));
    canvas.drawOval(Rect.fromCenter(center: const Offset(346, 523.5), width: 50, height: 10),
        Paint()..shader = lavag(const Offset(346, 523.5), 25)..color = Color.fromRGBO(0, 0, 0, lakeOp));
    canvas.drawPath(_path('M312 522 A34 8 0 0 0 380 522 L381 525 A35 9.5 0 0 1 311 525 Z'), _fill(rim));
    for (final String d in _lavaD) {
      canvas.drawPath(_path(d), _stroke(const Color(0xFFFF5A1F), 11, .35));
    }
    for (final String d in _lavaD) {
      canvas.drawPath(_path(d), _stroke(const Color(0xFFFFB13B), 4));
    }
    canvas.drawOval(Rect.fromCenter(center: const Offset(346, 521), width: 60, height: 16),
        Paint()..shader = lavag(const Offset(346, 521), 30));
    for (final List<double> b in _bombs) {
      canvas.drawCircle(Offset(b[0], b[1]), b[2], _fill(b[3] > 0 ? const Color(0xFFFFD36B) : const Color(0xFFFF8A2A)));
    }
    canvas.restore();

    // ---- colline lontane
    canvas.drawPath(_path(_farD), _fill(far));

    // ---- mare con i Faraglioni e la barca (solo se la scena è larga, come in index.html)
    if (wide) {
      final double sx = x0 + vis * .79, ex = x0 + vis + 40, w = ex - sx;
      canvas.drawPath(
          _path('M$sx 770 L$sx 700 C${sx + 20} 676 ${sx + 60} 664 ${sx + 120} 660 L$ex 660 L$ex 770 Z'), _fill(sea));
      for (final List<double> a in const <List<double>>[<double>[.42, 46, 30], <double>[.58, 70, 44], <double>[.74, 38, 26]]) {
        final double x = sx + w * a[0], hh = a[1], ww = a[2];
        const double y = 684;
        canvas.drawPath(
            _path('M${x - ww / 2} $y C${x - ww / 2 + 4} ${y - hh * .6} ${x - ww * .2} ${y - hh} ${x + ww * .05} ${y - hh} '
                'C${x + ww * .3} ${y - hh * .9} ${x + ww / 2 - 3} ${y - hh * .4} ${x + ww / 2} $y Z'),
            _fill(rock));
      }
      for (int i = 0; i < _waves.length; i++) {
        final List<double> wv = _waves[i];
        final double x = sx + 60 + wv[0] * (ex - sx - 80);
        canvas.drawLine(Offset(x, 672 + i * 8.0), Offset(x + wv[1], 672 + i * 8.0), _stroke(wave, 2, .45));
      }
      canvas.save();
      canvas.translate(sx + w * .22, 686);
      canvas.drawPath(_path('M8 -7 L8 -24 M5 -24 L11 -24'), _stroke(hull, 1.6));
      canvas.drawPath(_path('M-12 -9 L-24 2 M6 -9 L18 2'), _stroke(hull, 1.6));
      canvas.drawPath(
          _path('M-30 -17 C-29 -12 -27 -8 -24 -7 L22 -7 C25 -8 27 -12 28 -16 C29 -10 28 -3 23 1 C18 4 10 5 0 5 '
              'C-10 5 -18 4 -23 1 C-28 -3 -30 -10 -30 -17 Z'),
          _fill(hull));
      canvas.drawPath(_path('M-25 -3 C-12 -1 12 -1 24 -3'), _stroke(stripe, 2));
      if (night) canvas.drawCircle(const Offset(8, -26), 2.4, _fill(g0));
      canvas.restore();
    }

    // ---- università sulla collina
    canvas.save();
    canvas.translate(690, 668);
    canvas.scale(.62);
    canvas.translate(-800, -800);
    final Path building = Path()
      ..addRRect(RRect.fromLTRBR(660, 742, 722, 802, const Radius.circular(2)))
      ..addPath(_path('M654 745 L691 726 L728 745 Z'), Offset.zero)
      ..addRRect(RRect.fromLTRBR(878, 742, 940, 802, const Radius.circular(2)))
      ..addPath(_path('M872 745 L909 726 L946 745 Z'), Offset.zero)
      ..addRRect(RRect.fromLTRBR(716, 722, 884, 802, const Radius.circular(2)))
      ..addPath(_path('M708 726 L800 690 L892 726 Z'), Offset.zero)
      ..addRect(const Rect.fromLTRB(770, 662, 830, 692))
      ..addPath(_path('M764 666 A36 36 0 0 1 836 666 Z'), Offset.zero)
      ..addRect(const Rect.fromLTRB(795, 616, 805, 632))
      ..addRect(const Rect.fromLTRB(799, 600, 801, 616));
    canvas.drawPath(building, _fill(uni));
    final Paint wp = _fill(win);
    for (final List<double> r in _windows) {
      canvas.drawRRect(RRect.fromLTRBR(r[0], r[1], r[0] + r[2], r[1] + r[3], Radius.circular(r[4])), wp);
    }
    canvas.restore();

    // ---- 'U Liotru sulla collina
    canvas.save();
    canvas.translate(wide ? x0 + vis * .72 : x0 + vis * .8, 748);
    canvas.scale(.85);
    canvas.drawOval(Rect.fromCenter(center: const Offset(2, 1), width: 116, height: 11), _fill(shadow));
    final Paint lp = _fill(lio);
    for (final String d in _elephantD) {
      canvas.drawPath(_path(d), lp);
    }
    canvas.drawCircle(const Offset(6, -185), 4.5, lp);
    canvas.drawPath(_path('M-54 -40 C-61 -30 -61 -16 -57 -8 C-55 -3 -51 -3 -51 -8'), _stroke(lio, 7));
    canvas.drawPath(_path('M42 -36 C48 -30 48 -22 45 -16'), _stroke(lio, 2));
    canvas.drawPath(_path('M6 -189 L6 -201 M2 -196 L10 -196'), _stroke(lio, 2));
    final Paint cl = _fill(lio2);
    canvas.drawPath(_path('M-40 -55 C-31 -57 -26 -50 -27 -42 C-28 -35 -33 -31 -38 -33 C-36 -40 -37 -48 -40 -55 Z'), cl);
    canvas.drawPath(_path('M-12 -60 C0 -63 14 -63 26 -60 L27 -46 C14 -43 0 -43 -14 -46 Z'), cl);
    canvas.drawPath(_path('M-50 -30 C-55 -26 -56 -22 -54 -18'),
        _stroke(night ? const Color(0xFFC9BBA8) : const Color(0xFFF3EEE6), 2.5));
    final Paint gp = _fill(gly, .85);
    for (final List<double> r in _glyphs) {
      canvas.drawRect(Rect.fromLTWH(r[0], r[1], r[2], r[3]), gp);
    }
    canvas.restore();

    // ---- colline vicine e primo piano
    canvas.drawPath(_path(_nearD), _fill(near));
    canvas.drawPath(_path(_frontD), _fill(front));

    canvas.restore();
  }

  // ---- forme (le stesse di web/index.html)
  static const String _farD = 'M0 700 C200 640 380 630 560 660 C760 694 900 650 1080 620 C1260 592 1440 630 1600 660 '
      'L1600 900 L0 900 Z';
  static const String _nearD = 'M0 770 C220 720 420 730 640 760 C860 790 1060 760 1280 735 C1420 720 1520 735 1600 750 '
      'L1600 900 L0 900 Z';
  static const String _frontD = 'M0 860 C300 820 600 815 900 835 C1150 852 1400 830 1600 820 L1600 900 L0 900 Z';
  static const String _coneD = 'M-300 730 C-80 664 150 584 266 540 C292 530 308 524 318 521 L374 521 '
      'C384 524 400 530 426 540 C542 584 772 664 992 730 Z';
  static const String _snowD = 'M318 521 L374 521 C384 524 400 530 426 540 C452 550 478 562 500 574 C488 578 478 572 470 580 '
      'C462 574 454 586 446 578 C440 594 430 580 424 592 C418 576 410 590 404 576 C396 590 388 572 380 584 '
      'C372 568 362 586 354 570 C346 588 336 568 328 584 C320 570 310 588 302 574 C294 590 286 574 278 588 '
      'C272 576 262 590 256 580 C246 588 236 576 224 582 C214 576 202 580 192 574 C214 562 240 550 266 540 '
      'C292 530 308 524 318 521 Z';
  static const List<String> _lavaD = <String>[
    'M324 526 C306 540 290 556 272 574 C254 592 236 612 212 642',
    'M369 526 C388 542 404 560 424 580 C444 600 466 622 494 648',
    'M347 530 C344 548 352 566 346 586 C342 600 346 614 344 628',
  ];
  static const List<String> _elephantD = <String>[
    'M42 -40 C44 -52 30 -62 6 -62 C-14 -62 -26 -58 -32 -52 C-40 -58 -54 -56 -56 -44 C-57 -38 -55 -34 -52 -32 '
        'C-46 -28 -40 -26 -37 -24 L-36 0 L-26 0 L-25 -18 L-16 -18 L-15 0 L-5 0 L-4 -20 L18 -20 L19 0 L29 0 L30 -20 '
        'L32 -20 L33 0 L42 0 L42 -24 C44 -30 44 -36 42 -40 Z',
    'M-4 -72 L16 -72 L16 -62 L-4 -62 Z',
    'M-1 -72 L13 -72 L10 -170 L2 -170 Z M2 -170 L10 -170 L6 -180 Z',
  ];
  // x, y, larghezza, altezza, raggio
  static const List<List<double>> _windows = <List<double>>[
    <double>[670, 756, 12, 20, 2], <double>[700, 756, 12, 20, 2], <double>[888, 756, 12, 20, 2],
    <double>[918, 756, 12, 20, 2], <double>[739, 742, 10, 26, 2], <double>[763, 742, 10, 26, 2],
    <double>[790, 752, 20, 50, 10], <double>[827, 742, 10, 26, 2], <double>[851, 742, 10, 26, 2],
    <double>[788, 670, 24, 16, 8],
  ];
  static const List<List<double>> _glyphs = <List<double>>[
    <double>[4, -88, 4, 7], <double>[4, -103, 4, 7], <double>[4.2, -118, 3.6, 7],
    <double>[4.3, -133, 3.4, 7], <double>[4.4, -148, 3.2, 7], <double>[4.5, -162, 3, 6],
  ];
  static const List<List<double>> _stars = <List<double>>[
    <double>[90, 60, 1.6], <double>[260, 150, 1.2], <double>[420, 40, 1.8], <double>[560, 210, 1.1],
    <double>[690, 90, 1.5], <double>[820, 30, 1.3], <double>[930, 170, 1.7], <double>[1060, 70, 1.2],
    <double>[1190, 230, 1.4], <double>[1310, 110, 1.9], <double>[1460, 50, 1.3], <double>[1540, 190, 1.1],
    <double>[160, 300, 1.1], <double>[380, 330, 1.3], <double>[760, 280, 1.0], <double>[1000, 340, 1.2],
    <double>[1380, 320, 1.0], <double>[640, 400, 1.1], <double>[1120, 420, 1.0], <double>[300, 470, 1.2],
  ];
  // lapilli fermi intorno al cratere: x, y, raggio, chiaro (1) o arancio (0)
  static const List<List<double>> _bombs = <List<double>>[
    <double>[318, 412, 3.5, 0], <double>[362, 380, 4, 0], <double>[332, 470, 3, 1], <double>[398, 432, 4, 1],
    <double>[300, 540, 4.5, 0], <double>[378, 498, 3, 0], <double>[420, 470, 3.5, 1], <double>[352, 300, 3.5, 0],
    <double>[300, 330, 2.5, 0], <double>[460, 430, 3, 1], <double>[270, 560, 4, 0], <double>[345, 330, 3, 1],
  ];
  // onde: posizione (0–1 nella larghezza del mare) e lunghezza
  static const List<List<double>> _waves = <List<double>>[
    <double>[.15, 34], <double>[.55, 28], <double>[.30, 46], <double>[.80, 30], <double>[.05, 40],
    <double>[.62, 52], <double>[.40, 26], <double>[.90, 36], <double>[.22, 44],
  ];

  /// Percorsi SVG con coordinate assolute: M, L, C, A, Z.
  static Path _path(String d) {
    final Path p = Path();
    final List<String> t = RegExp(r'[MLCAZ]|-?\d*\.?\d+(?:e-?\d+)?').allMatches(d).map((Match m) => m[0]!).toList();
    int i = 0;
    double n() => double.parse(t[i++]);
    bool isCmd(String s) => s.length == 1 && 'MLCAZ'.contains(s);
    String cmd = 'M';
    while (i < t.length) {
      if (isCmd(t[i])) cmd = t[i++];
      switch (cmd) {
        case 'M':
          p.moveTo(n(), n());
          cmd = 'L';
        case 'L':
          p.lineTo(n(), n());
        case 'C':
          p.cubicTo(n(), n(), n(), n(), n(), n());
        case 'A':
          {
            final double rx = n(), ry = n(), rot = n(), large = n(), sweep = n(), x = n(), y = n();
            p.arcToPoint(Offset(x, y),
                radius: Radius.elliptical(rx, ry), rotation: rot, largeArc: large != 0, clockwise: sweep != 0);
          }
        case 'Z':
          p.close();
          if (i < t.length && !isCmd(t[i])) return p;
      }
    }
    return p;
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.light != light || old.opacity != opacity || old.bg != bg || !_same(old.lab, lab) || !_same(old.glow, glow);

  static bool _same(List<Color> a, List<Color> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
