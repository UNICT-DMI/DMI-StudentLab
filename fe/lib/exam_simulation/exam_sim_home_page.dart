import 'package:flutter/material.dart';

import 'package:fe/services/auth_session.dart';
import 'package:fe/social/social_models.dart';
import 'package:fe/theme/app_palette.dart';
import 'package:fe/widgets/studentlab_ui/studentlab_ui.dart';

import 'exam_sim_access.dart';
import 'exam_sim_detail_page.dart';
import 'exam_sim_edit_page.dart';
import 'exam_sim_import_page.dart';
import 'exam_sim_models.dart';
import 'exam_sim_repository.dart';
import 'exam_sim_widgets.dart';

/// Pagina del modulo: percorso Ateneo → Dipartimento → Corso → Anno → Materia
/// in alto, sotto le prove della materia divise per tipo.
///
/// Flusso:
/// 1. legge dal database locale tutti i percorsi che hanno almeno una prova;
/// 2. sceglie il percorso del profilo, se c'è, altrimenti il primo;
/// 3. a ogni cambio di livello i livelli sotto passano alla prima scelta valida;
/// 4. carica le prove della materia e le raggruppa per tipo.
class ExamSimHomePage extends StatefulWidget {
  const ExamSimHomePage({super.key});

  @override
  State<ExamSimHomePage> createState() => _ExamSimHomePageState();
}

class _ExamSimHomePageState extends State<ExamSimHomePage> {
  final ExamSimRepository _repository = ExamSimRepository();

  List<ExamSimPath> _paths = const <ExamSimPath>[];
  List<ExamSim> _sims = const <ExamSim>[];
  bool _loading = true;
  Object? _error;

  String? _university;
  String? _department;
  String? _course;
  int? _year;
  bool _yearChosen = false;
  String? _subject;

  /// L'ultima materia aperta resta scelta finché l'app è aperta.
  static ExamSimPath? _lastPath;

  @override
  void initState() {
    super.initState();
    _load();
  }

  ExamSimPath? get _selectedPath {
    if (_university == null || _department == null || _course == null || _subject == null || !_yearChosen) {
      return null;
    }
    return ExamSimPath(
      university: _university!,
      department: _department!,
      course: _course!,
      year: _year,
      subject: _subject!,
    );
  }

