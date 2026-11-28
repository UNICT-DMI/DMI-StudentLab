import 'dart:convert';

import 'package:fe/material/upload/upload_items.dart';

import 'exam_sim_models.dart';

/// Importazione di una cartella con un catalogo, come quella dell'Archivio esami.
///
/// Formato del catalogo (`esami.txt`), una sezione per prova:
///
/// ```
/// [lab-01]
/// materia=Interazione e Multimedia
/// categoria=Laboratorio · simulazioni
/// titolo=Simulazione 1
/// data=2023-02-07            (facoltativa)
/// periodo=Sessione invernale (facoltativo)
/// durata=90 min
/// temi=Tema 1|Tema 2
/// traccia=pdf/lab-01-traccia.pdf
/// soluzione=pdf/lab-01-soluzione.pdf
/// immagini=img/es-1.jpg|img/es-2.jpg
/// note=…
/// ```
///
/// I percorsi dei file sono relativi alla cartella del catalogo. Un percorso
/// assoluto o con «..» viene ignorato: si leggono solo file della cartella
/// scelta, e niente viene scritto sul disco (i file vanno nel database).
class ExamSimCatalogEntry {
  final String key;
  final String subject;
  final ExamSimCategory category;
  final String title;
  final DateTime? examDate;
  final String sessionLabel;
  final int durationMinutes;
  final List<String> topics;
  final String notes;
  final UploadItem? trace;
  final UploadItem? solution;
  final List<UploadItem> outputs;
  final List<String> missing;

  const ExamSimCatalogEntry({
    required this.key,
    required this.subject,
    required this.category,
    required this.title,
    required this.examDate,
    required this.sessionLabel,
    required this.durationMinutes,
    required this.topics,
    required this.notes,
    required this.trace,
    required this.solution,
    required this.outputs,
    required this.missing,
  });

  bool get importable => trace != null;

  List<ExamSimNewFile> get newFiles => <ExamSimNewFile>[
        if (trace != null) ExamSimNewFile(role: ExamSimFileRole.trace, fileName: trace!.name, bytes: trace!.bytes),
        if (solution != null)
          ExamSimNewFile(role: ExamSimFileRole.solution, fileName: solution!.name, bytes: solution!.bytes),
        for (final UploadItem o in outputs)
          ExamSimNewFile(role: ExamSimFileRole.output, fileName: o.name, bytes: o.bytes),
      ];

  ExamSimDraft draft({
    required String university,
    required String department,
    required String course,
    required int? year,
  }) {
    return ExamSimDraft(
      path: ExamSimPath(
        university: university,
        department: department,
        course: course,
        year: year,
        subject: subject,
      ),
      category: category,
      title: title,
      examDate: examDate,
      sessionLabel: sessionLabel,
      durationMinutes: durationMinutes,
      topics: topics,
      notes: notes,
    );
  }
}

class ExamSimCatalog {
  /// Nome della cartella scelta: diventa la «sorgente» delle prove importate,
  /// così importando di nuovo la stessa cartella le prove si aggiornano.
  final String sourceName;
  final List<ExamSimCatalogEntry> entries;

  const ExamSimCatalog({required this.sourceName, required this.entries});

  List<ExamSimCatalogEntry> get importable =>
      entries.where((ExamSimCatalogEntry e) => e.importable).toList();

  Set<String> get subjects => entries.map((ExamSimCatalogEntry e) => e.subject).toSet();

  int get missingFiles =>
      entries.fold<int>(0, (int sum, ExamSimCatalogEntry e) => sum + e.missing.length);
}

class ExamSimCatalogException implements Exception {
  final String message;
  const ExamSimCatalogException(this.message);
  @override
  String toString() => message;
}

class ExamSimImporter {
  const ExamSimImporter._();

  static const String catalogName = 'esami.txt';

