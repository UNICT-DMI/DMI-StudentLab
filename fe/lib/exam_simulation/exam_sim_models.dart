import 'package:fe/widgets/studentlab_ui/studentlab_ui.dart';

/// Modelli del modulo «Simulazione esami».
///
/// Tutto vive nel database locale del dispositivo ([ExamSimDatabase]).
/// Ogni riga ha già i campi per la futura sincronizzazione con il server:
/// id universale (UUID creato qui), date di creazione/modifica/cancellazione,
/// `syncState` (oggi sempre `local`), `remoteId` e `remoteVersion` (vuoti).

/// Tipo di prova. L'`id` è salvato nel database: non rinominarlo.
enum ExamSimCategory {
  labSimulation('lab_simulation', 'Simulazioni di laboratorio', SlTone.info),
  realExam('real_exam', 'Prove reali', SlTone.warning),
  imageProcessing('image_processing', 'Elaborazione immagini', SlTone.violet),
  written('written', 'Scritti a risposta aperta', SlTone.cyan),
  other('other', 'Altre prove', SlTone.neutral);

  const ExamSimCategory(this.id, this.label, this.tone);

  final String id;
  final String label;
  final SlTone tone;

  static ExamSimCategory fromId(String? value) {
    for (final ExamSimCategory c in ExamSimCategory.values) {
      if (c.id == value) return c;
    }
    return ExamSimCategory.other;
  }

  /// Dal testo libero di un catalogo (es. «Laboratorio · simulazioni»).
  static ExamSimCategory fromLabel(String text) {
    final String t = text.toLowerCase();
    if (t.contains('simulazion')) return ExamSimCategory.labSimulation;
    if (t.contains('immagin')) return ExamSimCategory.imageProcessing;
    if (t.contains('real')) return ExamSimCategory.realExam;
    if (t.contains('scritt') || t.contains('aperta') || t.contains('domand')) {
      return ExamSimCategory.written;
    }
    return ExamSimCategory.other;
  }
}

/// Ruolo di un file dentro una prova. L'`id` è salvato nel database.
enum ExamSimFileRole {
  trace('trace', 'Traccia'),
  solution('solution', 'Soluzione'),
  output('output', 'Esempio di output');

  const ExamSimFileRole(this.id, this.label);

  final String id;
  final String label;

  static ExamSimFileRole fromId(String? value) {
    for (final ExamSimFileRole r in ExamSimFileRole.values) {
      if (r.id == value) return r;
    }
    return ExamSimFileRole.trace;
  }
}

/// Percorso accademico della prova: Ateneo → Dipartimento → Corso → Anno → Materia.
class ExamSimPath {
  final String university;
  final String department;
  final String course;
  final int? year;
  final String subject;

  const ExamSimPath({
    required this.university,
    required this.department,
    required this.course,
    required this.year,
    required this.subject,
  });

  String get yearLabel => year == null ? 'Anno non indicato' : '$year° anno';

  bool get isComplete =>
      university.trim().isNotEmpty &&
      department.trim().isNotEmpty &&
      course.trim().isNotEmpty &&
      subject.trim().isNotEmpty;
}

class ExamSim {
  final String id;
  final int ownerUserId;
  final ExamSimPath path;
  final int? subjectId;
  final ExamSimCategory category;
  final String title;
  final DateTime? examDate;
  final String sessionLabel;
  final int durationMinutes;
  final List<String> topics;
  final String notes;
  final String source;
  final String? sourceKey;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String syncState;

  /// Riepilogo dei file, letto insieme alla prova (non i contenuti).
  final bool hasTrace;
  final bool hasSolution;
  final int outputCount;

  const ExamSim({
    required this.id,
    required this.ownerUserId,
    required this.path,
    required this.subjectId,
    required this.category,
    required this.title,
    required this.examDate,
    required this.sessionLabel,
    required this.durationMinutes,
    required this.topics,
    required this.notes,
    required this.source,
    required this.sourceKey,
    required this.createdAt,
    required this.updatedAt,
    required this.syncState,
    this.hasTrace = false,
    this.hasSolution = false,
    this.outputCount = 0,
  });

  factory ExamSim.fromRow(Map<String, Object?> row) {
    return ExamSim(
      id: row['id'] as String,
      ownerUserId: (row['owner_user_id'] as int?) ?? 0,
      path: ExamSimPath(
        university: (row['university'] as String?) ?? '',
        department: (row['department'] as String?) ?? '',
        course: (row['course'] as String?) ?? '',
        year: row['year'] as int?,
        subject: (row['subject'] as String?) ?? '',
      ),
      subjectId: row['subject_id'] as int?,
      category: ExamSimCategory.fromId(row['category'] as String?),
      title: (row['title'] as String?) ?? '',
      examDate: _date(row['exam_date']),
      sessionLabel: (row['session_label'] as String?) ?? '',
      durationMinutes: (row['duration_minutes'] as int?) ?? 90,
      topics: splitTopics(row['topics'] as String?),
      notes: (row['notes'] as String?) ?? '',
      source: (row['source'] as String?) ?? 'manual',
      sourceKey: row['source_key'] as String?,
      createdAt: _date(row['created_at']) ?? DateTime.now(),
      updatedAt: _date(row['updated_at']) ?? DateTime.now(),
      syncState: (row['sync_state'] as String?) ?? 'local',
      hasTrace: ((row['trace_count'] as int?) ?? 0) > 0,
      hasSolution: ((row['solution_count'] as int?) ?? 0) > 0,
      outputCount: (row['output_count'] as int?) ?? 0,
    );
  }

