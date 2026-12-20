// Sfide e badge: pezzi in comune (badge «In arrivo» che oscilla, icone e colori dei badge,
// apertura del quiz di una sfida con la schermata dei quiz che c'è già).
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../services/auth_session.dart';
import '../../social/admin/academic_catalog_tools.dart' show catalogErrorText;
import '../../social/social_models.dart' show SocialUserType;
import '../../social/widgets/studentlab_user_avatar.dart';
import '../../theme/nightTheme.dart';
import '../../widgets/studentlab_coming_soon_badge.dart';
import '../quiz.dart';

/// Larghezza massima dei contenuti su PC, tablet e laptop.
const double kGameMaxWidth = 860;

Widget gameBody(Widget child, {double maxWidth = kGameMaxWidth}) {
  return Center(
    child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
  );
}

String gameError(Object error, String fallback) => catalogErrorText(error, fallback);

/// Icona dello studente o del docente, come nel resto dell'app (role: 'teacher' o 'student').
Widget userAvatar(Object? role, {double radius = 19}) => StudentLabUserAvatar(
      type: role?.toString() == 'teacher' ? SocialUserType.teacher : SocialUserType.student,
      radius: radius,
    );

/// La tua icona.
Widget myAvatar({double radius = 19}) =>
    StudentLabUserAvatar(type: AuthSession.instance.currentUser?.type ?? SocialUserType.student, radius: radius);

/// Lo stesso movimento del badge «IN ARRIVO» della home (Simulazione esame).
class WiggleComingSoonBadge extends StatefulWidget {
  const WiggleComingSoonBadge({super.key, this.seed = 0});

  final int seed;

  @override
  State<WiggleComingSoonBadge> createState() => _WiggleComingSoonBadgeState();
}

class _WiggleComingSoonBadgeState extends State<WiggleComingSoonBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 760 + (widget.seed % 4) * 90),
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.seed * 115), () {
      if (mounted) _controller.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: const StudentLabComingSoonBadge(),
      builder: (BuildContext context, Widget? child) {
        final double t = Curves.easeInOut.transform(_controller.value);
        return Transform.translate(
          offset: Offset(-1.6 + 3.2 * t, 0),
          child: Transform.rotate(angle: -0.025 + 0.050 * t, child: child),
        );
      },
    );
  }
}

IconData badgeIcon(String code) {
  switch (code) {
    case 'wins':
      return Icons.emoji_events_rounded;
    case 'challenger':
      return Icons.sports_kabaddi_rounded;
    case 'fair_play':
      return Icons.handshake_rounded;
    case 'friendship':
      return Icons.people_alt_rounded;
    case 'perfect':
      return Icons.gps_fixed_rounded;
    case 'lightning':
      return Icons.bolt_rounded;
    case 'explorer':
      return Icons.explore_rounded;
    case 'streak':
      return Icons.local_fire_department_rounded;
    default:
      return Icons.task_alt_rounded;
  }
}

/// Colore del medaglione: preso dal tema attivo, così cambia con il tema scelto.
Color badgeColor(String code) {
  switch (code) {
    case 'wins':
      return AppColors.socialBlue;
    case 'challenger':
      return AppColors.orangeAccent;
    case 'fair_play':
      return AppColors.greenAccent;
    case 'friendship':
      return AppColors.purpleAccent;
    case 'perfect':
      return AppColors.royalIndigo;
    case 'lightning':
      return AppColors.amber;
    case 'explorer':
      return AppColors.cyanAccent;
    case 'streak':
      return AppColors.redAccent;
    default:
      return AppColors.skyBlue;
  }
}

