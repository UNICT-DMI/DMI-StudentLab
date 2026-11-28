import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';
import 'auth_session.dart';
import 'user_facing_error.dart';

/// Una fonte degli avvisi: la pagina elenco di un sito di ateneo o di un corso.
class NoticeSource {
  final int id;

  /// ateneo | corso | docente
  final String kind;
  final String university;
  final String? department;
  final String? departmentName;
  final String? course;
  final String? courseName;
  final String listingUrl;
  final bool isActive;

  const NoticeSource({
    required this.id,
    required this.kind,
    required this.university,
    required this.listingUrl,
    required this.isActive,
    this.department,
    this.departmentName,
    this.course,
    this.courseName,
  });

  String get kindLabel => switch (kind) {
        'ateneo' => 'News di ateneo',
        'docente' => 'Avvisi dei docenti',
        _ => 'Avvisi del corso',
      };

  factory NoticeSource.fromJson(Map<String, dynamic> json) => NoticeSource(
        id: (json['id'] as num).toInt(),
        kind: '${json['kind'] ?? 'corso'}',
        university: '${json['university'] ?? ''}',
        department: json['department'] as String?,
        departmentName: json['department_name'] as String?,
        course: json['course'] as String?,
        courseName: json['course_name'] as String?,
        listingUrl: '${json['listing_url'] ?? ''}',
        isActive: json['is_active'] == true,
      );
}

/// Admin → Istituzione → Fonti degli avvisi.
class NoticeSourcesApiService {
  final ApiService _api = ApiService();

  Uri _uri(String path) => Uri.parse('${_api.baseUrl}$path');

  Map<String, String> get _headers {
    final String? token = AuthSession.instance.accessToken;
    return <String, String>{
      'Content-Type': 'application/json',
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

  Future<List<NoticeSource>> list() => _guard(() async {
        final http.Response r = await http.get(_uri('/admin/notice-sources'), headers: _headers);
        final dynamic data = _decode(r, 'Impossibile caricare le fonti.');
        return ((data as List<dynamic>?) ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map raw) => NoticeSource.fromJson(Map<String, dynamic>.from(raw)))
            .toList();
      }, 'Impossibile caricare le fonti.');

  Future<NoticeSource> create({
    required String kind,
    required String university,
    required String listingUrl,
    String? department,
    String? departmentName,
    String? course,
    String? courseName,
  }) =>
      _guard(() async {
        final http.Response r = await http.post(
          _uri('/admin/notice-sources'),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{
            'kind': kind,
            'university': university,
            'department': department,
            'department_name': departmentName,
            'course': course,
            'course_name': courseName,
            'listing_url': listingUrl,
          }),
        );
        final dynamic data = _decode(r, 'Fonte non salvata.');
        return NoticeSource.fromJson(Map<String, dynamic>.from(data as Map));
      }, 'Fonte non salvata.');

  Future<NoticeSource> setActive(int id, bool active) => _guard(() async {
        final http.Response r = await http.patch(
          _uri('/admin/notice-sources/$id'),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{'is_active': active}),
        );
        final dynamic data = _decode(r, 'Modifica non salvata.');
        return NoticeSource.fromJson(Map<String, dynamic>.from(data as Map));
      }, 'Modifica non salvata.');
}
