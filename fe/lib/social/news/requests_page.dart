// Richieste: le conversazioni nate da «Contatta» (Profilo → Contatta), ricevute e inviate.
// Stesso stile delle Comunicazioni private; la conversazione è a fumetti come Telegram/WhatsApp, con l'icona
// di studente o docente. Server: BE/routes/contact_threads.py.
import 'package:flutter/material.dart';

import '../../quiz/game/game_widgets.dart' show gameError, myAvatar, userAvatar;
import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'widgets/private_news_widgets.dart';

class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key});

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage> {
  final ApiService _api = ApiService();
  List<Map<String, dynamic>> _threads = <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;
  String _box = 'received';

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
      final Map<String, dynamic> data = await _api.getContactThreads();
      if (!mounted) return;
      setState(() {
        _threads = (data['threads'] as List? ?? const <dynamic>[])
            .whereType<Map>()
            .map((Map item) => Map<String, dynamic>.from(item))
            .toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = gameError(error, 'Richieste non disponibili');
        _loading = false;
      });
    }
  }

  Future<void> _open(Map<String, dynamic> thread) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RequestThreadPage(
        threadId: int.parse('${thread['id']}'),
        otherName: (thread['other'] as Map?)?['name']?.toString() ?? '',
        otherRole: (thread['other'] as Map?)?['role']?.toString(),
      ),
    ));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final int received = _threads.where((Map<String, dynamic> t) => t['box'] == 'received').length;
    final int sent = _threads.length - received;
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: const Text('Richieste'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Aggiorna',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
                child: Row(children: <Widget>[
                  ChoiceChip(
                    label: Text(received > 0 ? 'Ricevute · $received' : 'Ricevute'),
                    selected: _box == 'received',
                    onSelected: (_) => setState(() => _box = 'received'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(sent > 0 ? 'Inviate · $sent' : 'Inviate'),
                    selected: _box == 'sent',
                    onSelected: (_) => setState(() => _box = 'sent'),
                  ),
                ]),
              ),
              Expanded(child: _body()),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return PrivateNewsStateView(
        icon: Icons.error_outline_rounded,
        title: 'Impossibile caricare le richieste',
        message: _error!,
        actionLabel: 'Riprova',
        onAction: _load,
      );
    }
    final List<Map<String, dynamic>> items =
        _threads.where((Map<String, dynamic> t) => t['box'] == _box).toList();
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: <Widget>[
            const SizedBox(height: 110),
            PrivateNewsStateView(
              icon: Icons.chat_bubble_outline_rounded,
              title: _box == 'received' ? 'Nessuna richiesta ricevuta' : 'Nessuna richiesta inviata',
              message: '',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (BuildContext context, int index) => const SizedBox(height: 12),
        itemBuilder: (BuildContext context, int index) =>
            _RequestCard(thread: items[index], onOpen: () => _open(items[index])),
      ),
    );
  }
}

/// Stessa card delle conversazioni private, con il tipo di richiesta e lo stato.
class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.thread, required this.onOpen});

  final Map<String, dynamic> thread;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final String name = (thread['other'] as Map?)?['name']?.toString() ?? 'Utente';
    final DateTime? at = DateTime.tryParse(thread['last_message_at']?.toString() ?? '')?.toLocal();
    final bool unread = thread['unread'] == true;
    final String status = thread['status']?.toString() ?? 'open';
    final String preview = thread['preview']?.toString() ?? '';
    final String line = '${thread['request_label'] ?? 'Richiesta'} · ${thread['subject'] ?? ''}';
    final (String label, Color color) chip = unread
        ? ('Nuova', AppColors.skyBlue)
        : status == 'answered'
            ? ('Risposto', AppColors.greenAccent)
            : status == 'closed'
                ? ('Chiusa', AppColors.pureWhite.withValues(alpha: 0.5))
                : ('Aperta', AppColors.orangeAccent);
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppColors.eleganceMidnight,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: unread ? AppColors.skyBlue.withValues(alpha: 0.35) : AppColors.skyBlue.withValues(alpha: 0.12),
          ),
        ),
        child: Row(children: <Widget>[
          userAvatar((thread['other'] as Map?)?['role'], radius: 21),
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Row(children: <Widget>[
                Expanded(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 14)),
                ),
                const SizedBox(width: 8),
                if (at != null)
                  Text(formatPrivateNewsTimestamp(at),
                      style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.44), fontSize: 10)),
              ]),
              const SizedBox(height: 4),
              Text(line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.skyBlue.withValues(alpha: 0.85), fontSize: 11.5)),
              const SizedBox(height: 4),
              Text(thread['last_is_mine'] == true ? 'Tu: $preview' : preview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.70), fontSize: 12, height: 1.4)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: chip.$2.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(chip.$1, style: TextStyle(color: chip.$2, fontSize: 10, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 6),
            Icon(Icons.chevron_right_rounded, color: AppColors.skyBlue),
          ]),
        ]),
      ),
    );
  }
}

