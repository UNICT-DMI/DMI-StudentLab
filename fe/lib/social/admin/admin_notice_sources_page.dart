import 'package:flutter/material.dart';

import '../../services/notice_sources_api_service.dart';
import '../../theme/nightTheme.dart';

/// Admin → Istituzione → Fonti degli avvisi.
///
/// Ogni fonte è la pagina elenco di un sito ufficiale (news di ateneo, avvisi di
/// un corso, avvisi dei docenti di un corso). Lo script orario legge le fonti
/// attive da qui; l'app usa sigle e nomi per i filtri delle news.
/// Aggiungere un corso o un dipartimento = aggiungere le sue due pagine elenco
/// (avvisi del corso e avvisi dei docenti). Una fonte non si cancella: si
/// disattiva, così gli avvisi già importati restano.
class AdminNoticeSourcesPage extends StatefulWidget {
  const AdminNoticeSourcesPage({super.key});

  @override
  State<AdminNoticeSourcesPage> createState() => _AdminNoticeSourcesPageState();
}

class _AdminNoticeSourcesPageState extends State<AdminNoticeSourcesPage> {
  final NoticeSourcesApiService _api = NoticeSourcesApiService();

  List<NoticeSource> _items = <NoticeSource>[];
  bool _loading = true;
  String? _error;
  int? _busyId;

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
      final List<NoticeSource> items = await _api.list();
      if (!mounted) return;
      setState(() {
        _items = items;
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

  void _message(String text) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggle(NoticeSource s) async {
    setState(() => _busyId = s.id);
    try {
      await _api.setActive(s.id, !s.isActive);
      if (!mounted) return;
      setState(() => _busyId = null);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyId = null);
      _message(e.toString());
    }
  }

  Future<void> _add() async {
    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (_) => _NewSourceDialog(api: _api),
    );
    if (saved == true && mounted) {
      _message('Fonte aggiunta. Gli avvisi arriveranno alla prossima sincronizzazione (ogni ora).');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        title: const Text('Fonti degli avvisi'),
        actions: <Widget>[
          IconButton(tooltip: 'Aggiorna', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: AppColors.skyBlue,
        foregroundColor: AppColors.darkElegance,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Aggiungi fonte'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: _body(),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return Center(child: CircularProgressIndicator(color: AppColors.skyBlue));
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: AppColors.white70)),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('Riprova')),
          ]),
        ),
      );
    }
    // Raggruppa per ateneo › dipartimento › corso.
    final Map<String, List<NoticeSource>> groups = <String, List<NoticeSource>>{};
    for (final NoticeSource s in _items) {
      final String key = s.kind == 'ateneo'
          ? s.university
          : '${s.university} › ${s.departmentName ?? s.department ?? ''} › ${s.courseName ?? s.course ?? ''}';
      groups.putIfAbsent(key, () => <NoticeSource>[]).add(s);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: <Widget>[
          Text(
            'Ogni fonte è la pagina elenco di un sito ufficiale. Lo script orario legge le fonti attive; '
            'per un nuovo corso aggiungi le sue due pagine: avvisi del corso e avvisi dei docenti.',
            style: TextStyle(color: AppColors.white54, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 16),
          if (_items.isEmpty)
            Text('Nessuna fonte. Finché la tabella è vuota si usano le fonti di partenza (DMI e DSBGA).',
                style: TextStyle(color: AppColors.white70)),
          for (final MapEntry<String, List<NoticeSource>> g in groups.entries) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8, left: 2),
              child: Text(g.key, style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700)),
            ),
            for (final NoticeSource s in g.value) _tile(s),
          ],
        ],
      ),
    );
  }

  Widget _tile(NoticeSource s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.10)),
      ),
      child: Row(children: <Widget>[
        Icon(s.kind == 'docente' ? Icons.cast_for_education_outlined : Icons.rss_feed_rounded,
            color: s.isActive ? AppColors.skyBlue : AppColors.white38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(s.kindLabel,
                style: TextStyle(color: s.isActive ? AppColors.pureWhite : AppColors.white54, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(s.listingUrl, style: TextStyle(color: AppColors.white54, fontSize: 11)),
          ]),
        ),
        _busyId == s.id
            ? Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.skyBlue)),
              )
            : Switch(
                value: s.isActive,
                activeTrackColor: AppColors.availableGreen,
                onChanged: (_) => _toggle(s),
              ),
      ]),
    );
  }
}

class _NewSourceDialog extends StatefulWidget {
  final NoticeSourcesApiService api;
  const _NewSourceDialog({required this.api});

  @override
  State<_NewSourceDialog> createState() => _NewSourceDialogState();
}

class _NewSourceDialogState extends State<_NewSourceDialog> {
  final TextEditingController _university = TextEditingController(text: 'Università di Catania');
  final TextEditingController _department = TextEditingController();
  final TextEditingController _departmentName = TextEditingController();
  final TextEditingController _course = TextEditingController();
  final TextEditingController _courseName = TextEditingController();
  final TextEditingController _url = TextEditingController(text: 'https://');
  String _kind = 'corso';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _university, _department, _departmentName, _course, _courseName, _url,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      String? clean(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
      await widget.api.create(
        kind: _kind,
        university: _university.text.trim(),
        listingUrl: _url.text.trim(),
        department: _kind == 'ateneo' ? null : clean(_department),
        departmentName: _kind == 'ateneo' ? null : clean(_departmentName),
        course: _kind == 'ateneo' ? null : clean(_course),
        courseName: _kind == 'ateneo' ? null : clean(_courseName),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  InputDecoration _field(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: TextStyle(color: AppColors.white70),
        hintStyle: TextStyle(color: AppColors.white38),
        filled: true,
        fillColor: AppColors.brandNightBlue,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      );

  Widget _text(TextEditingController c, String label, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          enabled: !_saving,
          style: TextStyle(color: AppColors.pureWhite),
          decoration: _field(label, hint: hint),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bool ateneo = _kind == 'ateneo';
    return AlertDialog(
      backgroundColor: AppColors.eleganceDeepNavy,
      title: Text('Nuova fonte', style: TextStyle(color: AppColors.pureWhite)),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
            Wrap(spacing: 8, children: <Widget>[
              for (final MapEntry<String, String> k in const <String, String>{
                'corso': 'Avvisi del corso',
                'docente': 'Avvisi dei docenti',
                'ateneo': 'News di ateneo',
              }.entries)
                ChoiceChip(
                  label: Text(k.value),
                  selected: _kind == k.key,
                  onSelected: _saving ? null : (_) => setState(() => _kind = k.key),
                ),
            ]),
            const SizedBox(height: 12),
            _text(_university, 'Ateneo'),
            if (!ateneo) ...<Widget>[
              _text(_department, 'Sigla del dipartimento', hint: 'DMI'),
              _text(_departmentName, 'Nome del dipartimento', hint: 'Dipartimento di Matematica e Informatica'),
              _text(_course, 'Codice del corso', hint: 'L-31'),
              _text(_courseName, 'Nome del corso', hint: 'Informatica L-31'),
            ],
            _text(_url, 'Pagina elenco (https)', hint: 'https://web.dmi.unict.it/corsi/l-31/avvisi'),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_error!, style: TextStyle(color: AppColors.adminCoral, fontSize: 12)),
              ),
          ]),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Annulla')),
        TextButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Salvataggio…' : 'Aggiungi', style: TextStyle(color: AppColors.skyBlue)),
        ),
      ],
    );
  }
}
