import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../services/auth_session.dart';
import '../../services/user_facing_error.dart';

/// Struttura del catalogo ad albero (Struttura Drive): lettura e modifica delle cartelle.
class StructureApiService {
  static const String _baseUrl = 'https://dmi-student-lab.vercel.app';
  static const String _path = '/admin/material-storage/structure';

  Map<String, String> get _headers {
    final String? token = AuthSession.instance.accessToken;
    if (token == null || token.trim().isEmpty) {
      throw StateError('Sessione amministrativa non disponibile.');
    }
    return <String, String>{
      'Authorization': 'Bearer ${token.trim()}',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  Map<String, dynamic> _map(http.Response response, String fallback) {
    dynamic decoded;
    try {
      decoded = response.body.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      decoded = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300 && decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    throw UserFacingError(friendlyHttpMessage(response, fallback), status: response.statusCode);
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, String fallback) async => _map(
      await http.post(Uri.parse('$_baseUrl$_path$path'), headers: _headers, body: jsonEncode(body)), fallback);

  Future<Map<String, dynamic>> tree() async =>
      _map(await http.get(Uri.parse('$_baseUrl$_path/tree'), headers: _headers), 'Struttura non caricata');

  Future<Map<String, dynamic>> createFolder(int subjectId, List<String> path) =>
      _post('/folders', {'subject_id': subjectId, 'path_segments': path}, 'Cartella non creata');

  Future<Map<String, dynamic>> renameFolder(int subjectId, List<String> path, String name) =>
      _post('/folders/rename', {'subject_id': subjectId, 'path_segments': path, 'name': name},
          'Cartella non rinominata');

  Future<Map<String, dynamic>> moveFolder(
          int subjectId, List<String> path, int destinationSubjectId, List<String> destinationPath) =>
      _post(
          '/folders/move',
          {
            'subject_id': subjectId,
            'path_segments': path,
            'destination_subject_id': destinationSubjectId,
            'destination_path': destinationPath,
          },
          'Cartella non spostata');

  Future<Map<String, dynamic>> deleteEmptyFolder(int subjectId, List<String> path) =>
      _post('/folders/delete-empty', {'subject_id': subjectId, 'path_segments': path}, 'Cartella non eliminata');

  Future<Map<String, dynamic>> importDriveFile(String fileId, int subjectId, List<String> path) =>
      _post('/import', {'file_id': fileId, 'subject_id': subjectId, 'path_segments': path}, 'File non importato');
}
