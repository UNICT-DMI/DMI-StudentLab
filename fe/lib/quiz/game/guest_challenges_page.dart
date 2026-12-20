// Sfide degli ospiti (BE: routes/game_guest_challenges.py, services/guest_challenges.py).
// Ospite: nickname (salvato sul dispositivo) → avversario (lista o casuale) → ambito, Casuale o Materia
// (SubjectSelection) → 12 domande con il quiz di sempre (QuizPage) → risultato del quiz → esito della sfida
// con la stessa pagina degli utenti (ChallengeResultPage). Ogni sfida ha un codice segreto che resta solo su questo
// dispositivo, mandato nell'intestazione X-Guest-Token. L'ospite non prende punti; l'utente sì.
// Utente: «Le mie sfide → Ospiti» con Accetta (stesse 12 domande) e Rifiuta.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../services/auth_session.dart';
import '../../theme/nightTheme.dart';
import '../quiz.dart';
import 'challenge_result_page.dart';
import 'game_widgets.dart';

const String _guestBase = 'https://dmi-student-lab.vercel.app/game/guest-challenges';

List<Map<String, dynamic>> _maps(Object? raw) => (raw as List? ?? const <dynamic>[])
    .whereType<Map>()
    .map((Map item) => Map<String, dynamic>.from(item))
    .toList();

class GuestChallengeApi {
  static Map<String, String> _headers({String? guestToken, bool auth = false}) {
    final Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (guestToken != null) headers['X-Guest-Token'] = guestToken;
    if (auth) {
      final String? token = AuthSession.instance.accessToken;
      if (token == null || token.trim().isEmpty) throw Exception('Accedi per vedere le sfide.');
      headers['Authorization'] = 'Bearer ${token.trim()}';
    }
    return headers;
  }