/// Materiali, dal più fragile al più duro. Colori fissi (uguali in ogni tema), così il diamante
/// sembra sempre un diamante: [chiaro, medio, scuro].
const Map<String, List<Color>> kMaterials = <String, List<Color>>{
  'Argilla': <Color>[Color(0xFFE3A87C), Color(0xFFB5651D), Color(0xFF6B3410)],
  'Legno': <Color>[Color(0xFFC49A6C), Color(0xFF8D6E63), Color(0xFF4E342E)],
  'Rame': <Color>[Color(0xFFF6B08A), Color(0xFFC8693E), Color(0xFF7A3519)],
  'Bronzo': <Color>[Color(0xFFF2C98A), Color(0xFFCD7F32), Color(0xFF6E3F12)],
  'Ferro': <Color>[Color(0xFFC9CED3), Color(0xFF7D858D), Color(0xFF3B4147)],
  'Acciaio': <Color>[Color(0xFFEEF3F7), Color(0xFF9FB2C2), Color(0xFF4D6274)],
  'Titanio': <Color>[Color(0xFFF1EEF7), Color(0xFFA9A2BE), Color(0xFF4F4866)],
  'Zaffiro': <Color>[Color(0xFF8FB7FF), Color(0xFF2F6BFF), Color(0xFF0B2A8A)],
  'Diamante': <Color>[Color(0xFFFFFFFF), Color(0xFFC9F6FF), Color(0xFF6FD3F7)],
};

/// Materiali chiari: sopra ci va un'icona scura.
bool materialIsLight(String material) =>
    material == 'Acciaio' || material == 'Titanio' || material == 'Diamante';

List<Color> materialColors(String material) =>
    kMaterials[material] ?? <Color>[AppColors.slateGrey, AppColors.slateGrey, AppColors.eleganceDeepNavy];

/// Livelli dei badge: dal materiale meno duro al più duro.
const List<String> kBadgeLevelMaterials = <String>['', 'Bronzo', 'Acciaio', 'Zaffiro', 'Diamante'];

/// Colore principale del livello (testi e bordi).
Color badgeLevelColor(int level) =>
    level <= 0 ? AppColors.slateGrey : materialColors(kBadgeLevelMaterials[level.clamp(1, 4)])[1];

LinearGradient badgeLevelGradient(int level) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: level <= 0
          ? <Color>[AppColors.slateGrey, AppColors.slateGrey]
          : materialColors(kBadgeLevelMaterials[level.clamp(1, 4)]),
    );

/// Nell'app i materiali non si nominano: il livello si legge come ×1 … ×4 e dal colore.
String badgeLevelName(int level) => level <= 0 ? 'Da sbloccare' : '×${level.clamp(1, 4)}';

String badgeDescription(String code) {
  switch (code) {
    case 'wins':
      return 'Sfide vinte';
    case 'challenger':
      return 'Sfide lanciate';
    case 'fair_play':
      return 'Sfide ricevute e giocate';
    case 'friendship':
      return 'Sfide con la stessa persona';
    case 'perfect':
      return 'Quiz con tutte le risposte giuste';
    case 'lightning':
      return 'Bonus velocità pieno';
    case 'explorer':
      return 'Materie diverse con punti';
    case 'streak':
      return 'Giorni di fila';
    default:
      return 'Risposte giuste in totale';
  }
}

const List<double> _grey = <double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
];

/// Medaglione stile GitHub: disco con il colore del badge, anello del livello e «×2 ×3 ×4».
class GameBadgeMedal extends StatelessWidget {
  const GameBadgeMedal({super.key, required this.badge, this.size = 56, this.onTap});

