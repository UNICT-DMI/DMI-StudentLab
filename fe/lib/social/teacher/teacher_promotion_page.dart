import 'package:flutter/material.dart';

import 'package:fe/services/teacher_promotion_api_service.dart';
import 'package:fe/social/social_models.dart';
import 'package:fe/social/widgets/teacher_assignment_page.dart';
import 'package:fe/theme/nightTheme.dart';

/// «Diventa docente»: lo studente chiede di essere promosso a docente.
///
/// Flusso:
/// 1. sceglie le materie che insegna (stesso selettore degli insegnamenti:
///    ateneo → dipartimento → corso → materia → edizione);
/// 2. aggiunge, se vuole, l'email istituzionale e una nota per la verifica;
/// 3. invia: resta studente finché un admin non decide (Admin Panel →
///    «Promozioni a docente»). Durante la verifica nome, email e password non
///    si possono cambiare;
/// 4. se approvata diventa docente verificato, con l'Area docente e gli
///    insegnamenti già confermati.
class TeacherPromotionPage extends StatefulWidget {
  const TeacherPromotionPage({super.key});

  @override
  State<TeacherPromotionPage> createState() => _TeacherPromotionPageState();
}

class _ChosenSubject {
  final SocialSubject subject;
  final SubjectOffering? offering;
  const _ChosenSubject(this.subject, this.offering);

  String get key => '${subject.id}:${offering?.id}';
}

