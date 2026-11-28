import 'package:flutter/material.dart';

import '../../services/public_news_api_service.dart';
import '../../theme/nightTheme.dart';
import '../news/institutional_news_page.dart';
import '../news/models/public_news.dart';

/// «Gestisci news» per l'admin: un elenco di lavoro, non il feed degli studenti.
///
/// Ogni riga mostra titolo, autore, destinatari, data e le azioni di
/// moderazione permesse dal server (`canModerate`, `canDelete`,
/// `canBlockAuthor`): Apri · Rimuovi con motivo · Elimina · Blocca autore.
/// Gli studenti continuano a vedere le news nel feed «News».
///
/// Per ora l'elenco contiene le news pubblicate (attive): quelle già rimosse
/// richiedono un endpoint admin dedicato sul backend.
class AdminNewsManagePage extends StatefulWidget {
  const AdminNewsManagePage({super.key});

  @override
  State<AdminNewsManagePage> createState() => _AdminNewsManagePageState();
}

class _AdminNewsManagePageState extends State<AdminNewsManagePage> {
  static const int _pageSize = 50;

  final PublicNewsApiService _api = PublicNewsApiService();
  final TextEditingController _search = TextEditingController();

  final List<PublicNews> _items = <PublicNews>[];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  final Set<int> _busy = <int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (more) {
      if (_loadingMore || _items.length >= _total) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final PublicNewsFeedResult result = await _api.getFeed(
        search: _search.text,
        limit: _pageSize,
        offset: more ? _items.length : 0,
      );
      if (!mounted) return;
      setState(() {
        if (!more) _items.clear();
        _items.addAll(result.items);
        _total = result.total;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = 'Non è stato possibile caricare le news. Controlla la connessione e riprova.';
      });
    }
  }

  void _message(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(PublicNews news, Future<void> Function() action, String done) async {
    setState(() => _busy.add(news.id));
    try {
      await action();
      if (!mounted) return;
      _message(done);
      await _load();
    } catch (e) {
      if (!mounted) return;
      _message('Operazione non riuscita. Riprova tra poco.');
    } finally {
      if (mounted) setState(() => _busy.remove(news.id));
    }
  }

  Future<void> _remove(PublicNews news) async {
    final String? reason = await _askReason();
    if (reason == null) return;
    await _run(news, () => _api.moderate(newsId: news.id, reason: reason), 'News rimossa dalla bacheca pubblica.');
  }

  Future<void> _delete(PublicNews news) async {
    final bool ok = await _confirm('Elimina news', 'Eliminare «${news.title}»? L’operazione non si può annullare.', 'Elimina');
    if (!ok) return;
    await _run(news, () => _api.delete(news.id), 'News eliminata.');
  }

  Future<void> _block(PublicNews news) async {
    final bool ok = await _confirm(
      'Blocca autore',
      'Bloccare ${news.author.fullName}? Non vedrai più i suoi contenuti.',
      'Blocca',
    );
    if (!ok) return;
    await _run(news, () => _api.blockAuthor(news.author.id), 'Autore bloccato.');
  }

  Future<bool> _confirm(String title, String text, String action) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.eleganceDeepNavy,
        title: Text(title, style: TextStyle(color: AppColors.pureWhite)),
        content: Text(text, style: TextStyle(color: AppColors.white70, height: 1.4)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annulla')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action, style: TextStyle(color: AppColors.redAccent)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<String?> _askReason() async {
    final TextEditingController controller = TextEditingController();
    final String? reason = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.eleganceDeepNavy,
        title: Text('Rimuovi dalla bacheca', style: TextStyle(color: AppColors.pureWhite)),
        content: TextField(
          controller: controller,
          maxLength: 1000,
          maxLines: 3,
          autofocus: true,
          style: TextStyle(color: AppColors.pureWhite),
          decoration: InputDecoration(
            hintText: 'Motivo (resta nel registro della moderazione)',
            hintStyle: TextStyle(color: AppColors.white54),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Annulla')),
          TextButton(
            onPressed: () {
              final String text = controller.text.trim();
              if (text.isNotEmpty) Navigator.pop(dialogContext, text);
            },
            child: Text('Rimuovi', style: TextStyle(color: AppColors.redAccent)),
          ),
        ],
      ),
    );
    controller.dispose();
    return reason;
  }

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: const Text('Gestisci news', style: TextStyle(fontWeight: FontWeight.w600)),
        actions: <Widget>[
          IconButton(tooltip: 'Aggiorna', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(),
                  style: TextStyle(color: AppColors.pureWhite),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded, color: AppColors.white54),
                    hintText: 'Cerca per titolo o testo',
                    hintStyle: TextStyle(color: AppColors.white54),
                    filled: true,
                    fillColor: AppColors.eleganceMidnight,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _loading ? 'Caricamento…' : '$_total news pubblicate',
                    style: TextStyle(color: AppColors.white54, fontSize: 12),
                  ),
                ),
              ),
              Expanded(child: _body()),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: AppColors.skyBlue));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: AppColors.white70)),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('Riprova')),
          ]),
        ),
      );
    }
    if (_items.isEmpty) {
      return Center(child: Text('Nessuna news trovata.', style: TextStyle(color: AppColors.white54)));
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification n) {
        if (n.metrics.pixels >= n.metrics.maxScrollExtent - 300) _load(more: true);
        return false;
      },
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: _items.length + (_loadingMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (BuildContext context, int i) {
          if (i >= _items.length) {
            return Center(child: CircularProgressIndicator(color: AppColors.skyBlue));
          }
          final PublicNews news = _items[i];
          final bool busy = _busy.contains(news.id);
          final String context0 = news.academicContext;
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.eleganceMidnight,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.10)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(news.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.pureWhite, fontSize: 14, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                '${news.author.fullName} · ${news.author.roleLabel} · ${_date(news.createdAt)}',
                style: TextStyle(color: AppColors.white54, fontSize: 11),
              ),
              if (context0.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text('Per: $context0',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.white54, fontSize: 11)),
              ],
              const SizedBox(height: 10),
              if (busy)
                LinearProgressIndicator(color: AppColors.skyBlue, backgroundColor: Colors.transparent)
              else
                Wrap(spacing: 8, runSpacing: 6, children: <Widget>[
                  _Action(
                    icon: Icons.open_in_new_rounded,
                    label: 'Apri',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => PublicNewsDetailPage(news: news, isGuest: false),
                    )),
                  ),
                  if (news.canModerate)
                    _Action(icon: Icons.visibility_off_outlined, label: 'Rimuovi', onTap: () => _remove(news)),
                  if (news.canDelete)
                    _Action(icon: Icons.delete_outline_rounded, label: 'Elimina', danger: true, onTap: () => _delete(news)),
                  if (news.canBlockAuthor)
                    _Action(icon: Icons.block_rounded, label: 'Blocca autore', danger: true, onTap: () => _block(news)),
                ]),
            ]),
          );
        },
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  const _Action({required this.icon, required this.label, required this.onTap, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final Color color = danger ? AppColors.redAccent : AppColors.skyBlue;
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16, color: color),
      label: Text(label, style: TextStyle(color: color, fontSize: 12)),
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: color.withValues(alpha: 0.35)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: const Size(0, 34),
      ),
    );
  }
}