class RequestThreadPage extends StatefulWidget {
  const RequestThreadPage({super.key, required this.threadId, required this.otherName, this.otherRole});

  final int threadId;
  final String otherName;
  final String? otherRole;

  @override
  State<RequestThreadPage> createState() => _RequestThreadPageState();
}

class _RequestThreadPageState extends State<RequestThreadPage> {
  final ApiService _api = ApiService();
  final TextEditingController _composer = TextEditingController();
  Map<String, dynamic>? _data;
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
    _composer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data = await _api.getContactThread(widget.threadId);
      if (mounted) {
        setState(() {
          _data = data;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = gameError(error, 'Richiesta non disponibile');
          _loading = false;
        });
      }
    }
  }

  Future<void> _send() async {
    final String text = _composer.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final Map<String, dynamic> data = await _api.replyContactThread(widget.threadId, text);
      if (!mounted) return;
      _composer.clear();
      setState(() => _data = data);
    } catch (error) {
      _show(gameError(error, 'Risposta non inviata'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _close() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.eleganceDeepNavy,
        title: Text('Chiudere la richiesta?', style: TextStyle(color: AppColors.pureWhite, fontSize: 17)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annulla')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Chiudi', style: TextStyle(color: AppColors.redAccent)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.closeContactThread(widget.threadId);
      await _load();
    } catch (error) {
      _show(gameError(error, 'Richiesta non chiusa'));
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
    final bool canReply = data?['can_reply'] == true;
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        titleSpacing: 0,
        title: Row(children: <Widget>[
          userAvatar((data?['other'] as Map?)?['role'] ?? widget.otherRole, radius: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(widget.otherName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16)),
              if (data != null)
                Text(_roleLabel((data['other'] as Map?)?['role'] ?? widget.otherRole),
                    style: TextStyle(fontSize: 11.5, color: AppColors.pureWhite.withValues(alpha: 0.6))),
            ]),
          ),
        ]),
        actions: <Widget>[
          if (data != null && data['status'] != 'closed')
            IconButton(tooltip: 'Chiudi la richiesta', onPressed: _close, icon: const Icon(Icons.task_alt_rounded)),
          IconButton(
            tooltip: 'Aggiorna',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(children: <Widget>[
              Expanded(child: _messages()),
              if (canReply) _composerBar(),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _messages() {
    if (_loading && _data == null) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return PrivateNewsStateView(
        icon: Icons.error_outline_rounded,
        title: 'Impossibile caricare la richiesta',
        message: _error!,
        actionLabel: 'Riprova',
        onAction: _load,
      );
    }
    final Map<String, dynamic> data = _data!;
    final List<Map<String, dynamic>> messages = (data['messages'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map item) => Map<String, dynamic>.from(item))
        .toList();
    final Object? otherRole = (data['other'] as Map?)?['role'] ?? widget.otherRole;
    final List<Widget> items = <Widget>[
      _PinnedRequest(subject: data['subject']?.toString() ?? '', label: data['request_label']?.toString() ?? ''),
    ];
    String? lastDay;
    for (int i = 0; i < messages.length; i++) {
      final Map<String, dynamic> m = messages[i];
      final DateTime? at = DateTime.tryParse(m['created_at']?.toString() ?? '')?.toLocal();
      final String day = at == null ? '' : _dayLabel(at);
      if (day.isNotEmpty && day != lastDay) {
        items.add(_DayChip(text: day));
        lastDay = day;
      }
      final bool mine = m['mine'] == true;
      final bool firstOfRun = i == 0 || (messages[i - 1]['mine'] == true) != mine || day != _dayOf(messages[i - 1]);
      final bool lastOfRun = i == messages.length - 1 ||
          (messages[i + 1]['mine'] == true) != mine ||
          day != _dayOf(messages[i + 1]);
      items.add(_Bubble(
        message: m,
        mine: mine,
        at: at,
        showName: firstOfRun && !mine,
        showAvatar: lastOfRun,
        tail: lastOfRun,
        otherName: widget.otherName,
        otherRole: otherRole,
      ));
    }
    // Come in Telegram: la lista parte dal basso, l'ultimo messaggio è sempre in vista.
    return ListView(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      children: items.reversed.toList(),
    );
  }

  String _dayOf(Map<String, dynamic> m) {
    final DateTime? at = DateTime.tryParse(m['created_at']?.toString() ?? '')?.toLocal();
    return at == null ? '' : _dayLabel(at);
  }

  Widget _composerBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        border: Border(top: BorderSide(color: AppColors.skyBlue.withValues(alpha: 0.12))),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[
        Expanded(
          child: TextField(
            controller: _composer,
            minLines: 1,
            maxLines: 5,
            maxLength: 2000,
            enabled: !_sending,
            textInputAction: TextInputAction.newline,
            style: TextStyle(color: AppColors.pureWhite),
            decoration: InputDecoration(
              hintText: 'Scrivi una risposta',
              counterText: '',
              hintStyle: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.42)),
              filled: true,
              fillColor: AppColors.brandNightBlue,
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Invia',
          onPressed: _sending ? null : _send,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.socialBlue,
            foregroundColor: AppColors.pureWhite,
            padding: const EdgeInsets.all(13),
            shape: const CircleBorder(),
          ),
          icon: _sending
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.send_rounded),
        ),
      ]),
    );
  }
}

