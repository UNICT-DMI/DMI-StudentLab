// Lancia una sfida: avversario della tua categoria (cercato o casuale). La riga sceglie l'avversario, l'immagine
// apre il profilo di sempre. Poi SubjectSelection: Università o Cultura generale, poi Casuale (un pulsante) o
// Materia (il riquadro del Quiz con percorso, materia e argomenti). 12 domande uguali per tutti e due.
// Con [counterChallengeId] è una controproposta. Pari peso resta nel server ma l'app non lo propone.
// Server: BE/routes/game_challenge_modes.py.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../social/widgets/social_user_profile_page.dart';
import '../../theme/nightTheme.dart';
import '../subjectSelection.dart';
import 'game_widgets.dart';
import 'guest_challenges_page.dart' show GuestChallengeApi;
import 'launch_challenge_page.dart' show ChallengeSubject;

class ChallengeSetupPage extends StatefulWidget {
  const ChallengeSetupPage({
    super.key,
    this.opponentId,
    this.opponentName,
    this.opponentRole,
    this.initialSubject,
    this.counterChallengeId,
    this.guestNickname,
  });

  final int? opponentId;
  final String? opponentName;
  final String? opponentRole;
  final ChallengeSubject? initialSubject;
  final int? counterChallengeId;

  /// Ospite: giocatori dall'elenco per ospiti; la riga sceglie l'avversario (gli ospiti non aprono i profili).
  final String? guestNickname;

  @override
  State<ChallengeSetupPage> createState() => _ChallengeSetupPageState();
}

class _ChallengeSetupPageState extends State<ChallengeSetupPage> {
  final ApiService _api = ApiService();
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _players = <Map<String, dynamic>>[];
  bool _loadingPlayers = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.opponentId != null) {
        _choose(<String, dynamic>{
          'id': widget.opponentId,
          'name': widget.opponentName ?? '',
          'role': widget.opponentRole,
        });
        return;
      }
      _loadPlayers();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadPlayers([String query = '']) async {
    setState(() => _loadingPlayers = true);
    try {
      final List<Map<String, dynamic>> rows = widget.guestNickname != null
          ? await GuestChallengeApi.players(query: query)
          : await _api.getChallengePlayers(query: query);
      if (mounted && _query.text.trim() == query.trim()) setState(() => _players = rows);
    } catch (error) {
      _show(gameError(error, 'Giocatori non disponibili'));
    } finally {
      if (mounted) setState(() => _loadingPlayers = false);
    }
  }

  void _onQuery(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _loadPlayers(value.trim().length >= 2 ? value : ''));
  }

  Future<void> _randomOpponent() async {
    try {
      final Map<String, dynamic> player = widget.guestNickname != null
          ? await GuestChallengeApi.randomPlayer()
          : await _api.getRandomChallengePlayer();
      if (mounted) _choose(player);
    } catch (error) {
      _show(gameError(error, 'Nessun avversario disponibile'));
    }
  }

  /// Avversario scelto: percorso, materia e argomenti si scelgono come nel Quiz (SubjectSelection).
  void _choose(Map<String, dynamic> player) {
    if (int.tryParse('${player['id']}') == null) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => SubjectSelection(
        challengeOpponent: player,
        counterChallengeId: widget.counterChallengeId,
        guestNickname: widget.guestNickname,
      ),
    ));
  }

  /// L'immagine della riga apre il profilo di sempre.
  Future<void> _openProfile(Map<String, dynamic> player) async {
    final int? id = int.tryParse('${player['id']}');
    if (id == null) return;
    try {
      final user = await _api.getSocialUser(id);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SocialUserProfilePage(user: user)));
    } catch (error) {
      _show(gameError(error, 'Profilo non disponibile'));
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: AppColors.brandNightBlue));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: Text(widget.counterChallengeId != null ? 'Cambia proposta' : 'Lancia una sfida'),
      ),
      body: SafeArea(
        child: gameBody(
          widget.opponentId != null
              ? const Center(child: CircularProgressIndicator())
              : _playersView(),
          maxWidth: 760,
        ),
      ),
    );
  }

  Widget _playersView() {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: <Widget>[
      TextField(
        controller: _query,
        onChanged: _onQuery,
        style: TextStyle(color: AppColors.pureWhite),
        decoration: InputDecoration(
          hintText: 'Cerca per nome',
          hintStyle: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.42)),
          prefixIcon: Icon(Icons.search_rounded, color: AppColors.skyBlue),
          filled: true,
          fillColor: AppColors.brandNightBlue,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 10),
      _OptionTile(
        icon: Icons.casino_outlined,
        title: 'Avversario casuale',
        selected: false,
        onTap: _randomOpponent,
      ),
      const SizedBox(height: 6),
      if (_loadingPlayers)
        const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
      else
        for (final Map<String, dynamic> player in _players)
          _PlayerTile(
            player: player,
            onTap: () => _choose(player),
            onAvatar: widget.guestNickname != null ? null : () => _openProfile(player),
          ),
    ]);
  }
}

/// Materie con i loro argomenti: si sceglie una o più materie; nessun argomento scelto = tutti.
class ChallengeSubjectsPicker extends StatelessWidget {
  const ChallengeSubjectsPicker({super.key, required this.materie, required this.chosen, required this.onChanged});

