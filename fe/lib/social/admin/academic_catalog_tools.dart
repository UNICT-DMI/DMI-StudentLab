// Strumenti dell'admin per i percorsi dichiarati e per i corsi aggiunti al catalogo.
//
// - AdminPathCatalogSection: dentro la scheda di «Verifica percorsi» mostra se il corso è nel
//   catalogo e i pulsanti Associa al catalogo, Correggi dati e Chiedi correzione.
// - showCatalogAssociationDialog: scelta guidata Ateneo → Dipartimento → Corso (esistente o nuovo).
// - CatalogCoursesSetupView: corsi aggiunti al catalogo con i passi facoltativi
//   (avvisi e news, calendario, materie) da completare.
// Lo stile riprende quello della scheda di verifica: pulsanti con raggio 12, badge con raggio 8,
// riquadri con raggio 11 e i colori di AppColors (verde, ambra, rosso).
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../calendar/calendar_home_page.dart';
import '../../services/api_service.dart';
import '../../services/notice_sources_api_service.dart';
import '../../services/user_facing_error.dart';
import '../../theme/nightTheme.dart';
import '../social_models.dart';

const String _newValue = '__nuovo__';

/// Frase per l'utente a partire da un errore; il dettaglio tecnico va solo nei log (console).
///
/// Regola StudentLab: nell'app niente codici HTTP, JSON o nomi di eccezioni. Le frasi del server
/// («detail») sono già scritte per le persone e si mostrano così come sono.
String catalogErrorText(Object error, [String fallback = 'L\'operazione non è riuscita']) {
  debugPrint('[catalogo] ${error.runtimeType}: $error');
  if (error is UserFacingError) return error.message;
  // Errori di ApiService: «messaggio: 409 - {"detail": "..."}».
  final RegExpMatch? httpError = RegExp(r':\s(\d{3})\s-\s(.*)$', dotAll: true).firstMatch(error.toString());
  if (httpError != null) {
    try {
      final dynamic body = jsonDecode(httpError.group(2)!);
      if (body is Map && body['detail'] is String && isReadable((body['detail'] as String).trim())) {
        return (body['detail'] as String).trim();
      }
    } catch (_) {/* corpo non JSON: messaggio generico */}
    return friendlyStatusMessage(int.parse(httpError.group(1)!), fallback);
  }
  // Sul web un errore del server senza risposta leggibile arriva come errore di rete.
  if (kIsWeb && error is http.ClientException) {
    return '$fallback: il servizio non ha risposto. Riprova tra qualche minuto.';
  }
  return friendlyError(error, '$fallback. Controlla la connessione e riprova.');
}

/// Chiude un campo di testo dopo l'animazione di chiusura della finestra (che lo mostra ancora per un attimo).
void disposeAfterDialog(TextEditingController controller) {
  Future<void>.delayed(const Duration(milliseconds: 600), controller.dispose);
}

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

