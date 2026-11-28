import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:fe/services/admin_app_config_api_service.dart';
import 'package:fe/theme/app_palette.dart';
import 'package:fe/theme/nightTheme.dart';

/// Admin → «Aggiornamenti dell'app».
///
/// Quando pubblichi una nuova versione scrivi qui il numero (per esempio
/// 1.0.0+3): all'avvio l'app confronta la sua versione con questa e mostra
/// l'avviso. Chi ha l'app da Google Play viene mandato su Google Play, chi ha
/// installato l'APK a mano viene mandato alla pagina di download del sito.
class AdminAppUpdatesPage extends StatefulWidget {
  const AdminAppUpdatesPage({super.key});

  @override
  State<AdminAppUpdatesPage> createState() => _AdminAppUpdatesPageState();
}

class _AdminAppUpdatesPageState extends State<AdminAppUpdatesPage> {
  final AdminAppConfigApiService _api = AdminAppConfigApiService();
  final _form = GlobalKey<FormState>();

  final TextEditingController _latest = TextEditingController();
  final TextEditingController _minimum = TextEditingController();
  final TextEditingController _message = TextEditingController();
  final TextEditingController _android = TextEditingController();
  final TextEditingController _windows = TextEditingController();
  final TextEditingController _macos = TextEditingController();
  final TextEditingController _linux = TextEditingController();
  final TextEditingController _ios = TextEditingController();

  bool _force = false;
  bool _maintenance = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _saved;
  String _installed = '';

  static final RegExp _version = RegExp(r'^\d{1,4}(\.\d{1,4}){0,3}(\+\d{1,9})?$');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_latest, _minimum, _message, _android, _windows, _macos, _linux, _ios]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      final AdminAppConfig c = await _api.load();
      if (!mounted) return;
      setState(() {
        _installed = info.buildNumber.isEmpty ? info.version : '${info.version}+${info.buildNumber}';
        _latest.text = c.latestVersion;
        _minimum.text = c.minimumVersion;
        _message.text = c.message;
        _android.text = c.androidUrl;
        _windows.text = c.windowsUrl;
        _macos.text = c.macosUrl;
        _linux.text = c.linuxUrl;
        _ios.text = c.iosUrl;
        _force = c.forceUpdate;
        _maintenance = c.maintenance;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
      _saved = null;
    });
    try {
      await _api.save(AdminAppConfig(
        latestVersion: _latest.text,
        minimumVersion: _minimum.text,
        forceUpdate: _force,
        maintenance: _maintenance,
        message: _message.text,
        androidUrl: _android.text,
        windowsUrl: _windows.text,
        macosUrl: _macos.text,
        linuxUrl: _linux.text,
        iosUrl: _ios.text,
      ));
      if (!mounted) return;
      setState(() => _saved = 'Salvato. Gli utenti vedranno l’avviso alla prossima apertura dell’app.');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _checkVersion(String? v) {
    final String s = (v ?? '').trim();
    if (s.isEmpty) return 'Scrivi una versione, per esempio 1.0.0+3.';
    if (!_version.hasMatch(s)) return 'Formato: 1.0.0 oppure 1.0.0+3.';
    return null;
  }

  String? _checkUrl(String? v) {
    final String s = (v ?? '').trim();
    if (s.isEmpty) return null;
    if (!s.startsWith('https://')) return 'Il link deve iniziare con https://';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Scaffold(
      backgroundColor: p.darkElegance,
      appBar: AppBar(
        backgroundColor: p.brandNightBlue,
        foregroundColor: p.pureWhite,
        title: const Text('Aggiornamenti dell’app'),
      ),
      body: SafeArea(
        child: _loading
            ? Center(child: CircularProgressIndicator(color: p.skyBlue))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Form(
                    key: _form,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      children: [
                        _info(p),
                        const SizedBox(height: 16),
                        _section(p, 'Versioni', [
                          _field(p, _latest, 'Versione più recente',
                              'Quella appena pubblicata, per esempio 1.0.0+3. Chi ha una versione più vecchia vede l’avviso.',
                              _checkVersion),
                          _field(p, _minimum, 'Versione minima',
                              'Sotto questa versione l’aggiornamento è obbligatorio: l’app non si apre finché non aggiorni.',
                              _checkVersion),
                          _switch(p, 'Rendi obbligatorio l’aggiornamento', 'Anche chi è sopra la minima deve aggiornare per usare l’app.',
                              _force, (v) => setState(() => _force = v)),
                          _switch(p, 'Manutenzione', 'L’app mostra un avviso di manutenzione e non si apre. Da usare solo durante un intervento.',
                              _maintenance, (v) => setState(() => _maintenance = v)),
                          _field(p, _message, 'Messaggio (facoltativo)',
                              'Cosa c’è di nuovo, in una o due righe. Compare nell’avviso.', (_) => null,
                              maxLines: 3),
                        ]),
                        const SizedBox(height: 16),
                        _section(p, 'Dove si aggiorna', [
                          _field(p, _android, 'Android (Google Play)',
                              'Vuoto = la scheda di StudentLab su Google Play. Chi ha installato l’APK a mano va sempre su studentlab.net/download/.',
                              _checkUrl),
                          _field(p, _windows, 'Windows', 'Link al programma di installazione (.exe).', _checkUrl),
                          _field(p, _macos, 'macOS', 'Link al file .dmg.', _checkUrl),
                          _field(p, _linux, 'Linux', 'Link all’archivio .tar.gz.', _checkUrl),
                          _field(p, _ios, 'iPhone e iPad', 'Link all’App Store, quando ci sarà.', _checkUrl),
                        ]),
                        const SizedBox(height: 16),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(_error!, style: TextStyle(color: p.adminCoral)),
                          ),
                        if (_saved != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(_saved!, style: TextStyle(color: p.adminGreen)),
                          ),
                        SizedBox(
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            icon: _saving
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.save_outlined),
                            label: const Text('Salva'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _info(AppPalette p) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.skyBlue.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: p.skyBlue.withValues(alpha: 0.25)),
        ),
        child: Text(
          'Dopo aver pubblicato una nuova versione (Google Play, APK sul sito o versione per computer), '
          'scrivi qui il suo numero: all’apertura dell’app gli utenti con una versione più vecchia vedono «Aggiornamento disponibile».\n'
          'Il numero è nome+build, come in pubspec.yaml: per esempio 1.0.0+3.\n'
          'Questa app: $_installed',
          style: TextStyle(color: AppColors.white70, fontSize: 13, height: 1.45),
        ),
      );

  Widget _section(AppPalette p, String title, List<Widget> children) => Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        decoration: BoxDecoration(
          color: p.eleganceMidnight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.skyBlue.withValues(alpha: 0.12)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 10),
          ...children,
        ]),
      );

  Widget _field(AppPalette p, TextEditingController c, String label, String help, String? Function(String?) check,
          {int maxLines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: c,
          validator: check,
          maxLines: maxLines,
          style: TextStyle(color: p.pureWhite),
          decoration: InputDecoration(
            labelText: label,
            helperText: help,
            helperMaxLines: 3,
            labelStyle: TextStyle(color: AppColors.white70),
            helperStyle: TextStyle(color: AppColors.white54, fontSize: 12),
            filled: true,
            fillColor: p.darkElegance,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      );

  Widget _switch(AppPalette p, String title, String subtitle, bool value, ValueChanged<bool> onChanged) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: value,
          onChanged: onChanged,
          title: Text(title, style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle, style: TextStyle(color: AppColors.white54, fontSize: 12)),
        ),
      );
}
