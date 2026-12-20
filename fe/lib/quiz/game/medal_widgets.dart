// Medaglie per argomento: la moneta (faccia piatta, smusso, spessore, riflesso e lampo di luce), la pila del
// profilo (appena sovrapposte, oscillano; tocca per aprirle) e il dettaglio con argomenti e medaglie richieste.
// Dati: GET /game/medals/user/{id} (BE/routes/game_medals.py), regole in BE/services/game_medals.py.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'game_widgets.dart';

/// Icone che si possono dare a una medaglia (nome salvato sul server → icona). Le usa anche il pannello admin.
const Map<String, IconData> kMedalIcons = <String, IconData>{
  'workspace_premium': Icons.workspace_premium,
  'code': Icons.code,
  'terminal': Icons.terminal,
  'functions': Icons.functions,
  'alt_route': Icons.alt_route,
  'data_array': Icons.data_array,
  'memory': Icons.memory,
  'memory_alt': Icons.memory,
  'folder': Icons.folder,
  'account_tree': Icons.account_tree,
  'join': Icons.join_inner,
  'share': Icons.share,
  'tag': Icons.tag,
  'casino': Icons.casino,
  'percent': Icons.percent,
  'hub': Icons.hub,
  'grid_on': Icons.grid_on,
  'view_in_ar': Icons.view_in_ar,
  'swap_horiz': Icons.swap_horiz,
  'scatter_plot': Icons.scatter_plot,
  'straighten': Icons.straighten,
  'calculate': Icons.calculate,
  'pin': Icons.pin,
  'developer_board': Icons.developer_board,
  'all_inclusive': Icons.all_inclusive,
  'fast_forward': Icons.fast_forward,
  'sd_storage': Icons.sd_storage,
  'desktop_windows': Icons.desktop_windows,
  'shield': Icons.shield,
  'storage': Icons.storage,
  'dns': Icons.dns,
  'public': Icons.public,
  'apps': Icons.apps,
  'local_shipping': Icons.local_shipping,
  'router': Icons.router,
  'lan': Icons.lan,
  'science': Icons.science,
  'visibility': Icons.visibility,
  'image': Icons.image,
  'palette': Icons.palette,
  'tune': Icons.tune,
  'graphic_eq': Icons.graphic_eq,
  'compress': Icons.compress,
  'photo_filter': Icons.photo_filter,
  'integration_instructions': Icons.integration_instructions,
  'travel_explore': Icons.travel_explore,
  'engineering': Icons.engineering,
  'psychology': Icons.psychology,
  'school': Icons.school,
  'emoji_events': Icons.emoji_events,
  'bolt': Icons.bolt,
  'star': Icons.star,
};

/// Colori proposti nel pannello admin (uno per materia, l'oro per i titoli).
const List<String> kMedalColors = <String>[
  '#2F64F0', '#5236F0', '#E03C8F', '#F07A14', '#00C2A4', '#0FA0F0', '#F2321F', '#F5B800', '#14A44D', '#7A5C3E',
];

IconData medalIcon(Object? name) => kMedalIcons[name?.toString()] ?? Icons.workspace_premium;

Color medalColor(Object? hex) {
  final String value = (hex?.toString() ?? '').replaceFirst('#', '');
  final int? parsed = int.tryParse(value, radix: 16);
  return parsed == null || value.length != 6 ? const Color(0xFF2F64F0) : Color(0xFF000000 | parsed);
}

/// La moneta. [glint] (0..1) fa passare il lampo di luce; null = fermo.
class MedalCoin extends StatelessWidget {
  const MedalCoin({super.key, required this.medal, this.size = 52, this.glint, this.dimmed = false});

