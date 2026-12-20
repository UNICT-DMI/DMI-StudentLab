// Admin → Sfondo dell'app: opacità della scena (colline, Etna, università, Liotru, mare) che
// compare su tutte le schermate. Un valore per i temi chiari e uno per quelli scuri, uguale per
// tutti gli utenti. Salvataggio: PUT /admin/scene; l'app lo legge da GET /app/scene all'avvio.
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/app_palette.dart';
import '../../theme/nightTheme.dart';
import '../../widgets/studentlab_ui/scene_backdrop.dart';
import 'academic_catalog_tools.dart' show catalogErrorText;

class AdminScenePage extends StatefulWidget {
  const AdminScenePage({super.key});

  @override
  State<AdminScenePage> createState() => _AdminScenePageState();
}

class _AdminScenePageState extends State<AdminScenePage> {
  final ApiService _api = ApiService();
  int _light = StudentLabSceneSettings.defaultLight;
  int _dark = StudentLabSceneSettings.defaultDark;
  int _savedLight = StudentLabSceneSettings.defaultLight;
  int _savedDark = StudentLabSceneSettings.defaultDark;
  int _max = 60;
  bool _loading = true;
  bool _saving = false;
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
      final Map<String, dynamic> data = await _api.getAdminSceneSettings();
      if (!mounted) return;
      setState(() {
        _savedLight = _light = (data['light'] as num?)?.round() ?? _light;
        _savedDark = _dark = (data['dark'] as num?)?.round() ?? _dark;
        _max = (data['max'] as num?)?.round() ?? _max;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = catalogErrorText(e, 'Impostazioni non disponibili.');
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final Map<String, dynamic> data = await _api.saveAdminSceneSettings(light: _light, dark: _dark);
      StudentLabSceneSettings.apply(data);
      if (!mounted) return;
      setState(() {
        _savedLight = _light;
        _savedDark = _dark;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Salvato: vale per tutti gli utenti.')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(catalogErrorText(e, 'Non salvato.'))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool changed = _light != _savedLight || _dark != _savedDark;
    final bool light = AppPalette.currentIsLight;
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        title: const Text('Sfondo dell\'app'),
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
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: <Widget>[
                        Text(
                          'La scena del caricamento (colline, Etna, università, Liotru e mare) compare su tutte le '
                          'schermate dell\'app, nei colori del tema scelto. Qui decidi quanto si vede: vale per tutti '
                          'gli utenti, che non possono cambiarla. Nei temi chiari si fonde con i colori sotto, quindi '
                          'i testi scuri restano leggibili; a 0% la scena non c\'è.',
                          style: TextStyle(color: AppColors.pureWhite.withValues(alpha: .8), height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        _Preview(percent: light ? _light : _dark),
                        const SizedBox(height: 6),
                        Text(
                          light
                              ? 'Anteprima con il tuo tema (chiaro). Per vedere i temi scuri cambia tema dall\'Aspetto.'
                              : 'Anteprima con il tuo tema (scuro). Per vedere i temi chiari cambia tema dall\'Aspetto.',
                          style: TextStyle(color: AppColors.pureWhite.withValues(alpha: .6), fontSize: 12),
                        ),
                        const SizedBox(height: 18),
                        _OpacitySlider(
                          label: 'Temi chiari',
                          value: _light,
                          max: _max,
                          onChanged: (int v) => setState(() => _light = v),
                        ),
                        _OpacitySlider(
                          label: 'Temi scuri',
                          value: _dark,
                          max: _max,
                          onChanged: (int v) => setState(() => _dark = v),
                        ),
                        const SizedBox(height: 8),
                        Wrap(spacing: 10, runSpacing: 8, children: <Widget>[
                          FilledButton(
                            onPressed: changed && !_saving ? _save : null,
                            child: Text(_saving ? 'Salvo…' : 'Salva'),
                          ),
                          TextButton(
                            onPressed: _saving
                                ? null
                                : () => setState(() {
                                      _light = StudentLabSceneSettings.defaultLight;
                                      _dark = StudentLabSceneSettings.defaultDark;
                                    }),
                            child: Text(
                              'Valori consigliati (${StudentLabSceneSettings.defaultLight}% e ${StudentLabSceneSettings.defaultDark}%)',
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
    );
  }
}

class _OpacitySlider extends StatelessWidget {
  const _OpacitySlider({required this.label, required this.value, required this.max, required this.onChanged});

  final String label;
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(children: <Widget>[
      SizedBox(width: 110, child: Text(label, style: TextStyle(color: AppColors.pureWhite))),
      Expanded(
        child: Slider(
          value: value.clamp(0, max).toDouble(),
          min: 0,
          max: max.toDouble(),
          divisions: max,
          label: '$value%',
          onChanged: (double v) => onChanged(v.round()),
        ),
      ),
      SizedBox(
        width: 48,
        child: Text('$value%', textAlign: TextAlign.end, style: TextStyle(color: AppColors.pureWhite)),
      ),
    ]);
  }
}

/// Una schermata finta con due schede, con la scena sopra come nell'app.
class _Preview extends StatelessWidget {
  const _Preview({required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    Widget card(String title) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.brandNightBlue,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(title, style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700)),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(fit: StackFit.expand, children: <Widget>[
          ColoredBox(color: AppColors.darkElegance),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
              Row(children: <Widget>[Expanded(child: card('Esercitazione')), const SizedBox(width: 10), Expanded(child: card('Dispense'))]),
            ]),
          ),
          StudentLabSceneBackdrop(key: ValueKey<int>(percent), previewPercent: percent),
        ]),
      ),
    );
  }
}
