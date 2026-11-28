import 'academic_year_2026_27.dart';

/// Cosa si vede direttamente sui giorni del calendario, anche senza dati dal
/// server: festività e periodi del calendario didattico.
///
/// - Festività nazionali italiane (con Pasqua e Pasquetta calcolate) e la
///   patrona di Catania (Sant'Agata, 5 febbraio) per l'Università di Catania.
/// - Periodi del calendario didattico UniCT 2026/27 (lezioni, pause, sessioni,
///   appelli straordinari, scadenze) come «eventi» del giorno, senza id: si
///   vedono nel mese e nel foglio del giorno ma non si aprono.
class CalendarHoliday {
  final DateTime day;
  final String name;
  const CalendarHoliday(this.day, this.name);
}

/// Domenica di Pasqua (algoritmo gregoriano anonimo / Meeus).
DateTime easterSunday(int year) {
  final int a = year % 19, b = year ~/ 100, c = year % 100, d = b ~/ 4, e = b % 4;
  final int f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
  final int h = (19 * a + b - d - g + 15) % 30;
  final int i = c ~/ 4, k = c % 4;
  final int l = (32 + 2 * e + 2 * i - h - k) % 7;
  final int m = (a + 11 * h + 22 * l) ~/ 451;
  final int month = (h + l - 7 * m + 114) ~/ 31;
  final int day = ((h + l - 7 * m + 114) % 31) + 1;
  return DateTime(year, month, day);
}

List<CalendarHoliday> italianHolidays(int year, {bool catania = true}) {
  final DateTime easter = easterSunday(year);
  return <CalendarHoliday>[
    CalendarHoliday(DateTime(year, 1, 1), 'Capodanno'),
    CalendarHoliday(DateTime(year, 1, 6), 'Epifania'),
    if (catania) CalendarHoliday(DateTime(year, 2, 5), 'Sant’Agata'),
    CalendarHoliday(easter, 'Pasqua'),
    CalendarHoliday(easter.add(const Duration(days: 1)), 'Lunedì dell’Angelo'),
    CalendarHoliday(DateTime(year, 4, 25), 'Festa della Liberazione'),
    CalendarHoliday(DateTime(year, 5, 1), 'Festa del Lavoro'),
    CalendarHoliday(DateTime(year, 6, 2), 'Festa della Repubblica'),
    CalendarHoliday(DateTime(year, 8, 15), 'Ferragosto'),
    CalendarHoliday(DateTime(year, 11, 1), 'Ognissanti'),
    CalendarHoliday(DateTime(year, 12, 8), 'Immacolata'),
    CalendarHoliday(DateTime(year, 12, 25), 'Natale'),
    CalendarHoliday(DateTime(year, 12, 26), 'Santo Stefano'),
  ];
}

/// Festività di un mese: giorno del mese → nome.
Map<int, String> holidaysOfMonth(int year, int month, {bool catania = true}) => <int, String>{
      for (final CalendarHoliday h in italianHolidays(year, catania: catania))
        if (h.day.month == month) h.day.day: h.name,
    };

DateTime _parse(String value) {
  final List<String> parts = value.split('/');
  return DateTime(int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
}

String _kindOf(String title) {
  final String t = title.toLowerCase();
  if (t.contains('pausa')) return 'closure';
  if (t.contains('straordinari')) return 'extraordinary';
  if (t.contains('sessione')) return 'session';
  if (t.contains('attività formativa')) return 'lessons';
  return 'event';
}

/// Periodi del calendario didattico come eventi senza id (non si aprono).
List<Map<String, dynamic>> academicPeriodEvents() => <Map<String, dynamic>>[
      for (final (String title, String start, String end) in AcademicYear2026Card.periods)
        <String, dynamic>{
          'id': null,
          'synthetic': true,
          'title': title,
          'kind': _kindOf(title),
          'all_day': true,
          'starts_at': _parse(start).toIso8601String(),
          'ends_at': _parse(end).toIso8601String(),
          'status': 'confirmed',
        },
    ];
