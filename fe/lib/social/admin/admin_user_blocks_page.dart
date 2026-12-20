// Blocchi tra utenti visti dagli admin: chi ha bloccato chi, quando e perché.
// L'admin può rimuovere un blocco per conto di chi l'aveva messo: lui riceve una notifica con il motivo.
// Server: BE/routes/admin_user_blocks.py.
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'academic_catalog_tools.dart' show catalogErrorText, disposeAfterDialog;

class AdminUserBlocksPage extends StatefulWidget {
  /// Se indicato, mostra solo i blocchi in cui questo utente ha bloccato o è stato bloccato.
  final int? userId;
  final String? userName;

  const AdminUserBlocksPage({super.key, this.userId, this.userName});

  @override
  State<AdminUserBlocksPage> createState() => _AdminUserBlocksPageState();
}

class _AdminUserBlocksPageState extends State<AdminUserBlocksPage> {
  final ApiService _api = ApiService();
  final TextEditingController _search = TextEditingController();
  List<Map<String, dynamic>> _blocks = [];
  bool _loading = true;
  int? _busyId;
  String? _error;
  int? _userId;

  @override
  void initState() {
    super.initState();
    _userId = widget.userId;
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
      final List<Map<String, dynamic>> rows = await _api.getAdminUserBlocks(userId: _userId);
      if (mounted) setState(() => _blocks = rows);
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Non è stato possibile caricare i blocchi'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static String _name(dynamic person) =>
      person is Map ? '${person['name'] ?? 'Utente'}' : 'Account eliminato';

  static String _email(dynamic person) => person is Map ? '${person['email'] ?? ''}' : '';

  List<Map<String, dynamic>> get _visible {
    final String q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _blocks;
    return _blocks.where((Map<String, dynamic> b) {
      final String text = [
        _name(b['blocker']), _email(b['blocker']), _name(b['blocked']), _email(b['blocked']), '${b['reason'] ?? ''}',
      ].join(' ').toLowerCase();
      return text.contains(q);
    }).toList();
  }

  Future<void> _unblock(Map<String, dynamic> block) async {
    final String blocker = _name(block['blocker']);
    final String blocked = _name(block['blocked']);
    final TextEditingController note = TextEditingController();
    String? error;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
          title: const Text('Sblocca per conto dell\'utente'),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                'Rimuovi il blocco che $blocker ha messo verso $blocked. $blocker riceve una notifica con il '
                'motivo che scrivi qui.',
                style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: 'Motivo dello sblocco',
                  hintText: 'es. Il blocco è stato messo per errore, come da tua segnalazione.',
                  errorText: error,
                  border: const OutlineInputBorder(),
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
            ElevatedButton.icon(
              onPressed: () {
                if (note.text.trim().length < 3) {
                  setLocal(() => error = 'Scrivi il motivo: lo legge chi aveva bloccato.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.amber,
                foregroundColor: AppColors.eleganceSoftNight,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Sblocca'),
            ),
          ],
        ),
      ),
    );
    final String text = note.text.trim();
    disposeAfterDialog(note);
    if (confirmed != true || !mounted) return;
    setState(() => _busyId = block['id'] as int);
    try {
      await _api.adminRemoveUserBlock(block['id'] as int, text);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Blocco rimosso. $blocker riceve una notifica.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(catalogErrorText(e, 'Non è stato possibile rimuovere il blocco'))));
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Blocchi tra utenti'),
        actions: [IconButton(tooltip: 'Aggiorna', icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Text(
              'Blocchi messi dagli utenti: chi ha bloccato chi, quando e perché. Il motivo è facoltativo e lo '
              'vedono solo gli amministratori.',
              style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.35),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Cerca per nome, email o motivo',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (_userId != null) ...[
              const SizedBox(height: 10),
              Wrap(children: [
                InputChip(
                  avatar: const Icon(Icons.person_outline_rounded, size: 16),
                  label: Text('Solo: ${widget.userName ?? 'utente #$_userId'}'),
                  onDeleted: () {
                    setState(() => _userId = null);
                    _load();
                  },
                ),
              ]),
            ],
            const SizedBox(height: 8),
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              Padding(padding: const EdgeInsets.only(top: 40), child: Text(_error!, textAlign: TextAlign.center))
            else if (_visible.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(child: Text('Nessun blocco.', style: TextStyle(color: AppColors.white60))),
              )
            else
              for (final Map<String, dynamic> block in _visible) _card(block),
          ],
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> block) {
    final String created = '${block['created_at'] ?? ''}';
    final String date = created.length >= 10
        ? '${created.substring(8, 10)}/${created.substring(5, 7)}/${created.substring(0, 4)}'
        : '';
    final String? reason = block['reason'] as String?;
    final bool busy = _busyId == block['id'];
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.redAccent.withOpacity(0.14)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _personRow(Icons.person_rounded, 'Ha bloccato', block['blocker']),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(Icons.block_rounded, size: 16, color: AppColors.redAccent),
            const SizedBox(width: 6),
            Text(date.isEmpty ? 'bloccato' : 'bloccato il $date',
                style: TextStyle(color: AppColors.redAccent, fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
        ),
        _personRow(Icons.person_off_outlined, 'Bloccato', block['blocked']),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.amber.withOpacity(0.04),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.amber.withOpacity(0.12)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.notes_rounded, size: 17, color: AppColors.amber),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                reason == null ? 'Nessun motivo indicato.' : 'Motivo: $reason',
                style: TextStyle(color: AppColors.white60, fontSize: 11, height: 1.4),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        if (busy)
          const LinearProgressIndicator()
        else
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _unblock(block),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.amber,
                side: BorderSide(color: AppColors.amber.withOpacity(0.40)),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.lock_open_rounded),
              label: Text('Sblocca per conto di ${_name(block['blocker'])}', overflow: TextOverflow.ellipsis),
            ),
          ),
      ]),
    );
  }

  Widget _personRow(IconData icon, String label, dynamic person) {
    final bool inactive = person is Map && person['is_active'] == false;
    return Row(children: [
      Icon(icon, size: 18, color: AppColors.white54),
      const SizedBox(width: 8),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_name(person),
              style: TextStyle(color: AppColors.pureWhite, fontSize: 14, fontWeight: FontWeight.bold)),
          Text(
            [label, if (_email(person).isNotEmpty) _email(person), if (inactive) 'account disattivato'].join(' · '),
            style: TextStyle(color: AppColors.white54, fontSize: 10.5),
          ),
        ]),
      ),
    ]);
  }
}