  final Map<String, dynamic> medal;
  final double size;
  final double? glint;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final Color base = medalColor(medal['color']);
    final Color light = Color.lerp(base, Colors.white, 0.38)!;
    final Color dark = Color.lerp(base, Colors.black, 0.5)!;
    final bool title = medal['is_title'] == true;
    Widget coin = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: const Alignment(-0.8, -1),
          end: const Alignment(0.8, 1),
          colors: <Color>[light, base, dark],
          stops: const <double>[0, 0.52, 1],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(color: dark, offset: Offset(0, size * 0.055)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: size * 0.18, offset: Offset(0, size * 0.13)),
        ],
      ),
      child: ClipOval(
        child: Stack(fit: StackFit.expand, children: <Widget>[
          // smusso: luce in alto, ombra in basso, dello stesso colore
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.white.withValues(alpha: 0.30),
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.18),
                ],
                stops: const <double>[0, 0.08, 0.9, 1],
              ),
            ),
          ),
          // riflesso diagonale del metallo
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Colors.white.withValues(alpha: 0.50),
                  Colors.white.withValues(alpha: 0.12),
                  Colors.transparent,
                ],
                stops: const <double>[0, 0.36, 0.37],
              ),
            ),
          ),
          // bordino in rilievo (doppio per i titoli)
          Padding(
            padding: EdgeInsets.all(size * 0.11),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.38), width: math.max(1.2, size * 0.025)),
              ),
            ),
          ),
          if (title)
            Padding(
              padding: EdgeInsets.all(size * 0.045),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.30), width: math.max(1, size * 0.018)),
                ),
              ),
            ),
          Center(
            child: Icon(
              medalIcon(medal['icon']),
              size: size * 0.44,
              color: Colors.white,
              shadows: <Shadow>[
                Shadow(color: Colors.black.withValues(alpha: 0.45), offset: Offset(0, size * 0.03)),
                Shadow(color: Colors.white.withValues(alpha: 0.30), offset: Offset(0, -size * 0.02)),
              ],
            ),
          ),
          if (glint != null)
            FractionalTranslation(
              translation: Offset(-1.6 + 3.2 * glint!, 0),
              child: Transform.rotate(
                angle: 0.45,
                child: Center(
                  child: Container(
                    width: size * 0.22,
                    height: size * 2,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: <Color>[
                        Colors.white.withValues(alpha: 0),
                        Colors.white.withValues(alpha: 0.55),
                        Colors.white.withValues(alpha: 0),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
    if (dimmed) {
      coin = Opacity(
        opacity: 0.45,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.2126, 0.7152, 0.0722, 0, 0, //
            0.2126, 0.7152, 0.0722, 0, 0, //
            0.2126, 0.7152, 0.0722, 0, 0, //
            0, 0, 0, 1, 0,
          ]),
          child: coin,
        ),
      );
    }
    return coin;
  }
}

/// Pila del profilo: medaglie appena sovrapposte che oscillano piano e ogni tanto luccicano.
/// Tocca la pila per allargarla; con la pila aperta tocca una medaglia per il dettaglio.
class MedalStack extends StatefulWidget {
  const MedalStack({super.key, required this.medals, this.size = 50});

  final List<Map<String, dynamic>> medals;
  final double size;

  @override
  State<MedalStack> createState() => _MedalStackState();
}

class _MedalStackState extends State<MedalStack> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 5500))..repeat();
  bool _open = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> medals = widget.medals;
    final double s = widget.size;
    final double step = _open ? s + 8 : s * 0.72;
    final double width = s + step * (medals.length - 1) + 8;
    final Widget stack = SizedBox(
      width: width,
      height: s + 14,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? _) {
          final double t = _controller.value;
          return Stack(clipBehavior: Clip.none, children: <Widget>[
            // la prima medaglia sta sopra: si dipinge per ultima
            for (int i = medals.length - 1; i >= 0; i--)
              AnimatedPositioned(
                key: ValueKey<Object?>(medals[i]['code']),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                left: i * step,
                top: 4,
                child: _swaying(i, t, medals[i]),
              ),
          ]);
        },
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _open = !_open),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: stack),
    );
  }

  Widget _swaying(int i, double t, Map<String, dynamic> medal) {
    final double phase = (t * 2 * math.pi * 1.3) + i * 0.55;
    final double angle = math.sin(phase) * 0.05;
    final double dy = (math.sin(phase) + 1) * -1;
    // lampo: passa nell'ultimo 30% del giro, sfasato per medaglia
    final double g = ((t + i * 0.08) % 1.0);
    final double? glint = g > 0.62 && g < 0.85 ? (g - 0.62) / 0.23 : null;
    final Widget coin = Transform.translate(
      offset: Offset(0, dy),
      child: Transform.rotate(angle: angle, child: MedalCoin(medal: medal, size: widget.size, glint: glint)),
    );
    if (!_open) return coin;
    return GestureDetector(onTap: () => showMedalDetail(context, medal), child: coin);
  }
}

String _date(String? iso) {
  final DateTime? at = DateTime.tryParse(iso ?? '')?.toLocal();
  if (at == null) return '';
  const List<String> months = <String>['gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno', 'luglio',
    'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre'];
  return '${at.day} ${months[at.month - 1]} ${at.year}';
}

