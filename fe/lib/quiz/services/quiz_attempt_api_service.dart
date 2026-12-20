import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../services/auth_session.dart';
import 'free_quiz_api_service.dart';

class QuizAttemptApiService {
  static const String _baseUrl = 'https://dmi-student-lab.vercel.app';

  Uri _uri(String path) => Uri.parse('$_baseUrl${path.startsWith('/') ? path : '/$path'}');

  Map<String, String> get _headers {
    final token = AuthSession.instance.accessToken;
    if (token == null || token.trim().isEmpty) {
      throw Exception('Utente non autenticato.');
    }
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${token.trim()}',
    };
  }

  dynamic _decode(http.Response response, String fallback) {
    dynamic body;
    if (response.body.trim().isNotEmpty) {
      try {
        body = jsonDecode(response.body);
      } catch (_) {
        body = null;
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    if (body is Map && body['detail'] is String && (body['detail'] as String).trim().isNotEmpty) {
      throw Exception((body['detail'] as String).trim());
    }
    throw Exception(fallback);
  }

  Future<Map<String, dynamic>> startFreeQuiz({
    required String department,
    required String course,
    required String subject,
    required List<String> arguments,
    required int numberOfQuestions,
    List<String> questionIds = const <String>[],
  }) async {
    final response = await http.post(
      _uri('/quiz-attempts/start'),
      headers: _headers,
      body: jsonEncode({
        'department': department.trim(),
        'course': course.trim(),
        'subject': subject.trim(),
        'arguments': arguments.map((value) => value.trim()).where((value) => value.isNotEmpty).toList(),
        'all_arguments': arguments.isEmpty,
        'number_of_questions': numberOfQuestions,
        if (questionIds.isNotEmpty) 'question_ids': questionIds,
        'time_limit_seconds': null,
      }),
    );
    return Map<String, dynamic>.from(
      _decode(response, 'Non è stato possibile avviare il quiz.') as Map,
    );
  }

  Future<Map<String, dynamic>> startAssignedQuiz(int assignmentId) async {
    final response = await http.post(
      _uri('/quiz-attempts/assignments/$assignmentId/start'),
      headers: _headers,
    );
    return Map<String, dynamic>.from(
      _decode(response, 'Non è stato possibile avviare il quiz.') as Map,
    );
  }

  Future<Map<String, dynamic>> resumeAttempt(int attemptId) async {
    final response = await http.get(
      _uri('/quiz-attempts/$attemptId/resume'),
      headers: _headers,
    );
    return Map<String, dynamic>.from(
      _decode(response, 'Non è stato possibile riprendere il quiz.') as Map,
    );
  }

  Future<void> registerInterruption(int attemptId) async {
    final response = await http.post(
      _uri('/quiz-attempts/$attemptId/interruption'),
      headers: _headers,
    );
    _decode(response, 'Non è stato possibile registrare l’interruzione.');
  }

  Future<Map<String, dynamic>> completeAttempt({
    required int attemptId,
    required List<Map<String, dynamic>> answers,
    required int elapsedSeconds,
    required String completionReason,
    required int interruptionCount,
  }) async {
    final response = await http.post(
      _uri('/quiz-attempts/$attemptId/complete'),
      headers: _headers,
      body: jsonEncode({
        'answers': answers,
        'elapsed_seconds': elapsedSeconds,
        'completion_reason': completionReason,
        'interruption_count': interruptionCount,
      }),
    );
    return Map<String, dynamic>.from(
      _decode(response, 'Non è stato possibile consegnare il quiz.') as Map,
    );
  }

  /// «Quiz»: verifica una risposta del tentativo; vale la prima data (resta bloccata sul server).
  Future<FreeQuizAnswerValidation> answerQuestion({
    required int attemptId,
    required String questionId,
    required String optionId,
    required int responseSeconds,
  }) async {
    final response = await http.post(
      _uri('/quiz-attempts/$attemptId/answer'),
      headers: _headers,
      body: jsonEncode({
        'question_id': questionId,
        'selected_option_id': optionId,
        'response_time_seconds': responseSeconds < 0 ? 0 : responseSeconds,
      }),
    );
    final dynamic decoded = _decode(response, 'Non è stato possibile verificare la risposta.');
    if (decoded is! Map) throw Exception('Risposta di validazione non valida.');
    return FreeQuizAnswerValidation.fromJson(Map<String, dynamic>.from(decoded));
  }

  /// Il libro del quiz: definizione formale e spiegazione informale. Aperto prima di rispondere, la domanda
  /// vale 0 punti (lo decide il server).
  Future<Map<String, dynamic>> questionExplanation({required int attemptId, required String questionId}) async {
    final response = await http.post(
      _uri('/quiz-attempts/$attemptId/explanation'),
      headers: _headers,
      body: jsonEncode({'question_id': questionId}),
    );
    final dynamic decoded = _decode(response, 'Spiegazione non disponibile.');
    if (decoded is! Map) throw Exception('Spiegazione non disponibile.');
    return Map<String, dynamic>.from(decoded);
  }
}