String _key(String? value) => (value ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String _str(dynamic value) => value == null ? '' : '$value';

// ------------------------------------------------------------------ stile comune

ButtonStyle _filledStyle(Color color) => ElevatedButton.styleFrom(
      backgroundColor: color,
      foregroundColor: AppColors.eleganceSoftNight,
      elevation: 0,
      padding: const EdgeInsets.symmetric(vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );

ButtonStyle _outlinedStyle(Color color) => OutlinedButton.styleFrom(
      foregroundColor: color,
      side: BorderSide(color: color.withOpacity(0.40)),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );

/// Badge piccolo, come «Verifica in attesa».
class CatalogBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const CatalogBadge({super.key, required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.20)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 12),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

/// Riquadro di avviso, come quello «L'utente dichiara di essersi laureato…».
class _CatalogNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _CatalogNote({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.04),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: color.withOpacity(0.12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(text, style: TextStyle(color: AppColors.white60, fontSize: 10, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ scheda «Verifica percorsi»

/// Stato del percorso nel catalogo e azioni dell'admin, dentro la scheda di verifica.
class AdminPathCatalogSection extends StatefulWidget {
  final SocialAcademicPath path;
  final VoidCallback? onChanged;

  const AdminPathCatalogSection({super.key, required this.path, this.onChanged});

  @override
  State<AdminPathCatalogSection> createState() => _AdminPathCatalogSectionState();
}

class _AdminPathCatalogSectionState extends State<AdminPathCatalogSection> {
  final ApiService _api = ApiService();
  Map<String, dynamic>? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AdminPathCatalogSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path.id != widget.path.id) _load();
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic> status = await _api.getAcademicPathCatalogStatus(widget.path.id);
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // Se lo stato non arriva la scheda resta com'era: Verifica e Rifiuta funzionano lo stesso.
      if (mounted) setState(() => _status = null);
    }
  }

  Future<void> _run(Future<bool> Function() action, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bool changed = await action();
      if (changed) {
        await _load();
        widget.onChanged?.call();
        if (mounted) _toast(context, done);
      }
    } catch (e) {
      if (mounted) _toast(context, catalogErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _associate() => _run(() async {
        final Map<String, dynamic> options = await _api.getAcademicCatalogOptions();
        if (!mounted) return false;
        return showCatalogAssociationDialog(
          context,
          declared: _status!,
          courses: ((options['courses'] as List?) ?? const <dynamic>[])
              .whereType<Map>()
              .map((Map m) => Map<String, dynamic>.from(m))
              .toList(),
          submit: (Map<String, dynamic> data) => _api.associateAcademicPath(widget.path.id, data),
        );
      }, 'Percorso associato al catalogo.');

  Future<void> _correct() => _run(
      () => showCorrectPathDialog(context, status: _status!,
          submit: (Map<String, dynamic> data) => _api.correctAcademicPath(widget.path.id, data)),
      'Dati del percorso corretti. L\'utente riceve una notifica.');

  Future<void> _askCorrection() => _run(
      () => showCorrectionRequestDialog(context, course: _str(_status!['course']),
          submit: (String note) => _api.requestAcademicPathCorrection(widget.path.id, note)),
      'Richiesta di correzione inviata all\'utente.');

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? status = _status;
    if (status == null) return const SizedBox.shrink();
    final bool inCatalog = status['in_catalog'] == true;
    final Map<String, dynamic>? request =
        status['request'] is Map ? Map<String, dynamic>.from(status['request'] as Map) : null;
    final bool askedCorrection = !inCatalog && request?['status'] == 'rejected';
    final Color amber = AppColors.amber;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (inCatalog)
            CatalogBadge(icon: Icons.check_circle_outline_rounded, label: 'Nel catalogo',
                color: AppColors.greenAccent)
          else if (askedCorrection)
            CatalogBadge(icon: Icons.reply_rounded, label: 'Correzione chiesta all\'utente', color: amber)
          else
            CatalogBadge(icon: Icons.link_off_rounded, label: 'Non nel catalogo', color: amber),
        ]),
        if (!inCatalog) ...[
          const SizedBox(height: 10),
          _CatalogNote(
            icon: Icons.account_tree_outlined,
            color: amber,
            text: askedCorrection
                ? 'Hai chiesto all\'utente di correggere il percorso: ${_str(request?['admin_note'])}'
                : 'Questo corso non è nel catalogo. Puoi verificare il titolo lo stesso: finché il corso '
                    'non è associato, l\'utente non riceve i contenuti del corso.',
          ),
        ],
        const SizedBox(height: 12),
        if (_busy)
          const LinearProgressIndicator()
        else ...[
          if (!inCatalog) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _associate,
                style: _filledStyle(amber),
                icon: const Icon(Icons.add_link_rounded),
                label: const Text('Associa al catalogo'),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _correct,
                style: _outlinedStyle(amber),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Correggi dati'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _askCorrection,
                style: _outlinedStyle(amber),
                icon: const Icon(Icons.reply_rounded),
                label: const Text('Chiedi correzione'),
              ),
            ),
          ]),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------------ associazione guidata

/// Scelta guidata Ateneo → Dipartimento → Corso. Ogni livello: elemento esistente o «Nuovo».
/// [declared] contiene university, department, course, degree_type, request (con suggestions)
/// e proposed_codes. Restituisce true se l'associazione è stata salvata.
Future<bool> showCatalogAssociationDialog(
  BuildContext context, {
  required Map<String, dynamic> declared,
  required List<Map<String, dynamic>> courses,
  required Future<Map<String, dynamic>> Function(Map<String, dynamic> data) submit,
}) async {
  final bool? saved = await showDialog<bool>(
    context: context,
    builder: (_) => _AssociationDialog(declared: declared, courses: courses, submit: submit),
  );
  return saved == true;
}

class _AssociationDialog extends StatefulWidget {
  final Map<String, dynamic> declared;
  final List<Map<String, dynamic>> courses;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> data) submit;

  const _AssociationDialog({required this.declared, required this.courses, required this.submit});

  @override
  State<_AssociationDialog> createState() => _AssociationDialogState();
}

class _AssociationDialogState extends State<_AssociationDialog> {
  String? _university;
  String? _department;
  String? _course;
  final TextEditingController _uniName = TextEditingController();
  final TextEditingController _uniCode = TextEditingController();
  final TextEditingController _depName = TextEditingController();
  final TextEditingController _depCode = TextEditingController();
  final TextEditingController _courseName = TextEditingController();
  final TextEditingController _courseCode = TextEditingController();
  final TextEditingController _degree = TextEditingController();
  bool _saving = false;
  String? _error;

