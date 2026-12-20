import 'package:flutter/material.dart';

import '../../theme/nightTheme.dart';
import 'admin_access.dart';

/// Una voce dentro una sezione dell'Admin Panel.
///
/// - [builder]: apre una pagina che esiste già (i permessi admin vengono
///   ricontrollati sul server da [AdminHubPage.onOpen] prima di aprirla);
/// - [count]: facoltativo, quante cose aspettano una decisione (es. richieste
///   da verificare). Se fallisce non si mostra niente;
/// - [available] = false: funzione prevista ma non ancora pronta. Si vede con
///   «In arrivo» e non si apre.
class AdminHubEntry {
  final IconData icon;
  final String title;
  final String description;
  final WidgetBuilder? builder;
  final Future<int?> Function()? count;
  final bool available;

  const AdminHubEntry({
    required this.icon,
    required this.title,
    required this.description,
    this.builder,
    this.count,
    this.available = true,
  });

  const AdminHubEntry.comingSoon({
    required this.icon,
    required this.title,
    required this.description,
  })  : builder = null,
        count = null,
        available = false;
}

/// Un gruppo di voci con un titoletto (es. «Verifiche» dentro Account).
class AdminHubGroup {
  final String? title;
  final List<AdminHubEntry> entries;

  const AdminHubGroup({this.title, required this.entries});
}

/// Pagina di una sezione dell'Admin Panel (Da fare, Esercizi, Istituzione,
/// Account…).
///
/// Flusso: AdminPanelPage → riquadro della sezione → AdminHubPage → voce →
/// [onOpen] (ricontrolla i permessi admin sul server) → pagina della voce.
/// Al ritorno da una voce i contatori si ricaricano.
class AdminHubPage extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<AdminHubGroup> groups;
  final Future<void> Function(Widget page) onOpen;

  const AdminHubPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.groups,
    required this.onOpen,
  });

  @override
  State<AdminHubPage> createState() => _AdminHubPageState();
}

class _AdminHubPageState extends State<AdminHubPage> {
  final Map<AdminHubEntry, int?> _counts = <AdminHubEntry, int?>{};

  @override
  void initState() {
    super.initState();
    _loadCounts();
  }

  /// Solo le voci delle aree concesse; i gruppi rimasti vuoti spariscono.
  List<AdminHubGroup> get _visibleGroups => <AdminHubGroup>[
        for (final AdminHubGroup g in widget.groups)
          if (g.entries.any((AdminHubEntry e) => AdminAccess.showsTitle(e.title)))
            AdminHubGroup(
              title: g.title,
              entries: g.entries.where((AdminHubEntry e) => AdminAccess.showsTitle(e.title)).toList(),
            ),
      ];

  Future<void> _loadCounts() async {
    for (final AdminHubGroup group in _visibleGroups) {
      for (final AdminHubEntry entry in group.entries) {
        final Future<int?> Function()? count = entry.count;
        if (count == null) continue;
        count().then((int? value) {
          if (mounted) setState(() => _counts[entry] = value);
        }).catchError((Object _) {
          if (mounted) setState(() => _counts[entry] = null);
        });
      }
    }
  }

  Future<void> _open(AdminHubEntry entry) async {
    final WidgetBuilder? builder = entry.builder;
    if (!entry.available || builder == null) return;
    await widget.onOpen(builder(context));
    if (mounted) _loadCounts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: RefreshIndicator(
              onRefresh: _loadCounts,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: <Widget>[
                  Row(children: <Widget>[
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.brandNightBlue,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(widget.icon, color: AppColors.skyBlue),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        widget.subtitle,
                        style: TextStyle(color: AppColors.white54, fontSize: 13, height: 1.4),
                      ),
                    ),
                  ]),
                  for (final AdminHubGroup group in _visibleGroups) ...<Widget>[
                    const SizedBox(height: 20),
                    if (group.title != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10, left: 2),
                        child: Text(
                          group.title!.toUpperCase(),
                          style: TextStyle(
                            color: AppColors.white54,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                    for (final AdminHubEntry entry in group.entries) ...<Widget>[
                      _HubTile(entry: entry, count: _counts[entry], onTap: () => _open(entry)),
                      const SizedBox(height: 10),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  final AdminHubEntry entry;
  final int? count;
  final VoidCallback onTap;

  const _HubTile({required this.entry, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bool enabled = entry.available && entry.builder != null;
    final int? n = count;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(15),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.eleganceMidnight,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.10)),
            ),
            child: Row(children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.brandNightBlue,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(entry.icon, color: AppColors.skyBlue, size: 21),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(entry.title,
                      style: TextStyle(color: AppColors.pureWhite, fontSize: 14, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(entry.description,
                      style: TextStyle(color: AppColors.white54, fontSize: 11, height: 1.35)),
                ]),
              ),
              const SizedBox(width: 8),
              if (!enabled)
                _Badge(label: 'In arrivo', color: AppColors.white54)
              else if (n != null && n > 0)
                _Badge(label: n > 99 ? '99+' : '$n', color: AppColors.pendingAmber)
              else
                Icon(Icons.arrow_forward_ios_rounded, color: AppColors.white30, size: 14),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;

  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}