  /// Legge il catalogo dai file scelti o trascinati.
  static ExamSimCatalog parse(List<UploadItem> items, {String defaultSubject = ''}) {
    final List<UploadItem> catalogs =
        items.where((UploadItem i) => i.name.toLowerCase() == catalogName).toList();
    if (catalogs.isEmpty) {
      throw const ExamSimCatalogException(
          'Nella cartella non c’è il file «esami.txt» con l’elenco delle prove.');
    }
    // Se ce n'è più d'uno vale quello meno profondo.
    catalogs.sort((UploadItem a, UploadItem b) => a.folders.length.compareTo(b.folders.length));
    final UploadItem catalog = catalogs.first;
    final List<String> base = catalog.folders;

    // Mappa «percorso relativo alla cartella del catalogo» → file.
    final Map<String, UploadItem> byPath = <String, UploadItem>{};
    for (final UploadItem item in items) {
      if (item.folders.length < base.length) continue;
      bool inside = true;
      for (int i = 0; i < base.length; i++) {
        if (item.folders[i] != base[i]) {
          inside = false;
          break;
        }
      }
      if (!inside) continue;
      final String rel = <String>[...item.folders.skip(base.length), item.name].join('/');
      byPath[rel.toLowerCase()] = item;
    }

    UploadItem? lookup(String raw, List<String> missing) {
      final String value = raw.trim().replaceAll('\\', '/');
      if (value.isEmpty) return null;
      final List<String> parts = value.split('/').where((String s) => s.isNotEmpty && s != '.').toList();
      final bool unsafe = value.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(value) || parts.contains('..');
      final UploadItem? found = unsafe ? null : byPath[parts.join('/').toLowerCase()];
      if (found == null) missing.add(value);
      return found;
    }

    final String text = utf8.decode(catalog.bytes, allowMalformed: true);
    final List<ExamSimCatalogEntry> entries = <ExamSimCatalogEntry>[];
    String? key;
    Map<String, String> fields = <String, String>{};

    void flush() {
      if (key == null) return;
      final List<String> missing = <String>[];
      final UploadItem? trace = lookup(fields['traccia'] ?? '', missing);
      final UploadItem? solution = lookup(fields['soluzione'] ?? '', missing);
      final List<UploadItem> outputs = <UploadItem>[];
      for (final String image in (fields['immagini'] ?? '').split('|')) {
        final UploadItem? found = lookup(image, missing);
        if (found != null && examSimMimeType(found.name).startsWith('image/')) outputs.add(found);
      }
      final String subject = (fields['materia'] ?? '').trim().isEmpty ? defaultSubject : fields['materia']!.trim();
      entries.add(ExamSimCatalogEntry(
        key: key,
        subject: subject,
        category: ExamSimCategory.fromLabel(fields['categoria'] ?? ''),
        title: (fields['titolo'] ?? '').trim().isEmpty ? key : fields['titolo']!.trim(),
        examDate: DateTime.tryParse((fields['data'] ?? '').trim()),
        sessionLabel: (fields['periodo'] ?? '').trim(),
        durationMinutes: _minutes(fields['durata']),
        topics: ExamSim.splitTopics(fields['temi']),
        notes: (fields['note'] ?? '').trim(),
        trace: trace != null && examSimMimeType(trace.name) == 'application/pdf' ? trace : null,
        solution:
            solution != null && examSimMimeType(solution.name) == 'application/pdf' ? solution : null,
        outputs: outputs,
        missing: missing,
      ));
    }

    for (final String rawLine in const LineSplitter().convert(text)) {
      final String line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[') && line.endsWith(']')) {
        flush();
        key = line.substring(1, line.length - 1).trim();
        fields = <String, String>{};
        continue;
      }
      final int eq = rawLine.indexOf('=');
      if (key != null && eq > 0) {
        fields[rawLine.substring(0, eq).trim().toLowerCase()] =
            rawLine.substring(eq + 1).replaceAll(r'\n', '\n');
      }
    }
    flush();

    if (entries.isEmpty) {
      throw const ExamSimCatalogException('Il file «esami.txt» non contiene prove.');
    }
    final String sourceName = base.isEmpty ? 'cartella' : base.last;
    return ExamSimCatalog(sourceName: sourceName, entries: entries);
  }

  /// «90 min», «90», «1 h 30» → minuti; se manca, 90.
  static int _minutes(String? value) {
    final String v = (value ?? '').toLowerCase();
    final RegExpMatch? hours = RegExp(r'(\d+)\s*h').firstMatch(v);
    final RegExpMatch? mins = RegExp(r'(\d+)\s*(min|m\b|$)').firstMatch(v.replaceAll(RegExp(r'\d+\s*h'), ''));
    int total = 0;
    if (hours != null) total += int.parse(hours.group(1)!) * 60;
    if (mins != null) total += int.parse(mins.group(1)!);
    if (total <= 0) {
      final RegExpMatch? any = RegExp(r'\d+').firstMatch(v);
      total = any == null ? 90 : int.parse(any.group(0)!);
    }
    return total.clamp(1, 600);
  }
}
