import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';
import 'auth_session.dart';
import 'user_facing_error.dart';

/// Configurazione degli aggiornamenti dell'app (Admin Panel).
class AdminAppConfig {
  String latestVersion;
  String minimumVersion;
  bool forceUpdate;
  bool maintenance;
  String message;
  String androidUrl;
  String iosUrl;
  String windowsUrl;
  String linuxUrl;
  String macosUrl;

  AdminAppConfig({
    this.latestVersion = '1.0.0',
    this.minimumVersion = '1.0.0',
    this.forceUpdate = false,
    this.maintenance = false,
    this.message = '',
    this.androidUrl = '',
    this.iosUrl = '',
    this.windowsUrl = '',
    this.linuxUrl = '',
    this.macosUrl = '',
  });

  factory AdminAppConfig.fromJson(Map<String, dynamic> j) => AdminAppConfig(
        latestVersion: '${j['latest_version'] ?? '1.0.0'}',
        minimumVersion: '${j['minimum_version'] ?? '1.0.0'}',
        forceUpdate: j['force_update'] == true,
        maintenance: j['maintenance'] == true,
        message: '${j['message'] ?? ''}',
        androidUrl: '${j['android_url'] ?? ''}',
        iosUrl: '${j['ios_url'] ?? ''}',
        windowsUrl: '${j['windows_url'] ?? ''}',
        linuxUrl: '${j['linux_url'] ?? ''}',
        macosUrl: '${j['macos_url'] ?? ''}',
      );

  Map<String, dynamic> toJson() => {
        'latest_version': latestVersion.trim(),
        'minimum_version': minimumVersion.trim(),
        'force_update': forceUpdate,
        'maintenance': maintenance,
        'message': message.trim(),
        'android_url': androidUrl.trim(),
        'ios_url': iosUrl.trim(),
        'windows_url': windowsUrl.trim(),
        'linux_url': linuxUrl.trim(),
        'macos_url': macosUrl.trim(),
      };
}

class AdminAppConfigApiService {
  final ApiService _api = ApiService();

  Uri get _uri => Uri.parse('${_api.baseUrl}/admin/app-config');

  Map<String, String> get _headers {
    final String? token = AuthSession.instance.accessToken;
    return <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  AdminAppConfig _decode(http.Response r, String fallback) {
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return AdminAppConfig.fromJson(Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map));
    }
    throw UserFacingError(friendlyHttpMessage(r, fallback), status: r.statusCode);
  }

  Future<AdminAppConfig> load() async {
    const String fallback = 'Impossibile leggere gli aggiornamenti dell’app.';
    try {
      return _decode(await http.get(_uri, headers: _headers), fallback);
    } on UserFacingError {
      rethrow;
    } catch (_) {
      throw UserFacingError('$fallback Controlla la connessione e riprova.');
    }
  }

  Future<AdminAppConfig> save(AdminAppConfig config) async {
    const String fallback = 'Impossibile salvare gli aggiornamenti dell’app.';
    try {
      return _decode(await http.put(_uri, headers: _headers, body: jsonEncode(config.toJson())), fallback);
    } on UserFacingError {
      rethrow;
    } catch (_) {
      throw UserFacingError('$fallback Controlla la connessione e riprova.');
    }
  }
}
