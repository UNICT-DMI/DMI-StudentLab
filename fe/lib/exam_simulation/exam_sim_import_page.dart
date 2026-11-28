import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:fe/material/upload/upload_items.dart';
import 'package:fe/services/auth_session.dart';
import 'package:fe/social/social_models.dart';
import 'package:fe/theme/app_palette.dart';
import 'package:fe/widgets/studentlab_ui/studentlab_ui.dart';

import 'exam_sim_access.dart';
import 'exam_sim_import.dart';
import 'exam_sim_models.dart';
import 'exam_sim_repository.dart';

/// Importa una cartella di prove con il catalogo «esami.txt».
///
/// Flusso:
/// 1. scegli la cartella (computer) o trascinala nella pagina (computer e web);
/// 2. l'app legge il catalogo e mostra quante prove ha trovato e quali file mancano;
/// 3. indichi Ateneo, Dipartimento, Corso e Anno (la materia è nel catalogo);
/// 4. «Importa» salva ogni prova nel database del dispositivo. Importando di
///    nuovo la stessa cartella le prove vengono aggiornate, non duplicate.
///
/// Su telefono e tablet Android la cartella non si può aprire: lì si usa
/// «Aggiungi prova» per una prova alla volta.
class ExamSimImportPage extends StatefulWidget {
  final ExamSimPath? initialPath;

  const ExamSimImportPage({super.key, this.initialPath});

  @override
  State<ExamSimImportPage> createState() => _ExamSimImportPageState();
}

class _ExamSimImportPageState extends State<ExamSimImportPage> {
  final ExamSimRepository _repository = ExamSimRepository();
  final TextEditingController _university = TextEditingController();
  final TextEditingController _department = TextEditingController();
  final TextEditingController _course = TextEditingController();
  final TextEditingController _defaultSubject = TextEditingController();
  int? _year;

  ExamSimCatalog? _catalog;
  bool _reading = false;
  bool _dragging = false;
  bool _importing = false;
  int _done = 0;
  String? _message;
  String? _readNote;