  final Map<String, dynamic> badge;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String code = badge['code']?.toString() ?? '';
    final int level = (badge['level'] as num? ?? 0).toInt();
    final Color color = badgeColor(code);
    final Color deep = AppColors.eleganceDeepNavy;
    Widget disc = Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.065),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: badgeLevelGradient(level),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: size * 0.1, offset: Offset(0, size * 0.05)),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-0.35, -0.45),
            radius: 0.95,
            colors: <Color>[color, Color.lerp(color, deep, 0.7)!],
          ),
          border: Border.all(color: AppColors.pureWhite.withValues(alpha: 0.18), width: size * 0.02),
        ),
        child: Icon(badgeIcon(code), color: AppColors.pureWhite, size: size * 0.44),
      ),
    );
    if (level == 0) {
      disc = Opacity(opacity: 0.5, child: ColorFiltered(colorFilter: const ColorFilter.matrix(_grey), child: disc));
    }
    return Tooltip(
      message: '${badge['name'] ?? ''} · ${badgeLevelName(level)}',
      child: InkWell(
        onTap: onTap ?? () => showGameBadgeDetail(context, badge),
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size + 6,
          height: size + 4,
          child: Stack(clipBehavior: Clip.none, children: <Widget>[
            disc,
            if (level >= 2)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: size * 0.09, vertical: size * 0.015),
                  decoration: BoxDecoration(
                    gradient: badgeLevelGradient(level),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.darkElegance, width: 2),
                  ),
                  child: Text('×$level',
                      style: TextStyle(
                          color: level == 3 ? Colors.white : const Color(0xFF0B1530),
                          fontSize: size * 0.19,
                          fontWeight: FontWeight.w800)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

String _dayLabel(String? iso) {
  final DateTime? value = DateTime.tryParse(iso ?? '')?.toLocal();
  if (value == null) return '';
  const List<String> months = <String>['gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno', 'luglio',
    'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre'];
  return '${value.day} ${months[value.month - 1]} ${value.year}';
}

/// Dettaglio: medaglione grande, i 4 livelli con le soglie e la data di ogni livello sbloccato.
Future<void> showGameBadgeDetail(BuildContext context, Map<String, dynamic> badge) {
  final String code = badge['code']?.toString() ?? '';
  final int level = (badge['level'] as num? ?? 0).toInt();
  final int count = (badge['count'] as num? ?? 0).toInt();
  final List<int> levels =
      (badge['levels'] as List? ?? const <dynamic>[]).map((dynamic v) => (v as num).toInt()).toList();
  final List<String> dates = (badge['level_dates'] as List? ?? const <dynamic>[]).map((dynamic v) => '$v').toList();
  final String partner = badge['partner_name']?.toString() ?? '';
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => Dialog(
      backgroundColor: AppColors.eleganceMidnight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            GameBadgeMedal(badge: badge, size: 116, onTap: () {}),
            const SizedBox(height: 14),
            Text(level > 0 ? '${badge['name']} · ${badgeLevelName(level)}' : '${badge['name']}',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.pureWhite, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(partner.isNotEmpty ? '${badgeDescription(code)} · $partner' : badgeDescription(code),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 13)),
            const SizedBox(height: 4),
            Text('$count', style: TextStyle(color: badgeLevelColor(level), fontSize: 22, fontWeight: FontWeight.w800)),
            if (levels.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: <Widget>[
                for (int i = 0; i < levels.length; i++)
                  Opacity(
                    opacity: i < level ? 1 : 0.4,
                    child: Container(
                      width: 82,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.brandNightBlue,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: i < level ? badgeLevelColor(i + 1) : AppColors.skyBlue.withValues(alpha: 0.1)),
                      ),
                      child: Column(children: <Widget>[
                        Text(badgeLevelName(i + 1),
                            style: TextStyle(
                                color: badgeLevelColor(i + 1), fontWeight: FontWeight.w800, fontSize: 12.5)),
                        Text('${levels[i]}',
                            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.75), fontSize: 12)),
                      ]),
                    ),
                  ),
              ]),
            ],
            if (dates.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              for (int i = dates.length - 1; i >= 0; i--)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.skyBlue.withValues(alpha: 0.08))),
                  ),
                  child: Row(children: <Widget>[
                    Expanded(
                      child: Text(
                          '${badgeLevelName(i + 1)}${i < levels.length ? ' · ${levels[i]}' : ''}',
                          style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.8), fontSize: 13)),
                    ),
                    Text(_dayLabel(dates[i]),
                        style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 12.5)),
                  ]),
                ),
            ],
            const SizedBox(height: 6),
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

// ---------------------------------------------------------------- classi (da Matricola a Dottore di ricerca)

IconData classIcon(String code) {
  switch (code) {
    case 'primo_anno':
      return Icons.menu_book_rounded;
    case 'secondo_anno':
      return Icons.auto_stories_rounded;
    case 'laureando':
      return Icons.history_edu_rounded;
    case 'dottore':
      return Icons.school_rounded;
    case 'magistrale':
      return Icons.local_library_rounded;
    case 'dottore_magistrale':
      return Icons.workspace_premium_rounded;
    case 'dottorando':
      return Icons.science_rounded;
    case 'dottore_ricerca':
      return Icons.emoji_objects_rounded;
    default:
      return Icons.backpack_rounded;
  }
}

