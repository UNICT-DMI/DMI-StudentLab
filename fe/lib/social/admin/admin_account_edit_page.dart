// Admin → Utenti → Modifica account: nome, cognome, email, percorso e stato della verifica studente.
// Motivo obbligatorio, registro delle modifiche (prima → dopo) e avviso facoltativo all'utente.
// Server: BE/routes/admin_account_edit.py.
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'academic_catalog_tools.dart' show catalogErrorText;

const Map<String, String> _verificationLabels = <String, String>{
  'none': 'Non richiesta',
  'pending': 'In attesa',
  'info_requested': 'Attendo lo studente',
  'answered': 'Risposta arrivata',
  'verified': 'Verificato',
  'rejected': 'Rifiutato',
  'closed': 'Chiusa (nessuna risposta)',
};

/// Apre la pagina e restituisce true se qualcosa è stato salvato.
Future<bool> openAdminAccountEdit(BuildContext context, int userId) async {
  final bool? saved = await Navigator.of(context)
      .push<bool>(MaterialPageRoute<bool>(builder: (_) => AdminAccountEditPage(userId: userId)));
  return saved == true;
}

/// Pulsante per la scheda utente (Admin → Utenti).
class AdminAccountEditButton extends StatelessWidget {
  final int userId;
  final VoidCallback? onChanged;

  const AdminAccountEditButton({super.key, required this.userId, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () async {
          if (await openAdminAccountEdit(context, userId)) onChanged?.call();
        },
        icon: const Icon(Icons.manage_accounts_outlined, size: 18),
        label: const Text('Modifica account'),
      ),
    );
  }
}

class AdminAccountEditPage extends StatefulWidget {
  final int userId;

  const AdminAccountEditPage({super.key, required this.userId});

  @override
  State<AdminAccountEditPage> createState() => _AdminAccountEditPageState();
}

class _AdminAccountEditPageState extends State<AdminAccountEditPage> {
  final ApiService _api = ApiService();
  final Map<String, TextEditingController> _fields = <String, TextEditingController>{
    'first_name': TextEditingController(),
    'last_name': TextEditingController(),
    'email': TextEditingController(),
    'university': TextEditingController(),
    'department': TextEditingController(),
    'course': TextEditingController(),
  };
  final TextEditingController _reason = TextEditingController();
  Map<String, dynamic> _account = <String, dynamic>{};
  List<Map<String, dynamic>> _history = <Map<String, dynamic>>[];
  String _verification = 'none';
  bool _notify = true;
  bool _confirmEmail = true;
  bool _loading = true;
  bool _saving = false;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final TextEditingController controller in _fields.values) {
      controller.dispose();
    }
    _reason.dispose();
    super.dispose();
  }

  void _apply(Map<String, dynamic> data) {
    _account = data['account'] is Map ? Map<String, dynamic>.from(data['account'] as Map) : <String, dynamic>{};
    _history = (data['history'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map row) => Map<String, dynamic>.from(row))
        .toList();
    _fields.forEach((String key, TextEditingController controller) => controller.text = '${_account[key] ?? ''}');
    final String state = '${_account['student_verification_status'] ?? 'none'}';
    _verification = _verificationLabels.containsKey(state) ? state : 'none';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data = await _api.getAdminAccount(widget.userId);
      if (mounted) setState(() => _apply(data));
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Account non disponibile.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _emailChanged =>
      _fields['email']!.text.trim().toLowerCase() != '${_account['email'] ?? ''}'.trim().toLowerCase();

  Future<void> _save() async {
    if (_reason.text.trim().length < 3) {
      setState(() => _error = 'Scrivi il motivo della modifica.');
      return;
    }
    final Map<String, dynamic> body = <String, dynamic>{
      for (final MapEntry<String, TextEditingController> entry in _fields.entries)
        if (entry.value.text.trim() != '${_account[entry.key] ?? ''}'.trim()) entry.key: entry.value.text.trim(),
      if (_verification != '${_account['student_verification_status'] ?? 'none'}')
        'student_verification_status': _verification,
      'reason': _reason.text.trim(),
      'notify': _notify,
      'confirm_new_email': _confirmEmail,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data = await _api.editAdminAccount(widget.userId, body);
      if (!mounted) return;
      setState(() {
        _apply(data);
        _reason.clear();
        _saved = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Modifiche salvate.')));
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Modifiche non salvate.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String key, String label, {TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _fields[key],
        enabled: !_saving,
        keyboardType: keyboard,
        onChanged: key == 'email' ? (_) => setState(() {}) : null,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
      ),
    );
  }

  String _date(String? iso) {
    final DateTime? value = DateTime.tryParse(iso ?? '')?.toLocal();
    if (value == null) return '';
    return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) Navigator.of(context).pop(_saved);
      },
      child: Scaffold(
        backgroundColor: AppColors.darkElegance,
        appBar: AppBar(title: const Text('Modifica account')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Card(
                      color: AppColors.eleganceMidnight,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _field('first_name', 'Nome'),
                          _field('last_name', 'Cognome'),
                          _field('email', 'Email', keyboard: TextInputType.emailAddress),
                          if (_emailChanged)
                            CheckboxListTile(
                              value: _confirmEmail,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text('Richiedi la conferma della nuova email (consigliato)'),
                              onChanged: _saving ? null : (bool? v) => setState(() => _confirmEmail = v ?? true),
                            ),
                          _field('university', 'Ateneo'),
                          _field('department', 'Dipartimento'),
                          _field('course', 'Corso'),
                          if ('${_account['role']}' == 'student')
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: DropdownButtonFormField<String>(
                                initialValue: _verification,
                                decoration: const InputDecoration(
                                  labelText: 'Verifica studente',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: _verificationLabels.entries
                                    .map((MapEntry<String, String> e) =>
                                        DropdownMenuItem<String>(value: e.key, child: Text(e.value)))
                                    .toList(),
                                onChanged: _saving ? null : (String? v) => setState(() => _verification = v ?? _verification),
                              ),
                            ),
                          TextField(
                            controller: _reason,
                            enabled: !_saving,
                            maxLength: 300,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Motivo della modifica (obbligatorio)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          CheckboxListTile(
                            value: _notify,
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text('Avvisa l\'utente con una notifica'),
                            onChanged: _saving ? null : (bool? v) => setState(() => _notify = v ?? true),
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(_error!, style: TextStyle(color: AppColors.redAccent)),
                            ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton(
                              onPressed: _saving ? null : _save,
                              child: Text(_saving ? 'Salvo…' : 'Salva modifiche'),
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      color: AppColors.eleganceMidnight,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Modifiche dell\'amministratore',
                              style: TextStyle(color: AppColors.pureWhite, fontSize: 15, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          if (_history.isEmpty)
                            Text('Nessuna modifica finora.', style: TextStyle(color: AppColors.white60, fontSize: 12.5))
                          else
                            for (final Map<String, dynamic> change in _history)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(
                                    '${change['label']}: «${change['old'] ?? '—'}» → «${change['new'] ?? '—'}»',
                                    style: TextStyle(color: AppColors.pureWhite, fontSize: 12.5),
                                  ),
                                  Text(
                                    '${change['admin']} · ${_date(change['created_at'] as String?)} · «${change['reason']}»',
                                    style: TextStyle(color: AppColors.white54, fontSize: 11.5),
                                  ),
                                ]),
                              ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
      ),
    );
  }
}
