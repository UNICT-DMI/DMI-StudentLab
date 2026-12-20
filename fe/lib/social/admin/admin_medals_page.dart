// Admin → Catalogo → Medaglie: il catalogo delle medaglie per argomento e la loro spiegazione.
// Per ogni medaglia: visibilità, argomenti (aggiungi/togli), medaglie richieste (dipendenze), titolo,
// icona e colore; si possono creare ed eliminare medaglie. Server: BE/routes/game_medals.py.
import 'package:flutter/material.dart';

import '../../quiz/game/medal_widgets.dart';
import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'academic_catalog_tools.dart' show catalogErrorText;

class AdminMedalsPage extends StatefulWidget {
  const AdminMedalsPage({super.key});

  @override
  State<AdminMedalsPage> createState() => _AdminMedalsPageState();
}

class _AdminMedalsPageState extends State<AdminMedalsPage> {
  final ApiService _api = ApiService();
  final TextEditingController _search = TextEditingController();
  List<Map<String, dynamic>> _medals = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _free = <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data = await _api.getAdminMedals();
      if (!mounted) return;
      setState(() {
        _medals = _maps(data['medals']);
        _free = _maps(data['topics_without_medal']);
      });
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Medaglie non disponibili.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static List<Map<String, dynamic>> _maps(Object? raw) => (raw as List? ?? const <dynamic>[])
      .whereType<Map>()
      .map((Map m) => Map<String, dynamic>.from(m))
      .toList();

  Future<void> _edit(Map<String, dynamic>? medal) async {
    final bool? changed = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => AdminMedalEditPage(medal: medal, all: _medals),
    ));
    if (changed == true && mounted) _load();
  }

  Future<void> _toggleVisible(Map<String, dynamic> medal, bool visible) async {
    try {
      await _api.saveAdminMedal(medal['code'].toString(), <String, dynamic>{..._payload(medal), 'visible': visible});
      if (mounted) setState(() => medal['visible'] = visible);
    } catch (e) {
      _show(catalogErrorText(e, 'Modifica non salvata.'));
    }
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final String q = _search.text.trim().toLowerCase();
    final List<Map<String, dynamic>> shown = q.isEmpty
        ? _medals
        : _medals
            .where((Map<String, dynamic> m) =>
                '${m['name']} ${m['code']} ${(m['topics'] as List? ?? const <dynamic>[]).map((dynamic t) => t is Map ? '${t['topic']} ${t['subject_name']}' : '').join(' ')}'
                    .toLowerCase()
                    .contains(q))
            .toList();
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        title: const Text('Medaglie'),
        actions: <Widget>[
          IconButton(tooltip: 'Aggiorna', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        backgroundColor: AppColors.socialBlue,
        foregroundColor: AppColors.pureWhite,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuova medaglia'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!, style: TextStyle(color: AppColors.pureWhite)))
                    : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: <Widget>[
                        const _RulesCard(),
                        if (_free.isNotEmpty) _FreeTopicsCard(topics: _free),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          style: TextStyle(color: AppColors.pureWhite),
                          decoration: InputDecoration(
                            hintText: 'Cerca medaglia, argomento o materia',
                            hintStyle: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.42)),
                            prefixIcon: Icon(Icons.search_rounded, color: AppColors.skyBlue),
                            filled: true,
                            fillColor: AppColors.brandNightBlue,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final Map<String, dynamic> m in shown)
                          _MedalRow(medal: m, onTap: () => _edit(m), onVisible: (bool v) => _toggleVisible(m, v)),
                      ]),
          ),
        ),
      ),
    );
  }
}

