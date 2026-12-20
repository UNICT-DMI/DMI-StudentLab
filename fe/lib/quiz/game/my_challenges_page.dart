// Le mie sfide (stile chess.com): da giocare, in attesa e storico con esito e punti.
// Tocca una sfida per il dettaglio: giocarla (con la tua materia o «Casuale») o rifiutarla.
// Server: GET /game/challenges, /game/challenges/{id}, /play, /decline, /game/settings.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../social/news/widgets/private_news_widgets.dart' show PrivateNewsStateView;
import '../../theme/nightTheme.dart';
import 'game_widgets.dart';
import 'challenge_result_page.dart';
import 'challenge_setup_page.dart';
import 'guest_challenges_page.dart';
import 'launch_challenge_page.dart';


class MyChallengesPage extends StatefulWidget {
  const MyChallengesPage({super.key, this.initialSubject});

  final ChallengeSubject? initialSubject;

  @override
  State<MyChallengesPage> createState() => _MyChallengesPageState();
}

class _MyChallengesPageState extends State<MyChallengesPage> {
  final ApiService _api = ApiService();
  List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;
  String _filter = 'all';
  int _guestToPlay = 0;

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
      final Map<String, dynamic> data = await _api.getMyChallenges();
      unawaited(_loadGuests());
      if (!mounted) return;
      setState(() {
        _items = (data['challenges'] as List? ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map item) => Map<String, dynamic>.from(item))
            .toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = gameError(error, 'Sfide non disponibili');
        _loading = false;
      });
    }
  }

  Future<void> _loadGuests() async {
    try {
      final List<Map<String, dynamic>> items = await GuestChallengeApi.received();
      if (mounted) setState(() => _guestToPlay = items.where((Map<String, dynamic> c) => c['to_play'] == true).length);
    } catch (_) {}
  }

  Future<void> _openGuests() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const GuestChallengesReceivedPage()),
    );
    if (mounted) _load();
  }

  bool _toPlay(Map<String, dynamic> c) => c['to_play'] == true;

  bool _waiting(Map<String, dynamic> c) =>
      !_toPlay(c) && (c['status'] == 'pending' || c['status'] == 'playing');

  List<Map<String, dynamic>> get _visible {
    switch (_filter) {
      case 'play':
        return _items.where(_toPlay).toList();
      case 'waiting':
        return _items.where(_waiting).toList();
      case 'won':
        return _items.where((Map<String, dynamic> c) => c['result'] == 'win').toList();
      case 'lost':
        return _items.where((Map<String, dynamic> c) => c['result'] == 'loss').toList();
      default:
        return _items;
    }
  }

  Future<void> _open(Map<String, dynamic> challenge) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ChallengeDetailPage(challengeId: int.parse('${challenge['id']}')),
    ));
    if (mounted) _load();
  }

  Future<void> _launch() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ChallengeSetupPage(initialSubject: widget.initialSubject),
    ));
    if (mounted) _load();
  }

  Future<void> _settings() async {
    bool? accept;
    try {
      accept = await _api.getAcceptChallenges();
    } catch (error) {
      _show(gameError(error, 'Impostazioni non disponibili'));
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) => AlertDialog(
          backgroundColor: AppColors.eleganceDeepNavy,
          title: Text('Impostazioni sfide', style: TextStyle(color: AppColors.pureWhite, fontSize: 17)),
          content: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: accept ?? true,
            title: Text('Ricevi sfide', style: TextStyle(color: AppColors.pureWhite)),
            onChanged: (bool value) async {
              setLocal(() => accept = value);
              try {
                await _api.setAcceptChallenges(value);
              } catch (error) {
                setLocal(() => accept = !value);
                _show(gameError(error, 'Impostazioni non salvate'));
              }
            },
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Chiudi')),
          ],
        ),
      ),
    );
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: AppColors.brandNightBlue));
  }

  @override
  Widget build(BuildContext context) {
    final int toPlay = _items.where(_toPlay).length;
    final int waiting = _items.where(_waiting).length;
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: const Text('Le mie sfide'),
        actions: <Widget>[
          IconButton(tooltip: 'Impostazioni', onPressed: _settings, icon: const Icon(Icons.tune_rounded)),
          IconButton(
              tooltip: 'Aggiorna', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _launch,
        backgroundColor: AppColors.socialBlue,
        foregroundColor: AppColors.pureWhite,
        icon: const Icon(Icons.sports_kabaddi_outlined),
        label: const Text('Lancia una sfida'),
      ),
      body: SafeArea(
        child: gameBody(Column(children: <Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(children: <Widget>[
              _chip('all', 'Tutte'),
              _chip('play', toPlay > 0 ? 'Da giocare · $toPlay' : 'Da giocare'),
              _chip('waiting', waiting > 0 ? 'In attesa · $waiting' : 'In attesa'),
              _chip('won', 'Vinte'),
              _chip('lost', 'Perse'),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  avatar: const Icon(Icons.person_outline_rounded, size: 18),
                  label: Text(_guestToPlay > 0 ? 'Ospiti · $_guestToPlay' : 'Ospiti'),
                  onPressed: _openGuests,
                ),
              ),
            ]),
          ),
          Expanded(child: _body()),
        ])),
      ),
    );
  }

  Widget _chip(String value, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _filter == value,
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return PrivateNewsStateView(
          icon: Icons.error_outline_rounded, title: 'Sfide non disponibili', message: _error!,
          actionLabel: 'Riprova', onAction: _load);
    }
    final List<Map<String, dynamic>> items = _visible;
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: const <Widget>[
          SizedBox(height: 110),
          PrivateNewsStateView(icon: Icons.sports_kabaddi_outlined, title: 'Nessuna sfida', message: ''),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (BuildContext context, int index) => const SizedBox(height: 10),
        itemBuilder: (BuildContext context, int index) =>
            ChallengeRow(challenge: items[index], onTap: () => _open(items[index])),
      ),
    );
  }
}

