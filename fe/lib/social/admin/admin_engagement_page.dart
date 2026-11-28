import 'dart:async';

import 'package:flutter/material.dart';

import 'package:fe/services/engagement_api_service.dart';
import 'package:fe/theme/app_palette.dart';
import 'package:fe/theme/nightTheme.dart';

/// Admin → Account → «Continuità di accesso».
///
/// Per ogni utente: giorni di fila in cui ha usato l'app (striscia attuale),
/// la striscia più lunga, i giorni totali, l'ultimo accesso e i punti.
/// Un giorno conta quando l'utente usa l'app con l'accesso (ora italiana);
/// la striscia si azzera se salta un giorno intero.
class AdminEngagementPage extends StatefulWidget {
  const AdminEngagementPage({super.key});

  @override
  State<AdminEngagementPage> createState() => _AdminEngagementPageState();
}

class _AdminEngagementPageState extends State<AdminEngagementPage> {
  final EngagementApiService _api = EngagementApiService();
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;

  static const int _pageSize = 50;
  static const Map<String, String> _sorts = <String, String>{
    'current': 'Striscia attuale',
    'longest': 'Striscia più lunga',
    'points': 'Punti',
    'recent': 'Ultimo accesso',
    'days': 'Giorni totali',
  };

  String _sort = 'current';
  EngagementSummary _summary = const EngagementSummary();
  List<EngagementRow> _items = <EngagementRow>[];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final EngagementPage page = await _api.list(sort: _sort, query: _search.text, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _summary = page.summary;
        _items = page.items;
        _total = page.total;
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

  Future<void> _loadMore() async {
    if (_loadingMore || _items.length >= _total) return;
    setState(() => _loadingMore = true);
    try {
      final EngagementPage page =
          await _api.list(sort: _sort, query: _search.text, limit: _pageSize, offset: _items.length);
      if (!mounted) return;
      setState(() {
        _items = <EngagementRow>[..._items, ...page.items];
        _total = page.total;
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  // ---------------------------------------------------------------- testi
  static String _date(DateTime? d) => d == null
      ? '—'
      : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _lastSeen(DateTime? d) {
    if (d == null) return 'mai';
    final DateTime now = DateTime.now();
    final int diff = DateTime(now.year, now.month, now.day).difference(d).inDays;
    if (diff <= 0) return 'oggi';
    if (diff == 1) return 'ieri';
    if (diff < 7) return '$diff giorni fa';
    return _date(d);
  }

  static String _days(int n) => n == 1 ? '1 giorno' : '$n giorni';

  static String _kindLabel(String kind) => switch (kind) {
        'daily_access' => 'Accesso del giorno',
        'streak_bonus' => 'Bonus continuità',
        _ => kind,
      };

  // ---------------------------------------------------------------- pagina
  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Scaffold(
      backgroundColor: p.darkElegance,
      appBar: AppBar(
        backgroundColor: p.brandNightBlue,
        foregroundColor: p.pureWhite,
        title: const Text('Continuità di accesso'),
        actions: <Widget>[
          IconButton(tooltip: 'Aggiorna', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: <Widget>[
                  _intro(p),
                  const SizedBox(height: 12),
                  _summaryTiles(p),
                  const SizedBox(height: 14),
                  _searchField(p),
                  const SizedBox(height: 10),
                  _sortChips(p),
                  const SizedBox(height: 12),
                  ..._body(p),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _intro(AppPalette p) => Text(
        'Un giorno conta quando l’utente usa l’app con l’accesso (ora italiana). '
        'La striscia si azzera se salta un giorno intero. '
        'Punti: +1 per ogni giorno, +5 ogni 7 giorni di fila.',
        style: TextStyle(color: AppColors.white60, fontSize: 12, height: 1.4),
      );

  Widget _summaryTiles(AppPalette p) {
    Widget tile(IconData icon, String label, String value, Color tone) => Container(
          width: 160,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.eleganceMidnight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tone.withValues(alpha: 0.28)),
          ),
          child: Row(children: <Widget>[
            Icon(icon, color: tone, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(value, style: TextStyle(color: p.pureWhite, fontSize: 18, fontWeight: FontWeight.w700)),
                Text(label, style: TextStyle(color: AppColors.white60, fontSize: 11)),
              ]),
            ),
          ]),
        );
    final EngagementSummary s = _summary;
    return Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
      tile(Icons.group_outlined, 'Utenti seguiti', '${s.trackedUsers}', p.skyBlue),
      tile(Icons.today_outlined, 'Attivi oggi', '${s.activeToday}', p.adminGreen),
      tile(Icons.date_range_outlined, 'Attivi in 7 giorni', '${s.activeLast7Days}', p.adminCyan),
      tile(Icons.local_fire_department_outlined, 'Strisce in corso', '${s.liveStreaks}', p.adminAmber),
      tile(Icons.emoji_events_outlined, 'Record', _days(s.bestStreak), p.adminAmber),
    ]);
  }

  Widget _searchField(AppPalette p) => TextField(
        controller: _search,
        onChanged: _onSearch,
        style: TextStyle(color: p.pureWhite),
        decoration: InputDecoration(
          hintText: 'Cerca per nome o email',
          hintStyle: TextStyle(color: AppColors.white54),
          prefixIcon: Icon(Icons.search_rounded, color: AppColors.white60),
          filled: true,
          fillColor: p.eleganceMidnight,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      );

  Widget _sortChips(AppPalette p) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _sorts.entries
              .map((MapEntry<String, String> e) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: _sort == e.key,
                      selectedColor: p.skyBlue.withValues(alpha: 0.25),
                      backgroundColor: p.eleganceMidnight,
                      labelStyle: TextStyle(color: p.pureWhite),
                      onSelected: (_) {
                        if (_sort == e.key) return;
                        setState(() => _sort = e.key);
                        _load();
                      },
                    ),
                  ))
              .toList(),
        ),
      );

  List<Widget> _body(AppPalette p) {
    if (_loading) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 40),
          child: Center(child: CircularProgressIndicator(color: p.skyBlue)),
        ),
      ];
    }
    if (_error != null) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: <Widget>[
            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: AppColors.white70)),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('Riprova')),
          ]),
        ),
      ];
    }
    if (_items.isEmpty) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 32),
          child: Text(
            _search.text.trim().isEmpty
                ? 'Ancora nessun accesso registrato: la lista si riempie da quando è attivo il conteggio.'
                : 'Nessun utente trovato.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.white54),
          ),
        ),
      ];
    }
    return <Widget>[
      for (int i = 0; i < _items.length; i++) ...<Widget>[
        _rowCard(p, i + 1, _items[i]),
        const SizedBox(height: 10),
      ],
      if (_items.length < _total)
        Center(
          child: _loadingMore
              ? Padding(padding: const EdgeInsets.all(12), child: CircularProgressIndicator(color: p.skyBlue))
              : TextButton(onPressed: _loadMore, child: Text('Mostra altri (${_total - _items.length})')),
        ),
    ];
  }

  Widget _rowCard(AppPalette p, int position, EngagementRow r) {
    final bool alive = r.currentStreak > 0;
    return Material(
      color: p.eleganceMidnight,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openDetail(r),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.skyBlue.withValues(alpha: 0.12)),
          ),
          child: Row(children: <Widget>[
            SizedBox(
              width: 28,
              child: Text('$position',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.white54, fontSize: 12)),
            ),
            const SizedBox(width: 6),
            CircleAvatar(
              radius: 18,
              backgroundColor: p.brandNightBlue,
              child: Text(
                r.name.isEmpty ? '?' : r.name.characters.first.toUpperCase(),
                style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: r.isActive ? p.pureWhite : AppColors.white54, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  'Ultimo accesso: ${_lastSeen(r.lastActiveDay)} · ${_days(r.activeDays)} in tutto',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.white60, fontSize: 12),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            _stat(p, Icons.local_fire_department_rounded, '${r.currentStreak}',
                alive ? p.adminAmber : AppColors.white38, 'di fila'),
            _stat(p, Icons.emoji_events_outlined, '${r.longestStreak}', p.adminCyan, 'record'),
            _stat(p, Icons.star_rounded, '${r.points}', p.adminGreen, 'punti'),
          ]),
        ),
      ),
    );
  }

  Widget _stat(AppPalette p, IconData icon, String value, Color tone, String label) => SizedBox(
        width: 52,
        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: <Widget>[
            Icon(icon, size: 15, color: tone),
            const SizedBox(width: 2),
            Flexible(
              child: Text(value,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ]),
          Text(label, style: TextStyle(color: AppColors.white54, fontSize: 10)),
        ]),
      );

  // ---------------------------------------------------------------- scheda utente
  Future<void> _openDetail(EngagementRow r) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.eleganceDeepNavy,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (BuildContext sheetContext) => _EngagementDetailSheet(api: _api, row: r),
    );
  }
}