  Map<String, dynamic> get _proposed =>
      widget.declared['proposed_codes'] is Map ? Map<String, dynamic>.from(widget.declared['proposed_codes'] as Map) : {};

  List<Map<String, dynamic>> get _suggestions {
    final dynamic request = widget.declared['request'];
    if (request is! Map) return const [];
    return ((request['suggestions'] as List?) ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map m) => Map<String, dynamic>.from(m))
        .toList();
  }

  // Elenchi unici per livello, presi dai corsi del catalogo.
  Map<String, String> get _universities => {
        for (final Map<String, dynamic> c in widget.courses) _str(c['university_code']): _str(c['university'])
      };

  Map<String, String> _departmentsOf(String? university) => {
        for (final Map<String, dynamic> c in widget.courses)
          if (_str(c['university_code']) == university) _str(c['department_code']): _str(c['department'])
      };

  List<Map<String, dynamic>> _coursesOf(String? university, String? department) => widget.courses
      .where((Map<String, dynamic> c) =>
          _str(c['university_code']) == university && _str(c['department_code']) == department)
      .toList();

  @override
  void initState() {
    super.initState();
    final String uni = _str(widget.declared['university']);
    final String dep = _str(widget.declared['department']);
    final String course = _str(widget.declared['course']);
    _degree.text = _str(widget.declared['degree_type']);
    // Se ateneo, dipartimento o corso esistono con lo stesso nome li propone già scelti.
    _university = _universities.entries
        .firstWhere((MapEntry<String, String> e) => _key(e.value) == _key(uni) || _key(e.key) == _key(uni),
            orElse: () => const MapEntry<String, String>(_newValue, ''))
        .key;
    _uniName.text = uni;
    _uniCode.text = _str(_proposed['university_code']);
    _department = _university == _newValue
        ? _newValue
        : _departmentsOf(_university).entries
            .firstWhere((MapEntry<String, String> e) => _key(e.value) == _key(dep) || _key(e.key) == _key(dep),
                orElse: () => const MapEntry<String, String>(_newValue, ''))
            .key;
    _depName.text = dep;
    _depCode.text = _str(_proposed['department_code']);
    _courseName.text = course;
    _course = _newValue;
    if (_department != _newValue) {
      for (final Map<String, dynamic> c in _coursesOf(_university, _department)) {
        if (_key(_str(c['course'])) == _key(course)) _course = _str(c['course_code']);
      }
    }
  }

  @override
  void dispose() {
    for (final TextEditingController c in [_uniName, _uniCode, _depName, _depCode, _courseName, _courseCode, _degree]) {
      c.dispose();
    }
    super.dispose();
  }

  void _useSuggestion(Map<String, dynamic> s) {
    setState(() {
      _university = _universities.containsKey(_str(s['university_code'])) ? _str(s['university_code']) : _newValue;
      _uniName.text = _str(s['university']);
      _uniCode.text = _str(s['university_code']);
      _department = _university != _newValue && _departmentsOf(_university).containsKey(_str(s['department_code']))
          ? _str(s['department_code'])
          : _newValue;
      _depName.text = _str(s['department']);
      _depCode.text = _str(s['department_code']);
      _course = _department != _newValue ? _str(s['course_code']) : _newValue;
      _courseName.text = _str(s['course']);
      _courseCode.text = _str(s['course_code']);
      if (_str(s['degree_type']).isNotEmpty) _degree.text = _str(s['degree_type']);
    });
  }

  /// Dati finali: per gli elementi esistenti nomi e codici del catalogo, per i nuovi quelli scritti.
  Map<String, dynamic> _data() {
    final bool newUni = _university == _newValue;
    final bool newDep = newUni || _department == _newValue;
    final bool newCourse = newDep || _course == _newValue;
    Map<String, dynamic>? existing;
    if (!newCourse) {
      for (final Map<String, dynamic> c in _coursesOf(_university, _department)) {
        if (_str(c['course_code']) == _course) existing = c;
      }
    }
    return <String, dynamic>{
      'university': newUni ? _uniName.text.trim() : _universities[_university]!,
      'university_code': newUni ? _uniCode.text.trim().toUpperCase() : _university!,
      'department': newDep ? _depName.text.trim() : _departmentsOf(_university)[_department]!,
      'department_code': newDep ? _depCode.text.trim().toUpperCase() : _department!,
      'course': newCourse ? _courseName.text.trim() : _str(existing?['course']),
      'course_code': newCourse ? _courseCode.text.trim().toUpperCase() : _course!,
      'degree_type': newCourse ? _degree.text.trim() : _str(existing?['degree_type']),
    };
  }

  bool get _anyNew => _university == _newValue || _department == _newValue || _course == _newValue;

  Future<void> _save() async {
    final Map<String, dynamic> data = _data();
    const List<String> needed = ['university', 'university_code', 'department', 'department_code', 'course', 'course_code'];
    if (needed.any((String k) => _str(data[k]).isEmpty)) {
      setState(() => _error = 'Compila nome e codice di ateneo, dipartimento e corso.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_str(data['degree_type']).isEmpty) data['degree_type'] = null;
      await widget.submit(data);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = catalogErrorText(e);
        });
      }
    }
  }

  Widget _step(int number, String label, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: AppColors.amber.withOpacity(0.15),
          child: Text('$number', style: TextStyle(color: AppColors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: AppColors.white60, fontSize: 11)),
            const SizedBox(height: 4),
            child,
          ]),
        ),
      ]),
    );
  }

  Widget _picker(String? value, Map<String, String> items, String newLabel, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      value: items.containsKey(value) || value == _newValue ? value : _newValue,
      isExpanded: true,
      decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
      items: [
        for (final MapEntry<String, String> e in items.entries)
          DropdownMenuItem<String>(value: e.key, child: Text('${e.value} (${e.key})', overflow: TextOverflow.ellipsis)),
        DropdownMenuItem<String>(value: _newValue, child: Text('＋ Nuovo: $newLabel', overflow: TextOverflow.ellipsis)),
      ],
      onChanged: _saving ? null : onChanged,
    );
  }

  Widget _pair(TextEditingController name, TextEditingController code, String codeLabel, String codeHint) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        Expanded(
          flex: 3,
          child: TextField(controller: name, onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Nome', isDense: true, border: OutlineInputBorder())),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(controller: code, textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: codeLabel, hintText: codeHint, isDense: true,
                  border: const OutlineInputBorder())),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool newUni = _university == _newValue;
    final bool newDep = newUni || _department == _newValue;
    final bool newCourse = newDep || _course == _newValue;
    final Map<String, dynamic> data = _data();
    final Map<String, String> courseItems = {
      for (final Map<String, dynamic> c in _coursesOf(_university, _department))
        _str(c['course_code']): _str(c['course'])
    };

    return AlertDialog(
      title: const Text('Associa al catalogo'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Dichiarato: ${_str(widget.declared['course'])} · ${_str(widget.declared['department'])} · '
              '${_str(widget.declared['university'])}. Confronta con una fonte ufficiale; per ogni livello '
              'scegli un elemento esistente o creane uno nuovo.',
              style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35),
            ),
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Corrispondenze possibili', style: TextStyle(color: AppColors.white60, fontSize: 11)),
              Wrap(spacing: 6, children: [
                for (final Map<String, dynamic> s in _suggestions)
                  ActionChip(
                    label: Text('${_str(s['course'])} · ${_str(s['department_code'])}'),
                    onPressed: _saving ? null : () => _useSuggestion(s),
                  ),
              ]),
            ],
            const SizedBox(height: 14),
            _step(1, 'Ateneo', Column(children: [
              _picker(_university, _universities, _uniName.text, (String? v) => setState(() {
                    _university = v;
                    _department = _newValue;
                    _course = _newValue;
                  })),
              if (newUni) _pair(_uniName, _uniCode, 'Codice', 'es. UNIPA'),
            ])),
            _step(2, 'Dipartimento', Column(children: [
              if (newUni)
                Text('Nuovo ateneo: anche il dipartimento è nuovo.',
                    style: TextStyle(color: AppColors.white54, fontSize: 11))
              else
                _picker(_department, _departmentsOf(_university), _depName.text, (String? v) => setState(() {
                      _department = v;
                      _course = _newValue;
                    })),
              if (newDep) _pair(_depName, _depCode, 'Codice', 'es. DMI'),
            ])),
            _step(3, 'Corso', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (newDep)
                Text('Nuovo dipartimento: anche il corso è nuovo.',
                    style: TextStyle(color: AppColors.white54, fontSize: 11))
              else
                _picker(_course, courseItems, _courseName.text, (String? v) => setState(() => _course = v)),
              if (newCourse) ...[
                _pair(_courseName, _courseCode, 'Codice o classe', 'es. L-9'),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextField(controller: _degree, onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Tipo (es. Laurea triennale)', isDense: true,
                          border: OutlineInputBorder())),
                ),
              ],
            ])),
            _CatalogNote(
              icon: _anyNew ? Icons.add_circle_outline_rounded : Icons.link_rounded,
              color: AppColors.greenAccent,
              text: '${_anyNew ? 'Verrà aggiunto al catalogo' : 'Verrà associato a'}: '
                  '${_str(data['university_code'])} › ${_str(data['department_code'])} › '
                  '${_str(data['course_code'])} ${_str(data['course'])}. '
                  'Le altre richieste uguali in attesa si sistemano da sole.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: AppColors.redAccent, fontSize: 12)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Annulla')),
        ElevatedButton.icon(
          onPressed: _saving ? null : _save,
          style: _filledStyle(AppColors.amber).copyWith(
              padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 12, horizontal: 16))),
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add_link_rounded),
          label: const Text('Associa'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ correggi dati / chiedi correzione

/// L'admin corregge i dati dichiarati prima di decidere. Restituisce true se salvato.
Future<bool> showCorrectPathDialog(
  BuildContext context, {
  required Map<String, dynamic> status,
  required Future<Map<String, dynamic>> Function(Map<String, dynamic> data) submit,
}) async {
  final Map<String, TextEditingController> fields = {
    'university': TextEditingController(text: _str(status['university'])),
    'department': TextEditingController(text: _str(status['department'])),
    'course': TextEditingController(text: _str(status['course'])),
    'degree_type': TextEditingController(text: _str(status['degree_type'])),
    'start_year': TextEditingController(text: _str(status['start_year'])),
    'graduation_year': TextEditingController(text: _str(status['graduation_year'])),
    'note': TextEditingController(),
  };
  const Map<String, String> labels = {
    'university': 'Ateneo',
    'department': 'Dipartimento',
    'course': 'Corso',
    'degree_type': 'Titolo (es. Laurea triennale)',
    'start_year': 'Anno di inizio',
    'graduation_year': 'Anno di laurea',
    'note': 'Messaggio per l\'utente (facoltativo)',
  };
  final bool? saved = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) {
      bool saving = false;
      String? error;
      return StatefulBuilder(builder: (BuildContext ctx, StateSetter setLocal) {
        Future<void> save() async {
          int? year(String k) => fields[k]!.text.trim().isEmpty ? null : int.tryParse(fields[k]!.text.trim());
          if (['university', 'department', 'course'].any((String k) => fields[k]!.text.trim().length < 2)) {
            setLocal(() => error = 'Ateneo, dipartimento e corso sono obbligatori.');
            return;
          }
          if ((fields['start_year']!.text.trim().isNotEmpty && year('start_year') == null) ||
              (fields['graduation_year']!.text.trim().isNotEmpty && year('graduation_year') == null)) {
            setLocal(() => error = 'Gli anni devono essere numeri, es. 2019.');
            return;
          }
          setLocal(() {
            saving = true;
            error = null;
          });
          try {
            await submit(<String, dynamic>{
              'university': fields['university']!.text.trim(),
              'department': fields['department']!.text.trim(),
              'course': fields['course']!.text.trim(),
              'degree_type': fields['degree_type']!.text.trim().isEmpty ? null : fields['degree_type']!.text.trim(),
              'start_year': year('start_year'),
              'graduation_year': year('graduation_year'),
              'note': fields['note']!.text.trim().isEmpty ? null : fields['note']!.text.trim(),
            });
            if (ctx.mounted) Navigator.of(ctx).pop(true);
          } catch (e) {
            setLocal(() {
              saving = false;
              error = catalogErrorText(e);
            });
          }
        }

        return AlertDialog(
          title: const Text('Correggi dati'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Sistema i dati dichiarati. Il percorso viene confrontato di nuovo con il catalogo e '
                    'l\'utente riceve una notifica con i dati corretti.',
                    style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35)),
                for (final String k in labels.keys)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: TextField(
                      controller: fields[k],
                      enabled: !saving,
                      maxLines: k == 'note' ? 3 : 1,
                      keyboardType: k.endsWith('year') ? TextInputType.number : TextInputType.text,
                      decoration: InputDecoration(labelText: labels[k], isDense: true,
                          border: const OutlineInputBorder()),
                    ),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(error!, style: TextStyle(color: AppColors.redAccent, fontSize: 12)),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
            ElevatedButton.icon(
              onPressed: saving ? null : save,
              style: _filledStyle(AppColors.amber).copyWith(
                  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 12, horizontal: 16))),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Salva'),
            ),
          ],
        );
      });
    },
  );
  for (final TextEditingController c in fields.values) {
    disposeAfterDialog(c);
  }
  return saved == true;
}