Map<String, dynamic> _payload(Map<String, dynamic> m) => <String, dynamic>{
      'name': m['name'],
      'icon': m['icon'],
      'color': m['color'],
      'is_title': m['is_title'] == true,
      'visible': m['visible'] != false,
      'sort': m['sort'] ?? 0,
      'note': m['note'],
      'topics': (m['topics'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((Map t) => <String, dynamic>{
                'department': t['department'],
                'course': t['course'],
                'subject': t['subject'],
                'topic': t['topic'],
              })
          .toList(),
      'requires': (m['requires'] as List? ?? const <dynamic>[]).map((dynamic r) => '$r').toList(),
    };

/// Spiegazione delle medaglie (questa pagina fa da documentazione per l'admin).
class _RulesCard extends StatelessWidget {
  const _RulesCard();

  @override
  Widget build(BuildContext context) {
    final TextStyle body = TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.75), fontSize: 13, height: 1.45);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.12)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          Icon(Icons.menu_book_outlined, color: AppColors.skyBlue, size: 19),
          const SizedBox(width: 8),
          Text('Come funzionano',
              style: TextStyle(color: AppColors.pureWhite, fontSize: 14, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 10),
        Text('• Una medaglia raccoglie uno o più argomenti delle domande (anche di materie diverse) e prende il nome che le dai.', style: body),
        Text('• Si ottiene quando lo studente ha risposto giusto almeno una volta a tutte le domande di quegli argomenti, in Quiz, Simulazione o Sfide.', style: body),
        Text('• «Richiede» indica le medaglie da avere prima (es. Puntatori richiede Funzioni e Array e stringhe). Non si possono creare giri.', style: body),
        Text('• Un titolo (moneta con doppio bordino) può non avere argomenti: basta avere tutte le medaglie che richiede.', style: body),
        Text('• Una medaglia nascosta non si vede nel profilo e non si assegna: usala per quelle che aspettano nuove domande.', style: body),
        Text('• Chi ha già ottenuto una medaglia la tiene anche se poi aggiungi domande o cambi gli argomenti. Eliminandola, la perdono tutti.', style: body),
        Text('• Le classi Dottorando e Dottore di ricerca contano le medaglie e i titoli visibili.', style: body),
      ]),
    );
  }
}

class _FreeTopicsCard extends StatelessWidget {
  const _FreeTopicsCard({required this.topics});

  final List<Map<String, dynamic>> topics;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text('Argomenti senza medaglia: ${topics.length}',
            style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
            topics.take(12).map((Map<String, dynamic> t) => '${t['topic']} (${t['subject_name']})').join(' · ') +
                (topics.length > 12 ? ' …' : ''),
            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.75), fontSize: 12.5)),
      ]),
    );
  }
}

class _MedalRow extends StatelessWidget {
  const _MedalRow({required this.medal, required this.onTap, required this.onVisible});

  final Map<String, dynamic> medal;
  final VoidCallback onTap;
  final ValueChanged<bool> onVisible;

