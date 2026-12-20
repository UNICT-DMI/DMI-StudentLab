import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

enum AppUpdateStatus {
  upToDate,
  optional,
  required,
  maintenance,
}

class AppUpdateInfo {
  final AppUpdateStatus status;
  final String currentVersion;
  final String latestVersion;
  final String minimumVersion;
  final String message;
  final String updateUrl;

  /// true se l'app Android non arriva da Google Play (APK installato a mano):
  /// l'aggiornamento si scarica dal sito e si installa sopra quello attuale.
  final bool sideloaded;

  const AppUpdateInfo({
    required this.status,
    required this.currentVersion,
    required this.latestVersion,
    required this.minimumVersion,
    required this.message,
    required this.updateUrl,
    this.sideloaded = false,
  });

  bool get updateAvailable =>
      status == AppUpdateStatus.optional || status == AppUpdateStatus.required;

  bool get updateRequired => status == AppUpdateStatus.required;

  bool get isMaintenance => status == AppUpdateStatus.maintenance;
}

/// Controlla all'avvio se c'è una versione più recente (GET /app_version).
///
/// Confronta nome della versione E numero di build: «1.0.0+3» è più nuova di
/// «1.0.0+2», così si possono pubblicare aggiornamenti tenendo il nome 1.0.0.
class AppUpdateService {
  static const String _baseUrl = 'https://dmi-student-lab.vercel.app';
  static const String _playStoreId = 'com.android.vending';
  static const String _siteDownload = 'https://studentlab.net/download/#android';

  Future<AppUpdateInfo> checkForUpdates() async {
    final PackageInfo packageInfo = await PackageInfo.fromPlatform();
    final String build = packageInfo.buildNumber.trim();
    final String currentVersion =
        build.isEmpty ? packageInfo.version : '${packageInfo.version}+$build';

    final http.Response response = await http.get(
      Uri.parse('$_baseUrl/app_version'),
      headers: const {'Accept': 'application/json'},
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Impossibile verificare la versione dell\'app.');
    }

    final dynamic decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw Exception('Risposta versione non valida.');
    }
    final Map<String, dynamic> data = Map<String, dynamic>.from(decoded);

    final String latestVersion = data['latest_version']?.toString() ?? currentVersion;
    final String minimumVersion = data['minimum_version']?.toString() ?? currentVersion;
    final bool forceUpdate = data['force_update'] == true;
    final bool maintenance = data['maintenance'] == true;
    final String message = data['message']?.toString() ?? '';

    final bool sideloaded = !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        packageInfo.installerStore != _playStoreId;
    final String updateUrl = _resolveUpdateUrl(data, packageInfo, sideloaded);

    AppUpdateInfo info(AppUpdateStatus status) => AppUpdateInfo(
          status: status,
          currentVersion: currentVersion,
          latestVersion: latestVersion,
          minimumVersion: minimumVersion,
          message: message,
          updateUrl: updateUrl,
          sideloaded: sideloaded,
        );

    if (maintenance) return info(AppUpdateStatus.maintenance);
    // Nel sito non si chiede di aggiornare: la pagina è sempre l'ultima pubblicata, e una versione più nuova
    // segnata dall'admin (per Play o per l'APK) non deve bloccare chi entra dal browser.
    if (kIsWeb) return info(AppUpdateStatus.upToDate);

    final bool newerAvailable = _compareVersions(currentVersion, latestVersion) < 0;
    final bool belowMinimum = _compareVersions(currentVersion, minimumVersion) < 0;

    if (belowMinimum || (forceUpdate && newerAvailable)) return info(AppUpdateStatus.required);
    if (newerAvailable) return info(AppUpdateStatus.optional);
    return info(AppUpdateStatus.upToDate);
  }

  /// -1 se [first] è più vecchia, 1 se più nuova, 0 se uguale.
  /// Una versione senza numero di build vale come build 0.
  int _compareVersions(String first, String second) {
    final List<int> a = _parseVersion(first);
    final List<int> b = _parseVersion(second);
    final int length = a.length > b.length ? a.length : b.length;
    for (int index = 0; index < length; index++) {
      final int x = index < a.length ? a[index] : 0;
      final int y = index < b.length ? b[index] : 0;
      if (x != y) return x < y ? -1 : 1;
    }
    return 0;
  }

  /// «1.0.0+3» → [1, 0, 0, 0, 3]: nome a 4 parti, poi il build.
  List<int> _parseVersion(String version) {
    final List<String> parts = version.trim().split('+');
    final List<int> name = parts.first
        .split('-')
        .first
        .split('.')
        .map((String value) => int.tryParse(value) ?? 0)
        .toList();
    while (name.length < 4) {
      name.add(0);
    }
    final int build = parts.length > 1 ? int.tryParse(parts[1].trim()) ?? 0 : 0;
    return [...name.take(4), build];
  }

  String _resolveUpdateUrl(Map<String, dynamic> data, PackageInfo info, bool sideloaded) {
    String pick(String key) => data[key]?.toString().trim() ?? '';
    if (kIsWeb) {
      final String web = pick('web_url');
      return web.isNotEmpty ? web : pick('update_url');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        if (sideloaded) return _siteDownload;
        final String play = pick('android_url');
        return play.isNotEmpty ? play : 'https://play.google.com/store/apps/details?id=${info.packageName}';
      case TargetPlatform.iOS:
        return pick('ios_url');
      case TargetPlatform.windows:
        return pick('windows_url');
      case TargetPlatform.linux:
        return pick('linux_url');
      case TargetPlatform.macOS:
        return pick('macos_url');
      case TargetPlatform.fuchsia:
        return '';
    }
  }
}
