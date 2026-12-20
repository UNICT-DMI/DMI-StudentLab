// Lancia una sfida: scegli l'avversario e la materia (o «Casuale»), poi giochi subito.
// L'avversario ha 48 ore per rispondere. Server: POST /game/challenges (BE/routes/game_challenges.py).
import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../social/news/widgets/private_news_widgets.dart' show PrivateNewsStateView;
import '../../theme/nightTheme.dart';
import 'game_widgets.dart';
import 'my_challenges_page.dart';

/// Materia della sfida. Cultura generale: una materia oppure «casuale» (domande di materie diverse mescolate).
class ChallengeSubject {
  const ChallengeSubject({required this.department, required this.course, required this.subject, this.weight, this.questions});

  factory ChallengeSubject.fromMap(Map<String, dynamic> data) => ChallengeSubject(
        department: data['department']?.toString() ?? '',
        course: data['course']?.toString() ?? '',
        subject: data['subject']?.toString() ?? '',
        weight: data['weight'] as num?,
        questions: (data['questions'] as num?)?.toInt(),
      );

  /// Cultura generale: una materia o [randomSubject].
  factory ChallengeSubject.culture(String subject) => ChallengeSubject(
        department: cultureDepartment,
        course: cultureCourse,
        subject: subject,
        weight: 1,
        questions: 12,
      );

  static const String cultureDepartment = 'CULTURA';
  static const String cultureCourse = 'SUPERIORI';
  static const String randomSubject = 'casuale';

  final String department;
  final String course;
  final String subject;
  final num? weight;
  final int? questions;

  static const ChallengeSubject random = ChallengeSubject(department: '', course: '', subject: '');

  /// «Casuale» di cultura generale: il server mescola domande di materie diverse.
  static ChallengeSubject get cultureRandom => ChallengeSubject.culture(randomSubject);

  bool get isRandom => subject.isEmpty;

  bool get isCulture =>
      department.toUpperCase() == cultureDepartment && course.toUpperCase() == cultureCourse;

  bool get isCultureRandom => isCulture && subject == randomSubject;

  String get label {
    if (isCultureRandom) return 'Cultura generale';
    return subjectLabel(subject);
  }
}

/// Scelta della materia: risponde con la materia (anche di cultura generale), con «Casuale»
/// ([ChallengeSubject.random] = materie universitarie, [ChallengeSubject.cultureRandom] = cultura generale)
/// o con `null` se si chiude senza scegliere.
Future<ChallengeSubject?> showChallengeSubjectPicker(BuildContext context) => _openSheet(context, _SheetView.start);

/// «Casuale»: materie universitarie o cultura generale (chi non ha materie universitarie vede solo la seconda).
Future<ChallengeSubject?> showChallengeRandomPicker(BuildContext context) => _openSheet(context, _SheetView.random);

Future<ChallengeSubject?> _openSheet(BuildContext context, _SheetView view) {
  return showModalBottomSheet<ChallengeSubject>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.eleganceDeepNavy,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => _SubjectSheet(initialView: view),
  );
}

class _SubjectSheet extends StatefulWidget {
  const _SubjectSheet({required this.initialView});

  final _SheetView initialView;

  @override
  State<_SubjectSheet> createState() => _SubjectSheetState();
}

enum _SheetView { start, random, culture, subjects }

class _SubjectSheetState extends State<_SubjectSheet> {
  List<ChallengeSubject>? _subjects;
  List<Map<String, dynamic>>? _culture;
  String? _error;
  late _SheetView _view = widget.initialView;

  @override
  void initState() {
    super.initState();
    ApiService().getChallengeSubjects().then((List<Map<String, dynamic>> rows) {
      if (mounted) {
        setState(() => _subjects =
            rows.map(ChallengeSubject.fromMap).where((ChallengeSubject s) => !s.isCulture).toList());
      }
    }).catchError((Object error) {
      if (mounted) setState(() => _subjects = <ChallengeSubject>[]);
    });
    ApiService().getChallengeCultureSubjects().then((List<Map<String, dynamic>> rows) {
      if (mounted) setState(() => _culture = rows);
    }).catchError((Object error) {
      if (mounted) setState(() => _error = gameError(error, 'Materie non disponibili'));
    });
  }

