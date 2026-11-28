import 'package:flutter/material.dart';

import '../faq/faq_api_service.dart';
import '../faq/faq_widgets.dart';
import '../services/api_service.dart';
import '../services/auth_session.dart';
import '../social/social_models.dart';
import '../theme/app_palette.dart';
import '../widgets/studentlab_ui/studentlab_ui.dart';
import 'calendar_api_service.dart';
import 'calendar_editor_page.dart';
import 'calendar_overlays.dart';
import 'calendar_event_page.dart';
import 'calendar_import_page.dart';
import 'calendar_widgets.dart';

/// Calendario accademico (canvas: Calendario · prossimi / mese).
/// Per ospiti e utenti; chi ha l'account parte dal proprio percorso.
class CalendarHomePage extends StatefulWidget {
  final int? subjectId;
  final String? subjectName;
  final bool embedded;

  const CalendarHomePage({super.key, this.subjectId, this.subjectName, this.embedded = false});

  @override
  State<CalendarHomePage> createState() => _CalendarHomePageState();
}

class _CalendarHomePageState extends State<CalendarHomePage> {
  final CalendarApiService _api = CalendarApiService();
  final FaqApiService _filtersApi = FaqApiService();

  List<Map<String, dynamic>> _subjects = [];
  String? _university;
  String? _department;
  String? _course;
  int? _subjectId;
  String _view = 'month';
  String? _kind;
  String? _curriculum;
  String _section = 'events';
  DateTime _week = _monday(DateTime.now());
  // Orario: giorno scelto e vista (null = automatica: giorno sul telefono).
  DateTime _day = _dateOnly(DateTime.now());
  String? _lessonsView;
  List<Map<String, dynamic>> _lessons = [];

  static DateTime _monday(DateTime day) =>
      DateTime(day.year, day.month, day.day).subtract(Duration(days: day.weekday - 1));
  static const _lm18Curricula = <String>[
    'ARTIFICIAL INTELLIGENCE AND MACHINE LEARNING',
    'COMPUTER VISION AND MULTIMEDIA TECHNOLOGIES',
    'DISTRIBUTED ARCHITECTURES AND CYBERSECURITY',
    'HEALTH INFORMATICS',
    'QUANTUM PROGRAMMING AND HPC',
    'THEORETICAL COMPUTER SCIENCE',
  ];
  static const _l31Channels = <String>[
    '1° A-E', '1° F-N', '1° O-Z', '2° A-L', '2° M-Z',
    '3° A-L (AI AND ROBOTICS)', '3° A-L (COMP. TH. AND Q. ALG.)',
    '3° A-L (COMP. GR. AND GAMES)', '3° A-L (CYBERSECURITY AND D. F.)',
    '3° A-L (DATA SCIENCE)', '3° A-L (PROG. WEB, MOBILE AND V.E.)',
    '3° M-Z (AI AND ROBOTICS)', '3° M-Z (COMP. TH. AND Q. ALG.)',
    '3° M-Z (COMP. GR. AND GAMES)', '3° M-Z (CYBERSECURITY AND D. F.)',
    '3° M-Z (DATA SCIENCE)', '3° M-Z (PROG. WEB, MOBILE AND V.E.)',
  ];
  bool get _isLm18 => (_course ?? '').toLowerCase().contains('lm-18') ||
      (_course ?? '').toLowerCase().contains('informatica magistrale');
  bool get _isL31 => (_course ?? '').toLowerCase().contains('l-31') ||
      ((_course ?? '').toLowerCase().contains('informatica') && !_isLm18);
  bool _showAcademicFilters = false;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selectedDay;

  List<Map<String, dynamic>> _events = [];
  List<Map<String, dynamic>> _periods = [];
  List<Map<String, dynamic>> _followed = [];
  // Appelli delle materie del mio percorso ancora da sostenere (/calendar/my-exams).
  List<Map<String, dynamic>> _myExams = [];
  Set<String> _myExamIds = <String>{};
  bool _showAllMyExams = false;
  bool _loading = true;
  String? _error;
  bool _canWrite = false;
  List<int> _reminders = const [7, 1];

  String _pathKey(String key, String value) {
    final text = value.trim().toLowerCase();
    if (key == 'university' && (text == 'unict' || text.contains('università di catania') ||
        text.contains('università degli studi di catania'))) return 'unict';
    if (key == 'department') {
      if (text == 'dmi' || text.contains('matematica e informatica')) return 'dmi';
      if (text == 'dsbga' || text.contains('scienze biologiche, geologiche')) return 'dsbga';
    }
    if (key == 'course') {
      if (RegExp(r'\blm[ -]?18\b').hasMatch(text) || text.contains('informatica magistrale')) return 'lm-18';
      if (RegExp(r'\blm[ -]?40\b').hasMatch(text) || text.contains('matematica magistrale')) return 'lm-40';
      if (RegExp(r'\bl[ -]?31\b').hasMatch(text) || text == 'informatica' ||
          text == 'scienze e tecnologie informatiche') return 'l-31';
      if (RegExp(r'\bl[ -]?35\b').hasMatch(text) || text == 'matematica') return 'l-35';
      if (RegExp(r'\bl[ -]?13\b').hasMatch(text) || text == 'scienze biologiche') return 'l-13';
    }
    return text;
  }

  String _displayPath(String key, String value) {
    const names = <String, String>{'unict': 'Università di Catania',
      'dmi': 'Dipartimento di Matematica e Informatica',
      'dsbga': 'Dipartimento di Scienze Biologiche, Geologiche e Ambientali',
      'l-31': 'Informatica L-31', 'lm-18': 'Informatica magistrale (LM-18)',
      'l-35': 'Matematica L-35', 'lm-40': 'Matematica magistrale (LM-40)',
      'l-13': 'Scienze Biologiche L-13'};
    return names[_pathKey(key, value)] ?? value.trim();
  }

