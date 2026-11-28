import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:fe/theme/app_palette.dart';
import 'package:fe/widgets/studentlab_ui/studentlab_ui.dart';

import 'exam_sim_access.dart';
import 'exam_sim_edit_page.dart';
import 'exam_sim_models.dart';
import 'exam_sim_repository.dart';
import 'exam_sim_widgets.dart';

/// Una prova: Traccia · Soluzione · Esempio di output, con il cronometro.
///
/// Flusso del cronometro:
/// 1. «Avvia simulazione» fa partire il tempo (durata della prova);
/// 2. «Pausa» / «Riprendi» lo fermano e lo fanno ripartire;
/// 3. «Ho finito» salva il tempo nel database, scopre la soluzione e la apre;
/// 4. se esci mentre il tempo corre, l'app chiede conferma e salva il tempo
///    come «interrotta».
///
/// La soluzione resta coperta finché non finisci o non la chiedi. Se la apri
/// mentre il tempo corre, quella volta resta segnata «con soluzione vista».
class ExamSimDetailPage extends StatefulWidget {
  final String simId;

  const ExamSimDetailPage({super.key, required this.simId});

  @override
  State<ExamSimDetailPage> createState() => _ExamSimDetailPageState();
}

enum _Tab { trace, solution, output }

class _ExamSimDetailPageState extends State<ExamSimDetailPage> {
  final ExamSimRepository _repository = ExamSimRepository();
  final Map<String, Future<Uint8List>> _bytes = <String, Future<Uint8List>>{};

  ExamSim? _sim;
  List<ExamSimFile> _files = const <ExamSimFile>[];
  List<ExamSimAttempt> _attempts = const <ExamSimAttempt>[];
  bool _loading = true;
  Object? _error;

  _Tab _tab = _Tab.trace;
  int _traceIndex = 0;
  int _solutionIndex = 0;
  bool _solutionRevealed = false;

  // Cronometro
  Timer? _ticker;
  DateTime? _startedAt;
  DateTime? _runningSince;
  int _elapsedBefore = 0;
  bool _solutionSeenDuringRun = false;

  bool get _started => _startedAt != null;
  bool get _running => _runningSince != null;

  int get _elapsed {
    final DateTime? since = _runningSince;
    if (since == null) return _elapsedBefore;
    return _elapsedBefore + DateTime.now().difference(since).inSeconds;
  }

  int get _durationSeconds => (_sim?.durationMinutes ?? 90) * 60;