/// Chiede all'utente di sistemare il percorso, senza rifiutare il titolo.
Future<bool> showCorrectionRequestDialog(
  BuildContext context, {
  required String course,
  required Future<Map<String, dynamic>> Function(String note) submit,
}) async {
  final TextEditingController note = TextEditingController();
  final bool? sent = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) {
      bool sending = false;
      String? error;
      return StatefulBuilder(builder: (BuildContext ctx, StateSetter setLocal) {
        Future<void> send() async {
          if (note.text.trim().length < 3) {
            setLocal(() => error = 'Scrivi cosa deve correggere l\'utente.');
            return;
          }
          setLocal(() {
            sending = true;
            error = null;
          });
          try {
            await submit(note.text.trim());
            if (ctx.mounted) Navigator.of(ctx).pop(true);
          } catch (e) {
            setLocal(() {
              sending = false;
              error = catalogErrorText(e);
            });
          }
        }

        return AlertDialog(
          title: const Text('Chiedi correzione'),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('L\'utente riceve una notifica su «$course» con il tuo messaggio. Il titolo non viene '
                  'rifiutato: quando corregge il percorso, la richiesta torna in attesa.',
                  style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35)),
              const SizedBox(height: 10),
              TextField(
                controller: note,
                enabled: !sending,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Cosa deve correggere',
                    hintText: 'es. Indica il nome completo del corso e la classe di laurea.',
                    border: OutlineInputBorder()),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error!, style: TextStyle(color: AppColors.redAccent, fontSize: 12)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: sending ? null : () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
            ElevatedButton.icon(
              onPressed: sending ? null : send,
              style: _filledStyle(AppColors.amber).copyWith(
                  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 12, horizontal: 16))),
              icon: const Icon(Icons.send_rounded),
              label: const Text('Invia'),
            ),
          ],
        );
      });
    },
  );
  disposeAfterDialog(note);
  return sent == true;
}

