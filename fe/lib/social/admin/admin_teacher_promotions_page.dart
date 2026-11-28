import 'package:flutter/material.dart';

import 'package:fe/services/teacher_promotion_api_service.dart';
import 'package:fe/theme/nightTheme.dart';

/// Admin → «Promozioni a docente»: richieste degli studenti che chiedono di
/// diventare docenti.
///
/// Approva → l'utente diventa docente verificato e le materie indicate
/// diventano insegnamenti verificati (tutto in un'unica operazione sul server).
/// Rifiuta → resta studente; la nota spiega il motivo e la vede nel profilo.
class AdminTeacherPromotionsPage extends StatefulWidget {
  const AdminTeacherPromotionsPage({super.key});

  @override
  State<AdminTeacherPromotionsPage> createState() => _AdminTeacherPromotionsPageState();
}

class _AdminTeacherPromotionsPageState extends State<AdminTeacherPromotionsPage> {
  final TeacherPromotionApiService _api = TeacherPromotionApiService();

  static const Map<String, String> _filters = <String, String>{
    'pending': 'In attesa',
    'approved': 'Approvate',
    'rejected': 'Rifiutate',
    'all': 'Tutte',
  };

  String _status = 'pending';
  List<TeacherPromotionRequest> _items = <TeacherPromotionRequest>[];
  bool _loading = true;
  int? _busyId;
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
      final List<TeacherPromotionRequest> items = await _api.adminList(status: _status);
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

  Future<void> _decide(TeacherPromotionRequest r, bool approve) async {
    final TextEditingController note = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.eleganceDeepNavy,
        title: Text(approve ? 'Approva promozione' : 'Rifiuta promozione',
            style: TextStyle(color: AppColors.pureWhite)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text(
            approve
                ? '${r.userName ?? 'L’utente'} diventerà docente verificato e avrà l’Area docente con '
                    '${r.subjects.length == 1 ? 'la materia indicata' : 'le ${r.subjects.length} materie indicate'}.'
                : '${r.userName ?? 'L’utente'} resterà studente. Scrivi il motivo: lo vedrà nel suo profilo.',
            style: TextStyle(color: AppColors.white70, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            maxLines: 3,
            maxLength: 2000,
            style: TextStyle(color: AppColors.pureWhite),
            decoration: InputDecoration(
              hintText: approve ? 'Nota (facoltativa)' : 'Motivo',
              hintStyle: TextStyle(color: AppColors.white38),
              filled: true,
              fillColor: AppColors.brandNightBlue,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
            ),
          ),
        ]),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annulla')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(approve ? 'Approva' : 'Rifiuta',
                style: TextStyle(color: approve ? AppColors.availableGreen : AppColors.adminCoral)),
          ),
        ],
      ),
    );
    final String text = note.text.trim();
    note.dispose();
    if (ok != true || !mounted) return;
    if (!approve && text.isEmpty) {
      _message('Scrivi il motivo del rifiuto.');
      return;
    }
    setState(() => _busyId = r.id);
    try {
      await _api.adminDecide(r.id, approve: approve, note: text.isEmpty ? null : text);
      if (!mounted) return;
      _message(approve ? 'Promozione approvata.' : 'Promozione rifiutata.');
      setState(() => _busyId = null);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyId = null);
      _message(e.toString());
    }
  }

  void _message(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  String _date(DateTime? d) {
    if (d == null) return '';
    final DateTime l = d.toLocal();
    return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        title: const Text('Promozioni a docente'),
        actions: <Widget>[
          IconButton(tooltip: 'Aggiorna', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(children: <Widget>[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Row(
                  children: _filters.entries
                      .map((MapEntry<String, String> e) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(e.value),
                              selected: _status == e.key,
                              selectedColor: AppColors.skyBlue.withValues(alpha: 0.25),
                              backgroundColor: AppColors.eleganceMidnight,
                              labelStyle: TextStyle(color: AppColors.pureWhite),
                              onSelected: (_) {
                                if (_status == e.key) return;
                                setState(() => _status = e.key);
                                _load();
                              },
                            ),
                          ))
                      .toList(),
                ),
              ),
              Expanded(child: _body()),
            ]),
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
    if (_items.isEmpty) {
      return Center(child: Text('Nessuna richiesta.', style: TextStyle(color: AppColors.white54)));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, int i) => _card(_items[i]),
      ),
    );
  }

  Widget _card(TeacherPromotionRequest r) {
    final bool busy = _busyId == r.id;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.12)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          Icon(Icons.cast_for_education_rounded, color: AppColors.teacherIndigo),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(r.userName ?? 'Utente', style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700)),
              Text(
                <String>[if ((r.userEmail ?? '').isNotEmpty) r.userEmail!, _date(r.createdAt)]
                    .where((String s) => s.isNotEmpty)
                    .join(' · '),
                style: TextStyle(color: AppColors.white54, fontSize: 12),
              ),
            ]),
          ),
          _statusBadge(r.status),
        ]),
        const SizedBox(height: 10),
        ...r.subjects.map((TeacherPromotionSubject s) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: <Widget>[
                Icon(Icons.menu_book_outlined, size: 16, color: AppColors.skyBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.pathLabel.isEmpty ? s.subjectName : '${s.subjectName} · ${s.pathLabel}',
                    style: TextStyle(color: AppColors.pureWhite, fontSize: 13),
                  ),
                ),
              ]),
            )),
        if ((r.institutionalEmail ?? '').isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text('Email istituzionale: ${r.institutionalEmail}', style: TextStyle(color: AppColors.white70, fontSize: 12)),
        ],
        if ((r.note ?? '').isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text('Nota: ${r.note}', style: TextStyle(color: AppColors.white70, fontSize: 12, height: 1.35)),
        ],
        if ((r.decisionNote ?? '').isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text('Decisione: ${r.decisionNote}', style: TextStyle(color: AppColors.white54, fontSize: 12)),
        ],
        if (r.isPending) ...<Widget>[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: <Widget>[
            OutlinedButton.icon(
              onPressed: busy ? null : () => _decide(r, false),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.adminCoral,
                side: BorderSide(color: AppColors.adminCoral.withValues(alpha: 0.5)),
              ),
              icon: const Icon(Icons.close_rounded),
              label: const Text('Rifiuta'),
            ),
            ElevatedButton.icon(
              onPressed: busy ? null : () => _decide(r, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.availableGreen,
                foregroundColor: AppColors.pureWhite,
              ),
              icon: busy
                  ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.pureWhite))
                  : const Icon(Icons.check_rounded),
              label: const Text('Approva'),
            ),
          ]),
        ],
      ]),
    );
  }

  Widget _statusBadge(String status) {
    final (String label, Color color) = switch (status) {
      'pending' => ('In attesa', AppColors.pendingAmber),
      'approved' => ('Approvata', AppColors.availableGreen),
      'rejected' => ('Rifiutata', AppColors.adminCoral),
      _ => ('Annullata', AppColors.white54),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}