  List<ExamSimFile> _ofRole(ExamSimFileRole role) =>
      _files.where((ExamSimFile f) => f.role == role).toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ExamSim? sim = await _repository.get(widget.simId);
      final List<ExamSimFile> files = sim == null ? const <ExamSimFile>[] : await _repository.files(sim.id);
      final List<ExamSimAttempt> attempts = sim == null
          ? const <ExamSimAttempt>[]
          : await _repository.attempts(sim.id, ExamSimAccess.currentUserId);
      if (!mounted) return;
      _bytes.clear();
      setState(() {
        _sim = sim;
        _files = files;
        _attempts = attempts;
        _loading = false;
        _traceIndex = 0;
        _solutionIndex = 0;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<Uint8List> _read(ExamSimFile file) => _bytes.putIfAbsent(file.id, () => _repository.readFile(file));

  // --- Cronometro -----------------------------------------------------------

  void _start() {
    setState(() {
      _startedAt = DateTime.now();
      _runningSince = DateTime.now();
      _elapsedBefore = 0;
      _solutionSeenDuringRun = false;
      _solutionRevealed = false;
      _tab = _Tab.trace;
    });
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _pause() {
    setState(() {
      _elapsedBefore = _elapsed;
      _runningSince = null;
    });
  }

  void _resume() {
    setState(() => _runningSince = DateTime.now());
  }

  Future<void> _stop({required bool finished}) async {
    final DateTime? startedAt = _startedAt;
    if (startedAt == null) return;
    final int elapsed = _elapsed;
    _ticker?.cancel();
    _ticker = null;
    final bool seen = _solutionSeenDuringRun;
    setState(() {
      _startedAt = null;
      _runningSince = null;
      _elapsedBefore = 0;
    });
    try {
      await _repository.addAttempt(
        simId: widget.simId,
        userId: ExamSimAccess.currentUserId,
        startedAt: startedAt,
        endedAt: DateTime.now(),
        elapsedSeconds: elapsed,
        durationSeconds: _durationSeconds,
        finished: finished,
        solutionSeen: seen,
      );
      final List<ExamSimAttempt> attempts =
          await _repository.attempts(widget.simId, ExamSimAccess.currentUserId);
      if (!mounted) return;
      setState(() => _attempts = attempts);
    } catch (_) {
      if (mounted) _snack('Non sono riuscito a salvare il tempo.');
    }
    if (!finished || !mounted) return;
    final int margin = _durationSeconds - elapsed;
    setState(() {
      _solutionRevealed = true;
      if (_ofRole(ExamSimFileRole.solution).isNotEmpty) _tab = _Tab.solution;
    });
    _snack(margin >= 0
        ? 'Finita in ${examSimMinutesLabel(elapsed)} · ${examSimMinutesLabel(margin)} di margine'
        : 'Finita in ${examSimMinutesLabel(elapsed)} · oltre il tempo di ${examSimMinutesLabel(-margin)}');
  }

  Future<bool> _confirmLeave() async {
    if (!_started) return true;
    final p = context.palette;
    final bool? leave = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: p.eleganceDeepNavy,
        title: Text('Interrompere la simulazione?', style: TextStyle(color: p.pureWhite)),
        content: Text(
          'Il tempo (${examSimClock(_elapsed)}) viene salvato come «interrotta».',
          style: SlText.body(p),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Continua')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Interrompi')),
        ],
      ),
    );
    if (leave != true) return false;
    await _stop(finished: false);
    return true;
  }

  // --- Soluzione ------------------------------------------------------------

  Future<void> _revealSolution() async {
    if (_started) {
      final p = context.palette;
      final bool? ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          backgroundColor: p.eleganceDeepNavy,
          title: Text('Vedere la soluzione adesso?', style: TextStyle(color: p.pureWhite)),
          content: Text(
            'Il cronometro continua, ma questa volta resterà segnata «con soluzione vista».',
            style: SlText.body(p),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annulla')),
            TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Mostra')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      _solutionSeenDuringRun = true;
    }
    setState(() => _solutionRevealed = true);
  }

  // --- Modifica e cancellazione -------------------------------------------

  Future<void> _edit() async {
    final ExamSim? sim = _sim;
    if (sim == null) return;
    final String? id = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => ExamSimEditPage(existing: sim, existingFiles: _files)),
    );
    if (id != null && mounted) await _load();
  }

  Future<void> _delete() async {
    final ExamSim? sim = _sim;
    if (sim == null) return;
    final p = context.palette;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: p.eleganceDeepNavy,
        title: Text('Eliminare «${sim.title}»?', style: TextStyle(color: p.pureWhite)),
        content: Text(
          'Traccia, soluzione, immagini e tempi di questa prova vengono tolti dal dispositivo. '
          'Non si può annullare.',
          style: SlText.body(p),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annulla')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Elimina', style: TextStyle(color: p.adminCoral)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _ticker?.cancel();
    _startedAt = null;
    _runningSince = null;
    await _repository.delete(sim.id);
    if (mounted) Navigator.of(context).pop();
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // --- Interfaccia -------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ExamSim? sim = _sim;
    final double width = MediaQuery.sizeOf(context).width;
    final bool wide = width >= ExamSimBreakpoints.desktop;
    return PopScope(
      canPop: !_started,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop) return;
        final NavigatorState navigator = Navigator.of(context);
        if (await _confirmLeave() && mounted) navigator.pop();
      },
      child: Scaffold(
        backgroundColor: p.darkElegance,
        appBar: AppBar(
          backgroundColor: p.eleganceMidnight,
          foregroundColor: p.pureWhite,
          titleSpacing: 4,
          title: sim == null
              ? const Text('Prova')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
                  Text(sim.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                    <String>[sim.path.subject, sim.path.course, if (width >= ExamSimBreakpoints.tablet) sim.path.yearLabel]
                        .join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SlText.muted(p).copyWith(fontSize: 12),
                  ),
                ]),
          actions: <Widget>[
            if (sim != null && !wide)
              IconButton(
                tooltip: 'Dettagli e tempi',
                onPressed: () => _showDetailsSheet(p),
                icon: const Icon(Icons.info_outline_rounded),
              ),
            if (sim != null && ExamSimAccess.canEdit())
              PopupMenuButton<String>(
                tooltip: 'Altre azioni',
                color: p.eleganceDeepNavy,
                onSelected: (String value) => value == 'edit' ? _edit() : _delete(),
                itemBuilder: (_) => <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(value: 'edit', child: Text('Modifica', style: TextStyle(color: p.pureWhite))),
                  PopupMenuItem<String>(value: 'delete', child: Text('Elimina', style: TextStyle(color: p.adminCoral))),
                ],
              ),
          ],
        ),
        body: SafeArea(child: _body(p, wide)),
      ),
    );
  }

  Widget _body(AppPalette p, bool wide) {
    if (_loading) return Center(child: CircularProgressIndicator(color: p.skyBlue));
    if (_error != null || _sim == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: SlErrorCard(
          title: _sim == null && _error == null ? 'Prova non trovata' : 'Non riesco ad aprire la prova',
          message: _sim == null && _error == null
              ? 'Forse è stata eliminata.'
              : 'Il database del dispositivo non ha risposto. Riprova.',
          onRetry: _load,
        ),
      );
    }
    final Widget main = Column(children: <Widget>[
      _tabs(p),
      if (!wide) _compactTimer(p),
      Expanded(child: _content(p)),
    ]);
    if (!wide) return main;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
      Expanded(child: main),
      Container(
        width: 330,
        decoration: BoxDecoration(
          color: p.eleganceMidnight,
          border: Border(left: BorderSide(color: p.pureWhite.withValues(alpha: 0.08))),
        ),
        child: ListView(padding: const EdgeInsets.all(16), children: <Widget>[
          _timerPanel(p),
          const SizedBox(height: 14),
          _detailsPanel(p),
          const SizedBox(height: 14),
          _attemptsPanel(p),
        ]),
      ),
    ]);
  }

  // Schede in alto: Traccia · Soluzione · Esempio di output
  Widget _tabs(AppPalette p) {
    final bool hasOutput = _ofRole(ExamSimFileRole.output).isNotEmpty;
    final List<(_Tab, String, IconData)> tabs = <(_Tab, String, IconData)>[
      (_Tab.trace, 'Traccia', Icons.description_outlined),
      (_Tab.solution, 'Soluzione', _solutionRevealed ? Icons.visibility_outlined : Icons.lock_outline_rounded),
      if (hasOutput) (_Tab.output, 'Esempio di output', Icons.image_outlined),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: p.eleganceSoftNight,
        border: Border(bottom: BorderSide(color: p.pureWhite.withValues(alpha: 0.06))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: p.darkElegance, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: tabs.map(((_Tab, String, IconData) t) {
              final bool selected = _tab == t.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Semantics(
                  selected: selected,
                  button: true,
                  child: Material(
                    color: selected ? p.brandNightBlue : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => setState(() => _tab = t.$1),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                            Icon(t.$3,
                                size: 16,
                                color: selected
                                    ? (t.$1 == _Tab.solution ? p.adminGreen : p.skyBlue)
                                    : p.pureWhite.withValues(alpha: 0.7)),
                            const SizedBox(width: 8),
                            Text(t.$2,
                                style: TextStyle(
                                    color: selected ? p.pureWhite : p.pureWhite.withValues(alpha: 0.72),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _content(AppPalette p) {
    switch (_tab) {
      case _Tab.trace:
        {
          final List<ExamSimFile> traces = _ofRole(ExamSimFileRole.trace);
          if (traces.isEmpty) return _missing(p, 'Questa prova non ha la traccia.');
          final int i = _traceIndex.clamp(0, traces.length - 1);
          return _pdfWithPicker(p, traces, i, (int v) => setState(() => _traceIndex = v));
        }
      case _Tab.solution:
        {
          final List<ExamSimFile> solutions = _ofRole(ExamSimFileRole.solution);
          if (solutions.isEmpty) return _missing(p, 'Per questa prova non c’è una soluzione proposta.');
          if (!_solutionRevealed) return _covered(p);
          final int i = _solutionIndex.clamp(0, solutions.length - 1);
          return _pdfWithPicker(p, solutions, i, (int v) => setState(() => _solutionIndex = v));
        }
      case _Tab.output:
        return _outputs(p);
    }
  }

  Widget _pdfWithPicker(AppPalette p, List<ExamSimFile> files, int index, ValueChanged<int> onPick) {
    final ExamSimFile file = files[index];
    return Column(children: <Widget>[
      Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        color: p.eleganceSoftNight,
        child: Row(children: <Widget>[
          Expanded(
            child: Text(file.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.pureWhite, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          if (files.length > 1)
            for (int k = 0; k < files.length; k++)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ChoiceChip(
                  label: Text('${k + 1}'),
                  selected: k == index,
                  onSelected: (_) => onPick(k),
                ),
              )
          else
            Text(examSimFileSize(file.size), style: SlText.muted(p)),
        ]),
      ),
      Expanded(
        child: Container(
          color: p.eleganceSoftNight,
          child: FutureBuilder<Uint8List>(
            key: ValueKey<String>(file.id),
            future: _read(file),
            builder: (BuildContext context, AsyncSnapshot<Uint8List> snap) {
              if (snap.hasError) return _missing(p, 'Non riesco a leggere «${file.fileName}».');
              if (!snap.hasData) return Center(child: CircularProgressIndicator(color: p.skyBlue));
              // Zoom: pizzico sul telefono e sul tablet, Ctrl + rotella sul computer.
              return PdfViewer.data(snap.data!, sourceName: '${file.id}-${file.fileName}');
            },
          ),
        ),
      ),
    ]);
  }

  Widget _covered(AppPalette p) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SlPanel(
            accent: SlTone.warning,
            borderAlpha: 0.35,
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              const SlIconTile(icon: Icons.lock_outline_rounded, tone: SlTone.warning, size: 52),
              const SizedBox(height: 12),
              Text('La soluzione è coperta',
                  style: TextStyle(color: p.adminAmber, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                _started
                    ? 'Si apre da sola con «Ho finito». Se la apri adesso, questa volta resta segnata «con soluzione vista».'
                    : 'Prova prima a svolgere la traccia con il cronometro, poi confronta il tuo lavoro con la soluzione proposta.',
                textAlign: TextAlign.center,
                style: SlText.body(p),
              ),
              const SizedBox(height: 16),
              SlActionButton(icon: Icons.visibility_outlined, label: 'Mostra la soluzione', onPressed: _revealSolution),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _outputs(AppPalette p) {
    final List<ExamSimFile> images = _ofRole(ExamSimFileRole.output);
    if (images.isEmpty) return _missing(p, 'Nessun esempio di output.');
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: images.length,
      separatorBuilder: (BuildContext context, int index) => const SizedBox(height: 16),
      itemBuilder: (BuildContext context, int index) {
        final ExamSimFile file = images[index];
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text('Esempio ${index + 1} di ${images.length} · cosa deve comparire nella finestra dello sketch',
              style: SlText.muted(p)),
          const SizedBox(height: 8),
          FutureBuilder<Uint8List>(
            future: _read(file),
            builder: (BuildContext context, AsyncSnapshot<Uint8List> snap) {
              if (snap.hasError) return _missing(p, 'Non riesco a leggere «${file.fileName}».');
              if (!snap.hasData) {
                return SizedBox(height: 160, child: Center(child: CircularProgressIndicator(color: p.skyBlue)));
              }
              return Semantics(
                label: 'Esempio di output ${index + 1}',
                image: true,
                child: InkWell(
                  onTap: () => _zoomImage(p, snap.data!),
                  borderRadius: BorderRadius.circular(10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Image.memory(snap.data!, fit: BoxFit.contain),
                    ),
                  ),
                ),
              );
            },
          ),
        ]);
      },
    );
  }

  void _zoomImage(AppPalette p, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => Dialog.fullscreen(
        backgroundColor: p.eleganceShadow,
        child: Stack(children: <Widget>[
          Positioned.fill(child: InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(bytes)))),
          Positioned(
            top: 8,
            right: 8,
            child: SafeArea(
              child: IconButton(
                tooltip: 'Chiudi',
                onPressed: () => Navigator.pop(dialogContext),
                icon: Icon(Icons.close_rounded, color: p.pureWhite),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _missing(AppPalette p, String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center, style: SlText.muted(p)),
        ),
      );

  // --- Cronometro: pannello (computer) e barra (telefono/tablet) -----------

  Widget _timerButtons(AppPalette p, {bool expand = false}) {
    final ButtonStyle primary = FilledButton.styleFrom(
      backgroundColor: p.skyBlue,
      foregroundColor: p.darkElegance,
      minimumSize: const Size(0, 44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
    final ButtonStyle secondary = OutlinedButton.styleFrom(
      foregroundColor: p.pureWhite,
      minimumSize: const Size(0, 44),
      side: BorderSide(color: p.pureWhite.withValues(alpha: 0.16)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
    if (!_started) {
      final Widget start = FilledButton.icon(
        onPressed: _start,
        style: primary,
        icon: const Icon(Icons.timer_outlined, size: 18),
        label: const Text('Avvia simulazione'),
      );
      return expand ? SizedBox(width: double.infinity, child: start) : start;
    }
    final List<Widget> buttons = <Widget>[
      OutlinedButton(
        onPressed: _running ? _pause : _resume,
        style: secondary,
        child: Text(_running ? 'Pausa' : 'Riprendi'),
      ),
      FilledButton(onPressed: () => _stop(finished: true), style: primary, child: const Text('Ho finito')),
    ];
    if (!expand) {
      return Row(mainAxisSize: MainAxisSize.min, children: <Widget>[buttons[0], const SizedBox(width: 8), buttons[1]]);
    }
    return Row(children: <Widget>[
      Expanded(child: buttons[0]),
      const SizedBox(width: 8),
      Expanded(child: buttons[1]),
    ]);
  }

  Widget _timerPanel(AppPalette p) {
    final int elapsed = _elapsed;
    final int remaining = _durationSeconds - elapsed;
    final Color tone = _started ? ExamSimTimerRing.colorFor(p, elapsed, _durationSeconds) : p.skyBlue;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.eleganceDeepNavy,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tone.withValues(alpha: 0.28)),
      ),
      child: Column(children: <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            !_started ? 'Cronometro' : (_running ? 'Simulazione in corso' : 'In pausa'),
            style: TextStyle(color: tone, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        ExamSimTimerRing(elapsedSeconds: elapsed, durationSeconds: _durationSeconds),
        const SizedBox(height: 10),
        Text(
          !_started
              ? 'Durata della prova: ${_sim!.durationMinutes} min'
              : (remaining >= 0
                  ? 'Restano ${examSimMinutesLabel(remaining)}'
                  : 'Oltre il tempo di ${examSimMinutesLabel(-remaining)}'),
          style: SlText.body(p),
        ),
        const SizedBox(height: 12),
        _timerButtons(p, expand: true),
      ]),
    );
  }

  Widget _compactTimer(AppPalette p) {
    final int elapsed = _elapsed;
    final Color tone = _started ? ExamSimTimerRing.colorFor(p, elapsed, _durationSeconds) : p.skyBlue;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      decoration: BoxDecoration(
        color: p.eleganceMidnight,
        border: Border(bottom: BorderSide(color: p.pureWhite.withValues(alpha: 0.06))),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 8,
        spacing: 12,
        children: <Widget>[
          Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Icon(Icons.timer_outlined, size: 20, color: tone),
            const SizedBox(width: 8),
            Text(
              _started ? examSimClock(elapsed) : '${_sim!.durationMinutes} min',
              style: SlText.mono(p, size: 18, color: p.pureWhite, weight: FontWeight.w700),
            ),
            if (_started)
              Text(' / ${examSimClock(_durationSeconds)}', style: SlText.muted(p)),
          ]),
          _timerButtons(p),
        ],
      ),
    );
  }

  // --- Dettagli e tempi ---------------------------------------------------

  Widget _detailsPanel(AppPalette p) {
    final ExamSim sim = _sim!;
    final int outputs = _ofRole(ExamSimFileRole.output).length;
    return SlPanel(
      elevated: true,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        SlKeyValue(label: 'Tipo', value: sim.category.label),
        SlKeyValue(label: 'Durata', value: '${sim.durationMinutes} min'),
        if (sim.examDate != null) SlKeyValue(label: 'Data', value: examSimLongDate(sim.examDate!)),
        if (sim.sessionLabel.isNotEmpty) SlKeyValue(label: 'Sessione', value: sim.sessionLabel),
        SlKeyValue(label: 'Percorso', value: '${sim.path.university} · ${sim.path.department}'),
        SlKeyValue(label: 'Corso', value: '${sim.path.course} · ${sim.path.yearLabel}'),
        SlKeyValue(
          label: 'File',
          value: <String>[
            if (sim.hasTrace) 'Traccia',
            if (sim.hasSolution) 'Soluzione',
            if (outputs > 0) outputs == 1 ? '1 output' : '$outputs output',
          ].join(' · '),
        ),
        if (sim.topics.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: sim.topics.map((String t) => ExamSimChip(t)).toList()),
        ],
        if (sim.notes.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text(sim.notes, style: SlText.muted(p)),
        ],
      ]),
    );
  }

  Widget _attemptsPanel(AppPalette p) {
    return SlPanel(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text('I tuoi tempi', style: TextStyle(color: p.pureWhite, fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (_attempts.isEmpty)
          Text('Ancora nessuna simulazione per questa prova.', style: SlText.muted(p))
        else
          for (final ExamSimAttempt a in _attempts.take(8))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: <Widget>[
                Expanded(child: Text(examSimShortDate(a.startedAt.toLocal()), style: SlText.muted(p))),
                Text(
                  examSimClock(a.elapsedSeconds),
                  style: SlText.mono(p,
                      size: 13,
                      weight: FontWeight.w700,
                      color: !a.finished
                          ? p.pureWhite.withValues(alpha: 0.6)
                          : (a.inTime ? p.adminGreen : p.adminAmber)),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 92,
                  child: Text(
                    !a.finished ? 'interrotta' : (a.solutionSeen ? 'sol. vista' : (a.inTime ? 'in tempo' : 'oltre')),
                    textAlign: TextAlign.right,
                    style: SlText.muted(p).copyWith(fontSize: 11),
                  ),
                ),
              ]),
            ),
      ]),
    );
  }

  void _showDetailsSheet(AppPalette p) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.eleganceMidnight,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (BuildContext sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: <Widget>[
            _detailsPanel(p),
            const SizedBox(height: 14),
            _attemptsPanel(p),
          ]),
        ),
      ),
    );
  }
}
