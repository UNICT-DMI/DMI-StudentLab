// Admin → Catalogo → Peso delle materie (CFU): il peso nel punteggio delle Esercitazioni è CFU ÷ 6
// (6 CFU = ×1, 9 = ×1,5, 12 = ×2). Senza CFU una materia vale ×1.
// Server: BE/routes/game.py (/game/admin/subjects…).
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'academic_catalog_tools.dart' show catalogErrorText;

class AdminSubjectsCfuPage extends StatefulWidget {
  const AdminSubjectsCfuPage({super.key});

  @override
  State<AdminSubjectsCfuPage> createState() => _AdminSubjectsCfuPageState();
}

class _AdminSubjectsCfuPageState extends State<AdminSubjectsCfuPage> {
  final ApiService _api = ApiService();
  final TextEditingController _search = TextEditingController();
  List<Map<String, dynamic>> _subjects = <Map<String, dynamic>>[];
  int _total = 0;
  int _missing = 0;
  bool _missingOnly = false;
  bool _loading = true;
  bool _filling = false;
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
      final Map<String, dynamic> data = await _api.getSubjectsCfu(query: _search.text, missingOnly: _missingOnly);
      if (!mounted) return;
      setState(() {
        _subjects = (data['subjects'] as List? ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map m) => Map<String, dynamic>.from(m))
            .toList();
        _total = (data['total'] as num? ?? 0).toInt();
        _missing = (data['missing'] as num? ?? 0).toInt();
      });
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Materie non disponibili.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _fill() async {
    setState(() => _filling = true);
    try {
      final Map<String, dynamic> data = await _api.fillSubjectsCfuFromData();
      _snack('CFU compilati per ${data['updated'] ?? 0} materie.');
      await _load();
    } catch (e) {
      _snack(catalogErrorText(e, 'CFU non compilati.'));
    } finally {
      if (mounted) setState(() => _filling = false);
    }
  }

  Future<void> _save(Map<String, dynamic> subject, String text) async {
    final String value = text.trim();
    final int? cfu = value.isEmpty ? null : int.tryParse(value);
    if (value.isNotEmpty && (cfu == null || cfu < 1 || cfu > 60)) {
      _snack('I CFU vanno da 1 a 60.');
      return;
    }
    if (cfu == subject['cfu']) return;
    try {
      final Map<String, dynamic> data = await _api.setSubjectCfu(subject['id'] as int, cfu);
      if (!mounted) return;
      setState(() {
        subject['cfu'] = data['cfu'];
        subject['weight'] = data['weight'];
      });
    } catch (e) {
      _snack(catalogErrorText(e, 'CFU non salvati.'));
    }
  }

  String _weight(Object? value) => '×${(value as num? ?? 1).toString().replaceAll('.', ',')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(title: const Text('Peso delle materie (CFU)'), actions: [
        IconButton(tooltip: 'Aggiorna', onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text('Nel punteggio delle Esercitazioni ogni risposta corretta vale 10 × peso, con peso = CFU ÷ 6. '
                'Senza CFU la materia vale ×1.',
                style: TextStyle(color: AppColors.white70, fontSize: 13, height: 1.4)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Text('$_missing materie senza CFU su $_total',
                    style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w600)),
              ),
              OutlinedButton.icon(
                onPressed: _filling ? null : _fill,
                icon: const Icon(Icons.auto_fix_high_outlined),
                label: Text(_filling ? 'Compilo…' : 'Compila dai dati del catalogo'),
              ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'Cerca materia o corso',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.arrow_forward_rounded)),
              ),
            ),
            CheckboxListTile(
              value: _missingOnly,
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Solo materie senza CFU'),
              onChanged: (bool? v) {
                setState(() => _missingOnly = v ?? false);
                _load();
              },
            ),
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              Text(_error!, style: TextStyle(color: AppColors.redAccent))
            else
              for (final Map<String, dynamic> subject in _subjects)
                Card(
                  color: AppColors.eleganceMidnight,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text('${subject['name']}', style: TextStyle(color: AppColors.pureWhite)),
                    subtitle: Text('${subject['course'] ?? ''} · ${subject['department_code'] ?? ''}',
                        style: TextStyle(color: AppColors.white54, fontSize: 12)),
                    trailing: SizedBox(
                      width: 150,
                      child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        SizedBox(
                          width: 64,
                          child: TextFormField(
                            key: ValueKey<String>('cfu-${subject['id']}-${subject['cfu']}'),
                            initialValue: subject['cfu'] == null ? '' : '${subject['cfu']}',
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            decoration: const InputDecoration(hintText: 'CFU', isDense: true, border: OutlineInputBorder()),
                            onFieldSubmitted: (String v) => _save(subject, v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(_weight(subject['weight']),
                            style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ),
          ]),
        ),
      ),
    );
  }
}
