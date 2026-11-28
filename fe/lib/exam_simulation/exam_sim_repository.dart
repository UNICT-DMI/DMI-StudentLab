import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqflite_common/sqlite_api.dart';

import 'exam_sim_database.dart';
import 'exam_sim_models.dart';

/// Lettura e scrittura delle prove nel database locale.
///
/// Flusso di un salvataggio ([create] / [update]):
/// 1. i file vengono controllati (dimensione, tipo) e ne viene calcolata
///    l'impronta SHA-256;
/// 2. in una sola transazione si scrivono la prova, i metadati dei file e
///    i blocchi da 512 KB: se qualcosa fallisce non resta niente a metà.
class ExamSimRepository {
  ExamSimRepository({ExamSimDatabase? database})
      : _database = database ?? ExamSimDatabase.instance;

  final ExamSimDatabase _database;

  static const int chunkSize = 512 * 1024;
  static const int maxFileBytes = 50 * 1024 * 1024;

  static final Random _random = Random.secure();

  /// UUID v4 creato sul dispositivo: resterà lo stesso anche sul server.
  static String newId() {
    final List<int> b = List<int>.generate(16, (_) => _random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final String h = b.map((int x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }

  static String _now() => DateTime.now().toUtc().toIso8601String();

  // -------------------------------------------------------------------------
  // Lettura
  // -------------------------------------------------------------------------

  static const String _summaryColumns = '''
    s.*,
    (SELECT COUNT(*) FROM ${ExamSimDatabase.files} f WHERE f.sim_id = s.id AND f.role = 'trace') AS trace_count,
    (SELECT COUNT(*) FROM ${ExamSimDatabase.files} f WHERE f.sim_id = s.id AND f.role = 'solution') AS solution_count,
    (SELECT COUNT(*) FROM ${ExamSimDatabase.files} f WHERE f.sim_id = s.id AND f.role = 'output') AS output_count
  ''';

  /// Prove della materia scelta, ordinate per tipo, data e titolo.
  Future<List<ExamSim>> listForPath(ExamSimPath path) async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> rows = await db.rawQuery(
      '''
      SELECT $_summaryColumns
      FROM ${ExamSimDatabase.sims} s
      WHERE s.deleted_at IS NULL
        AND s.university = ? AND s.department = ? AND s.course = ?
        AND ${path.year == null ? 's.year IS NULL' : 's.year = ?'}
        AND s.subject = ?
      ORDER BY s.category, s.exam_date DESC, s.title COLLATE NOCASE
      ''',
      <Object?>[
        path.university,
        path.department,
        path.course,
        if (path.year != null) path.year,
        path.subject,
      ],
    );
    return rows.map(ExamSim.fromRow).toList();
  }

  Future<ExamSim?> get(String id) async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT $_summaryColumns FROM ${ExamSimDatabase.sims} s WHERE s.id = ? AND s.deleted_at IS NULL',
      <Object?>[id],
    );
    return rows.isEmpty ? null : ExamSim.fromRow(rows.first);
  }