  static List<String> splitTopics(String? value) {
    if (value == null || value.trim().isEmpty) return const <String>[];
    return value
        .split('|')
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
  }

  static DateTime? _date(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value);
  }
}

/// Metadati di un file salvato nel database (il contenuto si legge a parte).
class ExamSimFile {
  final String id;
  final String simId;
  final ExamSimFileRole role;
  final int position;
  final String fileName;
  final String mimeType;
  final int size;
  final String sha256;

  const ExamSimFile({
    required this.id,
    required this.simId,
    required this.role,
    required this.position,
    required this.fileName,
    required this.mimeType,
    required this.size,
    required this.sha256,
  });

  bool get isPdf => mimeType == 'application/pdf';
  bool get isImage => mimeType.startsWith('image/');

  factory ExamSimFile.fromRow(Map<String, Object?> row) {
    return ExamSimFile(
      id: row['id'] as String,
      simId: row['sim_id'] as String,
      role: ExamSimFileRole.fromId(row['role'] as String?),
      position: (row['position'] as int?) ?? 0,
      fileName: (row['file_name'] as String?) ?? 'file',
      mimeType: (row['mime_type'] as String?) ?? 'application/octet-stream',
      size: (row['size'] as int?) ?? 0,
      sha256: (row['sha256'] as String?) ?? '',
    );
  }
}

/// Una volta che hai cronometrato la prova.
class ExamSimAttempt {
  final String id;
  final String simId;
  final int userId;
  final DateTime startedAt;
  final DateTime endedAt;
  final int elapsedSeconds;
  final int durationSeconds;

  /// `true` se hai premuto «Ho finito»; `false` se sei uscito prima.
  final bool finished;

  /// `true` se la soluzione è stata aperta prima della fine.
  final bool solutionSeen;

  const ExamSimAttempt({
    required this.id,
    required this.simId,
    required this.userId,
    required this.startedAt,
    required this.endedAt,
    required this.elapsedSeconds,
    required this.durationSeconds,
    required this.finished,
    required this.solutionSeen,
  });

  bool get inTime => elapsedSeconds <= durationSeconds;

  factory ExamSimAttempt.fromRow(Map<String, Object?> row) {
    return ExamSimAttempt(
      id: row['id'] as String,
      simId: row['sim_id'] as String,
      userId: (row['user_id'] as int?) ?? 0,
      startedAt: DateTime.tryParse((row['started_at'] as String?) ?? '') ?? DateTime.now(),
      endedAt: DateTime.tryParse((row['ended_at'] as String?) ?? '') ?? DateTime.now(),
      elapsedSeconds: (row['elapsed_seconds'] as int?) ?? 0,
      durationSeconds: (row['duration_seconds'] as int?) ?? 0,
      finished: ((row['finished'] as int?) ?? 0) == 1,
      solutionSeen: ((row['solution_seen'] as int?) ?? 0) == 1,
    );
  }
}

/// File scelto dall'utente, ancora da salvare.
class ExamSimNewFile {
  final ExamSimFileRole role;
  final String fileName;
  final List<int> bytes;

  const ExamSimNewFile({required this.role, required this.fileName, required this.bytes});
}

/// Dati di una prova da creare o modificare.
class ExamSimDraft {
  final ExamSimPath path;
  final ExamSimCategory category;
  final String title;
  final DateTime? examDate;
  final String sessionLabel;
  final int durationMinutes;
  final List<String> topics;
  final String notes;

  const ExamSimDraft({
    required this.path,
    required this.category,
    required this.title,
    required this.examDate,
    required this.sessionLabel,
    required this.durationMinutes,
    required this.topics,
    required this.notes,
  });
}

// ---------------------------------------------------------------------------
// Formattazione (senza intl, che non è tra le dipendenze)
// ---------------------------------------------------------------------------

const List<String> _months = <String>[
  'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno',
  'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre',
];

String examSimLongDate(DateTime date) => '${date.day} ${_months[date.month - 1]} ${date.year}';

String examSimShortDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

/// 3725 → «62:05»; oltre l'ora resta in minuti, come il cronometro dell'esame.
String examSimClock(int seconds) {
  final int s = seconds < 0 ? 0 : seconds;
  final int minutes = s ~/ 60;
  final int rest = s % 60;
  return '${minutes.toString().padLeft(2, '0')}:${rest.toString().padLeft(2, '0')}';
}

String examSimMinutesLabel(int seconds) {
  final int s = seconds < 0 ? 0 : seconds;
  final int minutes = s ~/ 60;
  final int rest = s % 60;
  if (minutes == 0) return '$rest s';
  if (rest == 0) return '$minutes min';
  return '$minutes min $rest s';
}

String examSimFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String examSimMimeType(String fileName) {
  final String name = fileName.toLowerCase();
  if (name.endsWith('.pdf')) return 'application/pdf';
  if (name.endsWith('.png')) return 'image/png';
  if (name.endsWith('.jpg') || name.endsWith('.jpeg')) return 'image/jpeg';
  if (name.endsWith('.gif')) return 'image/gif';
  if (name.endsWith('.webp')) return 'image/webp';
  return 'application/octet-stream';
}