  Future<void> _load({ExamSimPath? select}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<ExamSimPath> paths = await _repository.paths();
      if (!mounted) return;
      _paths = paths;
      _choose(select ?? _selectedPath ?? _lastPath ?? _profilePath());
      await _loadSims();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadSims() async {
    final ExamSimPath? path = _selectedPath;
    final List<ExamSim> sims = path == null ? const <ExamSim>[] : await _repository.listForPath(path);
    if (!mounted) return;
    _lastPath = path;
    setState(() {
      _sims = sims;
      _loading = false;
    });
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

  // --- Scelte per livello --------------------------------------------------

  List<String> _distinct(Iterable<String> values) {
    final List<String> out = <String>[];
    for (final String v in values) {
      if (!out.contains(v)) out.add(v);
    }
    return out;
  }

  List<String> get _universities => _distinct(_paths.map((ExamSimPath p) => p.university));
  List<String> get _departments =>
      _distinct(_paths.where((ExamSimPath p) => p.university == _university).map((ExamSimPath p) => p.department));
  List<String> get _courses => _distinct(_paths
      .where((ExamSimPath p) => p.university == _university && p.department == _department)
      .map((ExamSimPath p) => p.course));
  List<int?> get _years {
    final List<int?> out = <int?>[];
    for (final ExamSimPath p in _paths) {
      if (p.university == _university && p.department == _department && p.course == _course && !out.contains(p.year)) {
        out.add(p.year);
      }
    }
    return out;
  }

  List<String> get _subjects => _distinct(_paths
      .where((ExamSimPath p) =>
          p.university == _university && p.department == _department && p.course == _course && p.year == _year)
      .map((ExamSimPath p) => p.subject));

  /// Applica una scelta (anche parziale) e completa i livelli mancanti.
  void _choose(ExamSimPath? wanted) {
    String? pick(List<String> options, String? value) =>
        options.isEmpty ? null : (value != null && options.contains(value) ? value : options.first);

    _university = pick(_universities, wanted?.university);
    _department = pick(_departments, wanted?.department);
    _course = pick(_courses, wanted?.course);
    final List<int?> years = _years;
    if (years.isEmpty) {
      _yearChosen = false;
      _year = null;
    } else {
      _yearChosen = true;
      _year = wanted != null && years.contains(wanted.year) ? wanted.year : years.first;
    }
    _subject = pick(_subjects, wanted?.subject);
  }

  Future<void> _changeLevel(int level) async {
    final p = context.palette;
    final List<_Option> options;
    switch (level) {
      case 0:
        options = _universities.map((String v) => _Option(v, v)).toList();
      case 1:
        options = _departments.map((String v) => _Option(v, v)).toList();
      case 2:
        options = _courses.map((String v) => _Option(v, v)).toList();
      case 3:
        options = _years.map((int? v) => _Option(v, v == null ? 'Anno non indicato' : '$v° anno')).toList();
      default:
        options = _subjects.map((String v) => _Option(v, v)).toList();
    }
    const List<String> titles = <String>['Ateneo', 'Dipartimento', 'Corso', 'Anno', 'Materia'];
    final _Option? chosen = await showModalBottomSheet<_Option>(
      context: context,
      backgroundColor: p.eleganceDeepNavy,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7),
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Align(alignment: Alignment.centerLeft, child: Text(titles[level], style: SlText.title(p))),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: options
                      .map((_Option o) => ListTile(
                            title: Text(o.label, style: TextStyle(color: p.pureWhite)),
                            onTap: () => Navigator.pop(sheetContext, o),
                          ))
                      .toList(),
                ),
              ),
            ]),
          ),
        );
      },
    );
    if (chosen == null || !mounted) return;
    setState(() {
      switch (level) {
        case 0:
          _choose(ExamSimPath(university: chosen.value as String, department: '', course: '', year: null, subject: ''));
        case 1:
          _choose(ExamSimPath(
              university: _university!, department: chosen.value as String, course: '', year: null, subject: ''));
        case 2:
          _choose(ExamSimPath(
              university: _university!,
              department: _department!,
              course: chosen.value as String,
              year: null,
              subject: ''));
        case 3:
          _choose(ExamSimPath(
              university: _university!,
              department: _department!,
              course: _course!,
              year: chosen.value as int?,
              subject: ''));
        default:
          _choose(ExamSimPath(
              university: _university!,
              department: _department!,
              course: _course!,
              year: _year,
              subject: chosen.value as String));
      }
      _loading = true;
    });
    await _loadSims();
  }

  // --- Azioni ---------------------------------------------------------------

  Future<void> _add() async {
    final String? id = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => ExamSimEditPage(initialPath: _selectedPath)),
    );
    if (id == null || !mounted) return;
    final ExamSim? created = await _repository.get(id);
    await _load(select: created?.path);
  }

  Future<void> _import() async {
    final ExamSimPath? imported = await Navigator.of(context).push<ExamSimPath>(
      MaterialPageRoute<ExamSimPath>(builder: (_) => ExamSimImportPage(initialPath: _selectedPath)),
    );
    if (imported == null || !mounted) return;
    await _load(select: imported);
  }

  Future<void> _open(ExamSim sim) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => ExamSimDetailPage(simId: sim.id)),
    );
    if (mounted) await _load();
  }

  // --- Interfaccia -------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bool canEdit = ExamSimAccess.canEdit();
    final bool wide = MediaQuery.sizeOf(context).width >= ExamSimBreakpoints.tablet;
    return Scaffold(
      backgroundColor: p.darkElegance,
      appBar: AppBar(
        backgroundColor: p.eleganceMidnight,
        foregroundColor: p.pureWhite,
        titleSpacing: 4,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
          const Text('Simulazione esami', style: TextStyle(fontWeight: FontWeight.w700)),
          if (wide)
            Text('Tracce, soluzioni e cronometro · salvati su questo dispositivo',
                style: SlText.muted(p).copyWith(fontSize: 12)),
        ]),
        actions: <Widget>[
          if (canEdit)
            IconButton(
              tooltip: 'Importa una cartella di prove',
              onPressed: _import,
              icon: const Icon(Icons.drive_folder_upload_outlined),
            ),
          if (canEdit && wide)
            Padding(
              padding: const EdgeInsets.only(right: 12, left: 4),
              child: FilledButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Aggiungi prova'),
                style: FilledButton.styleFrom(
                  backgroundColor: p.skyBlue,
                  foregroundColor: p.darkElegance,
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            )
          else if (canEdit)
            IconButton(tooltip: 'Aggiungi prova', onPressed: _add, icon: const Icon(Icons.add_rounded)),
        ],
      ),
      body: SafeArea(child: _body(p)),
    );
  }

  Widget _body(AppPalette p) {
    if (_loading && _paths.isEmpty) {
      return Center(child: CircularProgressIndicator(color: p.skyBlue));
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: SlErrorCard(
          title: 'Non riesco a leggere le prove',
          message: 'Il database del dispositivo non ha risposto. Riprova.',
          onRetry: _load,
        ),
      );
    }
    if (_paths.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: <Widget>[
        if (!kExamSimulationOpenToAll) ...<Widget>[
          const Align(
            alignment: Alignment.centerLeft,
            child: SlStatusBadge(label: 'In prova · solo il tuo account', tone: SlTone.warning),
          ),
          const SizedBox(height: 12),
        ],
        SlEmptyState(
          icon: Icons.assignment_outlined,
          title: 'Nessuna prova sul dispositivo',
          message: 'Aggiungi una prova con la traccia in PDF, oppure importa una cartella '
              'con il file «esami.txt», come l’Archivio esami.',
          actions: <Widget>[
            if (ExamSimAccess.canEdit()) ...<Widget>[
              SlActionButton(icon: Icons.add_rounded, label: 'Aggiungi prova', primary: true, onPressed: _add),
              SlActionButton(icon: Icons.drive_folder_upload_outlined, label: 'Importa cartella', onPressed: _import),
            ],
          ],
        ),
      ]);
    }

    return RefreshIndicator(
      onRefresh: () => _load(),
      child: LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
        final double padding = constraints.maxWidth >= ExamSimBreakpoints.tablet ? 24 : 14;
        final int columns = ExamSimBreakpoints.gridColumns(constraints.maxWidth - padding * 2);
        const double gap = 12;
        final double cardWidth = (constraints.maxWidth - padding * 2 - gap * (columns - 1)) / columns;
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(padding, 14, padding, 28),
          children: <Widget>[
            _pathBar(p),
            const SizedBox(height: 18),
            if (_subject != null)
              Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 12, runSpacing: 4, children: <Widget>[
                Text(_subject!, style: TextStyle(color: p.pureWhite, fontSize: 21, fontWeight: FontWeight.w700)),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(_sims.length == 1 ? '1 prova' : '${_sims.length} prove', style: SlText.muted(p)),
                ),
                if (!kExamSimulationOpenToAll)
                  const SlStatusBadge(label: 'In prova · solo il tuo account', tone: SlTone.warning),
              ]),
            if (_loading)
              Padding(
                padding: const EdgeInsets.only(top: 32),
                child: Center(child: CircularProgressIndicator(color: p.skyBlue)),
              )
            else
              for (final ExamSimCategory category in ExamSimCategory.values)
                ..._section(p, category, columns, cardWidth, gap),
          ],
        );
      }),
    );
  }

  List<Widget> _section(AppPalette p, ExamSimCategory category, int columns, double cardWidth, double gap) {
    final List<ExamSim> items = _sims.where((ExamSim s) => s.category == category).toList();
    if (items.isEmpty) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: 20),
      Text('${category.label} · ${items.length}',
          style: TextStyle(color: category.tone.resolve(p), fontSize: 14, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Wrap(
        spacing: gap,
        runSpacing: gap,
        children: items
            .map((ExamSim s) => SizedBox(width: cardWidth, child: ExamSimCard(sim: s, onTap: () => _open(s))))
            .toList(),
      ),
    ];
  }

  Widget _pathBar(AppPalette p) {
    final List<_Level> levels = <_Level>[
      _Level('Ateneo', _university ?? '—', _universities.length > 1),
      _Level('Dipartimento', _department ?? '—', _departments.length > 1),
      _Level('Corso', _course ?? '—', _courses.length > 1),
      _Level('Anno', !_yearChosen ? '—' : (_year == null ? 'Non indicato' : '$_year° anno'), _years.length > 1),
      _Level('Materia', _subject ?? '—', _subjects.length > 1),
    ];
    final List<Widget> children = <Widget>[];
    for (int i = 0; i < levels.length; i++) {
      if (i > 0) {
        children.add(Icon(Icons.chevron_right_rounded, size: 18, color: p.pureWhite.withValues(alpha: 0.4)));
      }
      children.add(_PathButton(
        level: levels[i],
        highlighted: i == levels.length - 1,
        onTap: levels[i].canChange ? () => _changeLevel(i) : null,
      ));
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: children),
    );
  }
}