/// Dettaglio: moneta grande, nome, materia o «Titolo», argomenti, medaglie richieste, data.
Future<void> showMedalDetail(BuildContext context, Map<String, dynamic> medal) {
  final bool title = medal['is_title'] == true;
  final List<Map<String, dynamic>> topics = (medal['topics'] as List? ?? const <dynamic>[])
      .whereType<Map>()
      .map((Map m) => Map<String, dynamic>.from(m))
      .toList();
  final List<String> requires = (medal['requires'] as List? ?? const <dynamic>[])
      .map((dynamic r) => r is Map ? '${r['name']}' : '$r')
      .toList();
  final String when = _date(medal['awarded_at']?.toString());
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => Dialog(
      backgroundColor: AppColors.eleganceMidnight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 620),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            MedalCoin(medal: medal, size: title ? 116 : 104),
            const SizedBox(height: 16),
            Text(medal['name']?.toString() ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.pureWhite, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(title ? 'Titolo' : (medal['subject']?.toString() ?? ''),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 13)),
            if (when.isNotEmpty)
              Text(when, style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.45), fontSize: 12)),
            if (requires.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: <Widget>[
                for (final String r in requires)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.brandNightBlue,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.18)),
                    ),
                    child: Text(r, style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.85), fontSize: 12)),
                  ),
              ]),
            ],
            if (topics.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              for (final Map<String, dynamic> t in topics)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.brandNightBlue.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(children: <Widget>[
                    Expanded(
                      child: Text(t['name']?.toString() ?? '',
                          style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.85), fontSize: 13)),
                    ),
                    if (t['questions'] != null)
                      Text('${t['correct'] ?? 0}/${t['questions']}',
                          style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 12)),
                  ]),
                ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Chiudi')),
            ),
          ]),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- profilo: classe e medaglie

/// Una sola richiesta per profilo (classe + medaglie), condivisa dai pezzi dell'intestazione.
class ProfileGameData {
  static final Map<int, Future<Map<String, dynamic>>> _cache = <int, Future<Map<String, dynamic>>>{};
  static final Map<int, DateTime> _at = <int, DateTime>{};

  static Future<Map<String, dynamic>> load(int userId) {
    final DateTime? at = _at[userId];
    if (at == null || DateTime.now().difference(at) > const Duration(seconds: 60)) {
      _at[userId] = DateTime.now();
      _cache[userId] = ApiService().getProfileGame(userId).catchError((Object _) {
        _at.remove(userId);
        return <String, dynamic>{};
      });
    }
    return _cache[userId]!;
  }
}

/// Stemma della classe, a sinistra della foto profilo. Tocca per la scala delle classi.
class ProfileClassEmblem extends StatelessWidget {
  const ProfileClassEmblem({super.key, required this.userId, this.size = 40});

  final int userId;
  final double size;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: ProfileGameData.load(userId),
      builder: (BuildContext context, AsyncSnapshot<Map<String, dynamic>> snap) {
        final Object? cls = snap.data?['class'];
        if (cls is! Map) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(right: 10, top: 16),
          child: GestureDetector(
            onTap: () => showClassLadder(context, (cls['level'] as num? ?? 0).toInt()),
            child: Tooltip(
              message: cls['name']?.toString() ?? '',
              child: ClassEmblem(
                  code: cls['code']?.toString() ?? '', material: cls['material']?.toString() ?? '', size: size),
            ),
          ),
        );
      },
    );
  }
}

/// Classe accanto a «Studente»/«Docente»: stemma piccolo e nome.
class ProfileClassName extends StatelessWidget {
  const ProfileClassName({super.key, required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: ProfileGameData.load(userId),
      builder: (BuildContext context, AsyncSnapshot<Map<String, dynamic>> snap) {
        final Object? cls = snap.data?['class'];
        if (cls is! Map) return const SizedBox.shrink();
        final List<Color> c = materialColors(cls['material']?.toString() ?? '');
        return InkWell(
          onTap: () => showClassLadder(context, (cls['level'] as num? ?? 0).toInt()),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: c[1].withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: c[1].withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ClassEmblem(code: cls['code']?.toString() ?? '', material: cls['material']?.toString() ?? '', size: 16),
                const SizedBox(width: 5),
                Text(cls['name']?.toString() ?? '',
                    style: TextStyle(color: c[1], fontSize: 11, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Le medaglie ottenute, dentro il riquadro del profilo, sotto ateneo/dipartimento/corso.
class ProfileMedalStack extends StatelessWidget {
  const ProfileMedalStack({super.key, required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: ProfileGameData.load(userId),
      builder: (BuildContext context, AsyncSnapshot<Map<String, dynamic>> snap) {
        final List<Map<String, dynamic>> medals = (snap.data?['medals'] as List? ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map m) => Map<String, dynamic>.from(m))
            .toList();
        if (medals.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Align(alignment: Alignment.centerLeft, child: MedalStack(medals: medals)),
        );
      },
    );
  }
}
