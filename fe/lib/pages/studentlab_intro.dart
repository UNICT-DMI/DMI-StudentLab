import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Introduzione di StudentLab: il LIBRO.
///
/// 1. compare il libro StudentLab chiuso (tela blu, logo in rilievo);
/// 2. la copertina si apre;
/// 3. il libro si china in avanti, come appoggiato su un tavolo;
/// 4. si sfogliano quattro pagine;
/// 5. dalle pagine esce la magia blu;
/// 6. la magia si raccoglie e diventa il logo;
/// 7. il logo si dissolve;
/// 8. (solo smartphone e tablet) compare la schermata standard: il lupo che
///    fluttua e «StudentLab».
///
/// Il libro è disegnato in 3D vero (prospettiva, luce, pagine che si curvano)
/// con un [CustomPainter]: si adatta a ogni misura e orientamento. Usa una
/// sola immagine, il lupo blu `assets/mascot/intro_lupo_blu.webp`.
/// Uguale per tutti i temi: blu su sabbia chiarissima.
///
/// Non si può saltare e si vede sempre tutta: [onFinished] arriva solo alla
/// fine. Quando farla vedere lo decide [StudentLabIntroSchedule].
class StudentLabIntro extends StatefulWidget {
  const StudentLabIntro({super.key, required this.withWolf, required this.onFinished});

  /// `true` su smartphone e tablet: finisce con la schermata del lupo.
  /// `false` su desktop: finisce col logo, poi l'app apre la Home.
  final bool withWolf;
  final VoidCallback onFinished;

  /// Durata completa (con il lupo) e corta (desktop), in secondi.
  static const double fullSeconds = 12.2;
  static const double desktopSeconds = 9.7;

  @override
  State<StudentLabIntro> createState() => _StudentLabIntroState();
}

/// Una volta ogni 24 ore: alla prima apertura e poi quando sono passate
/// almeno 24 ore dall'ultima introduzione vista per intero.
/// Usa lo stesso archivio sicuro del tema (chiave dedicata).
class StudentLabIntroSchedule {
  StudentLabIntroSchedule._();

  static const String _key = 'studentlab.intro.last_shown';
  static const Duration every = Duration(hours: 24);
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static Future<bool> isDue() async {
    try {
      final String? raw = await _storage.read(key: _key);
      final DateTime? last = raw == null ? null : DateTime.tryParse(raw);
      if (last == null) return true;
      final Duration since = DateTime.now().toUtc().difference(last);
      return since >= every || since.isNegative;
    } catch (_) {
      return true;
    }
  }

  static Future<void> markShown() async {
    try {
      await _storage.write(key: _key, value: DateTime.now().toUtc().toIso8601String());
    } catch (_) {}
  }
}