class _EngagementDetailSheet extends StatefulWidget {
  final EngagementApiService api;
  final EngagementRow row;

  const _EngagementDetailSheet({required this.api, required this.row});

  @override
  State<_EngagementDetailSheet> createState() => _EngagementDetailSheetState();
}

class _EngagementDetailSheetState extends State<_EngagementDetailSheet> {
  EngagementDetail? _detail;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.api.detail(widget.row.userId).then((EngagementDetail d) {
      if (mounted) setState(() => _detail = d);
    }).catchError((Object e) {
      if (mounted) setState(() => _error = e.toString());
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final EngagementRow r = _detail?.row ?? widget.row;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.95,
      builder: (BuildContext _, ScrollController controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: <Widget>[
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.white24, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 14),
          Text(r.name, style: TextStyle(color: p.pureWhite, fontSize: 18, fontWeight: FontWeight.w700)),
          if ((r.email ?? '').isNotEmpty)
            Text(r.email!, style: TextStyle(color: AppColors.white60, fontSize: 12)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
            _chip(p, Icons.local_fire_department_rounded, 'Di fila: ${_AdminEngagementPageState._days(r.currentStreak)}',
                r.currentStreak > 0 ? p.adminAmber : AppColors.white38),
            _chip(p, Icons.emoji_events_outlined,
                'Record: ${_AdminEngagementPageState._days(r.longestStreak)}'
                '${r.longestStreakEnd != null ? ' (fino al ${_AdminEngagementPageState._date(r.longestStreakEnd)})' : ''}',
                p.adminCyan),
            _chip(p, Icons.calendar_month_outlined, 'Giorni attivi: ${r.activeDays}', p.skyBlue),
            _chip(p, Icons.star_rounded, 'Punti: ${r.points}', p.adminGreen),
            _chip(p, Icons.flag_outlined, 'Primo accesso: ${_AdminEngagementPageState._date(r.firstActiveDay)}',
                AppColors.white60),
          ]),
          const SizedBox(height: 18),
          if (_error != null)
            Text(_error!, style: TextStyle(color: AppColors.white70))
          else if (_detail == null)
            Center(child: Padding(padding: const EdgeInsets.all(20), child: CircularProgressIndicator(color: p.skyBlue)))
          else ...<Widget>[
            Text('Ultime ${(_detail!.windowDays / 7).ceil()} settimane',
                style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            _heatmap(p, _detail!),
            const SizedBox(height: 18),
            Text('Punti', style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            if (_detail!.events.isEmpty)
              Text('Nessun punto ancora.', style: TextStyle(color: AppColors.white54))
            else
              for (final ev in _detail!.events)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: <Widget>[
                    Icon(ev.kind == 'streak_bonus' ? Icons.local_fire_department_rounded : Icons.login_rounded,
                        size: 16, color: ev.kind == 'streak_bonus' ? p.adminAmber : AppColors.white60),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_AdminEngagementPageState._kindLabel(ev.kind)}'
                        '${(ev.note ?? '').isNotEmpty ? ' · ${ev.note}' : ''}',
                        style: TextStyle(color: AppColors.white70, fontSize: 13),
                      ),
                    ),
                    Text(_AdminEngagementPageState._date(ev.day),
                        style: TextStyle(color: AppColors.white54, fontSize: 12)),
                    const SizedBox(width: 10),
                    Text('+${ev.points}', style: TextStyle(color: p.adminGreen, fontWeight: FontWeight.w700)),
                  ]),
                ),
          ],
        ],
      ),
    );
  }

  Widget _chip(AppPalette p, IconData icon, String text, Color tone) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: tone.withValues(alpha: 0.30)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Icon(icon, size: 14, color: tone),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: p.pureWhite, fontSize: 12)),
        ]),
      );

  /// Griglia stile «contributi»: una colonna per settimana (lun → dom).
  Widget _heatmap(AppPalette p, EngagementDetail d) {
    final DateTime today = DateTime(d.today.year, d.today.month, d.today.day);
    final int weeks = (d.windowDays / 7).ceil();
    final DateTime lastMonday = today.subtract(Duration(days: today.weekday - 1));
    final DateTime firstMonday = lastMonday.subtract(Duration(days: 7 * (weeks - 1)));
    const List<String> dayLetters = <String>['L', 'M', 'M', 'G', 'V', 'S', 'D'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Column(children: <Widget>[
          for (final String l in dayLetters)
            SizedBox(
              height: 16,
              width: 14,
              child: Text(l, style: TextStyle(color: AppColors.white38, fontSize: 9)),
            ),
        ]),
        for (int w = 0; w < weeks; w++)
          Column(children: <Widget>[
            for (int wd = 0; wd < 7; wd++)
              Builder(builder: (BuildContext _) {
                final DateTime day = firstMonday.add(Duration(days: 7 * w + wd));
                final bool future = day.isAfter(today);
                final bool on = d.days.contains(day);
                return Tooltip(
                  message: _AdminEngagementPageState._date(day),
                  child: Container(
                    width: 13,
                    height: 13,
                    margin: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      color: future
                          ? Colors.transparent
                          : on
                              ? p.adminAmber.withValues(alpha: 0.85)
                              : AppColors.white10,
                      borderRadius: BorderRadius.circular(3),
                      border: day == today ? Border.all(color: p.skyBlue, width: 1.2) : null,
                    ),
                  ),
                );
              }),
          ]),
      ]),
    );
  }
}