/// Riga stile chess.com: esito, avversario, materia e punteggio, punti guadagnati.
class ChallengeRow extends StatelessWidget {
  const ChallengeRow({super.key, required this.challenge, required this.onTap});

  final Map<String, dynamic> challenge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> other = Map<String, dynamic>.from(challenge['other'] as Map? ?? const <String, dynamic>{});
    final String name = other['name']?.toString() ?? 'Utente';
    final String status = challenge['status']?.toString() ?? '';
    final String? result = challenge['result']?.toString();
    final bool toPlay = challenge['to_play'] == true;
    final Map? subject = (challenge['my_subject'] ?? challenge['other_subject']) as Map?;
    final String subjectName = subjectLabel(subject?['subject']);
    final int? mine = (challenge['my_points'] as num?)?.toInt();
    final int? theirs = (challenge['other_points'] as num?)?.toInt();

    late final String mark;
    late final Color color;
    String detail;
    if (toPlay) {
      mark = '▶';
      color = AppColors.skyBlue;
      detail = status == 'playing' ? 'da completare' : 'tocca a te · ${hoursLeft(challenge['expires_at']?.toString())}';
    } else if (status == 'pending' || status == 'playing') {
      mark = '…';
      color = AppColors.amber;
      detail = 'tocca a ${name.split(' ').first} · ${hoursLeft(challenge['expires_at']?.toString())}';
    } else if (status == 'declined' || status == 'cancelled') {
      mark = '–';
      color = AppColors.pureWhite.withValues(alpha: 0.4);
      detail = status == 'declined' ? 'rifiutata' : 'annullata';
    } else {
      mark = result == 'win' ? 'V' : result == 'loss' ? 'P' : '=';
      color = result == 'win' ? AppColors.greenAccent : result == 'loss' ? AppColors.redAccent : AppColors.pureWhite.withValues(alpha: 0.6);
      detail = status == 'expired'
          ? (challenge['role'] == 'challenger' ? 'non ha giocato' : 'non giocata')
          : '${mine ?? 0}–${theirs ?? 0}';
      detail = '$detail · ${relativeDay((challenge['completed_at'] ?? challenge['created_at'])?.toString())}';
    }
    final String line = subjectName.isEmpty ? detail : '$subjectName · $detail';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: toPlay ? AppColors.socialBlue.withValues(alpha: 0.12) : AppColors.eleganceMidnight,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
              color: toPlay ? AppColors.socialBlue.withValues(alpha: 0.30) : AppColors.skyBlue.withValues(alpha: 0.12)),
        ),
        child: Row(children: <Widget>[
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
            child: Text(mark, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          const SizedBox(width: 10),
          userAvatar(other['role']),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 3),
              Text(line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 11.5)),
            ]),
          ),
          if (mine != null) ...<Widget>[
            const SizedBox(width: 8),
            Text(mine >= 0 ? '+$mine' : '$mine',
                style: TextStyle(
                    color: mine >= 0 ? AppColors.amber : AppColors.redAccent, fontWeight: FontWeight.w800, fontSize: 15)),
          ],
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: AppColors.skyBlue),
        ]),
      ),
    );
  }
}

class ChallengeDetailPage extends StatefulWidget {
  const ChallengeDetailPage({super.key, required this.challengeId});

  final int challengeId;

  @override
  State<ChallengeDetailPage> createState() => _ChallengeDetailPageState();
}