class _TeacherPromotionPageState extends State<TeacherPromotionPage> {
  final TeacherPromotionApiService _api = TeacherPromotionApiService();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  TeacherPromotionRequest? _current;
  final List<_ChosenSubject> _chosen = <_ChosenSubject>[];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final TeacherPromotionRequest? current = await _api.getMine();
      if (!mounted) return;
      setState(() {
        _current = current;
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

  Future<void> _addSubject() async {
    final Object? result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(builder: (_) => const TeacherAssignmentEditorPage(selectOnly: true)),
    );
    if (!mounted || result is! Map) return;
    final Object? subject = result['subject'];
    if (subject is! SocialSubject) return;
    final Object? offering = result['offering'];
    final _ChosenSubject chosen = _ChosenSubject(subject, offering is SubjectOffering ? offering : null);
    if (_chosen.any((_ChosenSubject c) => c.key == chosen.key)) {
      _message('Questa materia è già nell’elenco.');
      return;
    }
    if (_chosen.length >= 20) {
      _message('Puoi indicare al massimo 20 materie.');
      return;
    }
    setState(() => _chosen.add(chosen));
  }

  Future<void> _submit() async {
    if (_chosen.isEmpty) {
      _message('Aggiungi almeno una materia che insegni.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final TeacherPromotionRequest request = await _api.submit(
        subjects: _chosen.map((_ChosenSubject c) => (subjectId: c.subject.id, offeringId: c.offering?.id)).toList(),
        institutionalEmail: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
        note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _current = request;
        _chosen.clear();
        _sending = false;
      });
      _message('Richiesta inviata. Ti avviseremo quando sarà verificata.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _sending = false;
      });
    }
  }

  Future<void> _cancel() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.eleganceDeepNavy,
        title: Text('Annulla la richiesta', style: TextStyle(color: AppColors.pureWhite)),
        content: Text(
          'La richiesta di diventare docente verrà ritirata. Potrai inviarne una nuova quando vuoi.',
          style: TextStyle(color: AppColors.white70, height: 1.4),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Indietro')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Annulla richiesta', style: TextStyle(color: AppColors.adminCoral)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _sending = true);
    try {
      await _api.cancelMine();
      if (!mounted) return;
      setState(() => _sending = false);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString();
      });
    }
  }

  void _message(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final TeacherPromotionRequest? current = _current;
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        title: const Text('Diventa docente'),
      ),
      body: SafeArea(
        child: _loading
            ? Center(child: CircularProgressIndicator(color: AppColors.skyBlue))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: <Widget>[
                      _intro(),
                      const SizedBox(height: 16),
                      if (_error != null) ...<Widget>[_errorCard(_error!), const SizedBox(height: 16)],
                      if (current != null && current.isPending)
                        _pendingCard(current)
                      else ...<Widget>[
                        if (current != null) ...<Widget>[_lastDecisionCard(current), const SizedBox(height: 16)],
                        _form(),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _panel({required Widget child, Color? border}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.eleganceMidnight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: (border ?? AppColors.skyBlue).withValues(alpha: 0.18)),
        ),
        child: child,
      );

  Widget _intro() => _panel(
        border: AppColors.teacherIndigo,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Icon(Icons.cast_for_education_rounded, color: AppColors.teacherIndigo, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Se insegni una o più materie, chiedi di diventare docente. Un amministratore StudentLab '
              'verifica la richiesta: se la conferma, il tuo profilo diventa docente e si apre l’Area docente '
              'con le materie indicate. Per una materia si è docente o studente, non entrambi.',
              style: TextStyle(color: AppColors.white70, height: 1.45, fontSize: 13),
            ),
          ),
        ]),
      );

  Widget _errorCard(String text) => _panel(
        border: AppColors.adminCoral,
        child: Row(children: <Widget>[
          Icon(Icons.info_outline_rounded, color: AppColors.adminCoral),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: AppColors.pureWhite, height: 1.35))),
        ]),
      );

  Widget _subjectsList(List<TeacherPromotionSubject> subjects) => Column(
        children: subjects
            .map((TeacherPromotionSubject s) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.menu_book_outlined, color: AppColors.skyBlue),
                  title: Text(s.subjectName, style: TextStyle(color: AppColors.pureWhite)),
                  subtitle: s.pathLabel.isEmpty ? null : Text(s.pathLabel, style: TextStyle(color: AppColors.white54)),
                ))
            .toList(),
      );

  Widget _pendingCard(TeacherPromotionRequest r) => _panel(
        border: AppColors.pendingAmber,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Row(children: <Widget>[
            Icon(Icons.hourglass_top_rounded, color: AppColors.pendingAmber),
            const SizedBox(width: 8),
            Text('Richiesta in verifica',
                style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 15)),
          ]),
          const SizedBox(height: 6),
          Text(
            'Durante la verifica nome, cognome, email e password non si possono modificare.',
            style: TextStyle(color: AppColors.white54, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 10),
          _subjectsList(r.subjects),
          if ((r.institutionalEmail ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Email istituzionale: ${r.institutionalEmail}',
                  style: TextStyle(color: AppColors.white70, fontSize: 12)),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _sending ? null : _cancel,
              icon: Icon(Icons.close_rounded, color: AppColors.adminCoral),
              label: Text('Annulla richiesta', style: TextStyle(color: AppColors.adminCoral)),
            ),
          ),
        ]),
      );

  Widget _lastDecisionCard(TeacherPromotionRequest r) {
    final bool rejected = r.status == 'rejected';
    final String title = switch (r.status) {
      'approved' => 'Richiesta approvata',
      'rejected' => 'Richiesta non approvata',
      _ => 'Richiesta annullata',
    };
    return _panel(
      border: rejected ? AppColors.adminCoral : AppColors.white54,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text(title, style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700)),
        if ((r.decisionNote ?? '').isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(r.decisionNote!, style: TextStyle(color: AppColors.white70, height: 1.35)),
        ],
        const SizedBox(height: 6),
        Text('Puoi inviare una nuova richiesta qui sotto.', style: TextStyle(color: AppColors.white54, fontSize: 12)),
      ]),
    );
  }

  InputDecoration _field(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: TextStyle(color: AppColors.white70),
        hintStyle: TextStyle(color: AppColors.white38),
        filled: true,
        fillColor: AppColors.brandNightBlue,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );

  Widget _form() => _panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          Text('Materie che insegni',
              style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 4),
          Text('Ateneo → dipartimento → corso → anno → materia.',
              style: TextStyle(color: AppColors.white54, fontSize: 12)),
          const SizedBox(height: 8),
          if (_chosen.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Nessuna materia aggiunta.', style: TextStyle(color: AppColors.white54)),
            ),
          ..._chosen.map((_ChosenSubject c) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.menu_book_outlined, color: AppColors.skyBlue),
                title: Text(c.subject.name, style: TextStyle(color: AppColors.pureWhite)),
                subtitle: Text(
                  <String>[
                    if (c.subject.course.isNotEmpty) c.subject.course,
                    if (c.subject.studyYear != null) '${c.subject.studyYear}° anno',
                    if (c.offering != null && c.offering!.channel.isNotEmpty) 'canale ${c.offering!.channel}',
                  ].join(' · '),
                  style: TextStyle(color: AppColors.white54),
                ),
                trailing: IconButton(
                  tooltip: 'Togli',
                  icon: Icon(Icons.close_rounded, color: AppColors.white54),
                  onPressed: _sending ? null : () => setState(() => _chosen.remove(c)),
                ),
              )),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _sending ? null : _addSubject,
              icon: Icon(Icons.add_rounded, color: AppColors.skyBlue),
              label: Text('Aggiungi materia', style: TextStyle(color: AppColors.skyBlue)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emailController,
            enabled: !_sending,
            keyboardType: TextInputType.emailAddress,
            style: TextStyle(color: AppColors.pureWhite),
            decoration: _field('Email istituzionale (facoltativa)', hint: 'nome.cognome@unict.it'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            enabled: !_sending,
            minLines: 2,
            maxLines: 5,
            maxLength: 2000,
            style: TextStyle(color: AppColors.pureWhite),
            decoration: _field('Nota per la verifica (facoltativa)',
                hint: 'Es. ruolo, anno accademico, pagina docente sul sito del dipartimento'),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _sending ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.teacherIndigo,
                foregroundColor: AppColors.pureWhite,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: _sending
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.pureWhite),
                    )
                  : const Icon(Icons.send_rounded),
              label: const Text('Invia richiesta'),
            ),
          ),
        ]),
      );
}