  bool _samePath(String key, Object? first, Object? second) =>
      _pathKey(key, '$first') == _pathKey(key, '$second');

  @override
  void initState() {
    super.initState();
    _subjectId = widget.subjectId;
    _start();
  }

  Future<void> _start() async {
    try {
      _subjects = await _filtersApi.filters();
    } catch (_) {}
    if (_subjectId != null) {
      final s = _subjects.where((s) => s['id'] == _subjectId).firstOrNull;
      if (s != null) {
        _university = _displayPath('university', '${s['university']}');
        _department = _displayPath('department', '${s['department']}');
        _course = _displayPath('course', '${s['course']}');
      }
    } else if (AuthSession.instance.isAuthenticated && AuthSession.instance.currentUserId != null) {
      try {
        final paths = await ApiService().getUserAcademicPaths(AuthSession.instance.currentUserId!);
        final enrolled = paths.where((p) => p.status == AcademicPathStatus.enrolled).toList();
        final current = enrolled.where((p) => p.isCurrent);
        final SocialAcademicPath? path = current.isNotEmpty ? current.first : enrolled.firstOrNull;
        if (path != null) {
          _university = _displayPath('university', path.university);
          _department = _displayPath('department', path.department);
          _course = _displayPath('course', path.course);
        } else {
          final user = AuthSession.instance.currentUser;
          _university = user?.university.trim().isEmpty == true ? null : _displayPath('university', user!.university);
          _department = user?.department.trim().isEmpty == true ? null : _displayPath('department', user!.department);
          _course = user?.course.trim().isEmpty == true ? null : _displayPath('course', user!.course);
        }
      } catch (_) {
        final user = AuthSession.instance.currentUser;
        _university = user?.university.trim().isEmpty == true ? null : _displayPath('university', user!.university);
        _department = user?.department.trim().isEmpty == true ? null : _displayPath('department', user!.department);
        _course = user?.course.trim().isEmpty == true ? null : _displayPath('course', user!.course);
      }
    } else {
      // Il guest apre il calendario didattico generale dell'ateneo.
      _university = 'Università di Catania';
    }
    if (_api.isAuthenticated) {
      try {
        _canWrite = (await _api.manageable())['can_write'] == true;
        _reminders = await _api.reminderSettings();
      } catch (_) {}
    }
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final from = _view == 'month' ? DateTime(_month.year, _month.month, 1) : DateTime.now().subtract(const Duration(days: 1));
      final to = _view == 'month' ? DateTime(_month.year, _month.month + 1, 0) : DateTime.now().add(const Duration(days: 500));
      final bool hasWeeklyCourse = _api.isAuthenticated && (_course != null || _subjectId != null);
      final results = await Future.wait<dynamic>([
        _api.events(
            university: _subjectId == null ? _university : null,
            department: _subjectId == null ? _department : null,
            course: _subjectId == null ? _course : null,
            subjectId: _subjectId,
            curriculum: _isLm18 || _isL31 ? _curriculum : null,
            excludeTimetable: true,
            from: from,
            to: to),
        _api.currentPeriods(university: _university, department: _department, course: _course),
        if (hasWeeklyCourse) _api.events(
            university: _subjectId == null ? _university : null,
            department: _subjectId == null ? _department : null,
            course: _subjectId == null ? _course : null,
            subjectId: _subjectId,
            curriculum: _isLm18 || _isL31 ? _curriculum : null,
            timetableOnly: true, from: _week,
            to: _week.add(const Duration(days: 6))),
        if (_api.isAuthenticated) _api.followed(),
      ]);
      _events = results[0] as List<Map<String, dynamic>>;
      _periods = results[1] as List<Map<String, dynamic>>;
      _lessons = hasWeeklyCourse ? results[2] as List<Map<String, dynamic>> : [];
      _followed = _api.isAuthenticated ? results[hasWeeklyCourse ? 3 : 2] as List<Map<String, dynamic>> : [];
    } catch (e) {
      _error = calendarError(e, 'Calendario non disponibile.');
    }
    if (_api.isAuthenticated) {
      try {
        _myExams = await _api.myExams();
        _myExamIds = {for (final e in _myExams) '${e['id']}'};
      } catch (_) {
        _myExams = [];
        _myExamIds = <String>{};
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(Map<String, dynamic> e) async {
    if (e['id'] == null || e['synthetic'] == true) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CalendarEventPage(eventId: int.parse('${e['id']}'))));
    if (mounted) await _load();
  }

  List<String> _distinct(String key, bool Function(Map<String, dynamic>) where) {
    final values = <String, String>{};
    for (final subject in _subjects.where(where)) {
      final value = '${subject[key] ?? ''}'.trim();
      if (value.isNotEmpty) values[_pathKey(key, value)] = _displayPath(key, value);
    }
    return values.values.toList()..sort();
  }