  /// Tutti i percorsi che hanno almeno una prova: servono per il selettore
  /// Ateneo → Dipartimento → Corso → Anno → Materia.
  Future<List<ExamSimPath>> paths() async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> rows = await db.rawQuery('''
      SELECT DISTINCT university, department, course, year, subject
      FROM ${ExamSimDatabase.sims}
      WHERE deleted_at IS NULL
      ORDER BY university COLLATE NOCASE, department COLLATE NOCASE,
               course COLLATE NOCASE, year, subject COLLATE NOCASE
      ''');
    return rows
        .map((Map<String, Object?> r) => ExamSimPath(
              university: (r['university'] as String?) ?? '',
              department: (r['department'] as String?) ?? '',
              course: (r['course'] as String?) ?? '',
              year: r['year'] as int?,
              subject: (r['subject'] as String?) ?? '',
            ))
        .toList();
  }

  Future<int> count() async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM ${ExamSimDatabase.sims} WHERE deleted_at IS NULL',
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<List<ExamSimFile>> files(String simId) async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> rows = await db.query(
      ExamSimDatabase.files,
      where: 'sim_id = ?',
      whereArgs: <Object?>[simId],
      orderBy: 'role, position',
    );
    return rows.map(ExamSimFile.fromRow).toList();
  }

  /// Ricompone il file dai suoi blocchi e controlla l'impronta.
  Future<Uint8List> readFile(ExamSimFile file) async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> meta = await db.query(
      ExamSimDatabase.files,
      columns: <String>['chunk_count'],
      where: 'id = ?',
      whereArgs: <Object?>[file.id],
    );
    if (meta.isEmpty) throw StateError('File non trovato.');
    final int count = (meta.first['chunk_count'] as int?) ?? 0;
    final BytesBuilder builder = BytesBuilder(copy: false);
    // Un blocco per volta: su Android una lettura unica di più MB può fallire.
    for (int i = 0; i < count; i++) {
      final List<Map<String, Object?>> rows = await db.query(
        ExamSimDatabase.chunks,
        columns: <String>['data'],
        where: 'file_id = ? AND chunk_index = ?',
        whereArgs: <Object?>[file.id, i],
      );
      if (rows.isEmpty) throw StateError('File incompleto.');
      final Object? data = rows.first['data'];
      if (data is Uint8List) {
        builder.add(data);
      } else if (data is List<int>) {
        builder.add(data);
      } else {
        throw StateError('File illeggibile.');
      }
    }
    final Uint8List bytes = builder.takeBytes();
    if (file.sha256.isNotEmpty && sha256.convert(bytes).toString() != file.sha256) {
      throw StateError('Il file è stato modificato o è danneggiato.');
    }
    return bytes;
  }

  Future<List<ExamSimAttempt>> attempts(String simId, int userId) async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> rows = await db.query(
      ExamSimDatabase.attempts,
      where: 'sim_id = ? AND user_id = ?',
      whereArgs: <Object?>[simId, userId],
      orderBy: 'started_at DESC',
      limit: 20,
    );
    return rows.map(ExamSimAttempt.fromRow).toList();
  }

  // -------------------------------------------------------------------------
  // Scrittura
  // -------------------------------------------------------------------------

  /// Crea una prova con i suoi file. `sourceKey` serve all'importazione:
  /// importando di nuovo lo stesso catalogo la prova viene aggiornata.
  Future<String> create({
    required ExamSimDraft draft,
    required List<ExamSimNewFile> newFiles,
    required int ownerUserId,
    String source = 'manual',
    String? sourceKey,
  }) async {
    _checkDraft(draft);
    _checkFiles(newFiles);
    final Database db = await _database.database;
    final String now = _now();

    return db.transaction((Transaction txn) async {
      String id = newId();
      if (sourceKey != null) {
        final List<Map<String, Object?>> existing = await txn.query(
          ExamSimDatabase.sims,
          columns: <String>['id'],
          where: 'source = ? AND source_key = ?',
          whereArgs: <Object?>[source, sourceKey],
        );
        if (existing.isNotEmpty) {
          id = existing.first['id'] as String;
          await txn.update(
            ExamSimDatabase.sims,
            <String, Object?>{..._draftValues(draft), 'updated_at': now, 'deleted_at': null},
            where: 'id = ?',
            whereArgs: <Object?>[id],
          );
          await txn.delete(ExamSimDatabase.files, where: 'sim_id = ?', whereArgs: <Object?>[id]);
          await _insertFiles(txn, id, newFiles, now);
          return id;
        }
      }
      await txn.insert(ExamSimDatabase.sims, <String, Object?>{
        'id': id,
        'owner_user_id': ownerUserId,
        ..._draftValues(draft),
        'source': source,
        'source_key': sourceKey,
        'created_at': now,
        'updated_at': now,
        'sync_state': 'local',
      });
      await _insertFiles(txn, id, newFiles, now);
      return id;
    });
  }

  /// Aggiorna i dati. Per ogni ruolo presente in `replaceFiles` i file di
  /// quel ruolo vengono sostituiti; gli altri restano come sono.
  Future<void> update({
    required String id,
    required ExamSimDraft draft,
    List<ExamSimNewFile> replaceFiles = const <ExamSimNewFile>[],
    Set<ExamSimFileRole> removeRoles = const <ExamSimFileRole>{},
  }) async {
    _checkDraft(draft);
    _checkFiles(replaceFiles, requireTrace: false);
    final Database db = await _database.database;
    final String now = _now();
    await db.transaction((Transaction txn) async {
      await txn.update(
        ExamSimDatabase.sims,
        <String, Object?>{..._draftValues(draft), 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
      final Set<ExamSimFileRole> roles = <ExamSimFileRole>{
        ...removeRoles,
        ...replaceFiles.map((ExamSimNewFile f) => f.role),
      };
      for (final ExamSimFileRole role in roles) {
        if (role == ExamSimFileRole.trace &&
            !replaceFiles.any((ExamSimNewFile f) => f.role == ExamSimFileRole.trace)) {
          continue; // la traccia non si toglie, si sostituisce soltanto
        }
        await txn.delete(
          ExamSimDatabase.files,
          where: 'sim_id = ? AND role = ?',
          whereArgs: <Object?>[id, role.id],
        );
      }
      await _insertFiles(txn, id, replaceFiles, now);
    });
  }

  /// Cancella la prova: la riga resta segnata come cancellata (servirà alla
  /// sincronizzazione), mentre file e tempi vengono tolti per liberare spazio.
  Future<void> delete(String id) async {
    final Database db = await _database.database;
    final String now = _now();
    await db.transaction((Transaction txn) async {
      await txn.delete(ExamSimDatabase.files, where: 'sim_id = ?', whereArgs: <Object?>[id]);
      await txn.delete(ExamSimDatabase.attempts, where: 'sim_id = ?', whereArgs: <Object?>[id]);
      await txn.update(
        ExamSimDatabase.sims,
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
    });
  }

  Future<void> addAttempt({
    required String simId,
    required int userId,
    required DateTime startedAt,
    required DateTime endedAt,
    required int elapsedSeconds,
    required int durationSeconds,
    required bool finished,
    required bool solutionSeen,
  }) async {
    final Database db = await _database.database;
    await db.insert(ExamSimDatabase.attempts, <String, Object?>{
      'id': newId(),
      'sim_id': simId,
      'user_id': userId,
      'started_at': startedAt.toUtc().toIso8601String(),
      'ended_at': endedAt.toUtc().toIso8601String(),
      'elapsed_seconds': elapsedSeconds,
      'duration_seconds': durationSeconds,
      'finished': finished ? 1 : 0,
      'solution_seen': solutionSeen ? 1 : 0,
      'created_at': _now(),
      'sync_state': 'local',
    });
  }

  // -------------------------------------------------------------------------
  // Interni
  // -------------------------------------------------------------------------

  Map<String, Object?> _draftValues(ExamSimDraft d) => <String, Object?>{
        'university': d.path.university.trim(),
        'department': d.path.department.trim(),
        'course': d.path.course.trim(),
        'year': d.path.year,
        'subject': d.path.subject.trim(),
        'category': d.category.id,
        'title': d.title.trim(),
        'exam_date': d.examDate == null
            ? null
            : '${d.examDate!.year.toString().padLeft(4, '0')}-'
                '${d.examDate!.month.toString().padLeft(2, '0')}-'
                '${d.examDate!.day.toString().padLeft(2, '0')}',
        'session_label': d.sessionLabel.trim(),
        'duration_minutes': d.durationMinutes,
        'topics': d.topics.map((String t) => t.replaceAll('|', '/').trim()).where((String t) => t.isNotEmpty).join('|'),
        'notes': d.notes.trim(),
      };

  void _checkDraft(ExamSimDraft d) {
    if (!d.path.isComplete) {
      throw ArgumentError('Completa ateneo, dipartimento, corso e materia.');
    }
    if (d.title.trim().isEmpty) throw ArgumentError('Scrivi il titolo della prova.');
    if (d.durationMinutes < 1 || d.durationMinutes > 600) {
      throw ArgumentError('La durata deve essere tra 1 e 600 minuti.');
    }
  }

  void _checkFiles(List<ExamSimNewFile> list, {bool requireTrace = true}) {
    if (requireTrace && !list.any((ExamSimNewFile f) => f.role == ExamSimFileRole.trace)) {
      throw ArgumentError('Serve la traccia in PDF.');
    }
    for (final ExamSimNewFile f in list) {
      if (f.bytes.isEmpty) throw ArgumentError('«${f.fileName}» è vuoto.');
      if (f.bytes.length > maxFileBytes) {
        throw ArgumentError('«${f.fileName}» supera i 50 MB.');
      }
      final String mime = examSimMimeType(f.fileName);
      final bool okType = f.role == ExamSimFileRole.output ? mime.startsWith('image/') : mime == 'application/pdf';
      if (!okType) {
        throw ArgumentError(f.role == ExamSimFileRole.output
            ? '«${f.fileName}»: per l’esempio di output servono immagini PNG o JPG.'
            : '«${f.fileName}»: traccia e soluzione devono essere PDF.');
      }
      if (mime == 'application/pdf' && !_looksLikePdf(f.bytes)) {
        throw ArgumentError('«${f.fileName}» non è un PDF valido.');
      }
    }
  }

  static bool _looksLikePdf(List<int> bytes) =>
      bytes.length > 4 && bytes[0] == 0x25 && bytes[1] == 0x50 && bytes[2] == 0x44 && bytes[3] == 0x46;

  Future<void> _insertFiles(Transaction txn, String simId, List<ExamSimNewFile> list, String now) async {
    final Map<ExamSimFileRole, int> positions = <ExamSimFileRole, int>{};
    for (final ExamSimNewFile f in list) {
      final int position = positions[f.role] ?? 0;
      positions[f.role] = position + 1;
      final Uint8List bytes = f.bytes is Uint8List ? f.bytes as Uint8List : Uint8List.fromList(f.bytes);
      final String fileId = newId();
      final int chunkCount = (bytes.length + chunkSize - 1) ~/ chunkSize;
      await txn.insert(ExamSimDatabase.files, <String, Object?>{
        'id': fileId,
        'sim_id': simId,
        'role': f.role.id,
        'position': position,
        'file_name': f.fileName,
        'mime_type': examSimMimeType(f.fileName),
        'size': bytes.length,
        'sha256': sha256.convert(bytes).toString(),
        'chunk_count': chunkCount,
        'created_at': now,
        'updated_at': now,
        'sync_state': 'local',
      });
      for (int i = 0; i < chunkCount; i++) {
        final int start = i * chunkSize;
        final int end = min(start + chunkSize, bytes.length);
        await txn.insert(ExamSimDatabase.chunks, <String, Object?>{
          'file_id': fileId,
          'chunk_index': i,
          // sublist copia il blocco: sul web una «vista» porterebbe con sé tutto il file
          'data': bytes.sublist(start, end),
        });
      }
    }
  }
}