class _ChallengeDetailPageState extends State<ChallengeDetailPage> {
  final ApiService _api = ApiService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic> data = await _api.getChallenge(widget.challengeId);
      if (mounted) setState(() => _data = data);
    } catch (error) {
      if (mounted) setState(() => _error = gameError(error, 'Sfida non disponibile'));
    }
  }

  Future<void> _play({bool choose = false}) async {
    final Map<String, dynamic>? data = _data;
    if (data == null) return;
    ChallengeSubject? subject;
    if (choose) {
      subject = await showChallengeSubjectPicker(context);
      if (subject == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final ChallengeSubject? s = subject == null || subject.isRandom ? null : subject;
      final Map<String, dynamic> result = await _api.playChallenge(widget.challengeId,
          department: s?.department, course: s?.course, subject: s?.subject);
      if (!mounted) return;
      await openChallengeAttempt(context, Map<String, dynamic>.from(result['attempt'] as Map? ?? const <String, dynamic>{}));
      if (mounted) await _load();
      if (mounted) await _review();
    } catch (error) {
      _show(gameError(error, 'Sfida non disponibile'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Esito da rivedere, con i punti che compaiono uno alla volta.
  Future<void> _review() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ChallengeResultPage(challengeId: widget.challengeId),
    ));
    if (mounted) await _load();
  }

  String _proposalText(Map config) {
    final String mode = config['mode'] == 'materia' ? 'Materia' : 'Casuale';
    final String scope = switch (config['scope']) {
      'universita' => 'Università',
      'tutti' => 'Cultura generale e università',
      _ => 'Cultura generale',
    };
    final List<String> parts = <String>[mode, scope];
    if (config['mode'] != 'materia') {
      if (config['pick'] == 'pari_peso') parts.add('Pari peso');
    } else {
      final List<String> subjects = (config['selections'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((Map s) => subjectLabel(s['subject']))
          .where((String s) => s.isNotEmpty)
          .toList();
      if (subjects.isNotEmpty) parts.add(subjects.join(', '));
    }
    return parts.join(' · ');
  }

  Future<void> _startProposal(Future<Map<String, dynamic>> Function() call) async {
    setState(() => _busy = true);
    try {
      final Map<String, dynamic> result = await call();
      if (!mounted) return;
      await openChallengeAttempt(context, Map<String, dynamic>.from(result['attempt'] as Map? ?? const <String, dynamic>{}));
      if (mounted) await _load();
      if (mounted) await _review();
    } catch (error) {
      _show(gameError(error, 'Sfida non disponibile'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _counter(Map<String, dynamic> data) async {
    final Map other = data['other'] as Map? ?? const <String, dynamic>{};
    final int? otherId = int.tryParse('${other['id']}');
    if (otherId == null) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ChallengeSetupPage(
        opponentId: otherId,
        opponentName: other['name']?.toString(),
        opponentRole: other['role']?.toString(),
        counterChallengeId: widget.challengeId,
      ),
    ));
    if (mounted) await _load();
  }

  /// Sfida ricevuta con una proposta: accetta (stesse domande), cambia proposta o rifiuta.
  List<Widget> _proposalActions(Map<String, dynamic> data) {
    final Map config = data['config'] as Map;
    final ButtonStyle filled = FilledButton.styleFrom(
      backgroundColor: AppColors.greenAccent.withValues(alpha: 0.18),
      foregroundColor: AppColors.greenAccent,
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );
    final ButtonStyle outlined = OutlinedButton.styleFrom(
      foregroundColor: AppColors.skyBlue,
      side: BorderSide(color: AppColors.skyBlue.withValues(alpha: 0.5)),
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );
    return <Widget>[
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.eleganceMidnight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.35)),
        ),
        child: Row(children: <Widget>[
          Icon(config['mode'] == 'materia' ? Icons.menu_book_rounded : Icons.casino_outlined, color: AppColors.skyBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${_proposalText(config)} · 12 domande',
                style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 13.5)),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
          onPressed: _busy ? null : () => _startProposal(() => _api.acceptChallengeProposal(widget.challengeId)),
          style: filled,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Accetta')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
          onPressed: _busy ? null : () => _counter(data),
          style: outlined,
          icon: const Icon(Icons.swap_horiz_rounded),
          label: const Text('Cambia proposta')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _busy ? null : _decline,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.redAccent,
          side: BorderSide(color: AppColors.redAccent.withValues(alpha: 0.5)),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        ),
        icon: const Icon(Icons.close_rounded),
        label: const Text('Rifiuta'),
      ),
    ];
  }


  Future<void> _decline() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.eleganceDeepNavy,
        title: Text('Rifiutare la sfida?', style: TextStyle(color: AppColors.pureWhite, fontSize: 17)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annulla')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Rifiuta', style: TextStyle(color: AppColors.redAccent)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _api.declineChallenge(widget.challengeId);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      _show(gameError(error, 'Sfida non rifiutata'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: AppColors.brandNightBlue));
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? data = _data;
    final String name = (data?['other'] as Map?)?['name']?.toString() ?? 'Sfida';
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: Text(name),
      ),
      body: SafeArea(
        child: _error != null
            ? PrivateNewsStateView(icon: Icons.error_outline_rounded, title: 'Sfida non disponibile', message: _error!)
            : data == null
                ? const Center(child: CircularProgressIndicator())
                : gameBody(ListView(padding: const EdgeInsets.all(16), children: <Widget>[
                    _scoreboard(data, name),
                    const SizedBox(height: 16),
                    ..._actions(data),
                  ]), maxWidth: 720),
      ),
    );
  }

  Widget _scoreboard(Map<String, dynamic> data, String name) {
    final String status = data['status']?.toString() ?? '';
    final String? result = data['result']?.toString();
    final String headline = switch (status) {
      'completed' || 'expired' => result == 'win' ? 'Hai vinto' : result == 'loss' ? 'Hai perso' : 'Pareggio',
      'declined' => 'Sfida rifiutata',
      'cancelled' => 'Sfida annullata',
      'countered' => 'Proposta cambiata',
      _ => data['to_play'] == true ? 'Tocca a te' : 'In attesa di ${name.split(' ').first}',
    };
    final Color color = result == 'win'
        ? AppColors.greenAccent
        : result == 'loss'
            ? AppColors.redAccent
            : AppColors.skyBlue;
    final String left = status == 'pending' ? hoursLeft(data['expires_at']?.toString()) : '';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(children: <Widget>[
        Text(headline, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
        if (left.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(left, style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 12)),
        ],
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Expanded(child: _side('Tu', data['my_subject'] as Map?, data['my_points'], data['my_correct'], mine: true)),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Text('–', style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.4), fontSize: 22)),
          ),
          Expanded(
              child: _side(name, data['other_subject'] as Map?, data['other_points'], data['other_correct'],
                  role: (data['other'] as Map?)?['role'])),
        ]),
      ]),
    );
  }

  Widget _side(String who, Map? subject, Object? points, Object? correct, {bool mine = false, Object? role}) {
    final int? value = (points as num?)?.toInt();
    final num? weight = subject?['weight'] as num?;
    final int? questions = (subject?['questions'] as num?)?.toInt();
    return Column(children: <Widget>[
      mine ? myAvatar(radius: 22) : userAvatar(role, radius: 22),
      const SizedBox(height: 6),
      Text(who,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 13)),
      const SizedBox(height: 6),
      Text(value == null ? '—' : '$value',
          style: TextStyle(
              color: value != null && value < 0 ? AppColors.redAccent : AppColors.amber,
              fontSize: 26,
              fontWeight: FontWeight.w800)),
      if (correct != null && questions != null)
        Text('$correct/$questions corrette',
            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 11.5)),
      if (subject != null) ...<Widget>[
        const SizedBox(height: 4),
        Text('${subjectLabel(subject['subject'])} · ${weightLabel(weight)}',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 11)),
      ],
    ]);
  }

  List<Widget> _actions(Map<String, dynamic> data) {
    if (data['to_play'] != true) {
      return <Widget>[
        if (data['can_review'] == true)
          OutlinedButton.icon(
            onPressed: _review,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.skyBlue,
              side: BorderSide(color: AppColors.skyBlue.withValues(alpha: 0.5)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Rivedi l\'esito'),
          ),
      ];
    }
    final bool opponentTurn = data['role'] == 'opponent' && data['my_attempt_id'] == null;
    if (opponentTurn && data['config'] is Map) return _proposalActions(data);
    final ButtonStyle green = FilledButton.styleFrom(
      backgroundColor: AppColors.greenAccent.withValues(alpha: 0.18),
      foregroundColor: AppColors.greenAccent,
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );
    if (!opponentTurn) {
      return <Widget>[
        FilledButton.icon(
            onPressed: _busy ? null : () => _play(),
            style: green,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Gioca')),
      ];
    }
    return <Widget>[
      Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: <Widget>[
        FilledButton.icon(
            onPressed: _busy ? null : () => _play(),
            style: green,
            icon: const Icon(Icons.casino_outlined),
            label: const Text('Gioca · Casuale')),
        FilledButton.icon(
            onPressed: _busy ? null : () => _play(choose: true),
            style: green,
            icon: const Icon(Icons.list_alt_rounded),
            label: const Text('Gioca · Scegli materia')),
        OutlinedButton.icon(
          onPressed: _busy ? null : _decline,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.redAccent,
            side: BorderSide(color: AppColors.redAccent.withValues(alpha: 0.5)),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          ),
          icon: const Icon(Icons.close_rounded),
          label: const Text('Rifiuta'),
        ),
      ]),
    ];
  }
}