class _StudentLabIntroState extends State<StudentLabIntro> with SingleTickerProviderStateMixin {
  late final double _seconds = widget.withWolf ? StudentLabIntro.fullSeconds : StudentLabIntro.desktopSeconds;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_seconds * 1000).round()),
  );
  _IntroArt? _art;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((AnimationStatus s) {
      if (s == AnimationStatus.completed && !_done) {
        _done = true;
        StudentLabIntroSchedule.markShown();
        widget.onFinished();
      }
    });
    _start();
  }

  Future<void> _start() async {
    try {
      final _IntroArt art = await _IntroArt.load();
      if (!mounted) {
        art.dispose();
        return;
      }
      setState(() => _art = art);
      _c.forward();
    } catch (_) {
      // Senza immagini non si blocca l'avvio.
      if (mounted && !_done) {
        _done = true;
        widget.onFinished();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _IntroArt? art = _art;
    return Semantics(
      label: 'StudentLab si sta aprendo',
      child: ColoredBox(
        color: _sand,
        child: art == null
            ? const SizedBox.expand()
            : AnimatedBuilder(
                animation: _c,
                builder: (BuildContext context, _) => CustomPaint(
                  size: Size.infinite,
                  painter: _IntroPainter(art: art, t: _c.value * _seconds, withWolf: widget.withWolf),
                ),
              ),
      ),
    );
  }
}

const Color _sand = Color(0xFFF8F4EC);

// =============================================================================
// Immagini: texture del libro costruite all'avvio, lupo standard
// =============================================================================

class _IntroArt {
  _IntroArt(this.cover, this.endpaper, this.pageR, this.pageL, this.edge, this.wolf, this.logo);

  final ui.Image cover;
  final ui.Image endpaper;
  final ui.Image pageR;
  final ui.Image pageL;
  final ui.Image edge;
  final ui.Image wolf;
  final List<ui.Path> logo;

  /// Il lupo blu standard (uguale per tutti i temi), copiato da questo modulo.
  static const String wolfAsset = 'assets/mascot/intro_lupo_blu.webp';

  void dispose() {
    for (final ui.Image i in <ui.Image>[cover, endpaper, pageR, pageL, edge, wolf]) {
      i.dispose();
    }
  }

  static Future<ui.Image> _asset(String name) async {
    final ByteData data = await rootBundle.load(name);
    final ui.Codec codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final ui.FrameInfo frame = await codec.getNextFrame();
    return frame.image;
  }

  static ui.Image _draw(double w, double h, void Function(Canvas c) paint, {double s = 3}) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    c.scale(s, s);
    paint(c);
    return rec.endRecording().toImageSync((w * s).round(), (h * s).round());
  }

  /// Trama della tela della copertina, disegnata (nessun file da caricare).
  static ui.Image _cloth() => _draw(170, 170, (Canvas c) {
        c.drawRect(const Rect.fromLTWH(0, 0, 170, 170), Paint()..color = const Color(0xFFE9E4DA));
        final _Rnd r = _Rnd(21);
        for (int i = 0; i < 170; i += 2) {
          final double a = .10 + r.next() * .14;
          c.drawRect(Rect.fromLTWH(0, i.toDouble(), 170, 1), Paint()..color = Color.fromRGBO(60, 50, 40, a));
          c.drawRect(Rect.fromLTWH(i.toDouble(), 0, 1, 170), Paint()..color = Color.fromRGBO(60, 50, 40, a * .8));
        }
        for (int i = 0; i < 260; i++) {
          c.drawCircle(Offset(r.next() * 170, r.next() * 170), .6 + r.next(), Paint()..color = Color.fromRGBO(255, 255, 255, .25 * r.next()));
        }
      }, s: 1);

  static Future<_IntroArt> load() async {
    final ui.Image cloth = _cloth();
    final ui.Image wolf = await _asset(wolfAsset);
    final List<ui.Path> logo = <ui.Path>[
      for (final List<double> p in _logoPolys)
        ui.Path()..addPolygon(<Offset>[for (int i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1])], true),
    ];

    final ui.Image cover = _draw(_wc, _hc, (Canvas c) {
      const Rect r = Rect.fromLTWH(0, 0, _wc, _hc);
      c.drawRect(r, Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(_wc, _hc), const <Color>[Color(0xFF2F5FD0), Color(0xFF1F45A8), Color(0xFF163583)], const <double>[0, .55, 1]));
      final Paint tex = Paint()
        ..blendMode = BlendMode.multiply
        ..color = const Color.fromRGBO(0, 0, 0, .55)
        ..filterQuality = FilterQuality.medium;
      for (double x = 0; x < _wc; x += 170) {
        for (double y = 0; y < _hc; y += 170) {
          c.drawImageRect(cloth, Rect.fromLTWH(0, 0, cloth.width.toDouble(), cloth.height.toDouble()), Rect.fromLTWH(x, y, 170, 170), tex);
        }
      }
      c.drawRect(const Rect.fromLTWH(16, 0, 3, _hc), Paint()..color = const Color(0x40000000));
      c.drawRect(const Rect.fromLTWH(19, 0, 2, _hc), Paint()..color = const Color(0x1FFFFFFF));
      final RRect frame = RRect.fromRectAndRadius(const Rect.fromLTWH(38, 30, _wc - 62, _hc - 60), const Radius.circular(14));
      c.drawRRect(frame, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0x8C08143C));
      c.drawRRect(frame.shift(const Offset(2, 2)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x73BAE6FD));
      const Offset lc = Offset(_wc / 2 + 8, _hc / 2 - 10);
      const double ls = .13;
      void logoAt(Offset o, Paint p) {
        c.save();
        c.translate(o.dx, o.dy);
        c.scale(ls);
        for (final ui.Path w in logo) {
          c.drawPath(w, p);
        }
        c.restore();
      }
      logoAt(lc + const Offset(2, 3), Paint()..color = const Color(0x8C061032));
      logoAt(lc, Paint()..shader = ui.Gradient.linear(const Offset(-560, -500), const Offset(560, 500), const <Color>[Color(0xFFE0F2FE), Color(0xFF93C5FD), Color(0xFFBFDBFE), Color(0xFF7DB5F5)], const <double>[0, .45, .7, 1]));
      c.drawRect(r, Paint()..shader = ui.Gradient.radial(const Offset(_wc * .3, _hc * .2), _hc * .9, const <Color>[Color(0x2EFFFFFF), Color(0x1F000000)]));
    });

    final ui.Image endpaper = _draw(_wc, _hc, (Canvas c) {
      c.drawRect(const Rect.fromLTWH(0, 0, _wc, _hc), Paint()..color = const Color(0xFFD6E6FB));
      final _Rnd r = _Rnd(3);
      final Paint dot = Paint()..color = const Color(0x1A2563EB);
      for (int i = 0; i < 260; i++) {
        c.drawCircle(Offset(r.next() * _wc, r.next() * _hc), 1 + r.next() * 2.2, dot);
      }
      c.drawRect(const Rect.fromLTWH(0, 0, _wc, _hc), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0x4D1E3A8A));
    });

    ui.Image page(bool right) => _draw(_wp, _hp, (Canvas c) {
          c.drawRect(const Rect.fromLTWH(0, 0, _wp, _hp), Paint()..color = const Color(0xFFFBF8F1));
          final double gx = right ? 0 : _wp;
          c.drawRect(const Rect.fromLTWH(0, 0, _wp, _hp), Paint()..shader = ui.Gradient.linear(Offset(gx, 0), Offset(right ? 60 : _wp - 60, 0), const <Color>[Color(0x47786446), Color(0x00786446)]));
          final _Rnd r = _Rnd(right ? 5 : 8);
          final double m0 = right ? 44 : 30;
          c.drawRect(Rect.fromLTWH(m0, 40, 120, 9), Paint()..color = const Color(0xBF3B4A6B));
          final Paint line = Paint()..color = const Color(0x593B4A6B);
          for (int i = 0; i < 17; i++) {
            final double y = 70.0 + i * 19;
            if (i == 8) {
              c.drawRect(Rect.fromLTWH(m0, y - 4, _wp - m0 - 40, 56), Paint()..color = const Color(0x2E2563EB));
              i += 2;
              continue;
            }
            c.drawRect(Rect.fromLTWH(m0, y, (_wp - m0 - 36) * (i % 5 == 4 ? .6 : .9 + r.next() * .1), 4), line);
          }
        });

    final ui.Image edge = _draw(64, 64, (Canvas c) {
      c.drawRect(const Rect.fromLTWH(0, 0, 64, 64), Paint()..color = const Color(0xFFF1EBDD));
      for (int i = 0; i < 64; i += 3) {
        c.drawRect(Rect.fromLTWH(0, i.toDouble(), 64, 1), Paint()..color = i % 6 != 0 ? const Color(0x40A08C6E) : const Color(0x80FFFFFF));
      }
    }, s: 1);

    final _IntroArt art = _IntroArt(cover, endpaper, page(true), page(false), edge, wolf, logo);
    cloth.dispose();
    return art;
  }
}

