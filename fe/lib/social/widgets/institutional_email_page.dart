// Profilo → Verifiche del profilo → Verifica (ateneo con dominio studenti, es. UNICT):
// lo studente scrive la parte prima della @, riceve un codice di 6 cifre e lo conferma.
// Dopo la conferma la richiesta passa agli amministratori. Restituisce true se l'email è confermata.
// Server: BE/routes/student_verifications.py (/me/email/send, /me/email/confirm).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import '../admin/academic_catalog_tools.dart' show catalogErrorText;

class InstitutionalEmailPage extends StatefulWidget {
  final List<String> domains;

  const InstitutionalEmailPage({super.key, required this.domains});

  @override
  State<InstitutionalEmailPage> createState() => _InstitutionalEmailPageState();
}

class _InstitutionalEmailPageState extends State<InstitutionalEmailPage> {
  final ApiService _api = ApiService();
  final TextEditingController _local = TextEditingController();
  final TextEditingController _code = TextEditingController();
  late String _domain = widget.domains.first;
  String? _sentTo;
  bool _busy = false;
  bool _done = false;
  String? _error;
  int _resendIn = 0;
  int _expiresIn = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _local.dispose();
    _code.dispose();
    super.dispose();
  }

  void _startTimer(int resend, int expires) {
    _timer?.cancel();
    setState(() {
      _resendIn = resend;
      _expiresIn = expires;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_resendIn > 0) _resendIn--;
        if (_expiresIn > 0) _expiresIn--;
      });
      if (_resendIn == 0 && _expiresIn == 0) timer.cancel();
    });
  }

  Future<void> _send() async {
    if (_local.text.trim().isEmpty) {
      setState(() => _error = 'Scrivi la parte prima della @.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data = await _api.sendInstitutionalEmailCode(_local.text.trim(), _domain);
      if (!mounted) return;
      setState(() => _sentTo = '${data['sent_to'] ?? '•••@$_domain'}');
      _startTimer((data['resend_in'] as num? ?? 45).toInt(), (data['expires_in'] as num? ?? 900).toInt());
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Codice non inviato.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    if (_code.text.trim().length != 6) {
      setState(() => _error = 'Il codice ha 6 cifre.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.confirmInstitutionalEmailCode(_code.text.trim());
      if (!mounted) return;
      _timer?.cancel();
      setState(() => _done = true);
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e, 'Codice non confermato.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  ButtonStyle get _primary => ElevatedButton.styleFrom(
        backgroundColor: AppColors.greenAccent,
        foregroundColor: AppColors.eleganceSoftNight,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );

  Widget _card({required String title, String? subtitle, required List<Widget> children}) {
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
        Text(title, style: TextStyle(color: AppColors.pureWhite, fontSize: 17, fontWeight: FontWeight.bold)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle, style: TextStyle(color: AppColors.white70, fontSize: 13, height: 1.4)),
        ],
        const SizedBox(height: 12),
        ...children,
      ]),
    );
  }

  String _mmss(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) Navigator.of(context).pop(_done);
      },
      child: Scaffold(
        backgroundColor: AppColors.darkElegance,
        appBar: AppBar(title: const Text('Email dell\'ateneo')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (_done)
                _card(
                  title: 'Email confermata',
                  subtitle: 'La richiesta è passata agli amministratori. Ti avvisiamo appena è approvata, '
                      'o se serve qualche altra informazione.',
                  children: [
                    Icon(Icons.verified_outlined, size: 44, color: AppColors.greenAccent),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        style: _primary,
                        child: const Text('Fatto'),
                      ),
                    ),
                  ],
                )
              else ...[
                _card(
                  title: 'La tua email dell\'ateneo',
                  subtitle: 'Scrivi solo la parte prima della @.',
                  children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: TextField(
                          controller: _local,
                          enabled: !_busy,
                          autocorrect: false,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.domains.length == 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text('@$_domain',
                              style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w600)),
                        )
                      else
                        DropdownButton<String>(
                          value: _domain,
                          items: widget.domains
                              .map((String d) => DropdownMenuItem<String>(value: d, child: Text('@$d')))
                              .toList(),
                          onChanged: _busy ? null : (String? v) => setState(() => _domain = v ?? _domain),
                        ),
                    ]),
                    const SizedBox(height: 8),
                    Text('Il codice può finire in Posta indesiderata.',
                        style: TextStyle(color: AppColors.white54, fontSize: 12)),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _busy || _resendIn > 0 ? null : _send,
                        style: _primary,
                        icon: const Icon(Icons.mail_outline_rounded),
                        label: Text(_sentTo == null
                            ? 'Invia il codice'
                            : _resendIn > 0
                                ? 'Invia di nuovo tra $_resendIn s'
                                : 'Invia di nuovo'),
                      ),
                    ),
                  ],
                ),
                if (_sentTo != null)
                  _card(
                    title: 'Inserisci il codice',
                    subtitle: 'Inviato a $_sentTo${_expiresIn > 0 ? ' · scade tra ${_mmss(_expiresIn)}' : ''}',
                    children: [
                      TextField(
                        controller: _code,
                        enabled: !_busy,
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                        style: const TextStyle(fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.bold),
                        decoration: const InputDecoration(border: OutlineInputBorder(), counterText: ''),
                        onSubmitted: (_) => _confirm(),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _busy ? null : _confirm,
                          style: _primary,
                          icon: const Icon(Icons.verified_outlined),
                          label: const Text('Conferma'),
                        ),
                      ),
                    ],
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(_error!, style: TextStyle(color: AppColors.redAccent)),
                  ),
                if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