// ------------------------------------------------------------------ corsi aggiunti: passi facoltativi

/// Corsi aggiunti al catalogo con i passi facoltativi: avvisi e news, calendario, materie.
class CatalogCoursesSetupView extends StatefulWidget {
  final ValueChanged<int>? onCount;

  const CatalogCoursesSetupView({super.key, this.onCount});

  @override
  State<CatalogCoursesSetupView> createState() => _CatalogCoursesSetupViewState();
}

class _CatalogCoursesSetupViewState extends State<CatalogCoursesSetupView> {
  final ApiService _api = ApiService();
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;
  bool _showAll = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<Map<String, dynamic>> rows = await _api.getCatalogCoursesSetup(includeDone: _showAll);
      if (!mounted) return;
      setState(() => _courses = rows);
      widget.onCount?.call(rows.where((Map<String, dynamic> c) => c['complete'] != true && c['setup_done_at'] == null).length);
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _safe(Future<void> Function() action, [String? done]) async {
    try {
      await action();
      await _load();
      if (mounted && done != null) _toast(context, done);
    } catch (e) {
      if (mounted) _toast(context, catalogErrorText(e));
    }
  }

  Future<void> _addNews(Map<String, dynamic> c) async {
    final bool? saved = await showDialog<bool>(context: context, builder: (_) => _NewsSourceDialog(course: c));
    if (saved == true) await _safe(() async {}, 'Fonte degli avvisi aggiunta.');
  }