// =============================================================================
// Disegno
// =============================================================================

const double _wp = 300, _hp = 420, _wc = 314, _hc = 440, _cb = 8, _t0 = 50, _d = 1700;
const List<Color> _blues = <Color>[Color(0xFFBAE6FD), Color(0xFF7DD3FC), Color(0xFF38BDF8), Color(0xFF3B82F6), Color(0xFF2563EB), Color(0xFF1E40AF)];

double _cl(double x, double a, double b) => x < a ? a : (x > b ? b : x);
double _seg(double t, double a, double b) => _cl((t - a) / (b - a), 0, 1);
double _lerp(double a, double b, double k) => a + (b - a) * k;
double _eio(double x) => x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3).toDouble() / 2;
double _eo(double x) => 1 - math.pow(1 - x, 3).toDouble();
double _eob(double x) {
  const double c1 = 1.6, c3 = c1 + 1;
  return 1 + c3 * math.pow(x - 1, 3).toDouble() + c1 * math.pow(x - 1, 2).toDouble();
}

double _ess(double x) => x * x * (3 - 2 * x);

class _Rnd {
  _Rnd(this._s);
  int _s;
  double next() {
    _s = (_s * 16807) % 2147483647;
    return (_s - 1) / 2147483646;
  }
}

class _Opt {
  const _Opt({this.tex, this.col, this.dark = .9, this.u0 = 0, this.u1 = 1, this.repX = 1, this.n = 6, this.bias = 0, this.skip = false});
  final ui.Image? tex;
  final Color? col;
  final double dark;
  final double u0, u1, repX;
  final int n;
  final double bias;
  final bool skip;
}

class _Face {
  _Face(this.q, this.z, this.sh, this.o);
  final List<List<double>> q;
  final double z;
  final double sh;
  final _Opt o;
}

class _IntroPainter extends CustomPainter {
  _IntroPainter({required this.art, required this.t, required this.withWolf});

  final _IntroArt art;
  final double t;
  final bool withWolf;

  // Camera
  double _tilt = 0, _yaw = 0, _cx = 540, _cy = 1000, _s = 1, _ox = 0;
  final List<_Face> _faces = <_Face>[];
  static final List<double> _light = (() {
    const List<double> v = <double>[-.35, -.55, .76];
    final double n = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    return <double>[v[0] / n, v[1] / n, v[2] / n];
  })();

  List<double> _xf(List<double> p) {
    double x = p[0] + _ox, y = p[1], z = p[2];
    final double cy = math.cos(_yaw), sy = math.sin(_yaw);
    final double x1 = x * cy + z * sy, z1 = -x * sy + z * cy;
    x = x1;
    z = z1;
    final double ct = math.cos(_tilt), st = math.sin(_tilt);
    final double y2 = y * ct - z * st, z2 = y * st + z * ct;
    return <double>[x * _s, y2 * _s, z2 * _s];
  }

  Offset _pr(List<double> q) {
    final double d = _d - q[2];
    return Offset(_cx + _d * q[0] / d, _cy + _d * q[1] / d);
  }

  static List<double> _sub(List<double> a, List<double> b) => <double>[a[0] - b[0], a[1] - b[1], a[2] - b[2]];
  static List<double> _lerp3(List<double> a, List<double> b, double k) =>
      <double>[_lerp(a[0], b[0], k), _lerp(a[1], b[1], k), _lerp(a[2], b[2], k)];