  @override
  Widget build(BuildContext context) {
    final bool visible = medal['visible'] != false;
    final List<String> requires = (medal['requires_names'] as List? ?? const <dynamic>[]).map((dynamic r) => '$r').toList();
    final String subjects = (medal['topics'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map t) => '${t['subject_name']}')
        .toSet()
        .join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.eleganceMidnight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.10)),
          ),
          child: Row(children: <Widget>[
            MedalCoin(medal: medal, size: medal['is_title'] == true ? 52 : 46, dimmed: !visible),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text('${medal['name']}${medal['is_title'] == true ? ' · titolo' : ''}',
                    style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
                Text(
                    <String>[
                      if (subjects.isNotEmpty) subjects,
                      '${medal['questions'] ?? 0} domande',
                      '${medal['earned'] ?? 0} studenti',
                    ].join(' · '),
                    style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 12)),
                if (requires.isNotEmpty)
                  Text('Richiede: ${requires.join(', ')}',
                      style: TextStyle(color: AppColors.skyBlue.withValues(alpha: 0.85), fontSize: 12)),
              ]),
            ),
            Tooltip(
              message: visible ? 'Visibile' : 'Nascosta',
              child: Switch(value: visible, onChanged: onVisible),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Crea o modifica una medaglia.
class AdminMedalEditPage extends StatefulWidget {
  const AdminMedalEditPage({super.key, required this.medal, required this.all});

  final Map<String, dynamic>? medal;
  final List<Map<String, dynamic>> all;

  @override
  State<AdminMedalEditPage> createState() => _AdminMedalEditPageState();
}

class _AdminMedalEditPageState extends State<AdminMedalEditPage> {
  final ApiService _api = ApiService();
  late final TextEditingController _name = TextEditingController(text: widget.medal?['name']?.toString() ?? '');
  late final TextEditingController _note = TextEditingController(text: widget.medal?['note']?.toString() ?? '');
  late String _icon = widget.medal?['icon']?.toString() ?? 'workspace_premium';
  late String _color = widget.medal?['color']?.toString() ?? kMedalColors.first;
  late bool _title = widget.medal?['is_title'] == true;
  late bool _visible = widget.medal?['visible'] != false;
  late final List<Map<String, dynamic>> _topics = (widget.medal?['topics'] as List? ?? const <dynamic>[])
      .whereType<Map>()
      .map((Map t) => Map<String, dynamic>.from(t))
      .toList();
  late final Set<String> _requires =
      (widget.medal?['requires'] as List? ?? const <dynamic>[]).map((dynamic r) => '$r').toSet();
  bool _saving = false;

  bool get _isNew => widget.medal == null;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _preview => <String, dynamic>{'icon': _icon, 'color': _color, 'is_title': _title};

  Future<void> _addTopics() async {
    final List<Map<String, dynamic>>? picked = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.eleganceDeepNavy,
      constraints: const BoxConstraints(maxWidth: 760),
      builder: (_) => _TopicPicker(already: _topics),
    );
    if (picked == null || !mounted) return;
    setState(() => _topics.addAll(picked));
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      _show('Dai un nome alla medaglia.');
      return;
    }
    setState(() => _saving = true);
    final Map<String, dynamic> body = <String, dynamic>{
      'name': _name.text.trim(),
      'icon': _icon,
      'color': _color,
      'is_title': _title,
      'visible': _visible,
      'sort': widget.medal?['sort'] ?? widget.all.length,
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      'topics': _topics
          .map((Map<String, dynamic> t) => <String, dynamic>{
                'department': t['department'],
                'course': t['course'],
                'subject': t['subject'],
                'topic': t['topic'],
              })
          .toList(),
      'requires': _requires.toList(),
    };
    try {
      if (_isNew) {
        await _api.createAdminMedal(body);
      } else {
        await _api.saveAdminMedal(widget.medal!['code'].toString(), body);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _show(catalogErrorText(e, 'Medaglia non salvata.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text('Eliminare «${widget.medal?['name']}»?'),
        content: Text('La perdono tutti i ${widget.medal?['earned'] ?? 0} studenti che l\'hanno ottenuta e sparisce dalle dipendenze delle altre medaglie.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('Elimina', style: TextStyle(color: AppColors.redAccent))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.deleteAdminMedal(widget.medal!['code'].toString());
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _show(catalogErrorText(e, 'Medaglia non eliminata.'));
    }
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final String me = widget.medal?['code']?.toString() ?? '';
    final List<Map<String, dynamic>> others =
        widget.all.where((Map<String, dynamic> m) => m['code'] != me).toList();
    final int questions = _topics.fold<int>(0, (int s, Map<String, dynamic> t) => s + ((t['questions'] as num?)?.toInt() ?? 0));
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        title: Text(_isNew ? 'Nuova medaglia' : 'Modifica medaglia'),
        actions: <Widget>[
          if (!_isNew)
            IconButton(tooltip: 'Elimina', onPressed: _delete, icon: Icon(Icons.delete_outline_rounded, color: AppColors.redAccent)),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(padding: const EdgeInsets.all(16), children: <Widget>[
              Center(child: MedalCoin(medal: _preview, size: _title ? 96 : 84)),
              const SizedBox(height: 16),
              _field(_name, 'Nome (es. Puntatori, Software Engineer)'),
              const SizedBox(height: 12),
              SwitchListTile(
                value: _title,
                onChanged: (bool v) => setState(() => _title = v),
                title: Text('Titolo', style: TextStyle(color: AppColors.pureWhite)),
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                value: _visible,
                onChanged: (bool v) => setState(() => _visible = v),
                title: Text('Visibile', style: TextStyle(color: AppColors.pureWhite)),
                contentPadding: EdgeInsets.zero,
              ),
              _label('Icona'),
              Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
                for (final String name in kMedalIcons.keys.where((String k) => k != 'memory_alt'))
                  InkWell(
                    onTap: () => setState(() => _icon = name),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _icon == name ? medalColor(_color).withValues(alpha: 0.25) : AppColors.brandNightBlue,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _icon == name ? medalColor(_color) : Colors.transparent),
                      ),
                      child: Icon(medalIcon(name), color: AppColors.pureWhite, size: 20),
                    ),
                  ),
              ]),
              _label('Colore'),
              Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                for (final String hex in kMedalColors)
                  InkWell(
                    onTap: () => setState(() => _color = hex),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: medalColor(hex),
                        shape: BoxShape.circle,
                        border: Border.all(color: _color.toUpperCase() == hex ? AppColors.pureWhite : Colors.transparent, width: 3),
                      ),
                    ),
                  ),
              ]),
              _label('Argomenti · $questions domande'),
              for (int i = 0; i < _topics.length; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  decoration: BoxDecoration(color: AppColors.eleganceMidnight, borderRadius: BorderRadius.circular(10)),
                  child: Row(children: <Widget>[
                    Expanded(
                      child: Text('${_topics[i]['topic']} · ${_topics[i]['subject_name'] ?? _topics[i]['subject']}',
                          style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.85), fontSize: 13)),
                    ),
                    Text('${_topics[i]['questions'] ?? 0}',
                        style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.5), fontSize: 12)),
                    IconButton(
                      tooltip: 'Togli',
                      onPressed: () => setState(() => _topics.removeAt(i)),
                      icon: Icon(Icons.close_rounded, size: 18, color: AppColors.redAccent),
                    ),
                  ]),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                    onPressed: _addTopics, icon: const Icon(Icons.add_rounded), label: const Text('Aggiungi argomenti')),
              ),
              _label('Richiede'),
              Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
                for (final Map<String, dynamic> m in others)
                  FilterChip(
                    label: Text('${m['name']}'),
                    selected: _requires.contains(m['code']),
                    onSelected: (bool v) => setState(() => v ? _requires.add('${m['code']}') : _requires.remove(m['code'])),
                  ),
              ]),
              _label('Nota (solo admin)'),
              _field(_note, 'Es. arriverà con le domande di Programmazione 2', lines: 2),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_rounded),
                label: const Text('Salva'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text, style: TextStyle(color: AppColors.pureWhite, fontSize: 14, fontWeight: FontWeight.w700)),
      );

  Widget _field(TextEditingController c, String hint, {int lines = 1}) => TextField(
        controller: c,
        maxLines: lines,
        style: TextStyle(color: AppColors.pureWhite),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.42)),
          filled: true,
          fillColor: AppColors.brandNightBlue,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      );
}