/// Riga nella scheda utente (Admin → Utenti): «Bloccato da N · Ha bloccato M», apre i blocchi dell'utente.
class AdminUserBlocksLine extends StatelessWidget {
  final int userId;
  final String userName;
  final Map<String, dynamic> counts;

  const AdminUserBlocksLine({super.key, required this.userId, required this.userName, required this.counts});

  @override
  Widget build(BuildContext context) {
    final int blockedBy = (counts['blocked_by'] as num?)?.toInt() ?? 0;
    final int blocking = (counts['blocking'] as num?)?.toInt() ?? 0;
    if (blockedBy == 0 && blocking == 0) return const SizedBox.shrink();
    final String text = [
      if (blockedBy > 0) 'Bloccato da $blockedBy ${blockedBy == 1 ? 'utente' : 'utenti'}',
      if (blocking > 0) 'Ha bloccato $blocking ${blocking == 1 ? 'utente' : 'utenti'}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => AdminUserBlocksPage(userId: userId, userName: userName))),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.redAccent.withOpacity(0.05),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.redAccent.withOpacity(0.16)),
          ),
          child: Row(children: [
            Icon(Icons.block_rounded, size: 16, color: AppColors.redAccent),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(color: AppColors.redAccent, fontSize: 11, fontWeight: FontWeight.w600))),
            Text('Vedi ›', style: TextStyle(color: AppColors.redAccent, fontSize: 11, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}