class _HexClipper extends CustomClipper<Path> {
  const _HexClipper();

  @override
  Path getClip(Size size) {
    final double w = size.width, h = size.height;
    return Path()
      ..moveTo(w * 0.5, 0)
      ..lineTo(w * 0.94, h * 0.25)
      ..lineTo(w * 0.94, h * 0.75)
      ..lineTo(w * 0.5, h)
      ..lineTo(w * 0.06, h * 0.75)
      ..lineTo(w * 0.06, h * 0.25)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Stemma della classe: esagono nel materiale della classe (bordo e fondo sfumati) con il suo simbolo.
class ClassEmblem extends StatelessWidget {
  const ClassEmblem({super.key, required this.code, required this.material, this.size = 40, this.dimmed = false});

  final String code;
  final String material;
  final double size;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final List<Color> c = materialColors(material);
    final double inset = size * 0.08;
    final Widget hex = SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: <Widget>[
        ClipPath(
          clipper: const _HexClipper(),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[c[2], c[1], c[0]]),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.all(inset),
          child: ClipPath(
            clipper: const _HexClipper(),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c),
              ),
            ),
          ),
        ),
        if (material == 'Diamante')
          Positioned(
            top: size * 0.14,
            right: size * 0.2,
            child: Icon(Icons.auto_awesome, size: size * 0.2, color: Colors.white.withValues(alpha: 0.9)),
          ),
        Icon(classIcon(code),
            size: size * 0.46, color: materialIsLight(material) ? const Color(0xFF0B1530) : Colors.white),
      ]),
    );
    return dimmed ? Opacity(opacity: 0.55, child: hex) : hex;
  }
}

