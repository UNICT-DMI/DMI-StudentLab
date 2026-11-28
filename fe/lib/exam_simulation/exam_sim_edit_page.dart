import 'package:flutter/material.dart';

import 'package:fe/material/upload/upload_items.dart';
import 'package:fe/services/auth_session.dart';
import 'package:fe/social/social_models.dart';
import 'package:fe/theme/app_palette.dart';
import 'package:fe/widgets/studentlab_ui/studentlab_ui.dart';

import 'exam_sim_access.dart';
import 'exam_sim_models.dart';
import 'exam_sim_repository.dart';

/// Aggiungi o modifica una prova.
///
/// Flusso:
/// 1. percorso: Ateneo, Dipartimento, Corso, Anno, Materia. I suggerimenti
///    vengono dal tuo profilo e dalle prove già salvate, ma puoi scrivere
///    qualsiasi valore (le prove restano sul dispositivo);
/// 2. dati della prova: tipo, titolo, durata, data, sessione, temi, note;
/// 3. file: traccia PDF (obbligatoria), soluzione PDF e immagini di output
///    (facoltative). I file vengono letti in memoria e salvati nel database
///    solo quando premi «Salva prova».
///
/// Chiude la pagina restituendo l'id della prova salvata.
class ExamSimEditPage extends StatefulWidget {
  final ExamSim? existing;
  final List<ExamSimFile> existingFiles;
  final ExamSimPath? initialPath;

  const ExamSimEditPage({
    super.key,
    this.existing,
    this.existingFiles = const <ExamSimFile>[],
    this.initialPath,
  });

  @override
  State<ExamSimEditPage> createState() => _ExamSimEditPageState();
}

class _ExamSimEditPageState extends State<ExamSimEditPage> {
  final ExamSimRepository _repository = ExamSimRepository();

  final Map<String, TextEditingController> _pathFields = <String, TextEditingController>{};
  final Map<String, FocusNode> _pathFocus = <String, FocusNode>{
    for (final String level in _levels) level: FocusNode(),
  };
  final TextEditingController _title = TextEditingController();
  final TextEditingController _duration = TextEditingController(text: '90');
  final TextEditingController _session = TextEditingController();
  final TextEditingController _topics = TextEditingController();
  final TextEditingController _notes = TextEditingController();

  int? _year;
  DateTime? _examDate;
  ExamSimCategory _category = ExamSimCategory.labSimulation;

  UploadItem? _trace;
  UploadItem? _solution;
  List<UploadItem> _outputs = const <UploadItem>[];
  bool _removeSolution = false;
  bool _removeOutputs = false;

  bool _saving = false;
  String? _message;

  Map<String, List<String>> _suggestions = <String, List<String>>{};

  static const List<String> _levels = <String>['university', 'department', 'course', 'subject'];
  static const Map<String, String> _levelLabels = <String, String>{
    'university': 'Ateneo',
    'department': 'Dipartimento',
    'course': 'Corso',
    'subject': 'Materia',
  };

  bool get _isEdit => widget.existing != null;

  List<ExamSimFile> _existingOf(ExamSimFileRole role) =>
      widget.existingFiles.where((ExamSimFile f) => f.role == role).toList();

  @override
  void initState() {
    super.initState();
    final ExamSim? e = widget.existing;
    final ExamSimPath? path = e?.path ?? widget.initialPath;
    final ExamSimPath? profile = path == null ? _profilePath() : null;
    final ExamSimPath? start = path ?? profile;
    _pathFields['university'] = TextEditingController(text: start?.university ?? '');
    _pathFields['department'] = TextEditingController(text: start?.department ?? '');
    _pathFields['course'] = TextEditingController(text: start?.course ?? '');
    _pathFields['subject'] = TextEditingController(text: start?.subject ?? '');
    _year = start?.year;
    if (e != null) {
      _title.text = e.title;
      _duration.text = '${e.durationMinutes}';
      _session.text = e.sessionLabel;
      _topics.text = e.topics.join(', ');
      _notes.text = e.notes;
      _examDate = e.examDate;
      _category = e.category;
    }
    _loadSuggestions();
  }

