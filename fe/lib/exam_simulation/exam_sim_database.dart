import 'package:sqflite_common/sqlite_api.dart';

import 'package:fe/local_storage/backend/local_database_backend.dart';

/// Database locale del modulo «Simulazione esami».
///
/// È un file separato (`studentlab_simulazioni.db`) aperto con lo stesso
/// backend del database principale: SQLite su Android, iOS e desktop,
/// IndexedDB sul web. Tenerlo separato evita di toccare le migrazioni
/// di `studentlab.db` e rende semplice, in futuro, spostare tutto sul server.
///
/// I file (PDF e immagini) stanno dentro il database, divisi in blocchi da
/// 512 KB (`exam_sim_file_chunks`): su Android una riga più grande di circa
/// 2 MB non si può leggere, e così funziona anche sul web.
class ExamSimDatabase {
  ExamSimDatabase._();

  static final ExamSimDatabase instance = ExamSimDatabase._();

  static const String fileName = 'studentlab_simulazioni.db';
  static const int version = 1;

  static const String sims = 'exam_sims';
  static const String files = 'exam_sim_files';
  static const String chunks = 'exam_sim_file_chunks';
  static const String attempts = 'exam_sim_attempts';

  final LocalDatabaseBackend _backend = createLocalDatabaseBackend();
  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    await _backend.initialize();
    return _backend.open(
      name: fileName,
      version: version,
      onConfigure: (Database db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (Database db, int _) => _createV1(db),
      onUpgrade: (Database db, int oldVersion, int newVersion) async {
        // Versione 1: niente da aggiornare. Le prossime aggiunte vanno qui,
        // una per versione, come in DatabaseMigrations.
      },
    );
  }

  static Future<void> _createV1(Database db) async {
    // Campi comuni per la futura sincronizzazione:
    // sync_state = 'local' finché non esiste il server; remote_id e
    // remote_version restano vuoti; deleted_at = cancellazione «morbida».
    await db.execute('''
      CREATE TABLE $sims (
        id TEXT PRIMARY KEY,
        owner_user_id INTEGER NOT NULL DEFAULT 0,
        university TEXT NOT NULL,
        department TEXT NOT NULL,
        course TEXT NOT NULL,
        year INTEGER,
        subject TEXT NOT NULL,
        subject_id INTEGER,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        exam_date TEXT,
        session_label TEXT,
        duration_minutes INTEGER NOT NULL DEFAULT 90,
        topics TEXT,
        notes TEXT,
        source TEXT NOT NULL DEFAULT 'manual',
        source_key TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_state TEXT NOT NULL DEFAULT 'local',
        remote_id TEXT,
        remote_version INTEGER
      )
      ''');
    await db.execute(
      'CREATE INDEX idx_exam_sims_path ON $sims(university, department, course, year, subject)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX idx_exam_sims_source ON $sims(source, source_key)',
    );

    await db.execute('''
      CREATE TABLE $files (
        id TEXT PRIMARY KEY,
        sim_id TEXT NOT NULL REFERENCES $sims(id) ON DELETE CASCADE,
        role TEXT NOT NULL,
        position INTEGER NOT NULL DEFAULT 0,
        file_name TEXT NOT NULL,
        mime_type TEXT NOT NULL,
        size INTEGER NOT NULL,
        sha256 TEXT NOT NULL,
        chunk_count INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'local',
        remote_id TEXT
      )
      ''');
    await db.execute('CREATE INDEX idx_exam_sim_files_sim ON $files(sim_id, role, position)');

    await db.execute('''
      CREATE TABLE $chunks (
        file_id TEXT NOT NULL REFERENCES $files(id) ON DELETE CASCADE,
        chunk_index INTEGER NOT NULL,
        data BLOB NOT NULL,
        PRIMARY KEY (file_id, chunk_index)
      )
      ''');

    await db.execute('''
      CREATE TABLE $attempts (
        id TEXT PRIMARY KEY,
        sim_id TEXT NOT NULL REFERENCES $sims(id) ON DELETE CASCADE,
        user_id INTEGER NOT NULL DEFAULT 0,
        started_at TEXT NOT NULL,
        ended_at TEXT NOT NULL,
        elapsed_seconds INTEGER NOT NULL,
        duration_seconds INTEGER NOT NULL,
        finished INTEGER NOT NULL DEFAULT 0,
        solution_seen INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'local',
        remote_id TEXT
      )
      ''');
    await db.execute('CREATE INDEX idx_exam_sim_attempts_sim ON $attempts(sim_id, user_id, started_at)');
  }
}