  final List<Map<String, dynamic>> materie;
  final Map<String, Set<String>> chosen;
  final VoidCallback onChanged;

  static String keyOf(Map<String, dynamic> m) => '${m['department']}|${m['course']}|${m['subject']}';

  @override
  Widget build(BuildContext context) {
    return Column(children: <Widget>[
      for (final Map<String, dynamic> m in materie) _subject(m),
    ]);
  }

  Widget _subject(Map<String, dynamic> m) {
    final String key = keyOf(m);
    final bool on = chosen.containsKey(key);
    final List<String> arguments =
        (m['arguments'] as List? ?? const <dynamic>[]).map((Object? a) => '$a').where((String a) => a.isNotEmpty).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: on ? AppColors.skyBlue.withValues(alpha: 0.10) : AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: on ? AppColors.skyBlue.withValues(alpha: 0.55) : AppColors.skyBlue.withValues(alpha: 0.12)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        CheckboxListTile(
          value: on,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AppColors.skyBlue,
          title: Text(subjectLabel(m['subject']),
              style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
          subtitle: m['weight'] == null
              ? null
              : Text(weightLabel(m['weight']), style: TextStyle(color: AppColors.amber, fontSize: 11.5)),
          onChanged: (bool? value) {
            if (value == true) {
              chosen[key] = <String>{};
            } else {
              chosen.remove(key);
            }
            onChanged();
          },
        ),
        if (on && arguments.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
              for (final String argument in arguments)
                FilterChip(
                  label: Text(argument, style: const TextStyle(fontSize: 12)),
                  selected: chosen[key]!.contains(argument),
                  onSelected: (bool selected) {
                    if (selected) {
                      chosen[key]!.add(argument);
                    } else {
                      chosen[key]!.remove(argument);
                    }
                    onChanged();
                  },
                ),
            ]),
          ),
      ]),
    );
  }
}

/// Le materie e gli argomenti di chi accetta («Accetta con le mie materie»).
Future<List<Map<String, dynamic>>?> pickChallengeSelections(
    BuildContext context, List<Map<String, dynamic>> materie) {
  final Map<String, Set<String>> chosen = <String, Set<String>>{};
  return Navigator.of(context).push<List<Map<String, dynamic>>>(MaterialPageRoute<List<Map<String, dynamic>>>(
    builder: (BuildContext pageContext) => StatefulBuilder(
      builder: (BuildContext context, StateSetter setLocal) => Scaffold(
        backgroundColor: AppColors.darkElegance,
        appBar: AppBar(
          backgroundColor: AppColors.brandNightBlue,
          foregroundColor: AppColors.pureWhite,
          elevation: 0,
          title: const Text('Le mie materie'),
        ),
        body: SafeArea(
          child: gameBody(
            ListView(padding: const EdgeInsets.all(16), children: <Widget>[
              ChallengeSubjectsPicker(materie: materie, chosen: chosen, onChanged: () => setLocal(() {})),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: chosen.isEmpty
                    ? null
                    : () => Navigator.of(pageContext).pop(<Map<String, dynamic>>[
                          for (final Map<String, dynamic> m in materie)
                            if (chosen.containsKey(ChallengeSubjectsPicker.keyOf(m)))
                              <String, dynamic>{
                                'department': m['department'],
                                'course': m['course'],
                                'subject': m['subject'],
                                'arguments': chosen[ChallengeSubjectsPicker.keyOf(m)]!.toList(),
                              },
                        ]),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.socialBlue,
                  foregroundColor: AppColors.pureWhite,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Accetta e gioca'),
              ),
            ]),
            maxWidth: 760,
          ),
        ),
      ),
    ),
  ));
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.icon, required this.title, required this.selected, required this.onTap});

  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: selected ? AppColors.skyBlue.withValues(alpha: 0.14) : AppColors.eleganceMidnight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: selected ? AppColors.skyBlue : AppColors.skyBlue.withValues(alpha: 0.12),
                width: selected ? 2 : 1),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20, color: AppColors.skyBlue),
              const SizedBox(width: 10),
              Flexible(
                child: Text(title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppColors.pureWhite,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 13.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  const _PlayerTile({required this.player, required this.onTap, this.onAvatar});

  final Map<String, dynamic> player;
  final VoidCallback? onTap;

  /// L'immagine apre il profilo; il resto della riga sceglie l'avversario.
  final VoidCallback? onAvatar;

  @override
  Widget build(BuildContext context) {
    final String course = player['course']?.toString() ?? '';
    final String category = player['class_name']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.eleganceMidnight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.12)),
          ),
          child: Row(children: <Widget>[
            InkWell(
              onTap: onAvatar,
              customBorder: const CircleBorder(),
              child: userAvatar(player['role'], radius: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(player['name']?.toString() ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
                if (course.isNotEmpty || category.isNotEmpty)
                  Text(<String>[if (category.isNotEmpty) category, if (course.isNotEmpty) course].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.55), fontSize: 11.5)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.pureWhite.withValues(alpha: 0.35)),
          ]),
        ),
      ),
    );
  }
}
