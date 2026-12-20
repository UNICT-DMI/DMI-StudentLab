// Admin → Sicurezza → Visibilità nella community: chi compare agli altri utenti
// (Colleghi, ricerca persone, profilo). Regole per ruolo, persone nascoste con il motivo ed eccezioni.
// Server: BE/routes/admin_community_visibility.py e BE/services/community_visibility.py.
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'academic_catalog_tools.dart' show catalogErrorText, disposeAfterDialog;

const Map<String, String> _roleNames = <String, String>{
  'student': 'Studente',
  'teacher': 'Docente',
  'creator': 'Creator',
  'admin': 'Admin',
};

Color _roleColor(String role) {
  switch (role) {
    case 'creator':
      return AppColors.amber;
    case 'admin':
      return AppColors.redAccent;
    case 'teacher':
      return AppColors.teacherIndigo;
    default:
      return AppColors.blueAccent;
  }
}

String _shortDate(String? iso) {
  final DateTime? date = DateTime.tryParse(iso ?? '')?.toLocal();
  if (date == null) return '';
  const List<String> months = <String>['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];
  return '${date.day} ${months[date.month - 1]}';
}

/// Riga dell'elenco: perché la persona è visibile o nascosta.
String visibilityWhy(Map<String, dynamic> person) {
  final String why = '${person['why'] ?? ''}'.trim();
  if (person['kind'] != 'manual') return why;
  final String by = '${person['changed_by'] ?? ''}'.trim();
  final String when = _shortDate(person['changed_at'] as String?);
  return [
    if (why.isNotEmpty) '«$why»',
    if (by.isNotEmpty) 'da $by',
    if (when.isNotEmpty) when,
  ].join(' · ');
}

/// Stato breve: «Nascosto · regola», «Nascosto a mano», «Sempre visibile»…
(String, Color) visibilityBadge(Map<String, dynamic> person) {
  final bool visible = person['visible'] == true;
  final String kind = '${person['kind'] ?? ''}';
  if (person['mode'] == 'visible' && visible) return ('Sempre visibile', AppColors.green);
  if (person['mode'] == 'hidden' && kind == 'manual') return ('Nascosto a mano', AppColors.redAccent);
  if (visible) return ('Visibile', AppColors.green);
  return (kind == 'account' ? 'Nascosto · account' : 'Nascosto · regola', AppColors.white54);
}

/// Finestra «Cambia»: Automatica / Sempre visibile / Sempre nascosto, con il motivo. true se salvato.
Future<bool> showCommunityVisibilityDialog(BuildContext context, Map<String, dynamic> person) async {
  final ApiService api = ApiService();
  final String name = '${person['name'] ?? 'Utente'}';
  final TextEditingController note = TextEditingController(
      text: person['mode'] != 'auto' ? '${person['why'] ?? ''}' : '');
  String mode = '${person['mode'] ?? 'auto'}';
  String? error;
  bool saving = false;
  final bool? saved = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setLocal) {
        Widget option(String value, String title, String subtitle) => ListTile(
              onTap: saving ? null : () => setLocal(() => mode = value),
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                mode == value ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                color: mode == value ? AppColors.amber : AppColors.white54,
              ),
              title: Text(title),
              subtitle: Text(subtitle, style: TextStyle(color: AppColors.white54, fontSize: 11.5)),
            );
        final String role = _roleNames['${person['role']}'] ?? '${person['role'] ?? ''}';
        final String course = '${person['course'] ?? ''}'.trim();
        return AlertDialog(
          title: Text('Visibilità di $name'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  [role, if (course.isNotEmpty) course].join(' · '),
                  style: TextStyle(color: AppColors.white60, fontSize: 12),
                ),
                const SizedBox(height: 8),
                option('auto', 'Automatica', 'Segue le regole del ruolo'),
                option('visible', 'Sempre visibile', 'Compare anche se il suo ruolo è nascosto'),
                option('hidden', 'Sempre nascosto', 'Non compare in Colleghi, ricerca e profilo'),
                if (mode != 'auto') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: note,
                    maxLines: 2,
                    maxLength: 300,
                    enabled: !saving,
                    decoration: InputDecoration(
                      labelText: 'Motivo (obbligatorio)',
                      hintText: mode == 'hidden'
                          ? 'es. Ha chiesto di non comparire nell\'elenco'
                          : 'es. Referente per il supporto agli studenti',
                      errorText: error,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  'Quello che ha già pubblicato resta con il suo nome. Non riceve nessuna notifica. '
                  'Gli account disattivati o con l\'email da confermare restano comunque nascosti.',
                  style: TextStyle(color: AppColors.white54, fontSize: 11.5, height: 1.35),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (mode != 'auto' && note.text.trim().length < 3) {
                        setLocal(() => error = 'Scrivi il motivo: resta nel registro degli admin.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await api.setCommunityVisibility(
                            person['id'] as int, mode, mode == 'auto' ? '' : note.text.trim());
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        setLocal(() {
                          saving = false;
                          error = catalogErrorText(e, 'Non è stato possibile salvare');
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.amber,
                foregroundColor: AppColors.eleganceSoftNight,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(saving ? 'Salvo…' : 'Salva'),
            ),
          ],
        );
      },
    ),
  );
  disposeAfterDialog(note);
  return saved == true;
}

