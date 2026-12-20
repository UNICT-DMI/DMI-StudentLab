// Profilo → Verifiche del profilo → Rispondi: lo studente invia i dati chiesti dall'amministratore
// (percorso, matricola, email istituzionale) e fino a 3 file (PDF, JPG, PNG). Restituisce true se inviata.
// Server: BE/routes/student_verifications.py (GET /me, POST /me/reply).
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import '../admin/academic_catalog_tools.dart' show catalogErrorText;
import '../admin/admin_student_verifications_page.dart' show VerificationThread;
import 'identity_document_check.dart';

class StudentVerificationReplyPage extends StatefulWidget {
  const StudentVerificationReplyPage({super.key});

  @override
  State<StudentVerificationReplyPage> createState() => _StudentVerificationReplyPageState();
}

class _StudentVerificationReplyPageState extends State<StudentVerificationReplyPage> {
  final ApiService _api = ApiService();
  final TextEditingController _matricola = TextEditingController();
  final TextEditingController _university = TextEditingController();
  final TextEditingController _department = TextEditingController();
  final TextEditingController _course = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _message = TextEditingController();
  final List<(String, Uint8List)> _files = <(String, Uint8List)>[];
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  static const int _maxFiles = 3;
  static const int _maxBytes = 5 * 1024 * 1024;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _matricola, _university, _department, _course, _email, _message,
    ]) {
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
      final Map<String, dynamic> data = await _api.getMyStudentVerification();
      if (!mounted) return;
      final Map<String, dynamic> profile =
          data['profile'] is Map ? Map<String, dynamic>.from(data['profile'] as Map) : <String, dynamic>{};
      setState(() {
        _data = data;
        _university.text = '${profile['university'] ?? ''}';
        _department.text = '${profile['department'] ?? ''}';
        _course.text = '${profile['course'] ?? ''}';
      });
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Verifica non disponibile.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Set<String> get _items {
    final Map<String, dynamic>? request =
        _data?['request'] is Map ? Map<String, dynamic>.from(_data!['request'] as Map) : null;
    return (request?['items'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map item) => '${item['key']}')
        .toSet();
  }

  Future<void> _pick() async {
    final FilePickerResult? result = await FilePicker.pickFiles(
      withData: true,
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const <String>['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (result == null || !mounted) return;
    final List<String> problems = <String>[];
    setState(() {
      for (final PlatformFile file in result.files) {
        final Uint8List? bytes = file.bytes;
        if (bytes == null) continue;
        if (_files.length >= _maxFiles) {
          problems.add('Puoi allegare al massimo $_maxFiles file.');
          break;
        }
        if (mentionsIdentityDocument(file.name)) {
          problems.add(identityDocumentMessage);
          continue;
        }
        if (bytes.length > _maxBytes) {
          problems.add('${file.name}: ogni file può essere al massimo di 5 MB.');
          continue;
        }
        _files.add((file.name, bytes));
      }
      _error = problems.isEmpty ? null : problems.toSet().join('\n');
    });
  }

  Future<void> _send() async {
    if (mentionsIdentityDocument(_message.text)) {
      setState(() => _error = identityDocumentMessage);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _api.replyStudentVerification(<String, String>{
        'message': _message.text.trim(),
        'matricola': _matricola.text.trim(),
        'university': _university.text.trim(),
        'department': _department.text.trim(),
        'course': _course.text.trim(),
        'institutional_email': _email.text.trim(),
      }, _files);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Risposta inviata.')));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = catalogErrorText(e, 'Risposta non inviata.');
        });
      }
    }
  }

  Widget _input(TextEditingController controller, String label, {String? hint, TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        enabled: !_sending,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), isDense: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? data = _data;
    final Map<String, dynamic>? request =
        data?['request'] is Map ? Map<String, dynamic>.from(data!['request'] as Map) : null;
    final List<Map<String, dynamic>> messages = (data?['messages'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map m) => Map<String, dynamic>.from(m))
        .toList();
    final Set<String> items = _items;
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(title: const Text('Verifica del profilo')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  if (request == null)
                    Text(_error ?? 'Non ci sono richieste a cui rispondere.',
                        style: TextStyle(color: AppColors.white70))
                  else ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.blueAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('StudentLab ti chiede alcune informazioni',
                            style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('${request['body'] ?? ''}', style: TextStyle(color: AppColors.white70, height: 1.4)),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    if (items.contains('path')) ...[
                      Text('Percorso accademico', style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      _input(_university, 'Ateneo'),
                      _input(_department, 'Dipartimento (se c\'è)'),
                      _input(_course, 'Corso di laurea', hint: 'es. Ingegneria industriale (L-9)'),
                    ],
                    if (items.contains('matricola'))
                      _input(_matricola, 'Matricola', hint: 'Solo lettere e numeri'),
                    if (items.contains('institutional_email'))
                      _input(_email, 'Email istituzionale', keyboard: TextInputType.emailAddress),
                    if (items.contains('certificate') || items.contains('other')) ...[
                      Text('Allegati (PDF, JPG o PNG · max 5 MB · max $_maxFiles)',
                          style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      for (int i = 0; i < _files.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.attach_file, color: AppColors.white70),
                          title: Text(_files[i].$1, style: TextStyle(color: AppColors.pureWhite)),
                          subtitle: Text('${(_files[i].$2.length / 1024).ceil()} KB',
                              style: TextStyle(color: AppColors.white54)),
                          trailing: IconButton(
                            tooltip: 'Togli',
                            onPressed: _sending ? null : () => setState(() => _files.removeAt(i)),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      if (_files.length < _maxFiles)
                        OutlinedButton.icon(
                          onPressed: _sending ? null : _pick,
                          icon: const Icon(Icons.add),
                          label: const Text('Aggiungi file'),
                        ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _message,
                      enabled: !_sending,
                      maxLines: 3,
                      maxLength: 1500,
                      decoration: const InputDecoration(
                        labelText: 'Messaggio (facoltativo)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    Text(
                      'I file li vedono solo gli amministratori e vengono cancellati 90 giorni dopo la decisione, '
                      'insieme alla matricola. Il percorso aggiorna anche il tuo profilo.',
                      style: TextStyle(color: AppColors.white54, fontSize: 11.5, height: 1.4),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(_error!, style: TextStyle(color: AppColors.redAccent)),
                      ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: _sending ? null : _send,
                        child: Text(_sending ? 'Invio…' : 'Invia risposta'),
                      ),
                    ),
                  ],
                  if (messages.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text('Storico', style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700)),
                    VerificationThread(messages: messages, adminView: false),
                  ],
                ]),
              ),
            ),
    );
  }
}