  String get _title => switch (_view) {
        _SheetView.start => 'Materia',
        _SheetView.random => 'Casuale',
        _SheetView.culture => 'Cultura generale',
        _SheetView.subjects => 'Materia universitaria',
      };

  List<Widget> _tiles() {
    final List<ChallengeSubject> subjects = _subjects ?? const <ChallengeSubject>[];
    switch (_view) {
      case _SheetView.start:
        return <Widget>[
          _SubjectTile(
            icon: Icons.public_rounded,
            title: 'Cultura generale',
            subtitle: '',
            onTap: () => setState(() => _view = _SheetView.culture),
          ),
          _SubjectTile(
            icon: Icons.casino_outlined,
            title: 'Casuale',
            subtitle: '',
            onTap: () => subjects.isEmpty
                ? Navigator.of(context).pop(ChallengeSubject.cultureRandom)
                : setState(() => _view = _SheetView.random),
          ),
          if (subjects.isNotEmpty)
            _SubjectTile(
              icon: Icons.school_outlined,
              title: 'Materia universitaria',
              subtitle: '',
              onTap: () => setState(() => _view = _SheetView.subjects),
            ),
        ];
      case _SheetView.random:
        return <Widget>[
          if (subjects.isNotEmpty)
            _SubjectTile(
              icon: Icons.school_outlined,
              title: 'Materie universitarie',
              subtitle: '',
              onTap: () => Navigator.of(context).pop(ChallengeSubject.random),
            ),
          _SubjectTile(
            icon: Icons.public_rounded,
            title: 'Cultura generale',
            subtitle: '',
            onTap: () => Navigator.of(context).pop(ChallengeSubject.cultureRandom),
          ),
        ];
      case _SheetView.culture:
        return <Widget>[
          for (final Map<String, dynamic> m in _culture ?? const <Map<String, dynamic>>[])
            _SubjectTile(
              icon: Icons.menu_book_outlined,
              title: subjectLabel(m['subject']),
              subtitle: '12 domande · ×1',
              onTap: () => Navigator.of(context).pop(ChallengeSubject.culture(m['subject']?.toString() ?? '')),
            ),
        ];
      case _SheetView.subjects:
        return <Widget>[
          for (final ChallengeSubject s in subjects)
            _SubjectTile(
              icon: Icons.menu_book_outlined,
              title: s.label,
              subtitle: '${s.course.toUpperCase()} · ${s.questions ?? 12} domande · ${weightLabel(s.weight)}',
              onTap: () => Navigator.of(context).pop(s),
            ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool loading = _culture == null || _subjects == null;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 18, 20, 8),
            child: Row(children: <Widget>[
              if (_view != widget.initialView)
                IconButton(
                  onPressed: () => setState(() => _view = widget.initialView),
                  icon: Icon(Icons.arrow_back_rounded, color: AppColors.pureWhite.withValues(alpha: 0.7)),
                )
              else
                const SizedBox(width: 12),
              Expanded(
                child: Text(_title,
                    style: TextStyle(color: AppColors.pureWhite, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: AppColors.pureWhite.withValues(alpha: 0.7)),
              ),
            ]),
          ),
          Expanded(
            child: _error != null
                ? PrivateNewsStateView(icon: Icons.error_outline_rounded, title: 'Materie non disponibili', message: _error!)
                : loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 20), children: _tiles()),
          ),
        ]),
      ),
    );
  }
}

class _SubjectTile extends StatelessWidget {
  const _SubjectTile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.eleganceMidnight,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.12)),
          ),
          child: Row(children: <Widget>[
            Icon(icon, color: AppColors.skyBlue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(title, style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
                if (subtitle.isNotEmpty)
                  Text(subtitle,
                      style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 11.5)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.skyBlue),
          ]),
        ),
      ),
    );
  }
}