  static bool get _canDrop =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    final ExamSimPath? start = widget.initialPath ?? _profilePath();
    _university.text = start?.university ?? '';
    _department.text = start?.department ?? '';
    _course.text = start?.course ?? '';
    _year = start?.year;
  }

  @override
  void dispose() {
    _university.dispose();
    _department.dispose();
    _course.dispose();
    _defaultSubject.dispose();
    super.dispose();
  }

  ExamSimPath? _profilePath() {
    final SocialUser? user = AuthSession.instance.currentUser;
    if (user == null || user.academicPaths.isEmpty) return null;
    final SocialAcademicPath main = user.academicPaths.firstWhere(
      (SocialAcademicPath a) => a.isPrimary,
      orElse: () => user.academicPaths.first,
    );
    return ExamSimPath(
        university: main.university, department: main.department, course: main.course, year: null, subject: '');
  }

  Future<void> _read(Future<UploadSelection?> Function() source) async {
    setState(() {
      _reading = true;
      _message = null;
      _readNote = null;
    });
    try {
      final UploadSelection? selection = await source();
      if (selection == null) {
        if (mounted) setState(() => _reading = false);
        return;
      }
      final ExamSimCatalog catalog = ExamSimImporter.parse(selection.items);
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _readNote = selection.note;
        _reading = false;
      });
    } on ExamSimCatalogException catch (error) {
      if (!mounted) return;
      setState(() {
        _catalog = null;
        _reading = false;
        _message = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _catalog = null;
        _reading = false;
        _message = 'Non riesco a leggere la cartella.';
      });
    }
  }

  Future<void> _import() async {
    final ExamSimCatalog? catalog = _catalog;
    if (catalog == null) return;
    final String university = _university.text.trim();
    final String department = _department.text.trim();
    final String course = _course.text.trim();
    if (university.isEmpty || department.isEmpty || course.isEmpty) {
      setState(() => _message = 'Completa ateneo, dipartimento e corso.');
      return;
    }
    final List<ExamSimCatalogEntry> entries = catalog.importable;
    setState(() {
      _importing = true;
      _done = 0;
      _message = null;
    });
    ExamSimPath? first;
    int failed = 0;
    for (final ExamSimCatalogEntry entry in entries) {
      final ExamSimCatalogEntry fixed = entry.subject.trim().isEmpty && _defaultSubject.text.trim().isNotEmpty
          ? ExamSimCatalogEntry(
              key: entry.key,
              subject: _defaultSubject.text.trim(),
              category: entry.category,
              title: entry.title,
              examDate: entry.examDate,
              sessionLabel: entry.sessionLabel,
              durationMinutes: entry.durationMinutes,
              topics: entry.topics,
              notes: entry.notes,
              trace: entry.trace,
              solution: entry.solution,
              outputs: entry.outputs,
              missing: entry.missing,
            )
          : entry;
      try {
        final ExamSimDraft draft =
            fixed.draft(university: university, department: department, course: course, year: _year);
        await _repository.create(
          draft: draft,
          newFiles: fixed.newFiles,
          ownerUserId: ExamSimAccess.currentUserId,
          source: 'import:${catalog.sourceName}',
          sourceKey: fixed.key,
        );
        first ??= draft.path;
      } catch (_) {
        failed++;
      }
      if (!mounted) return;
      setState(() => _done++);
    }
    if (!mounted) return;
    if (first == null) {
      setState(() {
        _importing = false;
        _message = 'Nessuna prova importata. Controlla che il catalogo abbia la materia e le tracce in PDF.';
      });
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(failed == 0
          ? 'Importate ${entries.length} prove.'
          : 'Importate ${entries.length - failed} prove · $failed non riuscite.'),
    ));
    Navigator.of(context).pop(first);
  }

  // --- Interfaccia -------------------------------------------------------

  InputDecoration _decoration(AppPalette p, String label) {
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: c));
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: p.pureWhite.withValues(alpha: 0.7)),
      filled: true,
      fillColor: p.eleganceSoftNight,
      enabledBorder: border(p.pureWhite.withValues(alpha: 0.14)),
      focusedBorder: border(p.skyBlue),
      border: border(p.pureWhite.withValues(alpha: 0.14)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bool wide = MediaQuery.sizeOf(context).width >= 700;
    return Scaffold(
      backgroundColor: p.darkElegance,
      appBar: AppBar(
        backgroundColor: p.eleganceMidnight,
        foregroundColor: p.pureWhite,
        title: const Text('Importa una cartella di prove', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: EdgeInsets.all(wide ? 24 : 14),
              children: <Widget>[
                _sourceCard(p),
                if (_message != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(_message!, style: TextStyle(color: p.adminCoral, fontSize: 13)),
                ],
                if (_catalog != null) ...<Widget>[
                  const SizedBox(height: 16),
                  _summary(p, _catalog!),
                  const SizedBox(height: 16),
                  _pathForm(p, _catalog!),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: _importing || _catalog!.importable.isEmpty ? null : _import,
                      icon: _importing
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: p.darkElegance))
                          : const Icon(Icons.download_done_rounded, size: 18),
                      label: Text(_importing
                          ? 'Importo $_done di ${_catalog!.importable.length}…'
                          : 'Importa ${_catalog!.importable.length} prove'),
                      style: FilledButton.styleFrom(
                        backgroundColor: p.skyBlue,
                        foregroundColor: p.darkElegance,
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sourceCard(AppPalette p) {
    final Widget content = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _dragging ? p.skyBlue.withValues(alpha: 0.10) : p.eleganceMidnight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _dragging ? p.skyBlue : p.skyBlue.withValues(alpha: 0.24), width: _dragging ? 2 : 1),
      ),
      child: Column(children: <Widget>[
        const SlIconTile(icon: Icons.drive_folder_upload_outlined, size: 56),
        const SizedBox(height: 12),
        Text(
          _canDrop ? 'Trascina qui la cartella delle prove' : 'Importazione da cartella',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.pureWhite, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          canPickFolder || _canDrop
              ? 'Serve il file «esami.txt» con l’elenco delle prove, e i PDF nelle sue sottocartelle '
                  '(come nell’Archivio esami). Massimo 500 file, 50 MB ciascuno.'
              : 'Su questo dispositivo non si può aprire una cartella: usa «Aggiungi prova» '
                  'per una prova alla volta, oppure importa dal computer.',
          textAlign: TextAlign.center,
          style: SlText.muted(p),
        ),
        const SizedBox(height: 14),
        if (_reading)
          CircularProgressIndicator(color: p.skyBlue)
        else if (canPickFolder)
          SlActionButton(
            icon: Icons.folder_open_rounded,
            label: _catalog == null ? 'Scegli la cartella' : 'Scegli un’altra cartella',
            primary: true,
            onPressed: () => _read(() => pickUploadFolder()),
          ),
        if (_readNote != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(_readNote!, style: SlText.muted(p)),
        ],
      ]),
    );
    if (!_canDrop) return content;
    return DropTarget(
      enable: !_reading && !_importing,
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (DropDoneDetails details) {
        setState(() => _dragging = false);
        _read(() async => itemsFromDrop(details.files));
      },
      child: content,
    );
  }

  Widget _summary(AppPalette p, ExamSimCatalog catalog) {
    final int ok = catalog.importable.length;
    final int skipped = catalog.entries.length - ok;
    final Map<ExamSimCategory, int> byCategory = <ExamSimCategory, int>{};
    for (final ExamSimCatalogEntry e in catalog.importable) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + 1;
    }
    return SlPanel(
      elevated: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text('Cartella «${catalog.sourceName}»', style: SlText.title(p)),
        const SizedBox(height: 8),
        SlKeyValue(label: 'Prove da importare', value: '$ok'),
        if (skipped > 0) SlKeyValue(label: 'Senza traccia', value: '$skipped (vengono saltate)'),
        if (catalog.missingFiles > 0) SlKeyValue(label: 'File non trovati', value: '${catalog.missingFiles}'),
        SlKeyValue(label: 'Materie', value: catalog.subjects.where((String s) => s.isNotEmpty).join(', ')),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: byCategory.entries
              .map((MapEntry<ExamSimCategory, int> e) =>
                  SlStatusBadge(label: '${e.key.label} · ${e.value}', tone: e.key.tone, pill: true))
              .toList(),
        ),
      ]),
    );
  }

  Widget _pathForm(AppPalette p, ExamSimCatalog catalog) {
    final bool someWithoutSubject = catalog.entries.any((ExamSimCatalogEntry e) => e.subject.trim().isEmpty);
    return SlPanel(
      elevated: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text('Dove vanno', style: TextStyle(color: p.skyBlue, fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('La materia di ogni prova è nel catalogo. Indica il resto del percorso.', style: SlText.muted(p)),
        const SizedBox(height: 12),
        TextField(controller: _university, style: TextStyle(color: p.pureWhite), decoration: _decoration(p, 'Ateneo')),
        const SizedBox(height: 12),
        TextField(
            controller: _department, style: TextStyle(color: p.pureWhite), decoration: _decoration(p, 'Dipartimento')),
        const SizedBox(height: 12),
        TextField(controller: _course, style: TextStyle(color: p.pureWhite), decoration: _decoration(p, 'Corso')),
        const SizedBox(height: 12),
        DropdownButtonFormField<int?>(
          initialValue: _year,
          dropdownColor: p.eleganceDeepNavy,
          style: TextStyle(color: p.pureWhite, fontSize: 15),
          decoration: _decoration(p, 'Anno'),
          items: <DropdownMenuItem<int?>>[
            const DropdownMenuItem<int?>(value: null, child: Text('Non indicato')),
            for (int y = 1; y <= 6; y++) DropdownMenuItem<int?>(value: y, child: Text('$y° anno')),
          ],
          onChanged: (int? v) => setState(() => _year = v),
        ),
        if (someWithoutSubject) ...<Widget>[
          const SizedBox(height: 12),
          TextField(
            controller: _defaultSubject,
            style: TextStyle(color: p.pureWhite),
            decoration: _decoration(p, 'Materia per le prove che non la indicano'),
          ),
        ],
      ]),
    );
  }
}