  Future<void> _openCalendar() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CalendarHomePage()));
    await _load();
  }

  Future<void> _openSubjects(Map<String, dynamic> c) async {
    await showDialog<void>(context: context, builder: (_) => _SubjectsDialog(course: c, api: _api));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text('Corsi aggiunti al catalogo. I passi sono facoltativi: puoi farli adesso o più avanti.',
              style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _showAll,
            onChanged: (bool v) {
              setState(() => _showAll = v);
              _load();
            },
            title: Text('Mostra anche i corsi completati', style: TextStyle(color: AppColors.white70, fontSize: 13)),
          ),
          if (_courses.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Center(child: Text('Nessun corso da completare.', style: TextStyle(color: AppColors.white60))),
            ),
          for (final Map<String, dynamic> c in _courses) _courseCard(c),
        ],
      ),
    );
  }

  Widget _courseCard(Map<String, dynamic> c) {
    final Map<String, dynamic> steps = Map<String, dynamic>.from((c['steps'] as Map?) ?? const {});
    Map<String, dynamic> step(String k) => Map<String, dynamic>.from((steps[k] as Map?) ?? const {});
    final bool closed = c['complete'] == true || c['setup_done_at'] != null;
    final String created = _str(c['created_at']).length >= 10 ? _str(c['created_at']).substring(0, 10) : '';
    final Map<String, dynamic> subjects = step('subjects');
    final Map<String, dynamic> byYear = Map<String, dynamic>.from((subjects['by_year'] as Map?) ?? const {});
    final String yearsText = byYear.isEmpty
        ? 'Materie del corso, con l\'anno, per materiali e quiz'
        : byYear.entries.map((MapEntry<String, dynamic> e) => e.key == 'altro' ? '${e.value} senza anno' : '${e.key}° anno: ${e.value}').join(' · ');

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.white12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(_str(c['course']),
                style: TextStyle(color: AppColors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          if (closed)
            CatalogBadge(icon: Icons.check_circle_outline_rounded, label: 'Completato', color: AppColors.greenAccent),
        ]),
        const SizedBox(height: 3),
        Text('${_str(c['course_code'])} · ${_str(c['department'])} · ${_str(c['university'])} · '
            '${c['users'] ?? 0} ${c['users'] == 1 ? 'utente' : 'utenti'}',
            style: TextStyle(color: AppColors.white60, fontSize: 12)),
        const SizedBox(height: 8),
        _StepRow(done: true, title: 'Nel catalogo', subtitle: created.isEmpty ? 'Associato' : 'Associato il $created'),
        _StepRow(
          done: step('news')['done'] == true,
          title: 'Avvisi e news',
          subtitle: step('news')['done'] == true
              ? '${step('news')['count']} fonti degli avvisi'
              : 'Link della pagina avvisi del corso, oppure le news dell\'ateneo',
          action: 'Aggiungi',
          onTap: () => _addNews(c),
        ),
        _StepRow(
          done: step('calendar')['done'] == true,
          title: 'Calendario',
          subtitle: step('calendar')['done'] == true
              ? '${step('calendar')['count']} eventi (lezioni, appelli, sessioni)'
              : 'Lezioni, appelli e sessioni: importa da PDF, CSV, iCal o web',
          action: 'Apri',
          onTap: _openCalendar,
        ),
        _StepRow(
          done: subjects['done'] == true,
          title: 'Materie per anno',
          subtitle: yearsText,
          action: subjects['done'] == true ? 'Modifica' : 'Aggiungi',
          onTap: () => _openSubjects(c),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _safe(
                () async => _api.setCatalogCourseSetupDone(c['id'] as int, done: c['setup_done_at'] == null),
                c['setup_done_at'] == null ? 'Il corso esce da «Da completare».' : 'Il corso torna in «Da completare».'),
            style: _outlinedStyle(c['setup_done_at'] == null ? AppColors.greenAccent : AppColors.amber),
            icon: Icon(c['setup_done_at'] == null ? Icons.done_all_rounded : Icons.undo_rounded),
            label: Text(c['setup_done_at'] == null ? 'Va bene così' : 'Rimetti da completare'),
          ),
        ),
      ]),
    );
  }
}