class LaunchChallengePage extends StatefulWidget {
  const LaunchChallengePage(
      {super.key, this.initialSubject, this.opponentId, this.opponentName, this.opponentRole});

  final ChallengeSubject? initialSubject;
  final int? opponentId;
  final String? opponentName;
  final String? opponentRole;

  @override
  State<LaunchChallengePage> createState() => _LaunchChallengePageState();
}

class _LaunchChallengePageState extends State<LaunchChallengePage> {
  final ApiService _api = ApiService();
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = <Map<String, dynamic>>[];
  bool _searching = false;
  Map<String, dynamic>? _opponent;
  ChallengeSubject? _subject;
  bool _random = false;
  // «Casuale»: materie universitarie (chi ne ha) o cultura generale.
  bool _hasUniversity = false;
  ChallengeSubject _randomKind = ChallengeSubject.cultureRandom;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    if (widget.opponentId != null) {
      _opponent = <String, dynamic>{
        'id': widget.opponentId,
        'name': widget.opponentName ?? '',
        'role': widget.opponentRole,
      };
    }
    _subject = widget.initialSubject;
    _random = widget.initialSubject == null;
    _api.getChallengeSubjects().then((List<Map<String, dynamic>> rows) {
      final bool university = rows.map(ChallengeSubject.fromMap).any((ChallengeSubject s) => !s.isCulture);
      if (mounted && university) {
        setState(() {
          _hasUniversity = true;
          _randomKind = ChallengeSubject.random;
        });
      }
    }).catchError((Object error) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onQuery(String value) {
    _debounce?.cancel();
    if (value.trim().length < 2) {
      setState(() => _results = <Map<String, dynamic>>[]);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value));
  }