/// Voce in Admin → Sicurezza, con il numero di persone nascoste ed eccezioni.
class AdminCommunityVisibilityTile extends StatefulWidget {
  const AdminCommunityVisibilityTile({super.key});

  @override
  State<AdminCommunityVisibilityTile> createState() => _AdminCommunityVisibilityTileState();
}

class _AdminCommunityVisibilityTileState extends State<AdminCommunityVisibilityTile> {
  Map<String, dynamic>? _counts;

  @override
  void initState() {
    super.initState();
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    try {
      final Map<String, dynamic> data = await ApiService().getCommunityVisibilityPeople(view: 'exceptions');
      if (mounted && data['counts'] is Map) setState(() => _counts = Map<String, dynamic>.from(data['counts'] as Map));
    } catch (_) {
      // Senza numeri la voce funziona lo stesso.
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? counts = _counts;
    return Card(
      color: AppColors.eleganceMidnight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Icon(Icons.visibility_outlined, color: AppColors.amber),
        title: Text('Visibilità nella community',
            style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w600)),
        subtitle: Text(
          counts == null
              ? 'Chi compare agli altri utenti: regole per ruolo e persone nascoste.'
              : '${counts['hidden'] ?? 0} nascosti · ${counts['exceptions'] ?? 0} eccezioni',
          style: TextStyle(color: AppColors.white60, fontSize: 12),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: AppColors.white38),
        onTap: () async {
          await Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AdminCommunityVisibilityPage()));
          _loadCounts();
        },
      ),
    );
  }
}

/// Riga nella scheda utente (Admin → Utenti): carica lo stato solo quando la tocchi (niente richieste
/// per ogni scheda dell'elenco), poi apre «Cambia».
class AdminVisibilityLine extends StatefulWidget {
  final int userId;

  const AdminVisibilityLine({super.key, required this.userId});

  @override
  State<AdminVisibilityLine> createState() => _AdminVisibilityLineState();
}

class _AdminVisibilityLineState extends State<AdminVisibilityLine> {
  bool _busy = false;
  String? _label;

  Future<void> _open() async {
    setState(() => _busy = true);
    try {
      final Map<String, dynamic> person = await ApiService().getCommunityVisibilityPerson(widget.userId);
      if (!mounted) return;
      setState(() => _label = visibilityBadge(person).$1);
      if (await showCommunityVisibilityDialog(context, person)) {
        final Map<String, dynamic> updated = await ApiService().getCommunityVisibilityPerson(widget.userId);
        if (mounted) setState(() => _label = visibilityBadge(updated).$1);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(catalogErrorText(e, 'Visibilità non disponibile'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: _busy ? null : _open,
        icon: _busy
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.visibility_outlined, size: 18),
        label: Text(_label == null ? 'Visibilità nella community' : 'Visibilità: $_label'),
      ),
    );
  }
}

class AdminCommunityVisibilityPage extends StatefulWidget {
  const AdminCommunityVisibilityPage({super.key});

