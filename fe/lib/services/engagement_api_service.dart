import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';
import 'auth_session.dart';
import 'user_facing_error.dart';

/// Riepilogo generale della continuità di accesso.
class EngagementSummary {
  final int trackedUsers;
  final int activeToday;
  final int activeLast7Days;
  final int liveStreaks;
  final int bestStreak;

  const EngagementSummary({
    this.trackedUsers = 0,
    this.activeToday = 0,
    this.activeLast7Days = 0,
    this.liveStreaks = 0,
    this.bestStreak = 0,
  });

  factory EngagementSummary.fromJson(Map<String, dynamic> j) => EngagementSummary(
        trackedUsers: _int(j['tracked_users']),
        activeToday: _int(j['active_today']),
        activeLast7Days: _int(j['active_last_7_days']),
        liveStreaks: _int(j['live_streaks']),
        bestStreak: _int(j['best_streak']),
      );
}

/// Una riga della lista: continuità e punti di un utente.
class EngagementRow {
  final int userId;
  final String name;
  final String? email;
  final String? role;
  final bool isActive;

  /// Giorni di fila fino a oggi (0 se l'ultimo accesso è prima di ieri).
  final int currentStreak;
  final int longestStreak;
  final DateTime? longestStreakEnd;
  final int activeDays;
  final DateTime? firstActiveDay;
  final DateTime? lastActiveDay;
  final int points;

  const EngagementRow({
    required this.userId,
    required this.name,
    this.email,
    this.role,
    this.isActive = true,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.longestStreakEnd,
    this.activeDays = 0,
    this.firstActiveDay,
    this.lastActiveDay,
    this.points = 0,
  });

  factory EngagementRow.fromJson(Map<String, dynamic> j) => EngagementRow(
        userId: _int(j['user_id']),
        name: '${j['name'] ?? ''}',
        email: j['email'] as String?,
        role: j['role'] as String?,
        isActive: j['is_active'] != false,
        currentStreak: _int(j['current_streak']),
        longestStreak: _int(j['longest_streak']),
        longestStreakEnd: _day(j['longest_streak_end']),
        activeDays: _int(j['active_days']),
        firstActiveDay: _day(j['first_active_day']),
        lastActiveDay: _day(j['last_active_day']),
        points: _int(j['points']),
      );
}

class EngagementPage {
  final EngagementSummary summary;
  final int total;
  final List<EngagementRow> items;

  const EngagementPage({required this.summary, required this.total, required this.items});
}

/// Scheda di un utente: giorni attivi recenti e ultime voci di punteggio.
class EngagementDetail {
  final EngagementRow row;
  final DateTime today;
  final int windowDays;
  final Set<DateTime> days;
  final Map<String, int> pointsByKind;
  final List<({String kind, int points, DateTime? day, String? note})> events;

  const EngagementDetail({
    required this.row,
    required this.today,
    required this.windowDays,
    required this.days,
    required this.pointsByKind,
    required this.events,
  });
}

int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

DateTime? _day(dynamic v) {
  if (v == null) return null;
  final DateTime? d = DateTime.tryParse('$v');
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// Chiamate admin per la continuità di accesso.
class EngagementApiService {
  final ApiService _api = ApiService();

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('${_api.baseUrl}$path').replace(queryParameters: query);

  Map<String, String> get _headers {
    final String? token = AuthSession.instance.accessToken;
    return <String, String>{
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  dynamic _decode(http.Response response, String fallback) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final String body = utf8.decode(response.bodyBytes).trim();
      return body.isEmpty ? null : jsonDecode(body);
    }
    throw UserFacingError(friendlyHttpMessage(response, fallback), status: response.statusCode);
  }

  Future<T> _guard<T>(Future<T> Function() call, String fallback) async {
    try {
      return await call();
    } on UserFacingError {
      rethrow;
    } catch (_) {
      throw UserFacingError('$fallback Controlla la connessione e riprova.');
    }
  }

  /// [sort]: current | longest | points | recent | days
  Future<EngagementPage> list({String sort = 'current', String? query, int limit = 50, int offset = 0}) =>
      _guard(() async {
        const String fallback = 'Impossibile caricare la continuità di accesso.';
        final http.Response r = await http.get(
          _uri('/admin/engagement/streaks', <String, String>{
            'sort': sort,
            'limit': '$limit',
            'offset': '$offset',
            if ((query ?? '').trim().isNotEmpty) 'q': query!.trim(),
          }),
          headers: _headers,
        );
        final Map<String, dynamic> data = Map<String, dynamic>.from(_decode(r, fallback) as Map);
        return EngagementPage(
          summary: EngagementSummary.fromJson(Map<String, dynamic>.from(data['summary'] as Map? ?? const {})),
          total: _int(data['total']),
          items: (data['items'] as List? ?? const <dynamic>[])
              .map((dynamic e) => EngagementRow.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList(),
        );
      }, 'Impossibile caricare la continuità di accesso.');

  Future<EngagementDetail> detail(int userId, {int days = 91}) => _guard(() async {
        const String fallback = 'Impossibile caricare la scheda.';
        final http.Response r =
            await http.get(_uri('/admin/engagement/users/$userId', <String, String>{'days': '$days'}), headers: _headers);
        final Map<String, dynamic> j = Map<String, dynamic>.from(_decode(r, fallback) as Map);
        return EngagementDetail(
          row: EngagementRow.fromJson(j),
          today: _day(j['today']) ?? DateTime.now(),
          windowDays: _int(j['window_days']),
          days: {for (final dynamic d in (j['days'] as List? ?? const <dynamic>[])) if (_day(d) != null) _day(d)!},
          pointsByKind: {
            for (final MapEntry<dynamic, dynamic> e in (j['points_by_kind'] as Map? ?? const {}).entries)
              '${e.key}': _int(e.value),
          },
          events: [
            for (final dynamic e in (j['point_events'] as List? ?? const <dynamic>[]))
              (
                kind: '${(e as Map)['kind'] ?? ''}',
                points: _int(e['points']),
                day: _day(e['day']),
                note: e['note'] as String?,
              ),
          ],
        );
      }, 'Impossibile caricare la scheda.');
}