String _roleLabel(Object? role) => role?.toString() == 'teacher' ? 'Docente' : 'Studente';

const List<String> _months = <String>['gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno', 'luglio',
  'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre'];

String _dayLabel(DateTime at) {
  final DateTime now = DateTime.now();
  final int days = DateTime(now.year, now.month, now.day).difference(DateTime(at.year, at.month, at.day)).inDays;
  if (days == 0) return 'Oggi';
  if (days == 1) return 'Ieri';
  return '${at.day} ${_months[at.month - 1]}${at.year == now.year ? '' : ' ${at.year}'}';
}

String _time(DateTime? at) =>
    at == null ? '' : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// In alto, come un messaggio fissato: oggetto e tipo della richiesta.
class _PinnedRequest extends StatelessWidget {
  const _PinnedRequest({required this.subject, required this.label});

  final String subject;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: AppColors.socialBlue, width: 3)),
      ),
      child: Row(children: <Widget>[
        Icon(Icons.push_pin_rounded, size: 18, color: AppColors.skyBlue),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(subject,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.pureWhite, fontWeight: FontWeight.w700, fontSize: 13.5)),
            if (label.isNotEmpty)
              Text(label, style: TextStyle(color: AppColors.skyBlue.withValues(alpha: 0.85), fontSize: 11.5)),
          ]),
        ),
      ]),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.brandNightBlue.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text,
            style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.75), fontSize: 11.5, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// Fumetto del messaggio: i tuoi a destra, quelli dell'altro a sinistra con la sua icona;
/// nome e ruolo sul primo fumetto di una serie, ora in basso a destra, «coda» sull'ultimo.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.at,
    required this.showName,
    required this.showAvatar,
    required this.tail,
    required this.otherName,
    required this.otherRole,
  });

  final Map<String, dynamic> message;
  final bool mine;
  final DateTime? at;
  final bool showName;
  final bool showAvatar;
  final bool tail;
  final String otherName;
  final Object? otherRole;

  @override
  Widget build(BuildContext context) {
    const Radius r = Radius.circular(16);
    const Radius small = Radius.circular(4);
    final BorderRadius radius = BorderRadius.only(
      topLeft: r,
      topRight: r,
      bottomLeft: !mine && tail ? small : r,
      bottomRight: mine && tail ? small : r,
    );
    final Widget bubble = LayoutBuilder(builder: (BuildContext context, BoxConstraints box) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (box.maxWidth * 0.78).clamp(220.0, 560.0).toDouble()),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
          decoration: BoxDecoration(
            color: mine ? AppColors.socialBlue.withValues(alpha: 0.20) : AppColors.eleganceMidnight,
            borderRadius: radius,
            border: Border.all(
              color: mine ? AppColors.socialBlue.withValues(alpha: 0.35) : AppColors.skyBlue.withValues(alpha: 0.12),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: <Widget>[
            if (showName)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text.rich(TextSpan(children: <InlineSpan>[
                  TextSpan(
                      text: otherName,
                      style: TextStyle(color: AppColors.skyBlue, fontWeight: FontWeight.w700, fontSize: 12.5)),
                  TextSpan(
                      text: '  ${_roleLabel(otherRole)}',
                      style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.5), fontSize: 11)),
                ])),
              ),
            SelectableText(message['body']?.toString() ?? '',
                style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.92), fontSize: 14, height: 1.4)),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(_time(at),
                  style: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.5), fontSize: 10.5)),
            ),
          ]),
        ),
      );
    });
    const double avatarRadius = 15;
    return Padding(
      padding: EdgeInsets.only(bottom: tail ? 10 : 3),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (!mine) ...<Widget>[
            showAvatar ? userAvatar(otherRole, radius: avatarRadius) : const SizedBox(width: avatarRadius * 2),
            const SizedBox(width: 8),
          ],
          Flexible(child: bubble),
          if (mine) ...<Widget>[
            const SizedBox(width: 8),
            showAvatar ? myAvatar(radius: avatarRadius) : const SizedBox(width: avatarRadius * 2),
          ],
        ],
      ),
    );
  }
}