/// Scelta degli argomenti: tutti quelli con domande, raggruppati per materia, con le medaglie che li usano già.
class _TopicPicker extends StatefulWidget {
  const _TopicPicker({required this.already});

  final List<Map<String, dynamic>> already;

  @override
  State<_TopicPicker> createState() => _TopicPickerState();
}

class _TopicPickerState extends State<_TopicPicker> {
  List<Map<String, dynamic>>? _topics;
  final Set<int> _picked = <int>{};
  String _q = '';

  @override
  void initState() {
    super.initState();
    ApiService().getAdminMedalTopics().then((List<Map<String, dynamic>> rows) {
      if (mounted) setState(() => _topics = rows);
    }).catchError((Object _) {
      if (mounted) setState(() => _topics = <Map<String, dynamic>>[]);
    });
  }

  String _key(Map<String, dynamic> t) =>
      '${t['department']}|${t['course']}|${t['subject']}|${t['topic']}'.toLowerCase().replaceAll('-', '_');

  @override
  Widget build(BuildContext context) {
    final Set<String> already = widget.already.map(_key).toSet();
    final List<Map<String, dynamic>> rows = (_topics ?? const <Map<String, dynamic>>[])
        .where((Map<String, dynamic> t) => !already.contains(_key(t)))
        .where((Map<String, dynamic> t) =>
            _q.isEmpty || '${t['topic']} ${t['subject_name']}'.toLowerCase().contains(_q.toLowerCase()))
        .toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              onChanged: (String v) => setState(() => _q = v),
              style: TextStyle(color: AppColors.pureWhite),
              decoration: InputDecoration(
                hintText: 'Cerca argomento o materia',
                hintStyle: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.42)),
                prefixIcon: Icon(Icons.search_rounded, color: AppColors.skyBlue),
                filled: true,
                fillColor: AppColors.brandNightBlue,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: _topics == null
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (BuildContext context, int i) {
                      final Map<String, dynamic> t = rows[i];
                      final int id = _topics!.indexOf(t);
                      final List<String> users =
                          (t['medals'] as List? ?? const <dynamic>[]).map((dynamic m) => '$m').toList();
                      return CheckboxListTile(
                        value: _picked.contains(id),
                        onChanged: (bool? v) => setState(() => v == true ? _picked.add(id) : _picked.remove(id)),
                        title: Text('${t['topic']}', style: TextStyle(color: AppColors.pureWhite, fontSize: 14)),
                        subtitle: Text(
                            '${t['subject_name']} · ${t['questions']} domande${users.isEmpty ? '' : ' · in: ${users.join(', ')}'}',
                            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 12)),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: FilledButton(
              onPressed: _picked.isEmpty
                  ? null
                  : () => Navigator.of(context).pop(_picked.map((int i) => _topics![i]).toList()),
              child: Text('Aggiungi ${_picked.length}'),
            ),
          ),
        ]),
      ),
    );
  }
}
