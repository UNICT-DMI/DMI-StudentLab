// Admin → Catalogo → Domini email degli atenei.
// «Studenti» (es. studium.unict.it): nel profilo la verifica passa dall'email con codice.
// «Personale» (es. unict.it): per riconoscere il personale. Valgono anche i sottodomini.
// Server: BE/routes/admin_email_domains.py.
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'academic_catalog_tools.dart' show catalogErrorText, disposeAfterDialog;

class AdminEmailDomainsPage extends StatefulWidget {
  const AdminEmailDomainsPage({super.key});

  @override
  State<AdminEmailDomainsPage> createState() => _AdminEmailDomainsPageState();
}

class _AdminEmailDomainsPageState extends State<AdminEmailDomainsPage> {
  final ApiService _api = ApiService();
  List<Map<String, dynamic>> _domains = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _universities = <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _rows(Object? value) =>
      (value as List? ?? const <dynamic>[]).whereType<Map>().map((Map m) => Map<String, dynamic>.from(m)).toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data = await _api.getAcademicEmailDomains();
      if (!mounted) return;
      setState(() {
        _domains = _rows(data['domains']);
        _universities = _rows(data['universities']);
      });
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Domini non disponibili.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _add({String? code, String? name}) async {
    final TextEditingController domain = TextEditingController();
    final TextEditingController newCode = TextEditingController(text: code ?? '');
    final TextEditingController newName = TextEditingController(text: name ?? '');
    String kind = 'students';
    String? error;
    bool saving = false;
    final bool? added = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
          title: const Text('Aggiungi dominio'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (code == null) ...[
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: 'Ateneo', border: OutlineInputBorder()),
                    items: _universities
                        .map((Map<String, dynamic> u) => DropdownMenuItem<String>(
                            value: '${u['code']}', child: Text('${u['name']} (${u['code']})')))
                        .toList(),
                    onChanged: (String? v) {
                      final Map<String, dynamic> u =
                          _universities.firstWhere((Map<String, dynamic> x) => '${x['code']}' == v);
                      newCode.text = '${u['code']}';
                      newName.text = '${u['name']}';
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: domain,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Dominio',
                    hintText: 'es. studium.unict.it',
                    prefixText: '@',
                    border: const OutlineInputBorder(),
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, children: [
                  ChoiceChip(
                    label: const Text('Studenti'),
                    selected: kind == 'students',
                    showCheckmark: false,
                    onSelected: (_) => setLocal(() => kind = 'students'),
                  ),
                  ChoiceChip(
                    label: const Text('Personale'),
                    selected: kind == 'staff',
                    showCheckmark: false,
                    onSelected: (_) => setLocal(() => kind = 'staff'),
                  ),
                ]),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (newCode.text.trim().isEmpty) {
                        setLocal(() => error = 'Scegli l\'ateneo.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await _api.addAcademicEmailDomain(
                            newCode.text.trim(), newName.text.trim(), domain.text.trim(), kind);
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        setLocal(() {
                          saving = false;
                          error = catalogErrorText(e, 'Dominio non aggiunto.');
                        });
                      }
                    },
              child: const Text('Aggiungi'),
            ),
          ],
        ),
      ),
    );
    disposeAfterDialog(domain);
    disposeAfterDialog(newCode);
    disposeAfterDialog(newName);
    if (added == true) {
      _snack('Dominio aggiunto.');
      _load();
    }
  }

  Future<void> _remove(Map<String, dynamic> row) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Rimuovere @${row['domain']}?'),
        content: const Text('Chi ha già confermato l\'email resta com\'è; i nuovi studenti di questo dominio '
            'passeranno dalla verifica dell\'amministratore.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Rimuovi')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.removeAcademicEmailDomain(row['id'] as int);
      _snack('Dominio rimosso.');
      _load();
    } catch (e) {
      _snack(catalogErrorText(e, 'Dominio non rimosso.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, List<Map<String, dynamic>>> byUniversity = <String, List<Map<String, dynamic>>>{};
    for (final Map<String, dynamic> row in _domains) {
      byUniversity.putIfAbsent('${row['university_code']}', () => <Map<String, dynamic>>[]).add(row);
    }
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(title: const Text('Domini email degli atenei'), actions: [
        IconButton(tooltip: 'Aggiorna', onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : () => _add(),
        icon: const Icon(Icons.add),
        label: const Text('Aggiungi dominio'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: AppColors.pureWhite)))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
                      Text('Valgono anche i sottodomini. «Studenti» fa comparire nel profilo la verifica '
                          'con l\'email dell\'ateneo.',
                          style: TextStyle(color: AppColors.white70, fontSize: 13, height: 1.4)),
                      const SizedBox(height: 12),
                      if (byUniversity.isEmpty)
                        Text('Nessun dominio.', style: TextStyle(color: AppColors.white60)),
                      for (final MapEntry<String, List<Map<String, dynamic>>> group in byUniversity.entries)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppColors.eleganceMidnight,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AppColors.white10),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${group.value.first['university']}',
                                style: TextStyle(color: AppColors.pureWhite, fontSize: 16, fontWeight: FontWeight.bold)),
                            Text(group.key, style: TextStyle(color: AppColors.white54, fontSize: 12)),
                            const SizedBox(height: 8),
                            for (final Map<String, dynamic> row in group.value)
                              Row(children: [
                                Expanded(
                                  child: Text('@${row['domain']}', style: TextStyle(color: AppColors.pureWhite)),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: (row['kind'] == 'students' ? AppColors.blueAccent : AppColors.teacherIndigo)
                                        .withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(row['kind'] == 'students' ? 'Studenti' : 'Personale',
                                      style: TextStyle(
                                          color: row['kind'] == 'students' ? AppColors.blueAccent : AppColors.teacherIndigo,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700)),
                                ),
                                IconButton(
                                  tooltip: 'Rimuovi',
                                  onPressed: () => _remove(row),
                                  icon: Icon(Icons.close_rounded, color: AppColors.white54),
                                ),
                              ]),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () => _add(code: group.key, name: '${group.value.first['university']}'),
                                icon: const Icon(Icons.add),
                                label: const Text('Aggiungi dominio'),
                              ),
                            ),
                          ]),
                        ),
                    ]),
                  ),
                ),
    );
  }
}