/// Etichetta della classe (profilo): stemma piccolo, nome e materiale. Tocca per la scala delle classi.
class ClassPill extends StatelessWidget {
  const ClassPill({super.key, required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final String material = data['material']?.toString() ?? '';
    final List<Color> c = materialColors(material);
    return InkWell(
      onTap: () => showClassLadder(context, (data['level'] as num? ?? 0).toInt()),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 3, 12, 3),
        decoration: BoxDecoration(
          color: c[1].withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c[1].withValues(alpha: 0.5)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          ClassEmblem(code: data['code']?.toString() ?? '', material: material, size: 24),
          const SizedBox(width: 7),
          Flexible(
            child: Text('${data['name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c[0], fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }
}

/// Requisito di una classe detto in modo concreto: «30 giorni di fila», «10 materie diverse»…
/// Con [progress] aggiunge quanto hai già: «12/30 giorni di fila».
String classRequirementText(Map<dynamic, dynamic> b, {bool progress = false}) {
  final int need = (b['count'] as num? ?? 0).toInt();
  final int have = (b['have_count'] as num? ?? 0).toInt();
  final String n = progress && have < need ? '${have.clamp(0, need)}/$need' : '$need';
  switch (b['code']) {
    case 'streak':
      return '$n giorni di fila';
    case 'explorer':
      return '$n materie diverse';
    case 'perfect':
      return '$n quiz perfetti';
    case 'wins':
      return '$n sfide vinte';
    case 'correct':
      return '$n risposte giuste';
    case 'medals':
      return '$n medaglie';
    case 'titles':
      return n == '1' ? '1 titolo' : '$n titoli';
    default:
      return '${b['name']} $n';
  }
}

String formatPoints(num value) {
  final String digits = value.round().abs().toString();
  final StringBuffer out = StringBuffer(value < 0 ? '-' : '');
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Scala di tutte le classi, dalla più alta: punti, sfide vinte e badge richiesti; la tua evidenziata.
Future<void> showClassLadder(BuildContext context, int current) async {
  List<Map<String, dynamic>> classes = <Map<String, dynamic>>[];
  try {
    classes = await ApiService().getGameClasses();
  } catch (_) {
    return;
  }
  if (!context.mounted || classes.isEmpty) return;
  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => Dialog(
      backgroundColor: AppColors.eleganceMidnight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: ListView(padding: const EdgeInsets.all(16), shrinkWrap: true, children: <Widget>[
          for (final Map<String, dynamic> c in classes.reversed) _LadderStep(data: c, current: current),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Chiudi')),
          ),
        ]),
      ),
    ),
  );
}

class _LadderStep extends StatelessWidget {
  const _LadderStep({required this.data, required this.current});

  final Map<String, dynamic> data;
  final int current;

  @override
  Widget build(BuildContext context) {
    final int level = (data['level'] as num? ?? 0).toInt();
    final bool mine = level == current;
    final String material = data['material']?.toString() ?? '';
    final List<String> needs = <String>[
      if ((data['wins'] as num? ?? 0) > 0) '${data['wins']} sfide vinte',
      for (final dynamic b in (data['badges'] as List? ?? const <dynamic>[]))
        if (b is Map) classRequirementText(b),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: mine ? materialColors(material)[1].withValues(alpha: 0.12) : AppColors.brandNightBlue,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: mine ? materialColors(material)[1].withValues(alpha: 0.6) : AppColors.skyBlue.withValues(alpha: 0.08)),
      ),
      child: Row(children: <Widget>[
        ClassEmblem(code: data['code']?.toString() ?? '', material: material, size: 40, dimmed: level > current),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(data['name']?.toString() ?? '',
                style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
            if (needs.isNotEmpty)
              Text(needs.join(' · '),
                  style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 11.5)),
          ]),
        ),
        Text(formatPoints(data['points'] as num? ?? 0),
            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.8), fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

/// Apre il quiz di una sfida con la schermata dei quiz che c'è già (timer e correzione alla consegna).
Future<void> openChallengeAttempt(BuildContext context, Map<String, dynamic> attempt) async {
  final int? attemptId = int.tryParse('${attempt['attempt_id']}');
  final List<Map<String, dynamic>> questions = (attempt['questions'] as List? ?? const <dynamic>[])
      .whereType<Map>()
      .map((Map item) => Map<String, dynamic>.from(item))
      .toList();
  if (attemptId == null || questions.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Il quiz della sfida non è disponibile.')));
    return;
  }
  final DateTime? startedAt = DateTime.tryParse(attempt['started_at']?.toString() ?? '');
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => QuizPage.assigned(
      attemptId: attemptId,
      department: attempt['department']?.toString() ?? '',
      course: attempt['course']?.toString() ?? '',
      sub: attempt['subject']?.toString() ?? '',
      assignedQuestions: questions,
      timeLimitSeconds: int.tryParse('${attempt['time_limit_seconds']}'),
      assignedStartedAt: startedAt?.toLocal(),
      executionMode: attempt['execution_mode']?.toString() ?? 'simulation',
      externalActivityPolicy: attempt['external_activity_policy']?.toString() ?? 'disabled',
    ),
  ));
}

String subjectLabel(Object? raw) {
  final String value = raw?.toString().replaceAll('_', ' ').trim() ?? '';
  if (value.isEmpty) return '';
  return value[0].toUpperCase() + value.substring(1);
}

String weightLabel(Object? weight) {
  final num value = weight is num ? weight : num.tryParse('$weight') ?? 1;
  return '×${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1).replaceAll('.', ',')}';
}

String relativeDay(String? iso) {
  final DateTime? value = DateTime.tryParse(iso ?? '')?.toLocal();
  if (value == null) return '';
  final DateTime now = DateTime.now();
  final int days = DateTime(now.year, now.month, now.day).difference(DateTime(value.year, value.month, value.day)).inDays;
  if (days <= 0) return 'oggi';
  if (days == 1) return 'ieri';
  if (days < 7) return '$days giorni fa';
  return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
}

String hoursLeft(String? iso) {
  final DateTime? value = DateTime.tryParse(iso ?? '')?.toLocal();
  if (value == null) return '';
  final Duration left = value.difference(DateTime.now());
  if (left.isNegative) return 'scaduta';
  if (left.inHours >= 1) return 'scade tra ${left.inHours} h';
  return 'scade tra ${left.inMinutes.clamp(1, 59)} min';
}
