// Admin → Studenti da verificare: dati della richiesta, conversazione con lo studente (richieste,
// risposte, allegati) e azioni Verifica / Chiedi informazioni / Rifiuta.
// Server: BE/routes/student_verifications.py.
import 'package:flutter/material.dart';

import '../../material/admin/drive_file_preview.dart';
import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import '../widgets/identity_document_check.dart';
import 'academic_catalog_tools.dart' show catalogErrorText, disposeAfterDialog;

const Map<String, String> _stateLabels = <String, String>{
  'pending': 'Da verificare',
  'info_requested': 'Attendo lo studente',
  'answered': 'Risposta arrivata',
};

Color _stateColor(String state) {
  switch (state) {
    case 'answered':
      return AppColors.blueAccent;
    case 'info_requested':
      return AppColors.white54;
    default:
      return AppColors.amber;
  }
}

String _date(String? iso) {
  final DateTime? value = DateTime.tryParse(iso ?? '')?.toLocal();
  if (value == null) return '';
  const List<String> months = <String>['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];
  return '${value.day} ${months[value.month - 1]}';
}

String _size(int bytes) =>
    bytes >= 1024 * 1024 ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB' : '${(bytes / 1024).ceil()} KB';

const Map<String, String> _answerLabels = <String, String>{
  'matricola': 'Matricola',
  'university': 'Ateneo',
  'department': 'Dipartimento',
  'course': 'Corso',
  'institutional_email': 'Email istituzionale',
};

/// Conversazione della verifica: usata qui e nella pagina dello studente.
class VerificationThread extends StatelessWidget {
  final List<Map<String, dynamic>> messages;
  final bool adminView;

  const VerificationThread({super.key, required this.messages, this.adminView = true});

  @override
  Widget build(BuildContext context) {
    final ApiService api = ApiService();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final Map<String, dynamic> message in messages)
        Builder(builder: (BuildContext context) {
          final String kind = '${message['kind']}';
          final bool fromStudent = kind == 'reply';
          final bool system = kind == 'decision' || kind == 'system';
          final Map<String, dynamic> answers =
              message['answers'] is Map ? Map<String, dynamic>.from(message['answers'] as Map) : <String, dynamic>{};
          final List<Map<String, dynamic>> items = (message['items'] as List? ?? const <dynamic>[])
              .whereType<Map>()
              .map((Map item) => Map<String, dynamic>.from(item))
              .toList();
          final List<Map<String, dynamic>> files = (message['attachments'] as List? ?? const <dynamic>[])
              .whereType<Map>()
              .map((Map item) => Map<String, dynamic>.from(item))
              .toList();
          return Container(
            margin: EdgeInsets.only(top: 8, left: fromStudent ? 28 : 0, right: fromStudent || system ? 0 : 28),
            padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
            decoration: BoxDecoration(
              color: system
                  ? AppColors.white10
                  : fromStudent
                      ? AppColors.blueAccent.withValues(alpha: 0.14)
                      : AppColors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                [message['author_name'] ?? '', _date(message['created_at'] as String?)]
                    .where((Object? v) => '$v'.isNotEmpty)
                    .join(' · '),
                style: TextStyle(color: AppColors.white54, fontSize: 11),
              ),
              if ('${message['body'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 3),
                SelectableText('${message['body']}',
                    style: TextStyle(color: AppColors.pureWhite, fontSize: 13, height: 1.4)),
              ],
              if (items.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final Map<String, dynamic> item in items)
                  Text('• ${item['label']}', style: TextStyle(color: AppColors.white70, fontSize: 12.5)),
                if (message['due_at'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Entro il ${_date(message['due_at'] as String?)}',
                        style: TextStyle(color: AppColors.white54, fontSize: 11.5)),
                  ),
              ],
              if (answers.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final MapEntry<String, dynamic> entry in answers.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: SelectableText.rich(TextSpan(children: [
                      TextSpan(
                          text: '${_answerLabels[entry.key] ?? entry.key}: ',
                          style: TextStyle(color: AppColors.white60, fontSize: 12.5)),
                      TextSpan(
                          text: '${entry.value}',
                          style: TextStyle(color: AppColors.pureWhite, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ])),
                  ),
              ],
              for (final Map<String, dynamic> file in files)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Material(
                    color: AppColors.eleganceSoftNight,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: file['deleted'] == true
                          ? null
                          : () => showDriveFilePreview(
                                context,
                                load: () => api.downloadVerificationAttachment('${file['url']}'),
                                name: '${file['name'] ?? 'allegato'}',
                                mimeType: '${file['content_type'] ?? 'application/octet-stream'}',
                              ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        child: Row(children: [
                          Icon(
                            '${file['content_type']}' == 'application/pdf'
                                ? Icons.picture_as_pdf_outlined
                                : Icons.image_outlined,
                            size: 18,
                            color: AppColors.white70,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('${file['name'] ?? 'allegato'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: AppColors.pureWhite, fontSize: 12.5)),
                          ),
                          Text(
                            file['deleted'] == true ? 'cancellato' : _size((file['size'] as num? ?? 0).toInt()),
                            style: TextStyle(color: AppColors.white54, fontSize: 11),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          );
        }),
    ]);
  }
}

class AdminStudentVerificationsPage extends StatefulWidget {
  const AdminStudentVerificationsPage({super.key});

  @override
  State<AdminStudentVerificationsPage> createState() => _AdminStudentVerificationsPageState();
}

class _AdminStudentVerificationsPageState extends State<AdminStudentVerificationsPage> {
  final ApiService _api = ApiService();
  List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];
  Map<String, dynamic> _counts = <String, dynamic>{};
  Map<String, String> _catalog = <String, String>{};
  String? _filter;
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
      final Map<String, dynamic> data = await _api.getStudentVerificationRequests();
      if (!mounted) return;
      setState(() {
        _items = (data['items'] as List? ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map row) => Map<String, dynamic>.from(row))
            .toList();
        _counts = data['counts'] is Map ? Map<String, dynamic>.from(data['counts'] as Map) : <String, dynamic>{};
        _catalog = data['items_catalog'] is Map
            ? (data['items_catalog'] as Map).map((Object? k, Object? v) => MapEntry('$k', '$v'))
            : <String, String>{};
      });
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Impossibile caricare le richieste.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _approve(Map<String, dynamic> item) async {
    try {
      await _api.decideStudentVerification(item['id'] as int, true);
      _snack('Profilo verificato.');
      await _load();
    } catch (e) {
      _snack(catalogErrorText(e, 'Impossibile aggiornare la richiesta.'));
    }
  }

  Future<void> _reject(Map<String, dynamic> item) async {
    final TextEditingController reason = TextEditingController();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Rifiuta la verifica'),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: reason,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Motivo (lo legge lo studente)',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Rifiuta')),
        ],
      ),
    );
    final String text = reason.text.trim();
    disposeAfterDialog(reason);
    if (confirmed != true) return;
    try {
      await _api.decideStudentVerification(item['id'] as int, false, reason: text);
      _snack('Richiesta rifiutata.');
      await _load();
    } catch (e) {
      _snack(catalogErrorText(e, 'Impossibile aggiornare la richiesta.'));
    }
  }

  Future<void> _ask(Map<String, dynamic> item) async {
    final String name = '${item['first_name'] ?? ''} ${item['last_name'] ?? ''}'.trim();
    final Set<String> selected = <String>{
      if ('${item['course'] ?? ''}'.trim().isEmpty) 'path',
      'certificate',
    };
    final TextEditingController message = TextEditingController(
      text: 'Ciao ${item['first_name'] ?? ''}, per verificare il tuo profilo ci servono questi dati. '
          'Nel certificato puoi coprire le informazioni che non servono.',
    );
    int days = 14;
    String? error;
    bool sending = false;
    final bool? sent = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) {
          final bool blocked = mentionsIdentityDocument(message.text);
          return AlertDialog(
            title: Text('Chiedi informazioni a $name'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Riceve una notifica e un\'email; risponde dall\'app.',
                      style: TextStyle(color: AppColors.white60, fontSize: 12)),
                  const SizedBox(height: 8),
                  for (final MapEntry<String, String> option in _catalog.entries)
                    CheckboxListTile(
                      value: selected.contains(option.key),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(option.value),
                      onChanged: sending
                          ? null
                          : (bool? v) => setLocal(() => v == true ? selected.add(option.key) : selected.remove(option.key)),
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: message,
                    maxLines: 4,
                    maxLength: 1500,
                    enabled: !sending,
                    onChanged: (_) => setLocal(() {}),
                    decoration: InputDecoration(
                      labelText: 'Messaggio',
                      border: const OutlineInputBorder(),
                      errorText: blocked ? identityDocumentMessage : error,
                      errorMaxLines: 4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(children: [
                    Text('Entro', style: TextStyle(color: AppColors.white70)),
                    const SizedBox(width: 12),
                    DropdownButton<int>(
                      value: days,
                      items: const <int>[7, 14, 30]
                          .map((int d) => DropdownMenuItem<int>(value: d, child: Text('$d giorni')))
                          .toList(),
                      onChanged: sending ? null : (int? v) => setLocal(() => days = v ?? days),
                    ),
                  ]),
                  Text('Scaduto il termine senza risposta, la richiesta si chiude da sola.',
                      style: TextStyle(color: AppColors.white54, fontSize: 11.5)),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: sending ? null : () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
              FilledButton(
                onPressed: sending || blocked || selected.isEmpty
                    ? null
                    : () async {
                        if (message.text.trim().length < 3) {
                          setLocal(() => error = 'Scrivi un messaggio per lo studente.');
                          return;
                        }
                        setLocal(() {
                          sending = true;
                          error = null;
                        });
                        try {
                          await _api.askStudentVerificationInfo(
                              item['id'] as int, selected.toList(), message.text.trim(), days);
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        } catch (e) {
                          setLocal(() {
                            sending = false;
                            error = catalogErrorText(e, 'Richiesta non inviata.');
                          });
                        }
                      },
                child: Text(sending ? 'Invio…' : 'Invia richiesta'),
              ),
            ],
          );
        },
      ),
    );
    disposeAfterDialog(message);
    if (sent == true) {
      _snack('Richiesta inviata a $name.');
      await _load();
    }
  }

  Widget _chip(String? state, String label) {
    final bool selected = _filter == state;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _filter = state),
    );
  }

  // Stesso stile di Admin → Verifica percorsi (admin_academic_paths_page.dart).
  Widget _infoRow(IconData icon, String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        Icon(icon, size: 20, color: AppColors.amber),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: AppColors.white54, fontSize: 13)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(value,
              textAlign: TextAlign.right,
              style: TextStyle(color: valueColor ?? AppColors.white70, fontSize: 13.5, fontWeight: FontWeight.w500)),
        ),
      ]),
    );
  }

  Widget _pill(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _smallBadge(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: AppColors.amber.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(9)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: AppColors.amber),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  ButtonStyle _outlined(Color color) => OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.40)),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );

  Widget _card(Map<String, dynamic> item) {
    final String state = '${item['status']}';
    final Map<String, dynamic>? email =
        item['institutional_email'] is Map ? Map<String, dynamic>.from(item['institutional_email'] as Map) : null;
    final List<Map<String, dynamic>> messages = (item['messages'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map m) => Map<String, dynamic>.from(m))
        .toList();
    String text(String key) => '${item[key] ?? ''}'.trim();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.white10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.account_balance_outlined, color: AppColors.amber, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${item['first_name'] ?? ''} ${item['last_name'] ?? ''}'.trim(),
                  style: TextStyle(color: AppColors.pureWhite, fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text('Utente #${item['id']}', style: TextStyle(color: AppColors.white54, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (email != null)
                  _pill(Icons.mark_email_read_outlined, 'Email ateneo confermata', AppColors.greenAccent),
                _pill(
                  state == 'answered'
                      ? Icons.mark_chat_read_outlined
                      : state == 'info_requested'
                          ? Icons.hourglass_bottom_rounded
                          : Icons.schedule_rounded,
                  _stateLabels[state] ?? state,
                  _stateColor(state),
                ),
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Divider(height: 1, color: AppColors.white10),
        const SizedBox(height: 6),
        _infoRow(Icons.account_balance_outlined, 'Ateneo', text('university').isEmpty ? 'Non indicato' : text('university'),
            valueColor: text('university').isEmpty ? AppColors.redAccent : null),
        if (text('department').isNotEmpty) _infoRow(Icons.domain_outlined, 'Dipartimento', text('department')),
        _infoRow(Icons.school_outlined, 'Corso', text('course').isEmpty ? 'Non indicato' : text('course'),
            valueColor: text('course').isEmpty ? AppColors.redAccent : null),
        _infoRow(Icons.alternate_email_rounded, 'Email',
            '${text('email')}${item['email_verified'] == true ? ' ✓' : ''}'),
        if (email != null) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            _smallBadge(Icons.verified_outlined, '${email['domain']} ✓'),
            _smallBadge(Icons.event_outlined, _date(email['verified_at'] as String?)),
          ]),
        ],
        if (messages.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Richieste e risposte',
              style: TextStyle(color: AppColors.pureWhite, fontSize: 13.5, fontWeight: FontWeight.w700)),
          VerificationThread(messages: messages),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _approve(item),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.greenAccent,
                foregroundColor: AppColors.eleganceSoftNight,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Verifica'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _reject(item),
              style: _outlined(AppColors.redAccent),
              icon: const Icon(Icons.close_rounded),
              label: const Text('Rifiuta'),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _ask(item),
            style: _outlined(AppColors.amber),
            icon: const Icon(Icons.reply_rounded),
            label: Text(messages.any((Map<String, dynamic> m) => m['kind'] == 'request')
                ? 'Chiedi altro'
                : 'Chiedi informazioni'),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> visible = _filter == null
        ? _items
        : _filter == 'email'
            ? _items.where((Map<String, dynamic> i) => i['institutional_email'] is Map).toList()
            : _items.where((Map<String, dynamic> i) => i['status'] == _filter).toList();
    final int withEmail = _items.where((Map<String, dynamic> i) => i['institutional_email'] is Map).length;
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(title: const Text('Studenti da verificare'), actions: [
        IconButton(tooltip: 'Aggiorna', onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: AppColors.pureWhite)))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.all(16), children: [
                        Wrap(spacing: 8, runSpacing: 6, children: [
                          _chip(null, 'Tutte · ${_items.length}'),
                          if (withEmail > 0) _chip('email', 'Email ateneo ✓ · $withEmail'),
                          for (final MapEntry<String, String> state in _stateLabels.entries)
                            _chip(state.key, '${state.value} · ${_counts[state.key] ?? 0}'),
                        ]),
                        const SizedBox(height: 12),
                        if (visible.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 60),
                            child: Center(
                              child: Text('Nessuna richiesta.', style: TextStyle(color: AppColors.white70)),
                            ),
                          )
                        else
                          for (final Map<String, dynamic> item in visible) _card(item),
                      ]),
                    ),
                  ),
                ),
    );
  }
}
