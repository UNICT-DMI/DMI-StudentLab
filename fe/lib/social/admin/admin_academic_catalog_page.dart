import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/nightTheme.dart';
import 'academic_catalog_tools.dart';

/// Corsi da associare: corsi dichiarati che non sono nel catalogo («In attesa») e corsi aggiunti
/// al catalogo con passi facoltativi ancora da fare («Da completare»: news, calendario, materie).
/// La verifica del titolo (laureato o no) è separata e resta in «Percorsi accademici».
class AdminAcademicCatalogPage extends StatefulWidget {
  const AdminAcademicCatalogPage({super.key});

  @override
  State<AdminAcademicCatalogPage> createState() => _AdminAcademicCatalogPageState();
}

class _AdminAcademicCatalogPageState extends State<AdminAcademicCatalogPage> {
  final ApiService _api = ApiService();
  final GlobalKey<_PendingCoursesState> _pendingKey = GlobalKey<_PendingCoursesState>();
  int? _pending;
  int? _toComplete;
  int _setupVersion = 0;

  @override
  Widget build(BuildContext context) {
    String label(String text, int? count) => count == null ? text : '$text · $count';
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Corsi da associare'),
          actions: [
            IconButton(
              tooltip: 'Aggiorna',
              icon: const Icon(Icons.refresh),
              onPressed: () {
                _pendingKey.currentState?.load();
                setState(() => _setupVersion++);
              },
            ),
          ],
          bottom: TabBar(tabs: [
            Tab(text: label('In attesa', _pending)),
            Tab(text: label('Da completare', _toComplete)),
          ]),
        ),
        body: TabBarView(children: [
          _PendingCourses(
            key: _pendingKey,
            api: _api,
            onCount: (int n) => setState(() => _pending = n),
            onAssigned: () => setState(() => _setupVersion++),
          ),
          CatalogCoursesSetupView(
            key: ValueKey<int>(_setupVersion),
            onCount: (int n) => setState(() => _toComplete = n),
          ),
        ]),
      ),
    );
  }
}

/// Corsi dichiarati dagli utenti che non sono ancora nel catalogo.
class _PendingCourses extends StatefulWidget {
  final ApiService api;
  final ValueChanged<int> onCount;
  final VoidCallback onAssigned;

  const _PendingCourses({super.key, required this.api, required this.onCount, required this.onAssigned});

  @override
  State<_PendingCourses> createState() => _PendingCoursesState();
}

class _PendingCoursesState extends State<_PendingCourses> {
  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  int? _busyId;
  String? _error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<Map<String, dynamic>> rows = await widget.api.getAcademicCatalogRequests(admin: true);
      if (!mounted) return;
      setState(() => _requests = rows);
      widget.onCount(rows.length);
    } catch (e) {
      if (mounted) setState(() => _error = catalogErrorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _act(Map<String, dynamic> row, Future<bool> Function() action, String done) async {
    setState(() => _busyId = row['id'] as int);
    try {
      if (await action()) {
        await load();
        widget.onAssigned();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(catalogErrorText(e))));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  int _pathId(Map<String, dynamic> row) => row['academic_path_id'] as int;

  Future<void> _automatic(Map<String, dynamic> row) => _act(row, () async {
        await widget.api.retryAcademicCatalogRequest(row['id'] as int);
        return true;
      }, 'Corso riconosciuto dal catalogo.');

  Future<void> _associate(Map<String, dynamic> row) => _act(row, () async {
        final Map<String, dynamic> status = await widget.api.getAcademicPathCatalogStatus(_pathId(row));
        final Map<String, dynamic> options = await widget.api.getAcademicCatalogOptions();
        if (!mounted) return false;
        return showCatalogAssociationDialog(
          context,
          declared: status,
          courses: ((options['courses'] as List?) ?? const <dynamic>[])
              .whereType<Map>()
              .map((Map m) => Map<String, dynamic>.from(m))
              .toList(),
          submit: (Map<String, dynamic> data) => widget.api.associateAcademicPath(_pathId(row), data),
        );
      }, 'Percorso associato al catalogo.');

  Future<void> _askCorrection(Map<String, dynamic> row) => _act(
      row,
      () => showCorrectionRequestDialog(context, course: '${row['course'] ?? ''}',
          submit: (String note) => widget.api.requestAcademicPathCorrection(_pathId(row), note)),
      'Richiesta di correzione inviata all\'utente.');

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)));
    }
    if (_requests.isEmpty) {
      return RefreshIndicator(
        onRefresh: load,
        child: ListView(children: [
          const SizedBox(height: 120),
          Center(child: Text('Nessun corso in attesa.', style: TextStyle(color: AppColors.white60))),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        itemCount: _requests.length,
        itemBuilder: (BuildContext context, int index) => _card(_requests[index]),
      ),
    );
  }

  Widget _card(Map<String, dynamic> row) {
    final bool busy = _busyId == row['id'];
    final Color amber = AppColors.amber;
    final int suggestions = ((row['suggestions'] as List?) ?? const <dynamic>[]).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.white12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${row['course'] ?? ''}', style: TextStyle(color: AppColors.white, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('${row['department'] ?? ''} · ${row['university'] ?? ''}',
            style: TextStyle(color: AppColors.white60, fontSize: 12)),
        Text('Dichiarato da ${row['name'] ?? ''} · ${row['email'] ?? ''}',
            style: TextStyle(color: AppColors.white54, fontSize: 11.5)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          CatalogBadge(icon: Icons.link_off_rounded, label: 'Non nel catalogo', color: amber),
          if (suggestions > 0)
            CatalogBadge(
                icon: Icons.manage_search_rounded,
                label: suggestions == 1 ? '1 corrispondenza possibile' : '$suggestions corrispondenze possibili',
                color: AppColors.greenAccent),
        ]),
        const SizedBox(height: 12),
        if (busy)
          const LinearProgressIndicator()
        else ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _associate(row),
              style: ElevatedButton.styleFrom(
                backgroundColor: amber,
                foregroundColor: AppColors.eleganceSoftNight,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('Associa al catalogo'),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _automatic(row),
                style: OutlinedButton.styleFrom(
                  foregroundColor: amber,
                  side: BorderSide(color: amber.withOpacity(0.40)),
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.auto_fix_high_outlined),
                label: const Text('Riconosci'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _askCorrection(row),
                style: OutlinedButton.styleFrom(
                  foregroundColor: amber,
                  side: BorderSide(color: amber.withOpacity(0.40)),
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.reply_rounded),
                label: const Text('Chiedi correzione'),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}
