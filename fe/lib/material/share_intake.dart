import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Un file arrivato da «Condividi → StudentLab».
///
/// [path] è la copia privata fatta da Android in
/// `cache/shared_incoming/<cartella casuale>/`; [name] è il nome già ripulito.
class SharedIncomingFile {
  final String path;
  final String name;

  const SharedIncomingFile({required this.path, required this.name});
}

/// Coda dei file condivisi da altre app (solo Android).
///
/// Flusso: MainActivity riceve l'intent SEND / SEND_MULTIPLE, copia i file
/// nella cache privata e avvisa sul canale `studentlab/share` ("changed").
/// Qui si prendono i file ("take"), la Home li apre nelle dispense e alla
/// fine [discard] cancella le copie temporanee.
class ShareIntake extends ChangeNotifier {
  ShareIntake._();

  static final ShareIntake instance = ShareIntake._();

  static const MethodChannel _channel = MethodChannel('studentlab/share');

  /// Massimo di file accettati in una volta (lo stesso limite è in MainActivity).
  static const int maxFiles = 20;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final List<SharedIncomingFile> _queue = <SharedIncomingFile>[];
  bool _textRejected = false;
  bool _started = false;

  bool get hasPending => _queue.isNotEmpty || _textRejected;

  /// Da chiamare una volta, quando la Home è pronta. Su web e desktop non fa nulla.
  Future<void> start() async {
    if (!supported || _started) return;
    _started = true;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'changed') await _pull();
      return null;
    });
    await _pull();
  }

  Future<void> _pull() async {
    try {
      final Map<String, dynamic>? data = await _channel.invokeMapMethod<String, dynamic>('take');
      if (data == null) return;
      final List<dynamic> files = (data['files'] as List<dynamic>?) ?? const <dynamic>[];
      for (final dynamic raw in files) {
        if (raw is! Map) continue;
        final String path = '${raw['path'] ?? ''}';
        final String name = '${raw['name'] ?? ''}';
        if (path.isEmpty || !_isIncoming(path) || _queue.length >= maxFiles) continue;
        _queue.add(SharedIncomingFile(path: path, name: name.isEmpty ? 'file' : name));
      }
      if (data['textRejected'] == true) _textRejected = true;
      if (hasPending) notifyListeners();
    } on MissingPluginException {
      // Build senza il canale (es. test): niente da fare.
    } on PlatformException catch (e) {
      debugPrint('SHARE INTAKE ERROR: ${e.code} ${e.message}');
    }
  }

  /// Prende i file in coda e la svuota.
  List<SharedIncomingFile> takeFiles() {
    final List<SharedIncomingFile> files = List<SharedIncomingFile>.of(_queue);
    _queue.clear();
    return files;
  }

  /// true una volta sola se è stato condiviso un testo o un link.
  bool takeTextRejected() {
    final bool value = _textRejected;
    _textRejected = false;
    return value;
  }

  static bool _isIncoming(String path) {
    final String sep = Platform.pathSeparator;
    return path.contains('${sep}shared_incoming$sep') && !path.split(sep).contains('..');
  }

  /// Cancella le copie temporanee (la dispensa ha già la sua copia).
  static Future<void> discard(Iterable<SharedIncomingFile> files) async {
    for (final SharedIncomingFile file in files) {
      if (!_isIncoming(file.path)) continue;
      try {
        final Directory dir = File(file.path).parent;
        if (dir.path.endsWith('${Platform.pathSeparator}shared_incoming')) continue;
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (e) {
        debugPrint('SHARE INTAKE CLEANUP: $e');
      }
    }
  }
}