  Future<void> _editReminders() async {
    final p = context.palette;
    final chosen = Set<int>.of(_reminders);
    final result = await showDialog<Set<int>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          backgroundColor: p.eleganceDeepNavy,
          title: const Text('Promemoria predefiniti'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Quando segui un appello ricevi un avviso:', style: SlText.body(p)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final d in const [14, 7, 3, 2, 1, 0])
                FilterChip(
                  label: Text(d == 0 ? 'Il giorno stesso' : (d == 1 ? '1 giorno prima' : '$d giorni prima')),
                  selected: chosen.contains(d),
                  onSelected: (v) => update(() => v ? chosen.add(d) : chosen.remove(d)),
                ),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Annulla')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, chosen), child: const Text('Salva')),
          ],
        ),
      ),
    );
    if (result == null) return;
    try {
      final saved = await _api.saveReminderSettings(result.toList());
      if (mounted) setState(() => _reminders = saved);
    } catch (e) {
      if (mounted) setState(() => _error = calendarError(e, 'Impostazioni non salvate.'));
    }
  }

  // --- UI --------------------------------------------------------------------

  Widget _periodBanner() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final List<Map<String, dynamic>> current = _periods.isNotEmpty
        ? _periods
        : (_isUnict ? academicPeriodEvents() : const <Map<String, dynamic>>[]).where((e) {
            final s = calendarDate(e['starts_at']);
            final f = calendarDate(e['ends_at']);
            return s != null && f != null && !today.isBefore(s) && !today.isAfter(f);
          }).toList();
    if (current.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final e = current.first;
    final kind = calendarKinds[e['kind']] ?? calendarKinds['event']!;
    final color = kind.$3.resolve(p);
    final followedCount = _followed.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Row(children: [
          SlIconTile(icon: kind.$2, tone: kind.$3, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${e['title']}', style: TextStyle(color: p.pureWhite, fontSize: 14, fontWeight: FontWeight.w700)),
              Text('${calendarWhen(e)}${(e['room']?.toString() ?? '').isEmpty ? '' : ' · ${e['room']}'}'
                  '${followedCount > 0 ? ' · $followedCount eventi seguiti' : ''}',
                  style: SlText.muted(p).copyWith(fontSize: 12)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _weeklyTimetable() {
    final p = context.palette;
    final days = List<DateTime>.generate(7, (index) => _week.add(Duration(days: index)));
    final byDay = <int, List<Map<String, dynamic>>>{};
    for (final lesson in _lessons) {
      final start = calendarDate(lesson['starts_at']);
      if (start != null) byDay.putIfAbsent(start.weekday, () => []).add(lesson);
    }
    for (final lessons in byDay.values) {
      lessons.sort((a, b) => '${a['starts_at']}'.compareTo('${b['starts_at']}'));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        IconButton(tooltip: 'Settimana precedente',
          onPressed: () { setState(() => _week = _week.subtract(const Duration(days: 7))); _load(); },
          icon: const Icon(Icons.chevron_left_rounded)),
        Expanded(child: Text('Settimana del ${calendarLong(_week)}',
          style: TextStyle(color: p.pureWhite, fontSize: 16, fontWeight: FontWeight.w700))),
        IconButton(tooltip: 'Settimana successiva',
          onPressed: () { setState(() => _week = _week.add(const Duration(days: 7))); _load(); },
          icon: const Icon(Icons.chevron_right_rounded)),
      ]),
      if (_course == null && _subjectId == null)
        const SlEmptyState(icon: Icons.school_outlined, title: 'Scegli un corso',
          message: 'Seleziona il corso nei filtri per vedere il suo orario settimanale.')
      else if (_lessons.isEmpty)
        const SlEmptyState(icon: Icons.schedule_outlined, title: 'Nessuna lezione questa settimana',
          message: 'Verifica il periodo didattico oppure passa a un’altra settimana.')
      else LayoutBuilder(builder: (context, constraints) {
        final viewport = constraints.maxWidth;
        final columns = viewport >= 1120 ? 7 : viewport >= 700 ? 3 : 2;
        final dayWidth = (viewport / columns).clamp(148.0, 220.0);
        return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final day in days) SizedBox(
            width: dayWidth,
            child: Padding(padding: const EdgeInsets.only(right: 8), child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: p.skyBlue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10)),
                  child: Text(calendarLong(day), maxLines: 2,
                    style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                const SizedBox(height: 7),
                for (final lesson in byDay[day.weekday] ?? const <Map<String, dynamic>>[])
                  Padding(padding: const EdgeInsets.only(bottom: 7), child: Material(
                    color: p.skyBlue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(11),
                    child: InkWell(onTap: () => _open(lesson),
                      borderRadius: BorderRadius.circular(11),
                      child: Padding(padding: const EdgeInsets.all(10), child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_lessonClock(lesson), style: TextStyle(color: p.skyBlue,
                            fontWeight: FontWeight.w800, fontSize: 12)),
                          const SizedBox(height: 5),
                          Text('${lesson['subject_name'] ?? lesson['title'] ?? ''}',
                            style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w700, fontSize: 12)),
                          if ('${lesson['room'] ?? ''}'.trim().isNotEmpty)
                            Text('${lesson['room']}', style: SlText.muted(p).copyWith(fontSize: 11)),
                          if (lesson['teachers'] is List && (lesson['teachers'] as List).isNotEmpty)
                            Text((lesson['teachers'] as List).join(', '),
                              style: SlText.muted(p).copyWith(fontSize: 11)),
                          if (lesson['curricula'] is List && (lesson['curricula'] as List).isNotEmpty)
                            Text((lesson['curricula'] as List).join(', '),
                              style: SlText.muted(p).copyWith(fontSize: 10)),
                        ]))),
                    ),
                  ),
              ],
            ))),
        ]),
      );
      }),
    ]);
  }

  // ---------------------------------------------------------------- orario del giorno
  /// Giorno scelto nell'orario giornaliero, sempre dentro la settimana caricata.
  /// (Somme sul calendario, non di 24 ore: così il cambio dell'ora legale non sposta il giorno.)
  DateTime get _lessonDay => DateTime(_week.year, _week.month, _week.day + _day.weekday - 1);

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Cambia giorno; se si esce dalla settimana caricata, carica quella nuova.
  void _setLessonDay(DateTime day) {
    final DateTime d = _dateOnly(day);
    final DateTime week = _monday(d);
    final bool reload = week != _week;
    setState(() {
      _day = d;
      _week = week;
    });
    if (reload) _load();
  }

  /// Giorno o settimana: se l'utente non ha scelto, giorno sul telefono e
  /// settimana sugli schermi larghi.
  String _effectiveLessonsView(BuildContext context) =>
      _lessonsView ?? (MediaQuery.sizeOf(context).width < 700 ? 'day' : 'week');

  Widget _lessonsArea() {
    final String view = _effectiveLessonsView(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SlFilterBar<String>(
        selected: view,
        options: const [
          SlFilterOption(value: 'day', label: 'Giorno'),
          SlFilterOption(value: 'week', label: 'Settimana'),
        ],
        onSelected: (value) => setState(() {
          _lessonsView = value;
          if (value == 'day') _day = _lessonDay;
        }),
      ),
      const SizedBox(height: 12),
      if (view == 'day') _dailyTimetable() else _weeklyTimetable(),
    ]);
  }

  List<Map<String, dynamic>> _lessonsOf(DateTime day) {
    final List<Map<String, dynamic>> list = _lessons.where((lesson) {
      final DateTime? start = calendarDate(lesson['starts_at']);
      return start != null && _dateOnly(start.toLocal()) == day;
    }).toList();
    list.sort((a, b) => '${a['starts_at']}'.compareTo('${b['starts_at']}'));
    return list;
  }

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static String? _relativeDay(DateTime day, DateTime today) {
    final int diff = DateTime.utc(day.year, day.month, day.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    return switch (diff) { 0 => 'Oggi', 1 => 'Domani', -1 => 'Ieri', _ => null };
  }

  static String _gapLabel(Duration d) {
    final int h = d.inHours;
    final int m = d.inMinutes % 60;
    if (h == 0) return 'Pausa di $m min';
    return m == 0 ? 'Pausa di $h h' : 'Pausa di $h h $m min';
  }

  Widget _dailyTimetable() {
    final p = context.palette;
    final DateTime day = _lessonDay;
    final DateTime today = _dateOnly(DateTime.now());
    final bool isToday = day == today;
    final String? holiday = holidaysOfMonth(day.year, day.month, catania: _isUnict)[day.day];
    final List<Map<String, dynamic>> lessons = _lessonsOf(day);
    final DateTime now = DateTime.now();

    // Lezione in corso e prossima (solo oggi).
    int current = -1;
    int next = -1;
    if (isToday) {
      for (int i = 0; i < lessons.length; i++) {
        final DateTime? s = calendarDate(lessons[i]['starts_at'])?.toLocal();
        final DateTime? e = calendarDate(lessons[i]['ends_at'])?.toLocal();
        if (s == null) continue;
        if (current < 0 && !now.isBefore(s) && (e == null || now.isBefore(e))) current = i;
        if (next < 0 && now.isBefore(s)) next = i;
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        IconButton(
          tooltip: 'Giorno precedente',
          onPressed: () => _setLessonDay(DateTime(day.year, day.month, day.day - 1)),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_relativeDay(day, today) != null)
              Text(_relativeDay(day, today)!, style: SlText.muted(p).copyWith(fontSize: 12)),
            Text(_cap(calendarLong(day)),
                style: TextStyle(color: p.pureWhite, fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
        ),
        if (!isToday)
          TextButton(onPressed: () => _setLessonDay(today), child: const Text('Oggi')),
        IconButton(
          tooltip: 'Giorno successivo',
          onPressed: () => _setLessonDay(DateTime(day.year, day.month, day.day + 1)),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ]),
      const SizedBox(height: 6),
      _weekStrip(day, today),
      const SizedBox(height: 14),
      if (holiday != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            Icon(Icons.celebration_rounded, size: 18, color: SlTone.danger.resolve(p)),
            const SizedBox(width: 8),
            Expanded(child: Text(holiday,
                style: TextStyle(color: SlTone.danger.resolve(p), fontWeight: FontWeight.w700))),
          ]),
        ),
      if (_course == null && _subjectId == null)
        const SlEmptyState(icon: Icons.school_outlined, title: 'Scegli un corso',
            message: 'Seleziona il corso nei filtri per vedere le sue lezioni del giorno.')
      else if (lessons.isEmpty)
        SlEmptyState(
          icon: Icons.free_breakfast_outlined,
          title: isToday ? 'Oggi nessuna lezione' : 'Nessuna lezione in questo giorno',
          message: 'Scorri i giorni con le frecce o tocca un giorno della settimana.',
        )
      else
        for (int i = 0; i < lessons.length; i++) ...[
          if (i > 0) _gapRow(lessons[i - 1], lessons[i]),
          _dayLessonRow(lessons[i], current: i == current, next: i == next && current < 0),
        ],
    ]);
  }

  /// Lun–Dom della settimana: tocca un giorno; il punto indica che ha lezioni.
  Widget _weekStrip(DateTime selected, DateTime today) {
    final p = context.palette;
    return Row(children: [
      for (int i = 0; i < 7; i++)
        Expanded(child: Builder(builder: (_) {
          final DateTime d = DateTime(_week.year, _week.month, _week.day + i);
          final bool sel = d == selected;
          final bool has = _lessonsOf(d).isNotEmpty;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Material(
              color: sel ? p.skyBlue.withValues(alpha: 0.22) : p.skyBlue.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _setLessonDay(d),
                child: Container(
                  height: 58,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: d == today ? p.skyBlue.withValues(alpha: 0.9) : Colors.transparent,
                      width: 1.4,
                    ),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(_cap(calendarWeekdays[i].substring(0, 3)),
                        style: SlText.muted(p).copyWith(fontSize: 11)),
                    Text('${d.day}',
                        style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 3),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: has ? p.skyBlue : Colors.transparent,
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          );
        })),
    ]);
  }

  Widget _gapRow(Map<String, dynamic> before, Map<String, dynamic> after) {
    final DateTime? end = calendarDate(before['ends_at'])?.toLocal();
    final DateTime? start = calendarDate(after['starts_at'])?.toLocal();
    if (end == null || start == null) return const SizedBox(height: 8);
    final Duration gap = start.difference(end);
    if (gap.inMinutes < 30) return const SizedBox(height: 8);
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(70, 2, 0, 10),
      child: Row(children: [
        Icon(Icons.more_vert_rounded, size: 16, color: SlText.muted(p).color),
        const SizedBox(width: 6),
        Text(_gapLabel(gap), style: SlText.muted(p).copyWith(fontSize: 11)),
      ]),
    );
  }

  Widget _dayLessonRow(Map<String, dynamic> lesson, {required bool current, required bool next}) {
    final p = context.palette;
    final DateTime? s = calendarDate(lesson['starts_at'])?.toLocal();
    final DateTime? e = calendarDate(lesson['ends_at'])?.toLocal();
    final Color accent = current ? SlTone.success.resolve(p) : p.skyBlue;
    final List teachers = lesson['teachers'] is List ? lesson['teachers'] as List : const [];
    final List curricula = lesson['curricula'] is List ? lesson['curricula'] as List : const [];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        width: 58,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(s == null ? '--:--' : calendarTime(s),
              style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w800, fontSize: 13)),
          Text(e == null ? '' : calendarTime(e), style: SlText.muted(p).copyWith(fontSize: 11)),
        ]),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Material(
          color: accent.withValues(alpha: current ? 0.14 : 0.08),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _open(lesson),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border(left: BorderSide(color: accent, width: 3)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text('${lesson['subject_name'] ?? lesson['title'] ?? ''}',
                        style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                  if (current)
                    const SlStatusBadge(label: 'In corso', tone: SlTone.success, pill: true)
                  else if (next)
                    const SlStatusBadge(label: 'Prossima', tone: SlTone.info, pill: true),
                ]),
                if ('${lesson['room'] ?? ''}'.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(children: [
                    Icon(Icons.place_outlined, size: 14, color: SlText.muted(p).color),
                    const SizedBox(width: 4),
                    Expanded(child: Text('${lesson['room']}', style: SlText.muted(p).copyWith(fontSize: 12))),
                  ]),
                ],
                if (teachers.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(children: [
                    Icon(Icons.person_outline_rounded, size: 14, color: SlText.muted(p).color),
                    const SizedBox(width: 4),
                    Expanded(child: Text(teachers.join(', '), style: SlText.muted(p).copyWith(fontSize: 12))),
                  ]),
                ],
                if (curricula.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(curricula.join(', '), style: SlText.muted(p).copyWith(fontSize: 11)),
                ],
              ]),
            ),
          ),
        ),
      ),
    ]);
  }

  String _lessonClock(Map<String, dynamic> lesson) {
    String time(Object? value) {
      final date = calendarDate(value);
      return date == null ? '--:--' :
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    return '${time(lesson['starts_at'])}–${time(lesson['ends_at'])}';
  }


  // v50: calendario didattico e festività direttamente sui giorni.
  bool get _isUnict =>
      _university == null ||
      (_university ?? '').toLowerCase().contains('catania') ||
      (_university ?? '').toLowerCase() == 'unict';

  /// Eventi del server più i periodi del calendario didattico (solo UniCT),
  /// senza doppioni (stesso titolo e stesso inizio).
  List<Map<String, dynamic>> _monthEvents() {
    final List<Map<String, dynamic>> all = List<Map<String, dynamic>>.of(_events);
    if (_isUnict) {
      final Set<String> seen = {
        for (final e in _events) '${'${e['title']}'.toLowerCase()}|${'${e['starts_at']}'.split('T').first}',
      };
      for (final e in academicPeriodEvents()) {
        final String key = '${'${e['title']}'.toLowerCase()}|${'${e['starts_at']}'.split('T').first}';
        if (!seen.contains(key)) all.add(e);
      }
    }
    final Set<String> ids = {for (final e in all) if (e['id'] != null) '${e['id']}'};
    for (final e in _myExams) {
      if (!ids.contains('${e['id']}')) all.add(e);
    }
    return all.where((e) => _kind == null || e['kind'] == _kind || e['synthetic'] == true).toList();
  }

  Future<void> _openCalendarDay(DateTime day, List<Map<String, dynamic>> events, String? holiday) async {
    setState(() => _selectedDay = day);
    final p = context.palette;
    final periods = events.where((e) => e['synthetic'] == true).toList();
    final real = events.where((e) => e['synthetic'] != true).toList();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.eleganceDeepNavy,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.78,
        child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 18, 8, 12),
            child: Row(children: [
              Expanded(child: Text(calendarLong(day), style: TextStyle(
                color: p.pureWhite, fontSize: 18, fontWeight: FontWeight.w700))),
              IconButton(tooltip: 'Chiudi', icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(sheetContext)),
            ])),
          Expanded(child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            if (holiday != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Icon(Icons.celebration_rounded, color: SlTone.danger.resolve(p), size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Festività · $holiday',
                      style: TextStyle(color: SlTone.danger.resolve(p), fontWeight: FontWeight.w700))),
                ]),
              ),
            for (final e in periods)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(
                    color: (calendarKinds[e['kind']]?.$3 ?? SlTone.neutral).resolve(p), shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${e['title']} · ${calendarWhen(e)}',
                      style: TextStyle(color: p.pureWhite.withValues(alpha: 0.85), fontSize: 13))),
                ]),
              ),
            if (holiday != null || periods.isNotEmpty) const SizedBox(height: 8),
            if (_canWrite)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _newEventOn(day);
                  },
                  icon: Icon(Icons.add_rounded, color: p.skyBlue),
                  label: Text('Aggiungi un evento in questo giorno', style: TextStyle(color: p.skyBlue)),
                ),
              ),
            if (real.isEmpty && holiday == null && periods.isEmpty)
              const SlEmptyState(icon: Icons.event_busy_outlined,
                  title: 'Nessun evento', message: 'Non ci sono eventi per questo giorno.'),
            for (final event in real)
              CalendarEventCard(event: event, onTap: () {
                Navigator.pop(sheetContext);
                _open(event);
              }),
          ])),
        ]),
      )),
    );
  }

  /// Tocca il nome del mese: scegli una data e il calendario ci va.
  Future<void> _jumpToDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay ?? DateTime(_month.year, _month.month, _month.month == now.month && _month.year == now.year ? now.day : 1),
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: 'Vai alla data',
      cancelText: 'Annulla',
      confirmText: 'Vai',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _month = DateTime(picked.year, picked.month);
      _selectedDay = picked;
    });
    await _load();
  }

  /// Nuovo evento già sul giorno scelto (solo per chi può scrivere).
  Future<void> _newEventOn(DateTime day) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CalendarEditorPage(
        university: _university,
        department: _department,
        course: _course,
        subjectId: _subjectId,
        initialDate: day,
      ),
    ));
    if (mounted) await _load();
  }

  /// «I tuoi prossimi appelli»: materie del tuo percorso ancora da sostenere.
  Widget _myExamsCard() {
    if (!_api.isAuthenticated || _myExams.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final shown = _showAllMyExams ? _myExams : _myExams.take(3).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        decoration: BoxDecoration(
          color: SlTone.warning.resolve(p).withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: SlTone.warning.resolve(p).withValues(alpha: 0.28)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.star_rounded, color: SlTone.warning.resolve(p), size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text('I tuoi prossimi appelli',
                style: TextStyle(color: p.pureWhite, fontSize: 15, fontWeight: FontWeight.w700))),
            Text('${_myExams.length}', style: SlText.mono(p, size: 12, color: SlTone.warning.resolve(p))),
          ]),
          const SizedBox(height: 4),
          Text('Materie del tuo percorso non ancora superate. Nel mese i loro giorni hanno la ★.',
              style: SlText.muted(p).copyWith(fontSize: 11)),
          const SizedBox(height: 10),
          for (final e in shown) CalendarEventCard(event: e, onTap: () => _open(e)),
          if (_myExams.length > 3)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _showAllMyExams = !_showAllMyExams),
                child: Text(_showAllMyExams ? 'Mostra meno' : 'Mostra tutti (${_myExams.length})'),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _monthGrid() {
    final p = context.palette;
    final first = DateTime(_month.year, _month.month, 1);
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final holidays = holidaysOfMonth(_month.year, _month.month, catania: _isUnict);
    final Color holidayColor = SlTone.danger.resolve(p);
    final Map<int, List<Map<String, dynamic>>> byDay = {};
    for (final e in _monthEvents()) {
      final start = calendarDate(e['starts_at']);
      final end = calendarDate(e['ends_at']) ?? start;
      if (start == null || end == null) continue;
      for (var d = 1; d <= days; d++) {
        final day = DateTime(_month.year, _month.month, d);
        if (!day.isBefore(DateTime(start.year, start.month, start.day)) &&
            !day.isAfter(DateTime(end.year, end.month, end.day))) {
          byDay.putIfAbsent(d, () => []).add(e);
        }
      }
    }
    final selected = _selectedDay;
    final now = DateTime.now();
    bool isToday(int d) => now.day == d && now.month == _month.month && now.year == _month.year;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _jumpToDate,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Flexible(
                  child: Text('${calendarMonths[_month.month - 1][0].toUpperCase()}${calendarMonths[_month.month - 1].substring(1)} ${_month.year}',
                      style: TextStyle(color: p.pureWhite, fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 4),
                Icon(Icons.arrow_drop_down_rounded, color: p.pureWhite.withValues(alpha: 0.7)),
              ]),
            ),
          ),
        ),
        TextButton(
          onPressed: () {
            setState(() {
              _month = DateTime(now.year, now.month);
              _selectedDay = null;
            });
            _load();
          },
          child: const Text('Oggi'),
        ),
        IconButton(
          tooltip: 'Mese precedente',
          onPressed: () {
            setState(() {
              _month = DateTime(_month.year, _month.month - 1);
              _selectedDay = null;
            });
            _load();
          },
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        IconButton(
          tooltip: 'Mese successivo',
          onPressed: () {
            setState(() {
              _month = DateTime(_month.year, _month.month + 1);
              _selectedDay = null;
            });
            _load();
          },
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(child: Center(child: Text(const ['L', 'M', 'M', 'G', 'V', 'S', 'D'][i],
              style: SlText.mono(p, size: 11, color: i == 6 ? holidayColor : null)))),
      ]),
      const SizedBox(height: 4),
      LayoutBuilder(builder: (context, constraints) {
        final bool wide = constraints.maxWidth / 7 >= 92;
        return GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 3,
          crossAxisSpacing: 3,
          childAspectRatio: wide ? 1.05 : 0.78,
          children: [
            for (var i = 0; i < offset; i++) const SizedBox.shrink(),
            for (var d = 1; d <= days; d++) _dayCell(
              d: d,
              events: byDay[d] ?? const <Map<String, dynamic>>[],
              holiday: holidays[d],
              sunday: DateTime(_month.year, _month.month, d).weekday == DateTime.sunday,
              today: isToday(d),
              selected: selected?.day == d && selected?.month == _month.month,
              wide: wide,
              holidayColor: holidayColor,
            ),
          ],
        );
      }),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 6, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.celebration_rounded, size: 11, color: holidayColor),
          const SizedBox(width: 5),
          Text('Festività', style: SlText.muted(p).copyWith(fontSize: 11)),
        ]),
        for (final k in calendarKinds.entries)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: k.value.$3.resolve(p), shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text(k.value.$1, style: SlText.muted(p).copyWith(fontSize: 11)),
          ]),
      ]),
    ]);
  }

  /// Un giorno del mese: numero (rosso nelle festività e la domenica), bande
  /// colorate dei periodi (lezioni, sessioni, pause…), pallini degli eventi e,
  /// su schermi larghi, il nome della festività o del primo evento.
  Widget _dayCell({
    required int d,
    required List<Map<String, dynamic>> events,
    required String? holiday,
    required bool sunday,
    required bool today,
    required bool selected,
    required bool wide,
    required Color holidayColor,
  }) {
    final p = context.palette;
    final periods = events.where((e) => e['synthetic'] == true || e['all_day'] == true).toList();
    final points = events.where((e) => e['synthetic'] != true).map((e) => '${e['kind']}').toSet().take(4).toList();
    final bool mine = events.any((e) => _myExamIds.contains('${e['id']}'));
    final List<Color> bands = periods
        .map((e) => (calendarKinds[e['kind']]?.$3 ?? SlTone.neutral).resolve(p))
        .toSet()
        .take(3)
        .toList();
    final String? label = holiday ??
        (events.isEmpty ? null : '${(events.firstWhere((e) => e['synthetic'] != true, orElse: () => events.first))['title']}');
    final Color base = holiday != null
        ? holidayColor.withValues(alpha: 0.12)
        : bands.isNotEmpty
            ? bands.first.withValues(alpha: 0.07)
            : Colors.transparent;
    return Material(
      color: selected ? p.skyBlue.withValues(alpha: 0.18) : base,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected
              ? p.skyBlue.withValues(alpha: 0.6)
              : today
                  ? p.skyBlue.withValues(alpha: 0.9)
                  : mine
                      ? SlTone.warning.resolve(p).withValues(alpha: 0.85)
                      : Colors.transparent,
          width: today || mine ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _openCalendarDay(DateTime(_month.year, _month.month, d), events, holiday),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('$d',
                  style: TextStyle(
                    color: holiday != null || sunday ? holidayColor : p.pureWhite,
                    fontSize: 13,
                    fontWeight: today || holiday != null ? FontWeight.w800 : FontWeight.w500,
                  )),
              const Spacer(),
              if (mine) Icon(Icons.star_rounded, size: 12, color: SlTone.warning.resolve(p)),
              if (holiday != null) Icon(Icons.celebration_rounded, size: 11, color: holidayColor),
            ]),
            if (wide && label != null) ...[
              const SizedBox(height: 2),
              Expanded(
                child: Text(label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: holiday != null ? holidayColor : p.pureWhite.withValues(alpha: 0.78),
                      fontSize: 10,
                      height: 1.15,
                      fontWeight: holiday != null ? FontWeight.w700 : FontWeight.w500,
                    )),
              ),
            ] else
              const Spacer(),
            if (points.isNotEmpty)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final k in points)
                  Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: (calendarKinds[k]?.$3 ?? SlTone.neutral).resolve(p),
                      shape: BoxShape.circle,
                    ),
                  ),
              ]),
            const SizedBox(height: 3),
            Row(children: [
              for (final c in bands)
                Expanded(
                  child: Container(
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final filtered = _events.where((e) => _kind == null || e['kind'] == _kind).toList();
    final now = DateTime.now();
    final weekEnd = now.add(Duration(days: 7 - now.weekday + 1));
    final thisWeek = filtered.where((e) => (calendarDate(e['starts_at']) ?? now).isBefore(weekEnd)).toList();
    final later = filtered.where((e) => !(calendarDate(e['starts_at']) ?? now).isBefore(weekEnd)).toList();
    return Scaffold(
      backgroundColor: p.darkElegance,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: p.eleganceMidnight,
        foregroundColor: p.pureWhite,
        title: Text(widget.subjectName == null ? 'Calendario' : 'Calendario · ${widget.subjectName}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          if (_api.isAuthenticated)
            IconButton(tooltip: 'Promemoria', onPressed: _editReminders, icon: const Icon(Icons.notifications_outlined)),
          if (_canWrite)
            PopupMenuButton<String>(
              tooltip: 'Gestisci',
              color: p.eleganceDeepNavy,
              onSelected: (v) async {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => v == 'new'
                      ? CalendarEditorPage(university: _university, department: _department, course: _course, subjectId: _subjectId)
                      : CalendarImportPage(university: _university, department: _department, course: _course),
                ));
                if (mounted) await _load();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'new', child: Text('Nuovo evento')),
                PopupMenuItem(value: 'import', child: Text('Importa (PDF, CSV, iCal, web)')),
              ],
              icon: const Icon(Icons.edit_calendar_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: _section == 'lessons' ? 1450 : 820),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
                children: [
                  Align(alignment: Alignment.centerRight, child: OutlinedButton.icon(
                    icon: const Icon(Icons.filter_list),
                    label: Text(_showAcademicFilters ? 'Chiudi filtri' : 'Filtri percorso'),
                    onPressed: () => setState(() => _showAcademicFilters = !_showAcademicFilters),
                  )),
                  if (_showAcademicFilters) Wrap(spacing: 6, runSpacing: 6, children: [
                    FaqFilterChip(
                      label: 'Ateneo',
                      selected: _university,
                      options: _distinct('university', (_) => true),
                      onChanged: (v) {
                        setState(() {
                          _university = v;
                          _department = null;
                          _course = null;
                          _subjectId = null;
                          _curriculum = null;
                        });
                        _load();
                      },
                    ),
                    if (_api.isAuthenticated) FaqFilterChip(
                      label: 'Dipartimento',
                      selected: _department,
                      options: _distinct('department', (s) => _university == null || _samePath('university', s['university'], _university)),
                      onChanged: (v) {
                        setState(() {
                          _department = v;
                          _course = null;
                          _subjectId = null;
                          _curriculum = null;
                        });
                        _load();
                      },
                    ),
                    if (_api.isAuthenticated) FaqFilterChip(
                      label: 'Corso',
                      selected: _course,
                      options: _distinct('course', (s) =>
                          (_university == null || _samePath('university', s['university'], _university)) &&
                          (_department == null || _samePath('department', s['department'], _department))),
                      onChanged: (v) {
                        setState(() {
                          _course = v;
                          _subjectId = null;
                          _curriculum = null;
                        });
                        _load();
                      },
                    ),
                    if (_api.isAuthenticated && (_isLm18 || _isL31)) FaqFilterChip(
                      label: _isLm18 ? 'Curriculum' : 'Canale / percorso',
                      selected: _curriculum,
                      options: _isLm18 ? _lm18Curricula : _l31Channels,
                      onChanged: (v) {
                        setState(() => _curriculum = v);
                        _load();
                      },
                    ),
                    if (_api.isAuthenticated && _course != null) FaqFilterChip(
                      label: 'Materia',
                      selected: _subjectId == null ? null :
                          _subjects.where((s) => s['id'] == _subjectId).firstOrNull?['name']?.toString(),
                      options: _distinct('name', (s) =>
                          (_university == null || _samePath('university', s['university'], _university)) &&
                          (_department == null || _samePath('department', s['department'], _department)) &&
                          _samePath('course', s['course'], _course)),
                      onChanged: (v) {
                        setState(() => _subjectId = _subjects.where((s) =>
                            s['name'] == v && _samePath('course', s['course'], _course) &&
                            (_department == null || _samePath('department', s['department'], _department)) &&
                            (_university == null || _samePath('university', s['university'], _university))).firstOrNull?['id'] as int?);
                        _load();
                      },
                    ),
                  ]),
                  const SizedBox(height: 12),
                  SlFilterBar<String>(
                    selected: _section,
                    options: [
                      const SlFilterOption(value: 'events', label: 'Calendario accademico'),
                      if (_api.isAuthenticated)
                        const SlFilterOption(value: 'lessons', label: 'Orario lezioni'),
                    ],
                    onSelected: (value) => setState(() => _section = value),
                  ),
                  const SizedBox(height: 12),
                  if (_section == 'events') ...[
                  _periodBanner(),
                  _myExamsCard(),
                  const SizedBox(height: 14),
                  if (_loading)
                    Padding(padding: const EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: p.skyBlue)))
                  else if (_error != null)
                    SlErrorCard(title: 'Calendario non disponibile', message: _error!, onRetry: _load)
                  else if (_view == 'month')
                    _monthGrid()
                  else if (_view == 'followed') ...[
                    if (_followed.isEmpty)
                      const SlEmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: 'Non segui ancora nessun evento',
                        message: 'Apri un appello e premi “Segui”: ricevi i promemoria e gli avvisi se cambia qualcosa.',
                      ),
                    for (final e in _followed) CalendarEventCard(event: e, onTap: () => _open(e)),
                  ] else ...[
                    if (filtered.isEmpty)
                      const SlEmptyState(
                        icon: Icons.event_busy_outlined,
                        title: 'Nessun evento in programma',
                        message: 'Prova a cambiare i filtri o il tipo di evento.',
                      ),
                    if (thisWeek.isNotEmpty) ...[
                      const SlOverline('Questa settimana'),
                      const SizedBox(height: 8),
                      for (final e in thisWeek) CalendarEventCard(event: e, onTap: () => _open(e)),
                      const SizedBox(height: 8),
                    ],
                    if (later.isNotEmpty) ...[
                      const SlOverline('Più avanti'),
                      const SizedBox(height: 8),
                      for (final e in later) CalendarEventCard(event: e, onTap: () => _open(e)),
                    ],
                  ],
                  ] else if (_loading)
                    Padding(padding: const EdgeInsets.all(30),
                      child: Center(child: CircularProgressIndicator(color: p.skyBlue)))
                  else if (_error != null)
                    SlErrorCard(title: 'Orario lezioni non disponibile', message: _error!, onRetry: _load)
                  else
                    _lessonsArea(),
                  if (!_api.isAuthenticated) ...[
                    const SizedBox(height: 10),
                    Text('Accedi per seguire gli appelli e ricevere i promemoria.', style: SlText.muted(p).copyWith(fontSize: 12)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