  static dynamic _decode(http.Response response, String fallback) {
    dynamic body;
    if (response.body.trim().isNotEmpty) {
      try {
        body = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        body = null;
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    if (body is Map && body['detail'] is String && (body['detail'] as String).trim().isNotEmpty) {
      throw Exception((body['detail'] as String).trim());
    }
    throw Exception(fallback);
  }

  static Future<List<Map<String, dynamic>>> players({String query = ''}) async {
    final Uri uri = Uri.parse('$_guestBase/players').replace(queryParameters: <String, String>{'q': query});
    final dynamic data = _decode(await http.get(uri, headers: _headers()), 'Giocatori non disponibili.');
    return _maps((data as Map?)?['players']);
  }

  static Future<Map<String, dynamic>> randomPlayer() async {
    final dynamic data =
        _decode(await http.get(Uri.parse('$_guestBase/players/random'), headers: _headers()), 'Nessun avversario.');
    return Map<String, dynamic>.from(data as Map);
  }

  static Future<Map<String, dynamic>> create({
    required String nickname,
    required int opponentId,
    required Map<String, dynamic> config,
  }) async {
    final http.Response response = await http.post(
      Uri.parse('$_guestBase/challenges'),
      headers: _headers(),
      body: jsonEncode(<String, dynamic>{'nickname': nickname, 'opponent_id': opponentId, 'config': config}),
    );
    return Map<String, dynamic>.from(_decode(response, 'Sfida non inviata.') as Map);
  }

  static Future<Map<String, dynamic>> complete(int id, String token, Map<String, String?> answers) async {
    final http.Response response = await http.post(
      Uri.parse('$_guestBase/challenges/$id/complete'),
      headers: _headers(guestToken: token),
      body: jsonEncode(<String, dynamic>{
        'answers': <Map<String, dynamic>>[
          for (final MapEntry<String, String?> e in answers.entries)
            <String, dynamic>{'question_id': e.key, 'selected_option_id': e.value},
        ],
      }),
    );
    return Map<String, dynamic>.from(_decode(response, 'Consegna non riuscita.') as Map);
  }

  static Future<Map<String, dynamic>> view(int id, String token) async {
    final http.Response response =
        await http.get(Uri.parse('$_guestBase/challenges/$id'), headers: _headers(guestToken: token));
    return Map<String, dynamic>.from(_decode(response, 'Sfida non disponibile.') as Map);
  }

  static Future<Map<String, dynamic>> result(int id, String token) async {
    final http.Response response =
        await http.get(Uri.parse('$_guestBase/challenges/$id/result'), headers: _headers(guestToken: token));
    return Map<String, dynamic>.from(_decode(response, 'Esito non disponibile.') as Map);
  }

  static Future<Map<String, dynamic>> receivedResult(int id) async {
    final dynamic data = _decode(
        await http.get(Uri.parse('$_guestBase/received/$id/result'), headers: _headers(auth: true)),
        'Esito non disponibile.');
    return Map<String, dynamic>.from(data as Map);
  }

  static Future<List<Map<String, dynamic>>> received() async {
    final dynamic data = _decode(
        await http.get(Uri.parse('$_guestBase/received'), headers: _headers(auth: true)), 'Sfide non disponibili.');
    return _maps((data as Map?)?['challenges']);
  }

  static Future<Map<String, dynamic>> accept(int id) async {
    final dynamic data = _decode(
        await http.post(Uri.parse('$_guestBase/received/$id/accept'), headers: _headers(auth: true)),
        'Sfida non disponibile.');
    return Map<String, dynamic>.from((data as Map)['attempt'] as Map);
  }

  static Future<void> decline(int id) async {
    _decode(await http.post(Uri.parse('$_guestBase/received/$id/decline'), headers: _headers(auth: true)),
        'Sfida non rifiutata.');
  }
}

/// Nickname e sfide dell'ospite: solo su questo dispositivo.
class GuestChallengeStore {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _nickKey = 'studentlab_guest_nickname_v1';
  static const String _listKey = 'studentlab_guest_challenges_v1';

  static Future<String?> nickname() async {
    try {
      final String? value = await _storage.read(key: _nickKey);
      return value == null || value.trim().isEmpty ? null : value.trim();
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveNickname(String value) async {
    try {
      await _storage.write(key: _nickKey, value: value.trim());
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> all() async {
    try {
      final String? raw = await _storage.read(key: _listKey);
      if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
      return _maps(jsonDecode(raw));
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> add(Map<String, dynamic> item) async {
    final List<Map<String, dynamic>> items = await all();
    items.removeWhere((Map<String, dynamic> e) => '${e['id']}' == '${item['id']}');
    items.insert(0, item);
    try {
      await _storage.write(key: _listKey, value: jsonEncode(items.take(30).toList()));
    } catch (_) {}
  }
}

/// Chiede il nickname la prima volta (o per cambiarlo); null se l'ospite annulla.
Future<String?> askGuestNickname(BuildContext context, {String? initial}) async {
  final TextEditingController controller = TextEditingController(text: initial ?? '');
  final RegExp valid = RegExp(r"^[0-9A-Za-zÀ-ÖØ-öø-ÿ _.\-']{2,24}$");
  final String? value = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => StatefulBuilder(
      builder: (BuildContext context, StateSetter setLocal) {
        final String text = controller.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        final bool ok = valid.hasMatch(text);
        return AlertDialog(
          title: const Text('Nickname'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 24,
            onChanged: (_) => setLocal(() {}),
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Annulla')),
            FilledButton(
              onPressed: ok ? () => Navigator.pop(dialogContext, text) : null,
              child: const Text('Continua'),
            ),
          ],
        );
      },
    ),
  );
  if (value != null) await GuestChallengeStore.saveNickname(value);
  return value;
}

String _scopeLabel(Map? config) {
  if (config == null) return '';
  final String scope = switch (config['scope']) {
    'universita' => 'Università',
    'tutti' => 'Cultura generale e università',
    _ => 'Cultura generale',
  };
  if (config['mode'] != 'materia') return 'Casuale · $scope';
  final List<String> subjects =
      _maps(config['selections']).map((Map<String, dynamic> s) => subjectLabel(s['subject'])).toList();
  return subjects.isEmpty ? scope : subjects.join(', ');
}

// ---------------------------------------------------------------- l'ospite gioca

/// Risposte dell'ospite nella forma di /quiz-attempts/{id}/complete, per il risultato del quiz di sempre.
Map<String, dynamic> _asCompletedAttempt(Map<String, dynamic> view) => <String, dynamic>{
      'answers': <Map<String, dynamic>>[
        for (final Map<String, dynamic> item in _maps(view['review']))
          <String, dynamic>{
            'question_text': item['text'],
            'selected_option_text': item['selected_option_text'],
            'correct_option_text': item['correct_option_text'],
            'formal_explanation': item['formal_explanation'],
            'informal_explanation': item['informal_explanation'],
            'correct_answer_explanation': item['correct_answer_explanation'],
            'is_correct': item['is_correct'] == true,
          },
      ],
    };

/// Esito della sfida per l'ospite: la stessa pagina degli utenti.
Future<void> openGuestChallengeResult(BuildContext context, int id, String token) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => ChallengeResultPage(challengeId: id, loader: () => GuestChallengeApi.result(id, token)),
  ));
}

/// L'ospite gioca le 12 domande con il quiz di sempre; poi risultato del quiz ed esito della sfida.
Future<void> playGuestChallenge(
  BuildContext context, {
  required int challengeId,
  required String token,
  required List<Map<String, dynamic>> questions,
  required String opponent,
  bool replace = false,
}) async {
  bool delivered = false;
  final MaterialPageRoute<void> route = MaterialPageRoute<void>(
    builder: (_) => QuizPage.assigned(
      attemptId: challengeId,
      department: '',
      course: '',
      sub: 'Sfida a $opponent',
      assignedQuestions: questions,
      executionMode: 'simulation',
      submitAnswers: (List<Map<String, dynamic>> answers, int elapsed) async {
        final Map<String, dynamic> view = await GuestChallengeApi.complete(challengeId, token, <String, String?>{
          for (final Map<String, dynamic> a in answers) '${a['question_id']}': a['selected_option_id']?.toString(),
        });
        delivered = true;
        return _asCompletedAttempt(view);
      },
    ),
  );
  final NavigatorState navigator = Navigator.of(context);
  if (replace) {
    await navigator.pushReplacement(route);
  } else {
    await navigator.push(route);
  }
  if (delivered) {
    await navigator.push(MaterialPageRoute<void>(
      builder: (_) =>
          ChallengeResultPage(challengeId: challengeId, loader: () => GuestChallengeApi.result(challengeId, token)),
    ));
  }
}

// ---------------------------------------------------------------- «Le mie sfide» dell'ospite

class GuestMyChallengesPage extends StatefulWidget {
  const GuestMyChallengesPage({super.key});

  @override
  State<GuestMyChallengesPage> createState() => _GuestMyChallengesPageState();
}

class _GuestMyChallengesPageState extends State<GuestMyChallengesPage> {
  List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];
  final Map<String, Map<String, dynamic>> _views = <String, Map<String, dynamic>>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final List<Map<String, dynamic>> items = await GuestChallengeStore.all();
    final List<Map<String, dynamic>?> views = await Future.wait(items.map((Map<String, dynamic> item) async {
      final int? id = int.tryParse('${item['id']}');
      if (id == null) return null;
      try {
        return await GuestChallengeApi.view(id, '${item['token']}');
      } catch (_) {
        return null;
      }
    }));
    if (!mounted) return;
    setState(() {
      _items = items;
      _views.clear();
      for (int i = 0; i < items.length; i++) {
        final Map<String, dynamic>? view = views[i];
        if (view != null) _views['${items[i]['id']}'] = view;
      }
      _loading = false;
    });
  }

  Future<void> _open(Map<String, dynamic> item) async {
    final int? id = int.tryParse('${item['id']}');
    if (id == null) return;
    final Map<String, dynamic>? view = _views['$id'];
    final String token = '${item['token']}';
    final List<Map<String, dynamic>> toPlay = _maps(view?['play_questions']);
    if (view?['status'] == 'playing' && toPlay.isNotEmpty) {
      await playGuestChallenge(context,
          challengeId: id, token: token, questions: toPlay, opponent: '${view?['opponent'] ?? ''}');
    } else {
      await openGuestChallengeResult(context, id, token);
    }
    if (mounted) _load();
  }

  String _status(Map<String, dynamic>? view) {
    if (view == null) return 'Non disponibile';
    final String total = '${view['questions'] ?? 12}';
    return switch ('${view['status']}') {
      'playing' => 'Da consegnare',
      'pending' || 'accepted' => 'In attesa · ${hoursLeft(view['expires_at']?.toString())}',
      'completed' =>
        '${switch ('${view['result']}') { 'win' => 'Vinta', 'loss' => 'Persa', _ => 'Pareggio' }} · ${view['guest_correct']}/$total a ${view['opponent_correct']}/$total',
      'declined' => 'Rifiutata',
      'expired' => 'Scaduta · ${view['guest_correct'] ?? 0}/$total',
      _ => '',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: const Text('Le mie sfide'),
        actions: <Widget>[IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: SafeArea(
        child: gameBody(_loading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
                ? Center(child: Icon(Icons.sports_kabaddi_outlined, size: 48, color: AppColors.skyBlue))
                : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: <Widget>[
                    for (final Map<String, dynamic> item in _items)
                      Card(
                        color: AppColors.eleganceMidnight,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          onTap: () => _open(item),
                          leading: userAvatar('student'),
                          title: Text('${_views['${item['id']}']?['opponent'] ?? item['opponent'] ?? ''}',
                              style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            <String>[
                              _scopeLabel(_views['${item['id']}']?['config'] as Map?),
                              _status(_views['${item['id']}']),
                            ].where((String s) => s.isNotEmpty).join(' · '),
                            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 12),
                          ),
                          trailing: Icon(Icons.chevron_right_rounded, color: AppColors.pureWhite.withValues(alpha: 0.35)),
                        ),
                      ),
                  ])),
      ),
    );
  }
}