class _StepRow extends StatelessWidget {
  final bool done;
  final String title;
  final String subtitle;
  final String? action;
  final VoidCallback? onTap;

  const _StepRow({required this.done, required this.title, required this.subtitle, this.action, this.onTap});

  @override
  Widget build(BuildContext context) {
    final Color color = done ? AppColors.greenAccent : AppColors.amber;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withOpacity(0.09),
              shape: BoxShape.circle,
              border: Border.all(color: color.withOpacity(0.25)),
            ),
            child: Icon(done ? Icons.check_rounded : Icons.radio_button_unchecked_rounded, color: color, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: AppColors.white, fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(color: AppColors.white60, fontSize: 11.5, height: 1.3)),
            ]),
          ),
          if (action != null && onTap != null)
            Text('$action ›', style: TextStyle(color: AppColors.amber, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

/// Nuova fonte degli avvisi per il corso (o per tutto l'ateneo), con i dati già compilati.
class _NewsSourceDialog extends StatefulWidget {
  final Map<String, dynamic> course;

  const _NewsSourceDialog({required this.course});

  @override
  State<_NewsSourceDialog> createState() => _NewsSourceDialogState();
}

class _NewsSourceDialogState extends State<_NewsSourceDialog> {
  final NoticeSourcesApiService _api = NoticeSourcesApiService();
  final TextEditingController _url = TextEditingController();
  String _kind = 'corso';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final String url = _url.text.trim();
    if (!url.startsWith('https://') || url.length < 12) {
      setState(() => _error = 'Incolla il link completo della pagina elenco degli avvisi (https://…).');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final Map<String, dynamic> c = widget.course;
    try {
      await _api.create(
        kind: _kind,
        university: _str(c['university']),
        listingUrl: url,
        department: _kind == 'corso' ? _str(c['department_code']) : null,
        departmentName: _kind == 'corso' ? _str(c['department']) : null,
        course: _kind == 'corso' ? _str(c['course_code']) : null,
        courseName: _kind == 'corso' ? _str(c['course']) : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = catalogErrorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> c = widget.course;
    return AlertDialog(
      title: const Text('Avvisi e news'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Incolla il link della pagina elenco degli avvisi: StudentLab legge da lì le news e le mostra a '
              'chi segue il corso. Se il sito ha un formato diverso da quelli di UNICT, controlla dopo qualche '
              'ora in «Fonti degli avvisi» che le news arrivino.',
              style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            ChoiceChip(
              label: Text('Avvisi del corso (${_str(c['course_code'])})'),
              selected: _kind == 'corso',
              onSelected: _saving ? null : (_) => setState(() => _kind = 'corso'),
            ),
            ChoiceChip(
              label: const Text('News di tutto l\'ateneo'),
              selected: _kind == 'ateneo',
              onSelected: _saving ? null : (_) => setState(() => _kind = 'ateneo'),
            ),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: _url,
            enabled: !_saving,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Link della pagina avvisi', hintText: 'https://…',
                border: OutlineInputBorder()),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: TextStyle(color: AppColors.redAccent, fontSize: 12)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Annulla')),
        ElevatedButton.icon(
          onPressed: _saving ? null : _save,
          style: _filledStyle(AppColors.amber).copyWith(
              padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 12, horizontal: 16))),
          icon: const Icon(Icons.rss_feed_rounded),
          label: const Text('Aggiungi'),
        ),
      ],
    );
  }
}

/// Materie del corso divise per anno: aggiungi o togli.
class _SubjectsDialog extends StatefulWidget {
  final Map<String, dynamic> course;
  final ApiService api;

  const _SubjectsDialog({required this.course, required this.api});

  @override
  State<_SubjectsDialog> createState() => _SubjectsDialogState();
}

class _SubjectsDialogState extends State<_SubjectsDialog> {
  final TextEditingController _name = TextEditingController();
  List<Map<String, dynamic>> _subjects = [];
  int? _year = 1;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  int get _courseId => widget.course['id'] as int;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final List<Map<String, dynamic>> rows = await widget.api.getCatalogCourseSubjects(_courseId);
      if (mounted) {
        setState(() {
          _subjects = rows;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = catalogErrorText(e);
        });
      }
    }
  }

  Future<void> _add() async {
    final String name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Scrivi il nome della materia.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.addCatalogCourseSubject(_courseId, name, _year);
      _name.clear();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> s) async {
    try {
      await widget.api.removeCatalogCourseSubject(_courseId, s['id'] as int);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, List<Map<String, dynamic>>> byYear = {};
    for (final Map<String, dynamic> s in _subjects) {
      final String label = s['study_year'] == null ? 'Senza anno' : '${s['study_year']}° anno';
      byYear.putIfAbsent(label, () => []).add(s);
    }
    return AlertDialog(
      title: Text('Materie · ${_str(widget.course['course'])}'),
      content: SizedBox(
        width: 520,
        child: _loading
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Le materie servono a materiali, quiz e calendario del corso. Indica l\'anno in cui si '
                      'frequentano.', style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35)),
                  const SizedBox(height: 12),
                  if (byYear.isEmpty)
                    Text('Ancora nessuna materia.', style: TextStyle(color: AppColors.white54, fontSize: 12)),
                  for (final MapEntry<String, List<Map<String, dynamic>>> group in byYear.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 2),
                      child: Text(group.key.toUpperCase(),
                          style: TextStyle(color: AppColors.white54, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w600)),
                    ),
                    for (final Map<String, dynamic> s in group.value)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(_str(s['name'])),
                        trailing: IconButton(
                          tooltip: 'Togli',
                          icon: Icon(Icons.close_rounded, color: AppColors.redAccent, size: 18),
                          onPressed: _saving ? null : () => _remove(s),
                        ),
                      ),
                  ],
                  const Divider(height: 24),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _name,
                        enabled: !_saving,
                        onSubmitted: (_) => _add(),
                        decoration: const InputDecoration(labelText: 'Nuova materia', isDense: true,
                            border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 110,
                      child: DropdownButtonFormField<int?>(
                        value: _year,
                        isDense: true,
                        decoration: const InputDecoration(labelText: 'Anno', isDense: true, border: OutlineInputBorder()),
                        items: [
                          for (int y = 1; y <= 6; y++) DropdownMenuItem<int?>(value: y, child: Text('$y°')),
                          const DropdownMenuItem<int?>(value: null, child: Text('—')),
                        ],
                        onChanged: _saving ? null : (int? v) => setState(() => _year = v),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _add,
                      style: _filledStyle(AppColors.amber),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Aggiungi materia'),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(_error!, style: TextStyle(color: AppColors.redAccent, fontSize: 12)),
                    ),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Chiudi')),
      ],
    );
  }
}