  Future<void> _search(String value) async {
    setState(() => _searching = true);
    try {
      final List<Map<String, dynamic>> rows = await _api.searchChallengeOpponents(value);
      if (mounted && _query.text == value) setState(() => _results = rows);
    } catch (error) {
      _show(gameError(error, 'Ricerca non riuscita'));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _pickSubject() async {
    final ChallengeSubject? picked = await showChallengeSubjectPicker(context);
    if (!mounted || picked == null) return;
    setState(() {
      _random = picked.isRandom || picked.isCultureRandom;
      if (_random) {
        _randomKind = picked;
      } else {
        _subject = picked;
      }
    });
  }

  Future<void> _pickRandom() async {
    if (!_hasUniversity) {
      setState(() {
        _random = true;
        _randomKind = ChallengeSubject.cultureRandom;
      });
      return;
    }
    final ChallengeSubject? picked = await showChallengeRandomPicker(context);
    if (!mounted || picked == null) return;
    setState(() {
      _random = true;
      _randomKind = picked;
    });
  }

  Future<void> _launch() async {
    final int? opponentId = int.tryParse('${_opponent?['id']}');
    if (opponentId == null) return;
    setState(() => _sending = true);
    try {
      final ChallengeSubject? s = _random ? (_randomKind.isRandom ? null : _randomKind) : _subject;
      final Map<String, dynamic> data = await _api.createChallenge(
          opponentId: opponentId, department: s?.department, course: s?.course, subject: s?.subject);
      final Map<String, dynamic> attempt = Map<String, dynamic>.from(data['attempt'] as Map? ?? const <String, dynamic>{});
      if (!mounted) return;
      await openChallengeAttempt(context, attempt);
      if (!mounted) return;
      await Navigator.of(context)
          .pushReplacement(MaterialPageRoute<void>(builder: (_) => const MyChallengesPage()));
    } catch (error) {
      _show(gameError(error, 'Sfida non inviata'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: AppColors.brandNightBlue));
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = _opponent != null && (_random || _subject != null) && !_sending;
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: const Text('Lancia una sfida'),
      ),
      body: SafeArea(
        child: gameBody(LayoutBuilder(builder: (BuildContext context, BoxConstraints box) {
          final bool wide = box.maxWidth >= 720;
          final Widget opponent = _opponentSection();
          final Widget subject = _subjectSection();
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: <Widget>[
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Expanded(child: opponent),
                const SizedBox(width: 16),
                Expanded(child: subject),
              ])
            else ...<Widget>[opponent, const SizedBox(height: 18), subject],
            const SizedBox(height: 22),
            Align(
              alignment: wide ? Alignment.centerRight : Alignment.center,
              child: SizedBox(
                width: wide ? 260 : double.infinity,
                child: FilledButton.icon(
                  onPressed: ready ? _launch : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.socialBlue,
                    foregroundColor: AppColors.pureWhite,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.play_arrow_rounded),
                  label: const Text('Lancia e gioca'),
                ),
              ),
            ),
          ]);
        })),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: TextStyle(color: AppColors.pureWhite, fontSize: 15, fontWeight: FontWeight.w700)),
      );

  Widget _opponentSection() {
    final Map<String, dynamic>? chosen = _opponent;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
      _label('Avversario'),
      if (chosen != null)
        _PersonCard(name: chosen['name']?.toString() ?? '', subtitle: '', selected: true, role: chosen['role'],
            onTap: widget.opponentId != null ? null : () => setState(() => _opponent = null))
      else ...<Widget>[
        TextField(
          controller: _query,
          onChanged: _onQuery,
          style: TextStyle(color: AppColors.pureWhite),
          decoration: InputDecoration(
            hintText: 'Cerca per nome',
            hintStyle: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.42)),
            prefixIcon: Icon(Icons.search_rounded, color: AppColors.skyBlue),
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                : null,
            filled: true,
            fillColor: AppColors.brandNightBlue,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 12),
        for (final Map<String, dynamic> user in _results)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _PersonCard(
              name: user['name']?.toString() ?? '',
              subtitle: user['course']?.toString() ?? '',
              role: user['role'],
              selected: false,
              onTap: () => setState(() => _opponent = user),
            ),
          ),
      ],
    ]);
  }

  Widget _subjectSection() {
    final ChallengeSubject? s = _subject;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
      _label('Materia'),
      Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
        ChoiceChip(
          avatar: const Icon(Icons.casino_outlined, size: 18),
          label: Text(_random && _hasUniversity
              ? (_randomKind.isCultureRandom ? 'Casuale · Cultura generale' : 'Casuale · Materie universitarie')
              : 'Casuale'),
          selected: _random,
          onSelected: (_) => _pickRandom(),
        ),
        if (s != null)
          ChoiceChip(
            label: Text(s.label),
            selected: !_random,
            onSelected: (_) => setState(() => _random = false),
          ),
        ActionChip(
          avatar: const Icon(Icons.list_alt_rounded, size: 18),
          label: const Text('Scegli'),
          onPressed: _pickSubject,
        ),
      ]),
      if (!_random && s != null && s.weight != null) ...<Widget>[
        const SizedBox(height: 10),
        Text('${s.questions ?? 12} domande · ${weightLabel(s.weight)}',
            style: TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    ]);
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard(
      {required this.name, required this.subtitle, required this.selected, required this.onTap, this.role});

  final String name;
  final Object? role;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: selected ? AppColors.socialBlue.withValues(alpha: 0.12) : AppColors.eleganceMidnight,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
              color: selected
                  ? AppColors.socialBlue.withValues(alpha: 0.30)
                  : AppColors.skyBlue.withValues(alpha: 0.12)),
        ),
        child: Row(children: <Widget>[
          userAvatar(role),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
              if (subtitle.isNotEmpty)
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 11.5)),
            ]),
          ),
          if (selected)
            Icon(onTap == null ? Icons.check_circle_rounded : Icons.close_rounded, color: AppColors.skyBlue)
          else
            Icon(Icons.chevron_right_rounded, color: AppColors.skyBlue),
        ]),
      ),
    );
  }
}