class _Option {
  final Object? value;
  final String label;
  const _Option(this.value, this.label);
}

class _Level {
  final String label;
  final String value;
  final bool canChange;
  const _Level(this.label, this.value, this.canChange);
}

class _PathButton extends StatelessWidget {
  final _Level level;
  final bool highlighted;
  final VoidCallback? onTap;

  const _PathButton({required this.level, required this.highlighted, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: onTap != null,
      label: '${level.label}: ${level.value}${onTap != null ? ', cambia' : ''}',
      excludeSemantics: true,
      child: Material(
        color: highlighted ? p.skyBlue.withValues(alpha: 0.12) : p.eleganceDeepNavy,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: highlighted ? p.skyBlue : p.pureWhite.withValues(alpha: 0.10)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, maxWidth: 260),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                Flexible(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(level.label,
                            style: TextStyle(
                                color: highlighted ? p.skyBlue : p.pureWhite.withValues(alpha: 0.62), fontSize: 11)),
                        Text(level.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.pureWhite, fontSize: 14, fontWeight: FontWeight.w600)),
                      ]),
                ),
                if (onTap != null) ...<Widget>[
                  const SizedBox(width: 4),
                  Icon(Icons.expand_more_rounded, size: 18, color: p.pureWhite.withValues(alpha: 0.6)),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
