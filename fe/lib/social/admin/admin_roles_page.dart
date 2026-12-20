// Admin → Ruoli e permessi (solo creator).
//
// Flusso: GET /admin/permissions (aree ed elenco admin) → tocchi un admin → scegli le aree → PUT
// /admin/permissions/{id}. «Togli il ruolo admin» lo riporta al ruolo di prima (POST …/revoke).
// Dal pannello non si nomina nessun admin.
// Regole sul server: BE/services/admin_permissions.py.
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'academic_catalog_tools.dart' show catalogErrorText;

class AdminRolesPage extends StatefulWidget {
  const AdminRolesPage({super.key});

  @override
  State<AdminRolesPage> createState() => _AdminRolesPageState();
}

class _AdminRolesPageState extends State<AdminRolesPage> {
  final ApiService _api = ApiService();
  List<Map<String, dynamic>> _areas = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _admins = <Map<String, dynamic>>[];
  bool _loading = true;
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
      final Map<String, dynamic> data = await _api.getAdminPermissions();
      if (!mounted) return;
      setState(() {
        _areas = _maps(data['areas']);
        _admins = _maps(data['admins']);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = catalogErrorText(e, 'Ruoli non disponibili.');
          _loading = false;
        });
      }
    }
  }

  static List<Map<String, dynamic>> _maps(Object? raw) => ((raw as List?) ?? const <dynamic>[])
      .whereType<Map>()
      .map((Map m) => Map<String, dynamic>.from(m))
      .toList();

  String _areaLabel(String key) =>
      _areas.firstWhere((Map<String, dynamic> a) => a['key'] == key, orElse: () => <String, dynamic>{'label': key})['label']
          .toString();

  void _show(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _edit(Map<String, dynamic> admin) async {
    final Set<String>? chosen = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.eleganceDeepNavy,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => _AreasSheet(
        title: admin['name']?.toString() ?? 'Admin',
        areas: _areas,
        selected: ((admin['areas'] as List?) ?? const <dynamic>[]).map((dynamic a) => a.toString()).toSet(),
        action: 'Salva',
      ),
    );
    if (chosen == null) return;
    try {
      await _api.saveAdminAreas(int.parse('${admin['id']}'), chosen.toList());
      _show('Permessi salvati.');
      await _load();
    } catch (e) {
      _show(catalogErrorText(e, 'Permessi non salvati.'));
    }
  }

  Future<void> _revoke(Map<String, dynamic> admin) async {
    final String previous = (admin['previous_role']?.toString() ?? '').isEmpty ? 'studente' : _roleName(admin['previous_role']);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Togliere il ruolo admin?'),
        content: Text('${admin['name']} torna $previous e non vede più il pannello admin.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Togli')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.revokeAdmin(int.parse('${admin['id']}'));
      _show('Ruolo admin tolto.');
      await _load();
    } catch (e) {
      _show(catalogErrorText(e, 'Non riuscito.'));
    }
  }

  static String _roleName(Object? role) {
    switch (role?.toString()) {
      case 'teacher':
        return 'docente';
      case 'tutor':
        return 'tutor';
      default:
        return 'studente';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        title: const Text('Ruoli e permessi'),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppColors.skyBlue))
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                    Text(_error!, style: TextStyle(color: AppColors.pureWhite)),
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: _load, child: const Text('Riprova')),
                  ]),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        children: <Widget>[
                          Text(
                            'Il creator vede e gestisce tutto. Un admin vede nel pannello solo le aree che gli concedi '
                            'qui; il server rifiuta tutto il resto. «Da fare» e questa pagina li vede solo il creator.',
                            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: .75), height: 1.4),
                          ),
                          const SizedBox(height: 16),
                          if (_admins.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 30),
                              child: Text('Nessun admin.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: AppColors.pureWhite.withValues(alpha: .6))),
                            ),
                          for (final Map<String, dynamic> admin in _admins) _adminCard(admin),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }

  Widget _adminCard(Map<String, dynamic> admin) {
    final List<String> areas = ((admin['areas'] as List?) ?? const <dynamic>[]).map((dynamic a) => a.toString()).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.skyBlue.withValues(alpha: .12)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(admin['name']?.toString() ?? '',
                  style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 15)),
              Text(admin['email']?.toString() ?? '',
                  style: TextStyle(color: AppColors.pureWhite.withValues(alpha: .55), fontSize: 12)),
            ]),
          ),
          IconButton(
            tooltip: 'Permessi',
            onPressed: () => _edit(admin),
            icon: Icon(Icons.tune_rounded, color: AppColors.skyBlue),
          ),
          IconButton(
            tooltip: 'Togli il ruolo admin',
            onPressed: () => _revoke(admin),
            icon: Icon(Icons.person_remove_outlined, color: AppColors.pureWhite.withValues(alpha: .7)),
          ),
        ]),
        const SizedBox(height: 8),
        if (areas.isEmpty)
          Text('Nessuna area: vede il pannello vuoto.',
              style: TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w600))
        else
          Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
            for (final String a in areas)
              Chip(
                label: Text(_areaLabel(a), style: const TextStyle(fontSize: 11.5)),
                visualDensity: VisualDensity.compact,
              ),
          ]),
        if ((admin['changed_by']?.toString() ?? '').isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text('Ultima modifica: ${admin['changed_by']}',
              style: TextStyle(color: AppColors.pureWhite.withValues(alpha: .45), fontSize: 11)),
        ],
      ]),
    );
  }
}

class _AreasSheet extends StatefulWidget {
  const _AreasSheet({required this.title, required this.areas, required this.selected, required this.action});

  final String title;
  final List<Map<String, dynamic>> areas;
  final Set<String> selected;
  final String action;

  @override
  State<_AreasSheet> createState() => _AreasSheetState();
}

class _AreasSheetState extends State<_AreasSheet> {
  late final Set<String> _chosen = Set<String>.of(widget.selected);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .8,
        child: Column(children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
            child: Row(children: <Widget>[
              Expanded(
                child: Text(widget.title,
                    style: TextStyle(color: AppColors.pureWhite, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: AppColors.pureWhite.withValues(alpha: .7)),
              ),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 8), children: <Widget>[
              for (final Map<String, dynamic> area in widget.areas)
                CheckboxListTile(
                  value: _chosen.contains(area['key']),
                  onChanged: (bool? on) => setState(() {
                    final String key = area['key'].toString();
                    if (on == true) {
                      _chosen.add(key);
                    } else {
                      _chosen.remove(key);
                    }
                  }),
                  title: Text(area['label']?.toString() ?? '', style: TextStyle(color: AppColors.pureWhite)),
                  subtitle: Text(area['description']?.toString() ?? '',
                      style: TextStyle(color: AppColors.pureWhite.withValues(alpha: .55), fontSize: 12)),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Row(children: <Widget>[
              TextButton(
                onPressed: () => setState(() => _chosen
                  ..clear()
                  ..addAll(widget.areas.map((Map<String, dynamic> a) => a['key'].toString()))),
                child: const Text('Tutte'),
              ),
              TextButton(onPressed: () => setState(_chosen.clear), child: const Text('Nessuna')),
              const Spacer(),
              FilledButton(onPressed: () => Navigator.pop(context, _chosen), child: Text(widget.action)),
            ]),
          ),
        ]),
      ),
    );
  }
}