  void _face(List<List<double>> p, _Opt o) {
    if (o.skip) return;
    final List<List<double>> q = p.map(_xf).toList();
    final List<double> a = _sub(q[1], q[0]), b = _sub(q[3], q[0]);
    List<double> n = <double>[a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
    final double nl = math.sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]);
    if (nl == 0) return;
    n = <double>[n[0] / nl, n[1] / nl, n[2] / nl];
    final List<double> c = <double>[
      (q[0][0] + q[1][0] + q[2][0] + q[3][0]) / 4,
      (q[0][1] + q[1][1] + q[2][1] + q[3][1]) / 4,
      (q[0][2] + q[1][2] + q[2][2] + q[3][2]) / 4,
    ];
    final List<double> v = <double>[-c[0], -c[1], _d - c[2]];
    if (n[0] * v[0] + n[1] * v[1] + n[2] * v[2] <= 0) return;
    final double sh = .58 + .42 * math.max(0.0, n[0] * _light[0] + n[1] * _light[1] + n[2] * _light[2]);
    _faces.add(_Face(q, c[2] + o.bias, sh, o));
  }

  void _drawFace(Canvas canvas, _Face f) {
    final _Opt o = f.o;
    final List<Offset> corners = f.q.map(_pr).toList();
    final ui.Path outline = ui.Path()..addPolygon(corners, true);
    final ui.Image? img = o.tex;
    if (img != null) {
      final int n = o.n;
      final List<Offset> pos = <Offset>[], tc = <Offset>[];
      final double iw = img.width.toDouble(), ih = img.height.toDouble();
      Offset p3(double u, double v) => _pr(_lerp3(_lerp3(f.q[0], f.q[1], u), _lerp3(f.q[3], f.q[2], u), v));
      Offset t2(double u, double v) => Offset((o.u0 + (o.u1 - o.u0) * u) * iw * o.repX, v * ih);
      for (int i = 0; i < n; i++) {
        for (int j = 0; j < n; j++) {
          final double u0 = i / n, u1 = (i + 1) / n, v0 = j / n, v1 = (j + 1) / n;
          pos.addAll(<Offset>[p3(u0, v0), p3(u1, v0), p3(u1, v1), p3(u0, v0), p3(u1, v1), p3(u0, v1)]);
          tc.addAll(<Offset>[t2(u0, v0), t2(u1, v0), t2(u1, v1), t2(u0, v0), t2(u1, v1), t2(u0, v1)]);
        }
      }
      canvas.drawVertices(
        ui.Vertices(ui.VertexMode.triangles, pos, textureCoordinates: tc),
        BlendMode.srcOver,
        Paint()
          ..shader = ui.ImageShader(img, ui.TileMode.repeated, ui.TileMode.repeated, Matrix4.identity().storage, filterQuality: FilterQuality.medium),
      );
    } else {
      canvas.drawPath(outline, Paint()..color = o.col ?? const Color(0xFFFBF8F1));
    }
    if (o.dark != 0) {
      canvas.drawPath(outline, Paint()..color = Color.fromRGBO(10, 15, 35, (1 - f.sh) * o.dark));
    }
  }

  void _box(double x0, double x1, double y0, double y1, double z0, double z1,
      {required _Opt top, required _Opt side, _Opt? bot, _Opt? right, _Opt? left}) {
    _face(<List<double>>[<double>[x0, y0, z1], <double>[x1, y0, z1], <double>[x1, y1, z1], <double>[x0, y1, z1]], top);
    _face(<List<double>>[<double>[x0, y1, z0], <double>[x1, y1, z0], <double>[x1, y0, z0], <double>[x0, y0, z0]], bot ?? side);
    _face(<List<double>>[<double>[x0, y1, z1], <double>[x1, y1, z1], <double>[x1, y1, z0], <double>[x0, y1, z0]], side);
    _face(<List<double>>[<double>[x1, y0, z1], <double>[x0, y0, z1], <double>[x0, y0, z0], <double>[x1, y0, z0]], side);
    _face(<List<double>>[<double>[x1, y1, z1], <double>[x1, y0, z1], <double>[x1, y0, z0], <double>[x1, y1, z0]], right ?? side);
    _face(<List<double>>[<double>[x0, y0, z1], <double>[x0, y1, z1], <double>[x0, y1, z0], <double>[x0, y0, z0]], left ?? side);
  }

  /// Pagine in alto, che scendono verso la rilegatura come in un libro vero.
  void _curvedTop(double x0, double x1, double th, ui.Image tex, int dir) {
    const int n = 10;
    final double w = x1 - x0;
    double h(double r) => th - math.min(th * .45, 10.0) * math.exp(-r / 26) + 3 * math.sin(math.pi * math.min(1.0, r / w));
    for (int i = 0; i < n; i++) {
      final double u0 = i / n, u1 = (i + 1) / n;
      final double xa = dir > 0 ? x0 + w * u0 : x1 - w * u0, xb = dir > 0 ? x0 + w * u1 : x1 - w * u1;
      final double ha = h(w * u0), hb = h(w * u1);
      final List<List<double>> p = dir > 0
          ? <List<double>>[<double>[xa, -_hp / 2, ha], <double>[xb, -_hp / 2, hb], <double>[xb, _hp / 2, hb], <double>[xa, _hp / 2, ha]]
          : <List<double>>[<double>[xb, -_hp / 2, hb], <double>[xa, -_hp / 2, ha], <double>[xa, _hp / 2, ha], <double>[xb, _hp / 2, hb]];
      _face(p, _Opt(tex: tex, n: 2, u0: dir > 0 ? u0 : 1 - u1, u1: dir > 0 ? u1 : 1 - u0, dark: 0));
    }
  }

  /// Copertina o pagina che ruota attorno al dorso (angolo a, cerniera a quota hz).
  void _panel(double a, double hz, double w, double y0, double y1, double thick,
      {required _Opt out, required _Opt inn, _Opt? edge, double curl = 0}) {
    final int n = curl > 0 ? 12 : 1;
    double at(double r) => a - curl * math.sin(a) * math.pow(r / w, 1.4).toDouble();
    List<double> p(double r, double y, double off) {
      final double aa = at(r), nx = -math.sin(aa), nz = math.cos(aa);
      return <double>[r * math.cos(aa) + nx * off, y, hz + r * math.sin(aa) + nz * off];
    }

    for (int i = 0; i < n; i++) {
      final double r0 = w * i / n, r1 = w * (i + 1) / n;
      _face(<List<double>>[p(r0, y0, thick), p(r1, y0, thick), p(r1, y1, thick), p(r0, y1, thick)], out);
      _face(<List<double>>[p(r0, y1, 0), p(r1, y1, 0), p(r1, y0, 0), p(r0, y0, 0)], inn);
    }
    if (thick > 0 && edge != null) {
      _face(<List<double>>[p(w, y1, thick), p(w, y0, thick), p(w, y0, 0), p(w, y1, 0)], edge);
      _face(<List<double>>[p(0, y1, thick), p(w, y1, thick), p(w, y1, 0), p(0, y1, 0)], edge);
      _face(<List<double>>[p(w, y0, thick), p(0, y0, thick), p(0, y0, 0), p(w, y0, 0)], edge);
    }
  }

  static const _Opt _blueEdge = _Opt(col: Color(0xFF15307A), dark: .8);
  static const _Opt _rim = _Opt(col: Color(0xFF2A4DA6), dark: .8);

  void _book(Canvas canvas) {
    _faces.clear();
    final double open = _eio(_seg(t, 0.9, 2.1));
    const List<List<double>> flips = <List<double>>[<double>[2.9, 3.6], <double>[3.3, 4.0], <double>[3.7, 4.4], <double>[4.1, 4.8]];
    final int done = flips.where((List<double> f) => t >= f[1]).length;
    final double tL = 2.2 * done, tR = _t0 - 2.2 * done;
    final _Opt edge = _Opt(tex: art.edge, n: 2, repX: 4, dark: .7);
    // copertina posteriore
    _box(0, _wc, -_hc / 2, _hc / 2, -_cb, 0, top: _rim, side: _blueEdge, bot: _Opt(tex: art.cover, n: 5));
    // blocco destro
    if (open > .12) _curvedTop(0, _wp, tR, art.pageR, 1);
    _box(0, _wp, -_hp / 2, _hp / 2, 0, tR, top: const _Opt(skip: true), side: edge, left: const _Opt(col: Color(0xFFE9E2D2)));
    // dorso
    if (open < .5) {
      _face(<List<double>>[<double>[0, -_hc / 2, tR + _cb], <double>[0, _hc / 2, tR + _cb], <double>[0, _hc / 2, -_cb], <double>[0, -_hc / 2, -_cb]],
          const _Opt(col: Color(0xFF1A3C95), dark: .85));
    }
    // blocco sinistro
    if (done > 0) {
      _curvedTop(-_wp, 0, tL, art.pageL, -1);
      _box(-_wp, 0, -_hp / 2, _hp / 2, 0, tL, top: const _Opt(skip: true), side: edge);
    }
    // copertina anteriore
    _panel(open * math.pi, _lerp(tR, 0, open), _wc, -_hc / 2, _hc / 2, _cb,
        out: _Opt(tex: art.cover, n: 6), inn: _Opt(tex: art.endpaper, n: 4), edge: _blueEdge);
    // pagine che girano
    for (final List<double> f in flips) {
      if (t > f[0] && t < f[1]) {
        final double k = _ess(_seg(t, f[0], f[1]));
        _panel(k * math.pi, _lerp(tR, tL, k) + 1, _wp, -_hp / 2, _hp / 2, 0,
            out: const _Opt(col: Color(0xFFFBF8F1), dark: .75, bias: 6),
            inn: const _Opt(col: Color(0xFFF6F1E6), dark: .75, bias: 6),
            curl: .55);
      }
    }
    _faces.sort((_Face a, _Face b) => a.z.compareTo(b.z));
    for (final _Face f in _faces) {
      _drawFace(canvas, f);
    }
  }

  void _withAlpha(Canvas canvas, Rect area, double a, void Function() draw) {
    if (a <= 0) return;
    if (a >= 1) {
      draw();
      return;
    }
    canvas.saveLayer(area, Paint()..color = Color.fromRGBO(0, 0, 0, a));
    draw();
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Spazio di disegno: 1080 × 1920 «unità». Verticale: tutto il quadro;
    // orizzontale (desktop): si ingrandisce sul libro e sul logo.
    final bool landscape = size.width > size.height;
    final double k = landscape ? math.min(size.width / 1080, size.height / 1250) : math.min(size.width / 1080, size.height / 1920);
    final double focusY = landscape ? 830 : 960;
    canvas.drawRect(Offset.zero & size, Paint()..color = _sand);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(k);
    canvas.translate(-540, -focusY);
    // area visibile in unità di disegno (per sfondo e livelli)
    final Rect view = Rect.fromLTWH(540 - size.width / 2 / k, focusY - size.height / 2 / k, size.width / k, size.height / k);
    _scene(canvas, view);
    canvas.restore();
  }

  void _scene(Canvas canvas, Rect view) {
    final Rect area = view;
    final double magic = _seg(t, 5.0, 6.7), conv = _seg(t, 6.5, 7.5), logoIn = _seg(t, 7.2, 8.0);
    final double logoOut = _eio(_seg(t, 8.9, 9.6)), wolfIn = withWolf ? _seg(t, 9.4, 10.3) : 0;
    final double bgA = .08 + .32 * math.max(magic, logoIn) * (1 - logoOut) + .16 * wolfIn;
    canvas.drawRect(view, Paint()..shader = ui.Gradient.radial(const Offset(540, 900), 1080, <Color>[Color.fromRGBO(147, 197, 253, bgA), const Color.fromRGBO(147, 197, 253, 0)]));
    final _Rnd r0 = _Rnd(4);
    for (int i = 0; i < 46; i++) {
      final double x = view.left + r0.next() * view.width, sp = 10 + r0.next() * 20;
      final double y = view.top + (((r0.next() * view.height - t * sp) % view.height) + view.height) % view.height;
      final double rad = 1.5 + r0.next() * 3;
      canvas.drawCircle(Offset(x, y), rad, Paint()..color = Color.fromRGBO(59, 130, 246, .07 + .07 * math.sin(t * 1.7 + i)));
    }

    // ---------- libro ----------
    final double appear = _eo(_seg(t, 0, 1.0)), open = _eio(_seg(t, 0.9, 2.1)), tilt = _eio(_seg(t, 1.7, 2.9)), out = _eio(_seg(t, 6.6, 7.5));
    _yaw = _lerp(-.42, 0, _eio(_seg(t, 0.6, 2.1))) + .015 * math.sin(t * 1.3) * tilt;
    _tilt = _lerp(.05, .98, tilt) + .01 * math.sin(t * 1.1);
    _ox = _lerp(-_wc / 2, 0, open);
    _s = _lerp(.95, 1.18, appear) * _lerp(1, 1.12, tilt) * (1 - .2 * out);
    _cx = 540;
    _cy = _lerp(1060, 1080, tilt) + 50 * (1 - appear) + 160 * out;
    if (out < 1) {
      _withAlpha(canvas, area, appear * (1 - out), () {
        final List<Offset> sh = <List<double>>[
          <double>[-_wc * open, -_hc / 2 + 10, -_cb - 14],
          <double>[_wc, -_hc / 2 + 10, -_cb - 14],
          <double>[_wc, _hc / 2 + 10, -_cb - 14],
          <double>[-_wc * open, _hc / 2 + 10, -_cb - 14],
        ].map((List<double> p) => _pr(_xf(p)) + const Offset(12, 28)).toList();
        canvas.drawPath(ui.Path()..addPolygon(sh, true), Paint()
          ..color = const Color(0x4D141E3C)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26));
        _book(canvas);
        if (magic > 0) {
          final Offset c = _pr(_xf(<double>[0, -40, _t0 / 2]));
          canvas.drawCircle(c, 420, Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(c, 420, <Color>[Color.fromRGBO(186, 230, 253, .85 * magic), Color.fromRGBO(56, 189, 248, .35 * magic), const Color.fromRGBO(56, 189, 248, 0)], const <double>[0, .4, 1]));
        }
      });
    }

    // ---------- magia ----------
    final Offset o = _pr(_xf(<double>[0, -30, _t0 / 2]));
    const Offset lc = Offset(540, 840);
    if (magic > 0 && conv < 1) {
      _withAlpha(canvas, area, 1 - _eo(conv), () {
        final double ll = _eo(magic);
        for (int rb = 0; rb < 3; rb++) {
          final ui.Path path = ui.Path();
          for (int i = 0; i <= 90; i++) {
            final double tt = i / 90 * ll;
            double x = o.dx + math.sin(tt * 6.2 + rb * 2.1 + t * 2.2) * (40 + tt * 200), y = o.dy - tt * 720;
            if (conv > 0) {
              final double q = _eio(conv);
              x = _lerp(x, lc.dx, q);
              y = _lerp(y, lc.dy, q);
            }
            i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
          }
          final ui.Gradient sh = ui.Gradient.linear(Offset(0, o.dy), Offset(0, o.dy - 760), <Color>[_blues[2 + rb], _blues[1 + rb], const Color(0xFFE0F2FE)], const <double>[0, .6, 1]);
          canvas.drawPath(path, Paint()
            ..shader = sh
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 28
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
          canvas.drawPath(path, Paint()
            ..shader = sh
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 6);
        }
        final _Rnd r1 = _Rnd(13);
        for (int i = 0; i < 150; i++) {
          final double tt = r1.next() * _eo(magic), a = r1.next() * 6.28, d = r1.next() * 130;
          double x = o.dx + math.sin(tt * 6.2 + t * 2.2 + i) * (40 + tt * 200) + math.cos(a) * d;
          double y = o.dy - tt * 720 + math.sin(a) * d;
          if (conv > 0) {
            final double q = _eio(conv);
            x = _lerp(x, lc.dx, q);
            y = _lerp(y, lc.dy, q);
          }
          final double al = (.35 + .65 * math.sin(t * 6 + i).abs());
          canvas.drawCircle(Offset(x, y), 2 + r1.next() * 5, Paint()..color = _blues[i % 6].withValues(alpha: al));
        }
      });
    }
    final double flash = math.sin(math.pi * _seg(t, 7.2, 7.8));
    if (flash > 0) {
      canvas.drawCircle(lc, 420, Paint()..shader = ui.Gradient.radial(lc, 420, <Color>[Color.fromRGBO(255, 255, 255, .95 * flash), Color.fromRGBO(186, 230, 253, .6 * flash), const Color.fromRGBO(186, 230, 253, 0)], const <double>[0, .35, 1]));
    }

    // ---------- logo ----------
    if (logoIn > 0 && logoOut < 1) {
      const double s = 470;
      final double kk = _eob(_seg(t, 7.3, 7.9)), pulse = 1 + .02 * math.sin(t * 5) * _seg(t, 8.1, 8.9);
      final double sc = kk * pulse * (1 - .35 * logoOut);
      _withAlpha(canvas, area, 1 - logoOut, () {
        canvas.save();
        canvas.translate(lc.dx, lc.dy);
        canvas.scale(sc);
        final RRect outer = RRect.fromRectAndRadius(const Rect.fromLTWH(-s / 2, -s / 2, s, s), const Radius.circular(s * .23));
        canvas.drawRRect(outer, Paint()
          ..color = const Color(0xA638BDF8)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40));
        canvas.drawRRect(outer, Paint()..shader = ui.Gradient.linear(const Offset(-s / 2, -s / 2), const Offset(s / 2, s / 2), const <Color>[Color(0xFF7DD3FC), Color(0xFF2563EB), Color(0xFF1E3A8A)], const <double>[0, .5, 1]));
        canvas.drawRRect(outer.deflate(12), Paint()..shader = ui.Gradient.linear(const Offset(0, -s / 2), const Offset(0, s / 2), const <Color>[Color(0xFF13265E), Color(0xFF0F1B4D)]));
        final double wk = _seg(t, 7.45, 8.2);
        for (int i = 0; i < art.logo.length; i++) {
          final double kw = _eob(_cl(wk * 1.6 - i * .2, 0, 1));
          if (kw <= 0) continue;
          canvas.save();
          canvas.translate(0, 8);
          canvas.scale(s / 1536 * 1.02 * kw);
          canvas.drawPath(art.logo[i], Paint()
            ..color = const Color(0xCC7DD3FC)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40));
          canvas.drawPath(art.logo[i], Paint()..shader = ui.Gradient.linear(const Offset(-560, -500), const Offset(560, 500), const <Color>[Color(0xFFBAE6FD), Color(0xFF3B82F6), Color(0xFF60A5FA)], const <double>[0, .5, 1]));
          canvas.restore();
        }
        canvas.restore();
      });
      if (logoOut > 0) {
        final _Rnd r2 = _Rnd(17);
        for (int i = 0; i < 80; i++) {
          final double a = r2.next() * 6.28, d = logoOut * (200 + r2.next() * 420);
          canvas.drawCircle(lc + Offset(math.cos(a) * d, math.sin(a) * d), 2 + r2.next() * 5, Paint()..color = _blues[i % 6].withValues(alpha: (1 - logoOut) * .9));
        }
      }
    }

    // ---------- schermata del lupo (smartphone e tablet) ----------
    if (wolfIn > 0) {
      final double k = _eo(wolfIn), fl = math.sin((t - 9.4) * math.pi / 1.8);
      final double sc = (0.98 + .04 * (fl * .5 + .5)) * _lerp(.9, 1, k), dy = -8 * fl;
      canvas.drawRect(view, Paint()..shader = ui.Gradient.radial(const Offset(460, 880), 700, <Color>[Color.fromRGBO(56, 189, 248, .16 * k), Color.fromRGBO(37, 99, 235, .07 * k), const Color.fromRGBO(37, 99, 235, 0)], const <double>[0, .6, 1]));
      const double ww = 1080 * .78, wh = ww * 640 / 626;
      canvas.save();
      canvas.translate(540, 860 + dy + 40 * (1 - k));
      canvas.scale(sc);
      canvas.drawImageRect(art.wolf, Rect.fromLTWH(0, 0, art.wolf.width.toDouble(), art.wolf.height.toDouble()),
          const Rect.fromLTWH(-ww / 2, -wh / 2, ww, wh), Paint()
            ..filterQuality = FilterQuality.high
            ..color = Color.fromRGBO(0, 0, 0, k));
      canvas.restore();
      final double tk = _eo(_seg(t, 9.8, 10.6));
      final TextPainter tp = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          style: TextStyle(fontSize: 108, fontWeight: FontWeight.w700, letterSpacing: -1, color: Color.fromRGBO(15, 23, 42, tk)),
          children: <InlineSpan>[
            const TextSpan(text: 'Student'),
            TextSpan(text: 'Lab', style: TextStyle(color: const Color(0xFF2563EB).withValues(alpha: tk))),
          ],
        ),
      )..layout();
      tp.paint(canvas, Offset(540 - tp.width / 2, 1920 - 250 - tp.height * .8 + 30 * (1 - tk)));
    }
  }

  @override
  bool shouldRepaint(_IntroPainter old) => old.t != t || old.art != art || old.withWolf != withWolf;
}

