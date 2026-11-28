import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';
import 'auth_session.dart';
import 'user_facing_error.dart';

/// Una materia della richiesta di promozione.
class TeacherPromotionSubject {
  final int subjectId;
  final int? offeringId;
  final String subjectName;
  final String? course;
  final String? department;
  final String? university;
  final int? studyYear;

  const TeacherPromotionSubject({
    required this.subjectId,
    required this.subjectName,
    this.offeringId,
    this.course,
    this.department,
    this.university,
    this.studyYear,
  });

  /// «Corso · anno» per la riga sotto il nome della materia.
  String get pathLabel {
    final List<String> parts = <String>[
      if ((course ?? '').trim().isNotEmpty) course!.trim(),
      if (studyYear != null) '$studyYear° anno',
    ];
    return parts.join(' · ');
  }

  factory TeacherPromotionSubject.fromJson(Map<String, dynamic> json) => TeacherPromotionSubject(
        subjectId: (json['subject_id'] as num).toInt(),
        offeringId: (json['offering_id'] as num?)?.toInt(),
        subjectName: '${json['subject_name'] ?? ''}',
        course: json['course'] as String?,
        department: json['department'] as String?,
        university: json['university'] as String?,
        studyYear: (json['study_year'] as num?)?.toInt(),
      );
}

/// Richiesta «Diventa docente» (studente → docente, decisa dall'admin).
class TeacherPromotionRequest {
  final int id;
  final int userId;

  /// pending | approved | rejected | cancelled
  final String status;
  final String? institutionalEmail;
  final String? note;
  final List<TeacherPromotionSubject> subjects;
  final String? decisionNote;
  final DateTime? decidedAt;
  final DateTime? createdAt;
  final String? userName;
  final String? userEmail;

  const TeacherPromotionRequest({
    required this.id,
    required this.userId,
    required this.status,
    required this.subjects,
    this.institutionalEmail,
    this.note,
    this.decisionNote,
    this.decidedAt,
    this.createdAt,
    this.userName,
    this.userEmail,
  });

  bool get isPending => status == 'pending';

  factory TeacherPromotionRequest.fromJson(Map<String, dynamic> json) => TeacherPromotionRequest(
        id: (json['id'] as num).toInt(),
        userId: (json['user_id'] as num).toInt(),
        status: '${json['status'] ?? ''}',
        institutionalEmail: json['institutional_email'] as String?,
        note: json['note'] as String?,
        subjects: ((json['subjects'] as List<dynamic>?) ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map raw) => TeacherPromotionSubject.fromJson(Map<String, dynamic>.from(raw)))
            .toList(),
        decisionNote: json['decision_note'] as String?,
        decidedAt: DateTime.tryParse('${json['decided_at'] ?? ''}'),
        createdAt: DateTime.tryParse('${json['created_at'] ?? ''}'),
        userName: json['user_name'] as String?,
        userEmail: json['user_email'] as String?,
      );
}

/// Chiamate al backend per la promozione a docente.
///
/// Gli errori arrivano come [UserFacingError]: una frase semplice, senza
/// codici o testi tecnici (regola Play Store).
class TeacherPromotionApiService {
  final ApiService _api = ApiService();

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('${_api.baseUrl}$path').replace(queryParameters: query);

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

  /// L'ultima richiesta dell'utente, o null se non ne ha mai fatte.
  Future<TeacherPromotionRequest?> getMine() => _guard(() async {
        final http.Response r = await http.get(_uri('/me/teacher_promotion'), headers: _headers);
        final dynamic data = _decode(r, 'Impossibile caricare la richiesta.');
        return data is Map ? TeacherPromotionRequest.fromJson(Map<String, dynamic>.from(data)) : null;
      }, 'Impossibile caricare la richiesta.');

  Future<TeacherPromotionRequest> submit({
    required List<({int subjectId, int? offeringId})> subjects,
    String? institutionalEmail,
    String? note,
  }) =>
      _guard(() async {
        final http.Response r = await http.post(
          _uri('/me/teacher_promotion'),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{
            'subjects': subjects
                .map((s) => <String, dynamic>{'subject_id': s.subjectId, 'offering_id': s.offeringId})
                .toList(),
            'institutional_email': institutionalEmail,
            'note': note,
          }),
        );
        final dynamic data = _decode(r, 'Richiesta non inviata.');
        return TeacherPromotionRequest.fromJson(Map<String, dynamic>.from(data as Map));
      }, 'Richiesta non inviata.');

  Future<void> cancelMine() => _guard(() async {
        final http.Response r = await http.delete(_uri('/me/teacher_promotion'), headers: _headers);
        _decode(r, 'Richiesta non annullata.');
      }, 'Richiesta non annullata.');

  // ------------------------------------------------------------------ admin

  Future<List<TeacherPromotionRequest>> adminList({String status = 'pending'}) => _guard(() async {
        final http.Response r = await http.get(
          _uri('/admin/teacher_promotions', <String, String>{'status': status}),
          headers: _headers,
        );
        final dynamic data = _decode(r, 'Impossibile caricare le richieste.');
        return ((data as List<dynamic>?) ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map raw) => TeacherPromotionRequest.fromJson(Map<String, dynamic>.from(raw)))
            .toList();
      }, 'Impossibile caricare le richieste.');

  Future<TeacherPromotionRequest> adminDecide(int id, {required bool approve, String? note}) => _guard(() async {
        final http.Response r = await http.patch(
          _uri('/admin/teacher_promotions/$id'),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{'status': approve ? 'approved' : 'rejected', 'note': note}),
        );
        final dynamic data = _decode(r, 'Decisione non salvata.');
        return TeacherPromotionRequest.fromJson(Map<String, dynamic>.from(data as Map));
      }, 'Decisione non salvata.');
}