  @override
  void dispose() {
    for (final TextEditingController c in _pathFields.values) {
      c.dispose();
    }
    for (final FocusNode n in _pathFocus.values) {
      n.dispose();
    }
    _title.dispose();
    _duration.dispose();
    _session.dispose();
    _topics.dispose();
    _notes.dispose();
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
      university: main.university,
      department: main.department,
      course: main.course,
      year: null,
      subject: '',
    );
  }

  Future<void> _loadSuggestions() async {
    final Map<String, Set<String>> values = <String, Set<String>>{
      for (final String level in _levels) level: <String>{},
    };
    final SocialUser? user = AuthSession.instance.currentUser;
    if (user != null) {
      for (final SocialAcademicPath a in user.academicPaths) {
        values['university']!.add(a.university);
        values['department']!.add(a.department);
        values['course']!.add(a.course);
      }
      for (final SocialSubject s in user.subjects) {
        values['subject']!.add(s.name);
      }
    }
    try {
      for (final ExamSimPath path in await _repository.paths()) {
        values['university']!.add(path.university);
        values['department']!.add(path.department);
        values['course']!.add(path.course);
        values['subject']!.add(path.subject);
      }
    } catch (_) {
      // Senza suggerimenti si scrive a mano.
    }
    if (!mounted) return;
    setState(() {
      _suggestions = values.map((String k, Set<String> v) {
        final List<String> list = v.where((String s) => s.trim().isNotEmpty).toList()
          ..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
        return MapEntry<String, List<String>>(k, list);
      });
    });
  }

  // --- File ----------------------------------------------------------------

  Future<void> _pickPdf(bool solution) async {
    final UploadSelection? picked = await pickUploadFiles(extensions: <String>['pdf']);
    if (picked == null || !mounted) return;
    if (picked.items.isEmpty) {
      setState(() => _message = picked.note ?? 'Il file scelto non è leggibile.');
      return;
    }
    setState(() {
      _message = null;
      if (solution) {
        _solution = picked.items.first;
        _removeSolution = false;
      } else {
        _trace = picked.items.first;
      }
    });
  }

  Future<void> _pickOutputs() async {
    final UploadSelection? picked = await pickUploadFiles(extensions: <String>['png', 'jpg', 'jpeg', 'webp']);
    if (picked == null || !mounted) return;
    setState(() {
      _message = picked.note;
      if (picked.items.isNotEmpty) {
        _outputs = picked.items;
        _removeOutputs = false;
      }
    });
  }

  // --- Salvataggio ---------------------------------------------------------

  Future<void> _save() async {
    final int? duration = int.tryParse(_duration.text.trim());
    final ExamSimDraft draft = ExamSimDraft(
      path: ExamSimPath(
        university: _pathFields['university']!.text.trim(),
        department: _pathFields['department']!.text.trim(),
        course: _pathFields['course']!.text.trim(),
        year: _year,
        subject: _pathFields['subject']!.text.trim(),
      ),
      category: _category,
      title: _title.text.trim(),
      examDate: _examDate,
      sessionLabel: _session.text.trim(),
      durationMinutes: duration ?? 0,
      topics: _topics.text.split(RegExp(r'[,;\n]')).map((String t) => t.trim()).where((String t) => t.isNotEmpty).toList(),
      notes: _notes.text.trim(),
    );
    final List<ExamSimNewFile> files = <ExamSimNewFile>[
      if (_trace != null) ExamSimNewFile(role: ExamSimFileRole.trace, fileName: _trace!.name, bytes: _trace!.bytes),
      if (_solution != null)
        ExamSimNewFile(role: ExamSimFileRole.solution, fileName: _solution!.name, bytes: _solution!.bytes),
      for (final UploadItem o in _outputs) ExamSimNewFile(role: ExamSimFileRole.output, fileName: o.name, bytes: o.bytes),
    ];
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final String id;
      if (_isEdit) {
        id = widget.existing!.id;
        await _repository.update(
          id: id,
          draft: draft,
          replaceFiles: files,
          removeRoles: <ExamSimFileRole>{
            if (_removeSolution) ExamSimFileRole.solution,
            if (_removeOutputs) ExamSimFileRole.output,
          },
        );
      } else {
        id = await _repository.create(draft: draft, newFiles: files, ownerUserId: ExamSimAccess.currentUserId);
      }
      if (!mounted) return;
      Navigator.of(context).pop(id);
    } on ArgumentError catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message = '${error.message}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message = 'Salvataggio non riuscito. Riprova.';
      });
    }
  }

  // --- Interfaccia -------------------------------------------------------

  InputDecoration _decoration(AppPalette p, String label, {String? hint}) {
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: c));
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: p.pureWhite.withValues(alpha: 0.7)),
      hintStyle: TextStyle(color: p.pureWhite.withValues(alpha: 0.4)),
      filled: true,
      fillColor: p.eleganceSoftNight,
      enabledBorder: border(p.pureWhite.withValues(alpha: 0.14)),
      focusedBorder: border(p.skyBlue),
      border: border(p.pureWhite.withValues(alpha: 0.14)),
    );
  }

  Widget _pathField(AppPalette p, String level) {
    final TextEditingController controller = _pathFields[level]!;
    final List<String> options = _suggestions[level] ?? const <String>[];
    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: _pathFocus[level]!,
      optionsBuilder: (TextEditingValue value) {
        final String q = value.text.trim().toLowerCase();
        return options.where((String o) => q.isEmpty || o.toLowerCase().contains(q)).take(8);
      },
      fieldViewBuilder: (BuildContext context, TextEditingController c, FocusNode node, VoidCallback onSubmit) {
        return TextField(
          controller: c,
          focusNode: node,
          style: TextStyle(color: p.pureWhite),
          decoration: _decoration(p, _levelLabels[level]!),
          textInputAction: TextInputAction.next,
        );
      },
      optionsViewBuilder: (BuildContext context, AutocompleteOnSelected<String> onSelected, Iterable<String> list) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: p.eleganceDeepNavy,
            elevation: 6,
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260, maxWidth: 420),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: list
                    .map((String o) => ListTile(
                          title: Text(o, style: TextStyle(color: p.pureWhite)),
                          onTap: () => onSelected(o),
                        ))
                    .toList(),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bool wide = MediaQuery.sizeOf(context).width >= 900;
    final List<Widget> left = <Widget>[_pathSection(p), const SizedBox(height: 16), _examSection(p)];
    final List<Widget> right = <Widget>[_filesSection(p)];
    return Scaffold(
      backgroundColor: p.darkElegance,
      appBar: AppBar(
        backgroundColor: p.eleganceMidnight,
        foregroundColor: p.pureWhite,
        title: Text(_isEdit ? 'Modifica prova' : 'Aggiungi una prova',
            style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: Column(children: <Widget>[
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(wide ? 24 : 14),
              children: <Widget>[
                if (wide)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                    Expanded(child: Column(children: left)),
                    const SizedBox(width: 20),
                    Expanded(child: Column(children: right)),
                  ])
                else ...<Widget>[...left, const SizedBox(height: 16), ...right],
              ],
            ),
          ),
          _footer(p),
        ]),
      ),
    );
  }

  Widget _pathSection(AppPalette p) {
    return SlPanel(
      elevated: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text('Dove va', style: TextStyle(color: p.skyBlue, fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        _pathField(p, 'university'),
        const SizedBox(height: 12),
        _pathField(p, 'department'),
        const SizedBox(height: 12),
        _pathField(p, 'course'),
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
        const SizedBox(height: 12),
        _pathField(p, 'subject'),
      ]),
    );
  }

  Widget _examSection(AppPalette p) {
    return SlPanel(
      elevated: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text('La prova', style: TextStyle(color: p.skyBlue, fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        TextField(
          controller: _title,
          style: TextStyle(color: p.pureWhite),
          decoration: _decoration(p, 'Titolo', hint: 'Es. Simulazione 7 · Prova del 7 febbraio'),
        ),
        const SizedBox(height: 12),
        Text('Tipo', style: SlText.muted(p)),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
          final double w = c.maxWidth >= 460 ? (c.maxWidth - 8) / 2 : c.maxWidth;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ExamSimCategory.values
                .map((ExamSimCategory cat) => SizedBox(
                      width: w,
                      child: SlChoiceTile(
                        title: cat.label,
                        selected: _category == cat,
                        onTap: () => setState(() => _category = cat),
                      ),
                    ))
                .toList(),
          );
        }),
        const SizedBox(height: 12),
        Row(children: <Widget>[
          Expanded(
            child: TextField(
              controller: _duration,
              keyboardType: TextInputType.number,
              style: TextStyle(color: p.pureWhite),
              decoration: _decoration(p, 'Durata (minuti)'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                final DateTime now = DateTime.now();
                final DateTime? picked = await showDatePicker(
                  context: context,
                  initialDate: _examDate ?? now,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(now.year + 2),
                );
                if (picked != null) setState(() => _examDate = picked);
              },
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(_examDate == null ? 'Data (facoltativa)' : examSimShortDate(_examDate!)),
              style: OutlinedButton.styleFrom(
                foregroundColor: p.pureWhite,
                minimumSize: const Size(0, 52),
                side: BorderSide(color: p.pureWhite.withValues(alpha: 0.14)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ]),
        if (_examDate != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => setState(() => _examDate = null), child: const Text('Togli la data')),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _session,
          style: TextStyle(color: p.pureWhite),
          decoration: _decoration(p, 'Sessione (facoltativa)', hint: 'Es. Sessione invernale · A.A. 2022/2023'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _topics,
          style: TextStyle(color: p.pureWhite),
          decoration: _decoration(p, 'Temi (facoltativi)', hint: 'Separati da virgola'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 4,
          style: TextStyle(color: p.pureWhite),
          decoration: _decoration(p, 'Note (facoltative)'),
        ),
      ]),
    );
  }

  Widget _filesSection(AppPalette p) {
    final List<ExamSimFile> oldTrace = _existingOf(ExamSimFileRole.trace);
    final List<ExamSimFile> oldSolution = _existingOf(ExamSimFileRole.solution);
    final List<ExamSimFile> oldOutputs = _existingOf(ExamSimFileRole.output);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
      Text('File', style: TextStyle(color: p.skyBlue, fontSize: 13, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      _FileRow(
        icon: Icons.description_outlined,
        tone: SlTone.info,
        title: 'Traccia · PDF',
        detail: _trace != null
            ? '${_trace!.name} · ${examSimFileSize(_trace!.size)}'
            : (oldTrace.isNotEmpty ? '${oldTrace.first.fileName} · già salvata' : 'Obbligatoria'),
        selected: _trace != null || oldTrace.isNotEmpty,
        actionLabel: _trace != null || oldTrace.isNotEmpty ? 'Cambia' : 'Scegli',
        onAction: () => _pickPdf(false),
      ),
      const SizedBox(height: 10),
      _FileRow(
        icon: Icons.fact_check_outlined,
        tone: SlTone.success,
        title: 'Soluzione proposta · PDF',
        detail: _solution != null
            ? '${_solution!.name} · ${examSimFileSize(_solution!.size)}'
            : (oldSolution.isNotEmpty && !_removeSolution
                ? '${oldSolution.first.fileName} · già salvata'
                : 'Facoltativa'),
        selected: _solution != null || (oldSolution.isNotEmpty && !_removeSolution),
        actionLabel: 'Scegli',
        onAction: () => _pickPdf(true),
        onRemove: _solution != null || (oldSolution.isNotEmpty && !_removeSolution)
            ? () => setState(() {
                  _solution = null;
                  _removeSolution = oldSolution.isNotEmpty;
                })
            : null,
      ),
      const SizedBox(height: 10),
      _FileRow(
        icon: Icons.image_outlined,
        tone: SlTone.neutral,
        title: 'Esempi di output · immagini',
        detail: _outputs.isNotEmpty
            ? (_outputs.length == 1 ? _outputs.first.name : '${_outputs.length} immagini')
            : (oldOutputs.isNotEmpty && !_removeOutputs
                ? '${oldOutputs.length} già salvate'
                : 'Facoltativi · PNG o JPG, anche più di uno'),
        selected: _outputs.isNotEmpty || (oldOutputs.isNotEmpty && !_removeOutputs),
        actionLabel: 'Scegli',
        onAction: _pickOutputs,
        onRemove: _outputs.isNotEmpty || (oldOutputs.isNotEmpty && !_removeOutputs)
            ? () => setState(() {
                  _outputs = const <UploadItem>[];
                  _removeOutputs = oldOutputs.isNotEmpty;
                })
            : null,
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.skyBlue.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Icon(Icons.info_outline_rounded, size: 18, color: p.skyBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'I file restano nel database di questo dispositivo e funzionano senza rete. '
              'Non vengono caricati sul server.',
              style: SlText.body(p),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _footer(AppPalette p) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: p.eleganceMidnight,
        border: Border(top: BorderSide(color: p.pureWhite.withValues(alpha: 0.08))),
      ),
      child: Row(children: <Widget>[
        Expanded(
          child: _message == null
              ? const SizedBox.shrink()
              : Text(_message!, style: TextStyle(color: p.adminCoral, fontSize: 13)),
        ),
        const SizedBox(width: 12),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
          child: const Text('Annulla'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: p.skyBlue,
            foregroundColor: p.darkElegance,
            minimumSize: const Size(0, 44),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _saving
              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.darkElegance))
              : const Text('Salva prova'),
        ),
      ]),
    );
  }
}

class _FileRow extends StatelessWidget {
  final IconData icon;
  final SlTone tone;
  final String title;
  final String detail;
  final bool selected;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback? onRemove;

  const _FileRow({
    required this.icon,
    required this.tone,
    required this.title,
    required this.detail,
    required this.selected,
    required this.actionLabel,
    required this.onAction,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Color c = tone.resolve(p);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: selected ? p.eleganceDeepNavy : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? c.withValues(alpha: 0.35) : p.pureWhite.withValues(alpha: 0.18)),
      ),
      child: Row(children: <Widget>[
        Icon(icon, color: c, size: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(title, style: TextStyle(color: p.pureWhite, fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: SlText.muted(p)),
          ]),
        ),
        if (onRemove != null)
          IconButton(tooltip: 'Togli', onPressed: onRemove, icon: Icon(Icons.close_rounded, color: p.pureWhite)),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
          child: Text(actionLabel),
        ),
      ]),
    );
  }
}