  @override
  State<AdminCommunityVisibilityPage> createState() => _AdminCommunityVisibilityPageState();
}

class _AdminCommunityVisibilityPageState extends State<AdminCommunityVisibilityPage> {
  final ApiService _api = ApiService();
  final TextEditingController _search = TextEditingController();
  Map<String, dynamic>? _rules;
  bool _savingRules = false;
  List<Map<String, dynamic>> _people = <Map<String, dynamic>>[];
  Map<String, dynamic> _counts = <String, dynamic>{};
  String _view = 'hidden';
  String? _kind;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRules();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadRules() async {
    try {
      final Map<String, dynamic> rules = await _api.getCommunityVisibilityRules();
      if (mounted) setState(() => _rules = rules);
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Non è stato possibile caricare le regole'));
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data =
          await _api.getCommunityVisibilityPeople(view: _view, kind: _view == 'hidden' ? _kind : null, q: _search.text);
      if (!mounted) return;
      setState(() {
        _people = (data['people'] as List? ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map row) => Map<String, dynamic>.from(row))
            .toList();
        _counts = data['counts'] is Map ? Map<String, dynamic>.from(data['counts'] as Map) : <String, dynamic>{};
      });
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Non è stato possibile caricare l\'elenco'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveRule(String key, Object value) async {
    final Map<String, dynamic>? current = _rules;
    if (current == null) return;
    final Map<String, dynamic> next = Map<String, dynamic>.from(current)..[key] = value;
    setState(() {
      _rules = next;
      _savingRules = true;
    });
    try {
      final Map<String, dynamic> saved = await _api.saveCommunityVisibilityRules(next);
      if (mounted) setState(() => _rules = saved);
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _rules = current);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(catalogErrorText(e, 'Non è stato possibile salvare la regola'))));
    } finally {
      if (mounted) setState(() => _savingRules = false);
    }
  }

  Widget _card({required String title, String? description, required List<Widget> children}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.white10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(color: AppColors.pureWhite, fontSize: 15, fontWeight: FontWeight.w700)),
        if (description != null) ...[
          const SizedBox(height: 4),
          Text(description, style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.4)),
        ],
        const SizedBox(height: 6),
        ...children,
      ]),
    );
  }

  Widget _ruleSwitch(String key, String title, String subtitle, {bool locked = false}) {
    final Map<String, dynamic>? rules = _rules;
    final bool value = locked || rules?[key] == true;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      value: value,
      activeThumbColor: AppColors.amber,
      onChanged: locked || rules == null || _savingRules ? null : (bool v) => _saveRule(key, v),
      title: Text(title, style: TextStyle(color: AppColors.pureWhite, fontSize: 13.5, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: TextStyle(color: AppColors.white54, fontSize: 11.5)),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
    );
  }

  Widget _personRow(Map<String, dynamic> person) {
    final String role = '${person['role'] ?? ''}';
    final String name = '${person['name'] ?? 'Utente'}';
    final (String label, Color color) = visibilityBadge(person);
    final String why = visibilityWhy(person);
    final bool account = person['kind'] == 'account';
    final List<String> parts = name.split(RegExp(r'\s+')).where((String p) => p.isNotEmpty).toList();
    final String initials = parts.isEmpty
        ? '?'
        : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: _roleColor(role).withValues(alpha: account ? 0.35 : 0.85),
          child: Text(initials, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(name, style: TextStyle(color: AppColors.pureWhite, fontSize: 13.5, fontWeight: FontWeight.w600)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _roleColor(role).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(_roleNames[role] ?? role,
                    style: TextStyle(color: _roleColor(role), fontSize: 10.5, fontWeight: FontWeight.w700)),
              ),
            ]),
            if (why.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(why, style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35)),
            ],
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
        TextButton(
          onPressed: () async {
            if (await showCommunityVisibilityDialog(context, person)) _load();
          },
          child: const Text('Cambia'),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? rules = _rules;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Visibilità nella community'),
        actions: [
          IconButton(
            tooltip: 'Aggiorna',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _loadRules();
              _load();
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                _card(
                  title: 'Chi possono vedere gli utenti',
                  description: 'Vale per l\'elenco Colleghi, la ricerca persone e il profilo. '
                      'Le eccezioni per singole persone sono più sotto.',
                  children: [
                    if (rules == null)
                      const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator())
                    else ...[
                      _ruleSwitch('students', 'Studenti', 'Visibili a chi ha fatto l\'accesso', locked: true),
                      _ruleSwitch('teachers', 'Docenti', 'Con l\'etichetta «Docente»'),
                      _ruleSwitch('tutors', 'Tutor', 'Studenti con il ruolo di tutor verificato'),
                      _ruleSwitch('creators', 'Creator', 'Nascosti, salvo eccezioni'),
                      _ruleSwitch('admins', 'Amministratori', 'Nascosti, salvo eccezioni'),
                    ],
                  ],
                ),
                _card(
                  title: 'Come compare lo staff visibile',
                  description: 'Creator e amministratori visibili (per regola o eccezione).',
                  children: [
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      _chip('Etichetta «Staff StudentLab»', rules?['staff_label'] != 'role',
                          () => _saveRule('staff_label', 'staff')),
                      _chip('Con il suo ruolo', rules?['staff_label'] == 'role', () => _saveRule('staff_label', 'role')),
                    ]),
                    const SizedBox(height: 8),
                    Text(
                      'Sempre nascosti, qualunque regola: account disattivati e con l\'email da confermare. '
                      'I blocchi tra utenti restano a parte (Utenti → Blocchi tra utenti).',
                      style: TextStyle(color: AppColors.white54, fontSize: 11.5, height: 1.35),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
                TextField(
                  controller: _search,
                  onSubmitted: (_) => _load(),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: 'Cerca nome o email',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: _load),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  _chip('Nascosti · ${_counts['hidden'] ?? 0}', _view == 'hidden', () {
                    setState(() {
                      _view = 'hidden';
                      _kind = null;
                    });
                    _load();
                  }),
                  _chip('Eccezioni · ${_counts['exceptions'] ?? 0}', _view == 'exceptions', () {
                    setState(() => _view = 'exceptions');
                    _load();
                  }),
                  _chip('Tutti', _view == 'all', () {
                    setState(() => _view = 'all');
                    _load();
                  }),
                ]),
                if (_view == 'hidden') ...[
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    for (final (String key, String label) in const <(String, String)>[
                      ('rule', 'Per ruolo'),
                      ('manual', 'A mano'),
                      ('account', 'Account'),
                    ])
                      _chip('$label · ${_counts[key] ?? 0}', _kind == key, () {
                        setState(() => _kind = _kind == key ? null : key);
                        _load();
                      }),
                  ]),
                ],
                const SizedBox(height: 8),
                if (_loading)
                  const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                else if (_error != null)
                  Padding(padding: const EdgeInsets.only(top: 30), child: Text(_error!, textAlign: TextAlign.center))
                else if (_people.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(child: Text('Nessuna persona.', style: TextStyle(color: AppColors.white60))),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.eleganceMidnight,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.white10),
                    ),
                    child: Column(children: [
                      for (int i = 0; i < _people.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: AppColors.white10),
                        _personRow(_people[i]),
                      ],
                    ]),
                  ),
                if (_view == 'hidden' && _kind == 'account' && _people.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Questi casi si risolvono dalla scheda dell\'utente (riattivazione, email), non con un\'eccezione.',
                      style: TextStyle(color: AppColors.white54, fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