// Le ali del logo StudentLab (ricavate dal logo dell'app), centro in (0,0), lato 1536.
const List<List<double>> _logoPolys = <List<double>>[
  <double>[534,-330, 528,-370, 511,-382, 503,-385, 497,-385, 484,-382, 435,-378, 409,-369, 387,-365, 377,-360, 362,-356, 348,-348, 325,-341, 315,-334, 301,-329, 288,-317, 264,-307, 257,-301, 246,-298, 235,-286, 211,-270, 197,-263, 186,-253, 181,-251, 173,-242, 164,-237, 148,-216, 121,-197, 116,-190, 111,-187, 86,-161, 68,-136, 53,-122, 49,-112, 22,-76, 17,-66, 10,-62, 5,-62, -3,-68, -22,-97, -28,-102, -35,-112, -39,-123, -47,-130, -55,-144, -66,-156, -69,-162, -83,-176, -88,-184, -113,-206, -117,-213, -161,-253, -186,-270, -197,-282, -212,-288, -226,-299, -244,-309, -284,-326, -299,-334, -311,-343, -335,-348, -344,-355, -356,-361, -381,-363, -393,-373, -447,-375, -455,-372, -506,-373, -515,-371, -515,-355, -518,-348, -517,-334, -520,-325, -518,-272, -520,-248, -519,-240, -514,-236, -488,-235, -474,-231, -453,-230, -446,-228, -437,-222, -397,-216, -357,-203, -324,-188, -304,-181, -283,-167, -263,-158, -253,-150, -240,-145, -225,-133, -215,-128, -204,-117, -193,-113, -181,-102, -173,-98, -160,-85, -151,-80, -140,-67, -133,-63, -111,-42, -109,-38, -69,4, -60,21, -47,34, -43,43, -30,54, -27,66, -17,78, -7,96, 1,104, 8,105, 23,89, 29,74, 42,59, 46,49, 60,33, 76,5, 91,-9, 95,-15, 105,-22, 109,-31, 122,-41, 127,-50, 141,-66, 152,-70, 163,-84, 169,-86, 183,-99, 190,-102, 204,-117, 216,-121, 228,-133, 248,-140, 255,-148, 276,-162, 292,-166, 311,-179, 327,-184, 349,-195, 375,-199, 390,-212, 412,-213, 428,-216, 465,-228, 493,-232, 517,-231, 529,-234, 534,-242, 535,-253],
  <double>[531,-112, 522,-117, 507,-120, 455,-120, 431,-110, 393,-104, 376,-94, 356,-90, 337,-78, 326,-76, 309,-67, 305,-63, 291,-58, 268,-43, 256,-30, 237,-21, 210,0, 198,5, 179,27, 165,36, 145,56, 116,91, 101,104, 98,112, 88,124, 84,138, 69,154, 63,169, 51,190, 40,222, 34,266, 35,279, 39,281, 44,277, 49,268, 65,248, 92,223, 106,202, 123,187, 136,172, 147,169, 157,157, 168,152, 179,141, 185,138, 196,126, 209,122, 227,111, 242,105, 255,94, 273,87, 285,77, 304,73, 323,61, 337,58, 356,48, 399,40, 421,30, 459,24, 506,24, 537,18, 544,6, 544,-51, 543,-60, 539,-69, 541,-91, 538,-101],
  <double>[-531,-96, -535,-86, -535,-13, -531,17, -528,20, -511,24, -452,24, -408,30, -390,36, -377,43, -356,46, -336,57, -310,63, -289,75, -277,79, -260,91, -245,95, -233,104, -216,110, -204,122, -195,125, -187,132, -174,139, -159,155, -150,159, -138,170, -132,173, -121,186, -105,195, -87,217, -64,238, -60,246, -47,258, -43,267, -37,270, -26,283, -21,282, -21,243, -31,219, -37,190, -47,176, -54,157, -64,144, -68,132, -76,122, -87,102, -98,92, -102,84, -114,69, -138,44, -148,37, -164,20, -170,17, -197,-11, -210,-17, -223,-28, -234,-32, -246,-42, -258,-47, -270,-58, -285,-60, -304,-74, -321,-78, -336,-87, -365,-95, -380,-103, -390,-106, -420,-109, -435,-116, -445,-118, -506,-118, -513,-116, -523,-102],
  <double>[556,184, 552,165, 547,152, 546,141, 537,134, 517,131, 439,132, 405,142, 375,147, 345,163, 317,168, 306,177, 280,191, 260,197, 246,210, 235,214, 220,226, 212,229, 187,253, 167,262, 158,273, 148,280, 140,291, 108,319, 102,326, 99,334, 85,346, 82,354, 68,366, 65,376, 52,390, 47,403, 33,425, 21,438, 18,445, 9,451, 3,450, -3,444, -6,437, -16,425, -21,414, -33,400, -37,388, -60,361, -69,346, -81,333, -85,326, -119,291, -131,281, -135,275, -145,268, -151,261, -177,242, -190,229, -202,225, -215,213, -228,209, -240,198, -257,192, -270,182, -288,179, -310,165, -331,160, -353,149, -378,147, -397,139, -454,132, -508,132, -521,134, -530,138, -533,142, -534,150, -540,165, -539,183, -547,199, -547,248, -549,256, -549,273, -546,279, -535,283, -385,285, -340,298, -324,300, -291,314, -264,320, -249,330, -229,336, -219,345, -203,351, -190,362, -180,365, -167,372, -162,377, -149,383, -139,393, -130,397, -121,405, -107,413, -92,428, -84,432, -73,443, -66,446, -60,456, -14,500, -12,506, 3,521, 8,522, 12,520, 25,506, 30,498, 43,488, 47,478, 59,469, 70,453, 78,445, 86,442, 96,431, 105,426, 117,412, 121,411, 134,399, 154,392, 165,380, 177,375, 187,366, 198,361, 210,350, 223,346, 245,333, 256,330, 277,317, 307,312, 325,300, 352,299, 374,289, 389,285, 485,282, 544,284, 552,281, 556,272],];