// ---------------------------------------------------------------- utente: sfide ricevute dagli ospiti

class GuestChallengesReceivedPage extends StatefulWidget {
  const GuestChallengesReceivedPage({super.key});

  @override
  State<GuestChallengesReceivedPage> createState() => _GuestChallengesReceivedPageState();
}

class _GuestChallengesReceivedPageState extends State<GuestChallengesReceivedPage> {
  List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];
  bool _loading = true;
  bool _busy = false;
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
      final List<Map<String, dynamic>> items = await GuestChallengeApi.received();
      if (mounted) setState(() => _items = items);
    } catch (error) {
      if (mounted) setState(() => _error = gameError(error, 'Sfide non disponibili'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _play(Map<String, dynamic> item) async {
    final int? id = int.tryParse('${item['id']}');
    if (id == null || _busy) return;
    setState(() => _busy = true);
    try {
      final Map<String, dynamic> attempt = await GuestChallengeApi.accept(id);
      if (!mounted) return;
      await openChallengeAttempt(context, attempt);
      if (!mounted) return;
      await _review(id);
    } catch (error) {
      _show(gameError(error, 'Sfida non disponibile'));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  Future<void> _review(int id) {
    return Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ChallengeResultPage(challengeId: id, loader: () => GuestChallengeApi.receivedResult(id)),
    ));
  }

  Future<void> _decline(Map<String, dynamic> item) async {
    final int? id = int.tryParse('${item['id']}');
    if (id == null || _busy) return;
    setState(() => _busy = true);
    try {
      await GuestChallengeApi.decline(id);
    } catch (error) {
      _show(gameError(error, 'Sfida non rifiutata'));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _status(Map<String, dynamic> item) {
    return switch ('${item['status']}') {
      'pending' => 'Da giocare · ${hoursLeft(item['expires_at']?.toString())}',
      'accepted' => item['to_play'] == true ? 'Da finire' : 'In corso',
      'completed' =>
        '${switch ('${item['result']}') { 'win' => 'Vinta', 'loss' => 'Persa', _ => 'Pareggio' }} · ${item['opponent_correct']} a ${item['guest_correct']}',
      'declined' => 'Rifiutata',
      'expired' => 'Scaduta',
      _ => '',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: const Text('Sfide degli ospiti'),
        actions: <Widget>[IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: SafeArea(
        child: gameBody(_loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!, style: TextStyle(color: AppColors.pureWhite)))
                : _items.isEmpty
                    ? Center(child: Icon(Icons.sports_kabaddi_outlined, size: 48, color: AppColors.skyBlue))
                    : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: <Widget>[
                        for (final Map<String, dynamic> item in _items) _card(item),
                      ])),
      ),
    );
  }

  Widget _card(Map<String, dynamic> item) {
    final bool toPlay = item['to_play'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.skyBlue.withValues(alpha: toPlay ? 0.45 : 0.12)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Text('${item['nickname'] ?? ''} (ospite)',
            style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 4),
        Text(
          <String>[_scopeLabel(item['config'] as Map?), '12 domande', _status(item)]
              .where((String s) => s.isNotEmpty)
              .join(' · '),
          style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.6), fontSize: 12),
        ),
        if (toPlay) ...<Widget>[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : () => _play(item),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(item['status'] == 'pending' ? 'Accetta' : 'Continua'),
          ),
          if (item['status'] == 'pending') ...<Widget>[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _decline(item),
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.redAccent),
              icon: const Icon(Icons.close_rounded),
              label: const Text('Rifiuta'),
            ),
          ],
        ],
        if (!toPlay && item['opponent_attempt_id'] != null && item['status'] != 'declined') ...<Widget>[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _review(int.parse('${item['id']}')),
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text("Rivedi l'esito"),
          ),
        ],
      ]),
    );
  }
}
