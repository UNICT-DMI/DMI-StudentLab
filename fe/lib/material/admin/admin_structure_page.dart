import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/user_facing_error.dart';
import '../../social/admin/admin_material_storage_api_service.dart';
import '../../theme/app_palette.dart';
import '../../widgets/studentlab_ui/studentlab_ui.dart';
import '../drive_direct_upload.dart';
import 'structure_api_service.dart';

/// Admin › Materiali e storage › Struttura Drive: ateneo › dipartimento › corso › materia › cartelle › file.
/// Le modifiche valgono subito anche per la sezione Materiale degli studenti.
class AdminStructurePage extends StatefulWidget {
  const AdminStructurePage({super.key});

  @override
  State<AdminStructurePage> createState() => _AdminStructurePageState();
}

enum _Kind { root, university, department, course, subject, folder, file }

class _Node {
  final String key;
  final _Kind kind;
  String label;
  final _Node? parent;
  final List<_Node> children = <_Node>[];
  final int? subjectId;
  final List<String> path;
  final Map<String, dynamic>? file;

  _Node(this.key, this.kind, this.label, this.parent, {this.subjectId, this.path = const <String>[], this.file});

  bool get isContainer => kind != _Kind.file;
  int? get materialId => file == null ? null : (file!['id'] as num?)?.toInt();

  _Node child(String key, _Kind kind, String label, {int? subjectId, List<String> path = const <String>[]}) {
    for (final _Node c in children) {
      if (c.key == key) return c;
    }
    final _Node n = _Node(key, kind, label, this, subjectId: subjectId, path: path);
    children.add(n);
    return n;
  }

  List<_Node> get trail {
    final List<_Node> out = <_Node>[];
    _Node? n = this;
    while (n != null) {
      out.insert(0, n);
      n = n.parent;
    }
    return out;
  }

  int get fileCount => kind == _Kind.file ? 1 : children.fold<int>(0, (int s, _Node c) => s + c.fileCount);

  /// File della cartella e delle sottocartelle.
  List<int> get materialIds => kind == _Kind.file
      ? <int>[if (materialId != null) materialId!]
      : children.expand((_Node c) => c.materialIds).toList();
}

class _AdminStructurePageState extends State<AdminStructurePage> {
  final StructureApiService _api = StructureApiService();
  final AdminMaterialStorageApiService _storage = AdminMaterialStorageApiService();
  final TextEditingController _search = TextEditingController();
  _Node _root = _Node('root', _Kind.root, 'StudentLab', null);
  _Node? _current;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String _query = '';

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

  Future<void> _load({List<String>? keepTrail}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> data = await _api.tree();
      final _Node root = _build(data);
      _Node target = root;
      for (final String key in keepTrail ?? (_current?.trail.map((_Node n) => n.key).toList() ?? <String>[])) {
        if (key == 'root') continue;
        _Node? next;
        for (final _Node c in target.children) {
          if (c.key == key) next = c;
        }
        if (next == null) break;
        target = next;
      }
      if (!mounted) return;
      setState(() {
        _root = root;
        _current = target;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e, 'Struttura non caricata');
      });
    }
  }

  static bool _isCulture(Map<String, dynamic> s) =>
      '${s['university_code'] ?? ''}'.toUpperCase() == 'STUDENTLAB' &&
      '${s['department_code'] ?? ''}'.toUpperCase() == 'CULTURA';

  _Node _build(Map<String, dynamic> data) {
    final _Node root = _Node('root', _Kind.root, 'StudentLab', null);
    final Map<int, _Node> subjects = <int, _Node>{};
    final List<Map<String, dynamic>> rows = (data['subjects'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map m) => Map<String, dynamic>.from(m))
        .toList();
    for (final Map<String, dynamic> s in rows) {
      final int id = (s['id'] as num).toInt();
      _Node parent;
      if (_isCulture(s)) {
        parent = root.child('cultura', _Kind.department, 'Cultura generale');
      } else {
        final String uni = '${s['university_code'] ?? s['university'] ?? ''}';
        final String dep = '${s['department_code'] ?? s['department'] ?? ''}';
        final String course = '${s['course_code'] ?? s['course'] ?? ''}';
        parent = root
            .child('u:$uni', _Kind.university, '${s['university'] ?? uni}')
            .child('d:$uni/$dep', _Kind.department, '${s['department'] ?? dep}')
            .child('c:$uni/$dep/$course', _Kind.course, '${s['course'] ?? course}');
      }
      subjects[id] = parent.child('s:$id', _Kind.subject, '${s['name'] ?? ''}', subjectId: id);
    }
    _Node folder(int subjectId, List<String> path) {
      _Node n = subjects[subjectId]!;
      for (int i = 0; i < path.length; i++) {
        n = n.child('f:${path[i]}', _Kind.folder, path[i], subjectId: subjectId, path: path.sublist(0, i + 1));
      }
      return n;
    }

    for (final Map f in (data['folders'] as List? ?? const <dynamic>[]).whereType<Map>()) {
      final int? sid = (f['subject_id'] as num?)?.toInt();
      if (sid == null || !subjects.containsKey(sid)) continue;
      folder(sid, (f['path'] as List? ?? const <dynamic>[]).map((dynamic e) => '$e').toList());
    }
    for (final Map raw in (data['files'] as List? ?? const <dynamic>[]).whereType<Map>()) {
      final Map<String, dynamic> f = Map<String, dynamic>.from(raw);
      final int? sid = (f['subject_id'] as num?)?.toInt();
      if (sid == null || !subjects.containsKey(sid)) continue;
      final List<String> path = (f['path'] as List? ?? const <dynamic>[]).map((dynamic e) => '$e').toList();
      final _Node parent = folder(sid, path);
      parent.children.add(_Node('m:${f['id']}', _Kind.file, '${f['name'] ?? f['original_name'] ?? ''}', parent,
          subjectId: sid, path: path, file: f));
    }
    void sort(_Node n) {
      n.children.sort((_Node a, _Node b) {
        if (a.isContainer != b.isContainer) return a.isContainer ? -1 : 1;
        return a.label.toLowerCase().compareTo(b.label.toLowerCase());
      });
      n.children.forEach(sort);
    }

    sort(root);
    return root;
  }

  // ---------------------------------------------------------------- azioni

  Future<void> _run(Future<dynamic> Function() action, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e, 'Operazione non riuscita'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askName(String title, {String initial = ''}) async {
    final TextEditingController c = TextEditingController(text: initial);
    final String? value = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Nome'),
          onSubmitted: (String v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(c.text.trim()), child: const Text('Salva')),
        ],
      ),
    );
    c.dispose();
    if (value == null || value.isEmpty || value.contains('/') || value.contains('\\')) return null;
    return value;
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  Future<void> _newFolder(_Node parent) async {
    final String? name = await _askName('Nuova cartella');
    if (name == null || parent.subjectId == null) return;
    await _run(() => _api.createFolder(parent.subjectId!, <String>[...parent.path, name]), 'Cartella creata');
  }

  Future<void> _rename(_Node n) async {
    final String? name = await _askName('Rinomina', initial: n.label);
    if (name == null || name == n.label) return;
    if (n.kind == _Kind.file) {
      await _run(() => _storage.rename(source: 'public', materialId: n.materialId!, displayName: name), 'Rinominato');
    } else if (n.kind == _Kind.folder) {
      await _run(() => _api.renameFolder(n.subjectId!, n.path, name), 'Rinominata');
    }
  }

  Future<void> _move(_Node n) async {
    final _Node? dest = await _pickDestination(n);
    if (dest == null || dest.subjectId == null) return;
    if (n.kind == _Kind.file) {
      await _run(
          () => _storage.placePublicFile(materialId: n.materialId!, subjectId: dest.subjectId!, pathSegments: dest.path),
          'Spostato');
    } else if (n.kind == _Kind.folder) {
      await _run(() => _api.moveFolder(n.subjectId!, n.path, dest.subjectId!, dest.path), 'Spostata');
    }
  }

  Future<void> _remove(_Node n) async {
    if (n.kind == _Kind.folder && n.fileCount == 0) {
      if (!await _confirm('Elimina cartella', '«${n.label}» è vuota.', 'Elimina')) return;
      await _run(() => _api.deleteEmptyFolder(n.subjectId!, n.path), 'Eliminata');
      return;
    }
    final int count = n.fileCount;
    if (!await _confirm('Togli dalla struttura', '«${n.label}» · ${count == 1 ? '1 file' : '$count file'}',
        'Togli')) {
      return;
    }
    await _run(() async {
      await _storage.removeFromStructure(
        materialIds: n.materialIds,
        subjectId: n.kind == _Kind.folder ? n.subjectId : null,
        pathSegments: n.kind == _Kind.folder ? n.path : null,
      );
    }, 'Tolto dalla struttura');
  }

  Future<void> _actions(_Node n) async {
    final p = context.palette;
    final List<(IconData, String, Future<void> Function(), bool)> items = <(IconData, String, Future<void> Function(), bool)>[
      if (n.kind == _Kind.subject || n.kind == _Kind.folder)
        (Icons.create_new_folder_outlined, 'Nuova cartella', () => _newFolder(n), false),
      if (n.kind == _Kind.subject || n.kind == _Kind.folder)
        (Icons.upload_file_rounded, 'File', () => _uploadFile(n), false),
      if (n.kind == _Kind.subject || n.kind == _Kind.folder)
        (Icons.folder_zip_outlined, 'Zip come cartella', () => _uploadZip(n), false),
      if (n.kind == _Kind.subject || n.kind == _Kind.folder)
        (Icons.add_to_drive_rounded, 'Cartella da Drive o MEGA', () => _importFromDrive(n), false),
      if (n.kind == _Kind.folder || n.kind == _Kind.file) (Icons.edit_outlined, 'Rinomina', () => _rename(n), false),
      if (n.kind == _Kind.folder || n.kind == _Kind.file)
        (Icons.drive_file_move_outline, 'Sposta', () => _move(n), false),
      if (n.kind == _Kind.folder || n.kind == _Kind.file)
        (Icons.remove_circle_outline_rounded, n.kind == _Kind.folder && n.fileCount == 0 ? 'Elimina' : 'Togli dalla struttura',
            () => _remove(n), true),
    ];
    if (items.isEmpty) return;
    final Future<void> Function()? chosen = await showModalBottomSheet<Future<void> Function()>(
      context: context,
      backgroundColor: p.eleganceMidnight,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (BuildContext ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          ListTile(
            leading: Icon(_icon(n), color: _tint(n, p)),
            title: Text(n.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.pureWhite, fontWeight: FontWeight.w700)),
            subtitle: Text(_where(n), style: SlText.muted(p), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          const Divider(height: 1),
          for (final (IconData icon, String label, Future<void> Function() run, bool danger) in items)
            ListTile(
              leading: Icon(icon, color: danger ? p.adminCoral : p.pureWhite),
              title: Text(label, style: TextStyle(color: danger ? p.adminCoral : p.pureWhite)),
              onTap: () => Navigator.of(ctx).pop(run),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (chosen != null) await chosen();
  }

  /// Sceglie dove spostare: una materia o una sua cartella.
  Future<_Node?> _pickDestination(_Node moving) async {
    final p = context.palette;
    _Node at = moving.parent ?? _root;
    return showModalBottomSheet<_Node>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.eleganceMidnight,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter set) {
          final List<_Node> options = at.children
              .where((_Node c) => c.isContainer && !(moving.kind == _Kind.folder && identical(c, moving)))
              .toList();
          final bool canDrop = at.subjectId != null && !identical(at, moving.parent);
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.75,
            child: Column(children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 16, 4),
                child: Row(children: <Widget>[
                  IconButton(
                    onPressed: at.parent == null ? null : () => set(() => at = at.parent!),
                    icon: Icon(Icons.arrow_back_rounded, color: p.pureWhite),
                  ),
                  Expanded(
                    child: Text(at.kind == _Kind.root ? 'Sposta in' : at.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.pureWhite, fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
              _Crumbs(trail: at.trail, onTap: (_Node n) => set(() => at = n)),
              const Divider(height: 1),
              Expanded(
                child: ListView(children: <Widget>[
                  for (final _Node c in options)
                    ListTile(
                      leading: Icon(_icon(c), color: _tint(c, p)),
                      title: Text(c.label, style: TextStyle(color: p.pureWhite)),
                      trailing: Icon(Icons.chevron_right_rounded, color: p.pureWhite.withValues(alpha: 0.4)),
                      onTap: () => set(() => at = c),
                    ),
                ]),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: <Widget>[
                    Expanded(
                      child: OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annulla')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: canDrop ? () => Navigator.of(ctx).pop(at) : null,
                        child: const Text('Sposta qui'),
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }

  /// Barra di avanzamento con «Ferma», per caricamenti e importazioni lunghe.
  _Progress _progress(String title) {
    final _Progress pr = _Progress();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          ValueListenableBuilder<double?>(
            valueListenable: pr.value,
            builder: (_, double? v, _) => LinearProgressIndicator(value: v),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(valueListenable: pr.status, builder: (_, String v, _) => Text(v)),
        ]),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              pr.stop = true;
              pr.status.value = 'Mi fermo dopo questo file…';
            },
            child: const Text('Ferma'),
          ),
        ],
      ),
    );
    return pr;
  }

  Future<void> _report(_Progress pr, String title, {required int done, int skipped = 0, required List<String> errors,
      int failed = 0}) async {
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(pr.stop ? '$title: fermato' : title),
        content: Text(<String>[
          'Caricati: $done',
          if (skipped > 0) 'Saltati: $skipped',
          if (failed > 0) 'Non caricati: $failed',
          ...errors,
        ].join('\n')),
        actions: <Widget>[FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
      ),
    );
    pr.dispose();
    await _load();
  }

  /// Carica [files] (percorso relativo, nome, byte) dentro [dest], direttamente su Drive.
  Future<void> _sendFiles(_Node dest, List<(List<String>, String, Uint8List)> files, String title) async {
    final DriveDirectUpload drive = DriveDirectUpload();
    final _Progress pr = _progress(title);
    int done = 0, failed = 0;
    final List<String> errors = <String>[];
    final Set<String> made = <String>{};
    for (int i = 0; i < files.length; i++) {
      if (pr.stop) break;
      final (List<String> rel, String name, Uint8List bytes) = files[i];
      final List<String> path = <String>[...dest.path, ...rel];
      for (int k = dest.path.length + 1; k <= path.length; k++) {
        final String key = path.sublist(0, k).join('/');
        if (made.add(key)) {
          try {
            await _api.createFolder(dest.subjectId!, path.sublist(0, k));
          } catch (_) {
            // esiste già
          }
        }
      }
      pr.status.value = '${i + 1} di ${files.length} · $name';
      try {
        await drive.uploadTo(
          sessionPath: '/admin/material-storage/structure/upload/session',
          completePath: '/admin/material-storage/structure/upload/complete',
          extra: <String, dynamic>{'subject_id': dest.subjectId, 'path_segments': path},
          filename: name,
          bytes: bytes,
          onProgress: (double v) => pr.value.value = (i + v) / files.length,
        );
        done++;
      } catch (e) {
        failed++;
        if (errors.length < 5) errors.add('$name: ${friendlyError(e, 'errore')}');
      }
      pr.value.value = (i + 1) / files.length;
    }
    await _report(pr, title, done: done, failed: failed, errors: errors);
  }

  Future<void> _uploadFile(_Node here) async {
    if (here.subjectId == null) return;
    final FilePickerResult? picked = await FilePicker.pickFiles(allowMultiple: true, withData: true);
    if (picked == null || picked.files.isEmpty || !mounted) return;
    final List<(List<String>, String, Uint8List)> files = <(List<String>, String, Uint8List)>[
      for (final PlatformFile f in picked.files)
        if (f.bytes != null && f.bytes!.isNotEmpty) (const <String>[], f.name, f.bytes!),
    ];
    if (files.isEmpty) return;
    await _sendFiles(here, files, 'Carica file');
  }

  static bool _skipZipEntry(String path) {
    final List<String> parts = path.split('/');
    return parts.any((String p) => p == '__MACOSX' || p.startsWith('._') || p == '.DS_Store' || p == 'Thumbs.db');
  }

  Future<void> _uploadZip(_Node here) async {
    if (here.subjectId == null) return;
    final FilePickerResult? picked = await FilePicker.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: const <String>['zip'],
    );
    if (picked == null || picked.files.isEmpty) return;
    final PlatformFile zip = picked.files.first;
    final Uint8List? zipBytes = zip.bytes;
    if (zipBytes == null || !mounted) return;
    final List<(List<String>, String, Uint8List)> entries = <(List<String>, String, Uint8List)>[];
    try {
      final Archive archive = ZipDecoder().decodeBytes(zipBytes);
      for (final ArchiveFile f in archive.files) {
        final String name = f.name.replaceAll('\\', '/');
        if (!f.isFile || _skipZipEntry(name)) continue;
        final List<String> parts = name.split('/').where((String p) => p.trim().isNotEmpty).toList();
        if (parts.isEmpty || parts.any((String p) => p == '..' || p == '.')) continue;
        final dynamic content = f.content;
        final Uint8List bytes = content is Uint8List ? content : Uint8List.fromList(List<int>.from(content as List));
        if (bytes.isEmpty) continue;
        entries.add((parts.sublist(0, parts.length - 1), parts.last, bytes));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Zip non leggibile: ${friendlyError(e, 'errore')}')));
      return;
    }
    if (entries.isEmpty || !mounted) return;
    // Se tutto lo zip sta in una sola cartella, quella è la radice: niente doppione.
    final Set<String> tops = entries.map((e) => e.$1.isEmpty ? '' : e.$1.first).toSet();
    final bool single = tops.length == 1 && tops.first.isNotEmpty;
    final String base = single ? tops.first : zip.name.replaceAll(RegExp(r'\.zip$', caseSensitive: false), '');
    final List<(List<String>, String, Uint8List)> relative = single
        ? entries.map((e) => (e.$1.sublist(1), e.$2, e.$3)).toList()
        : entries;
    final TextEditingController name = TextEditingController(text: base);
    final Set<String> folders = <String>{for (final e in relative) if (e.$1.isNotEmpty) e.$1.join(' › ')};
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(zip.name),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            TextField(controller: name, maxLength: 80, decoration: const InputDecoration(labelText: 'Nome della cartella')),
            Text('Dove: ${<String>[..._where(here).split(' › ').where((String x) => x.isNotEmpty), here.label].join(' › ')}'),
            const SizedBox(height: 8),
            Text('${relative.length} file · ${folders.length} sottocartelle'),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView(shrinkWrap: true, children: <Widget>[
                for (final String f in (folders.toList()..sort()).take(40))
                  Row(children: <Widget>[
                    const Icon(Icons.folder_rounded, size: 16),
                    const SizedBox(width: 6),
                    Expanded(child: Text(f, overflow: TextOverflow.ellipsis)),
                  ]),
                for (final e in relative.where((e) => e.$1.isEmpty).take(20))
                  Row(children: <Widget>[
                    const Icon(Icons.description_outlined, size: 16),
                    const SizedBox(width: 6),
                    Expanded(child: Text(e.$2, overflow: TextOverflow.ellipsis)),
                  ]),
              ]),
            ),
          ]),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text('Carica ${relative.length} file')),
        ],
      ),
    );
    final String root = name.text.trim();
    name.dispose();
    if (ok != true || root.isEmpty || root.contains('/') || root.contains('\\') || !mounted) return;
    if (here.path.length + 1 + relative.fold<int>(0, (int m, e) => e.$1.length > m ? e.$1.length : m) > 8) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Troppe cartelle una dentro l\'altra: al massimo otto livelli.')));
      return;
    }
    await _sendFiles(here, relative.map((e) => (<String>[root, ...e.$1], e.$2, e.$3)).toList(), 'Zip come cartella');
  }

  Future<void> _addMenu(_Node here) async {
    final p = context.palette;
    final Future<void> Function()? chosen = await showModalBottomSheet<Future<void> Function()>(
      context: context,
      backgroundColor: p.eleganceMidnight,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (BuildContext ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Aggiungi', style: TextStyle(color: p.pureWhite, fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
          ListTile(
            leading: Icon(Icons.create_new_folder_outlined, color: p.pureWhite),
            title: Text('Nuova cartella', style: TextStyle(color: p.pureWhite)),
            onTap: () => Navigator.of(ctx).pop(() => _newFolder(here)),
          ),
          ListTile(
            leading: Icon(Icons.upload_file_rounded, color: p.pureWhite),
            title: Text('File', style: TextStyle(color: p.pureWhite)),
            onTap: () => Navigator.of(ctx).pop(() => _uploadFile(here)),
          ),
          ListTile(
            leading: Icon(Icons.folder_zip_outlined, color: p.pureWhite),
            title: Text('Zip come cartella', style: TextStyle(color: p.pureWhite)),
            onTap: () => Navigator.of(ctx).pop(() => _uploadZip(here)),
          ),
          ListTile(
            leading: Icon(Icons.add_to_drive_rounded, color: p.pureWhite),
            title: Text('Cartella da Drive o MEGA', style: TextStyle(color: p.pureWhite)),
            onTap: () => Navigator.of(ctx).pop(() => _importFromDrive(here)),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (chosen != null) await chosen();
  }

  static bool _isDriveFolder(Map<String, dynamic> e) => e['mime_type'] == 'application/vnd.google-apps.folder';

  Future<List<Map<String, dynamic>>> _driveChildren(String? folderId) async {
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    String? token;
    do {
      final Map<String, dynamic> page = await _storage.getDriveTree(folderId, token);
      out.addAll((page['items'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((Map m) => Map<String, dynamic>.from(m)));
      token = page['next_page_token'] as String?;
    } while (token != null && token.isNotEmpty);
    return out;
  }

  /// Sceglie cartelle e file su Drive e li mette in [dest] (materia o cartella), con le sottocartelle.
  Future<void> _importFromDrive(_Node dest) async {
    if (dest.subjectId == null) return;
    final List<Map<String, dynamic>>? picked = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.eleganceMidnight,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (BuildContext ctx) => _DrivePicker(load: _driveChildren, isFolder: _isDriveFolder, target: dest.label),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final ValueNotifier<String> status = ValueNotifier<String>('Leggo le cartelle…');
    final ValueNotifier<double?> progress = ValueNotifier<double?>(null);
    bool stop = false;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Importa da Drive'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          ValueListenableBuilder<double?>(
            valueListenable: progress,
            builder: (_, double? v, _) => LinearProgressIndicator(value: v),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(valueListenable: status, builder: (_, String v, _) => Text(v)),
        ]),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              stop = true;
              status.value = 'Mi fermo dopo questo file…';
            },
            child: const Text('Ferma'),
          ),
        ],
      ),
    );
    int done = 0, skipped = 0, failed = 0;
    final List<String> errors = <String>[];
    try {
      final List<(Map<String, dynamic>, List<String>)> files = <(Map<String, dynamic>, List<String>)>[];
      final List<List<String>> folders = <List<String>>[];
      Future<void> collect(Map<String, dynamic> item, List<String> rel) async {
        if (stop || files.length >= 3000) return;
        if (_isDriveFolder(item)) {
          final List<String> here = <String>[...rel, '${item['name']}'];
          folders.add(here);
          status.value = 'Leggo «${item['name']}»…';
          for (final Map<String, dynamic> c in await _driveChildren('${item['id']}')) {
            await collect(c, here);
          }
        } else {
          files.add((item, rel));
        }
      }

      for (final Map<String, dynamic> item in picked) {
        await collect(item, const <String>[]);
      }
      for (final List<String> f in folders) {
        if (stop) break;
        final List<String> path = <String>[...dest.path, ...f];
        if (path.length > 8) continue;
        try {
          await _api.createFolder(dest.subjectId!, path);
        } catch (_) {
          // esiste già: va bene così
        }
      }
      for (int i = 0; i < files.length; i++) {
        if (stop) break;
        final (Map<String, dynamic> file, List<String> rel) = files[i];
        progress.value = (i + 1) / files.length;
        status.value = '${i + 1} di ${files.length} · ${file['name']}';
        final String mime = '${file['mime_type'] ?? ''}';
        if (file['indexed'] == true || mime.startsWith('application/vnd.google-apps.')) {
          skipped++;
          continue;
        }
        try {
          await _api.importDriveFile('${file['id']}', dest.subjectId!, <String>[...dest.path, ...rel]);
          done++;
        } on UserFacingError catch (e) {
          if (e.status == 409) {
            skipped++;
          } else {
            failed++;
            if (errors.length < 5) errors.add('${file['name']}: ${e.message}');
          }
        } catch (e) {
          failed++;
          if (errors.length < 5) errors.add('${file['name']}: ${friendlyError(e, 'errore')}');
        }
      }
    } catch (e) {
      errors.add(friendlyError(e, 'Drive non raggiungibile'));
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(stop ? 'Importazione fermata' : 'Importazione finita'),
        content: Text(<String>[
          'Importati: $done',
          if (skipped > 0) 'Già nel catalogo o documenti Google: $skipped',
          if (failed > 0) 'Non importati: $failed',
          ...errors,
        ].join('\n')),
        actions: <Widget>[FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
      ),
    );
    status.dispose();
    progress.dispose();
    await _load();
  }

  // ---------------------------------------------------------------- aspetto

  static IconData _icon(_Node n) {
    switch (n.kind) {
      case _Kind.root:
        return Icons.account_tree_outlined;
      case _Kind.university:
        return Icons.account_balance_outlined;
      case _Kind.department:
        return Icons.apartment_rounded;
      case _Kind.course:
        return Icons.school_outlined;
      case _Kind.subject:
        return Icons.menu_book_rounded;
      case _Kind.folder:
        return Icons.folder_rounded;
      case _Kind.file:
        final String mime = '${n.file?['mime_type'] ?? ''}';
        if (mime.contains('pdf')) return Icons.picture_as_pdf_outlined;
        if (mime.startsWith('image/')) return Icons.image_outlined;
        if (mime.contains('zip')) return Icons.folder_zip_outlined;
        return Icons.description_outlined;
    }
  }

  static Color _tint(_Node n, AppPalette p) {
    switch (n.kind) {
      case _Kind.folder:
        return p.adminAmber;
      case _Kind.file:
        return p.skyBlue;
      case _Kind.subject:
        return p.adminGreen;
      default:
        return p.adminCyan;
    }
  }

  static String _kindLabel(_Kind k) => switch (k) {
        _Kind.university => 'Ateneo',
        _Kind.department => 'Dipartimento',
        _Kind.course => 'Corso',
        _Kind.subject => 'Materia',
        _ => '',
      };

  String _where(_Node n) =>
      n.trail.skip(1).take(n.trail.length - 2).map((_Node t) => t.label).join(' › ');

  static String _size(num? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  Widget _chip(String text, Color color, {IconData? icon}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          if (icon != null) ...<Widget>[Icon(icon, size: 12, color: color), const SizedBox(width: 3)],
          Flexible(
            child: Text(text,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 11)),
          ),
        ]),
      );

  Widget _row(_Node n, {bool showWhere = false}) {
    final p = context.palette;
    final List<Widget> chips = <Widget>[
      if (n.kind != _Kind.file && n.kind != _Kind.folder) _chip(_kindLabel(n.kind), p.adminGreen, icon: Icons.link_rounded),
      if (n.isContainer) _chip('${n.fileCount} file', p.pureWhite.withValues(alpha: 0.7)),
      if (n.kind == _Kind.file) ...<Widget>[
        _chip(n.file?['source'] == 'drive' ? 'Drive' : 'StudentLab', p.adminCyan,
            icon: n.file?['source'] == 'drive' ? Icons.add_to_drive_rounded : Icons.cloud_outlined),
        if ('${n.file?['visibility_state']}' != 'visible')
          _chip('Nascosto', p.adminAmber, icon: Icons.visibility_off_outlined),
        if (_size(n.file?['size'] as num?).isNotEmpty) _chip(_size(n.file?['size'] as num?), p.pureWhite.withValues(alpha: 0.7)),
      ],
    ];
    final bool editable = n.kind == _Kind.subject || n.kind == _Kind.folder || n.kind == _Kind.file;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: p.eleganceMidnight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.pureWhite.withValues(alpha: 0.08)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            if (n.isContainer) {
              setState(() {
                _current = n;
                _search.clear();
                _query = '';
              });
            } else {
              _actions(n);
            }
          },
          onLongPress: editable ? () => _actions(n) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(children: <Widget>[
              SlIconTile(
                icon: _icon(n),
                tone: n.kind == _Kind.folder
                    ? SlTone.warning
                    : n.kind == _Kind.file
                        ? SlTone.info
                        : n.kind == _Kind.subject
                            ? SlTone.success
                            : SlTone.cyan,
                size: 38,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(n.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.pureWhite, fontSize: 14, fontWeight: FontWeight.w600)),
                  if (showWhere)
                    Text(_where(n), maxLines: 1, overflow: TextOverflow.ellipsis, style: SlText.muted(p)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 5, runSpacing: 4, children: chips),
                ]),
              ),
              if (editable)
                IconButton(
                  tooltip: 'Azioni',
                  onPressed: () => _actions(n),
                  icon: Icon(Icons.more_vert_rounded, color: p.pureWhite.withValues(alpha: 0.6)),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  List<_Node> _matches() {
    final String q = _query.toLowerCase();
    final List<_Node> out = <_Node>[];
    void walk(_Node n) {
      if (n.kind != _Kind.root && n.label.toLowerCase().contains(q)) out.add(n);
      if (out.length < 200) n.children.forEach(walk);
    }

    walk(_current?.kind == _Kind.root || _current == null ? _root : _current!);
    return out;
  }

  Widget _content() {
    final p = context.palette;
    final _Node here = _current ?? _root;
    if (_query.isNotEmpty) {
      final List<_Node> found = _matches();
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
        children: found.isEmpty
            ? <Widget>[
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text('Nessun risultato', style: SlText.muted(p))),
                ),
              ]
            : found.map((_Node n) => _row(n, showWhere: true)).toList(),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
        children: here.children.isEmpty
            ? <Widget>[
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text('Vuota', style: SlText.muted(p))),
                ),
              ]
            : here.children.map((_Node n) => _row(n)).toList(),
      ),
    );
  }

  Widget _treePane() {
    final p = context.palette;
    final Set<_Node> open = (_current?.trail ?? <_Node>[_root]).toSet();
    final List<Widget> rows = <Widget>[];
    void walk(_Node n, int depth) {
      for (final _Node c in n.children.where((_Node c) => c.isContainer)) {
        final bool selected = identical(c, _current);
        rows.add(InkWell(
          onTap: () => setState(() {
            _current = c;
            _search.clear();
            _query = '';
          }),
          child: Container(
            color: selected ? p.skyBlue.withValues(alpha: 0.14) : null,
            padding: EdgeInsets.fromLTRB(12.0 + depth * 16, 8, 12, 8),
            child: Row(children: <Widget>[
              Icon(open.contains(c) && c.children.any((_Node x) => x.isContainer)
                  ? Icons.expand_more_rounded
                  : Icons.chevron_right_rounded,
                  size: 18, color: p.pureWhite.withValues(alpha: 0.5)),
              Icon(_icon(c), size: 18, color: _tint(c, p)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(c.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.pureWhite, fontWeight: selected ? FontWeight.w700 : FontWeight.w400)),
              ),
              Text('${c.fileCount}', style: SlText.mono(p, size: 11)),
            ]),
          ),
        ));
        if (open.contains(c)) walk(c, depth + 1);
      }
    }

    walk(_root, 0);
    return ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: rows);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final _Node here = _current ?? _root;
    final bool canAdd = here.kind == _Kind.subject || here.kind == _Kind.folder;
    return PopScope(
      canPop: here.parent == null && _query.isEmpty,
      onPopInvokedWithResult: (bool didPop, dynamic _) {
        if (didPop) return;
        setState(() {
          if (_query.isNotEmpty) {
            _search.clear();
            _query = '';
          } else {
            _current = here.parent;
          }
        });
      },
      child: Scaffold(
        backgroundColor: p.darkElegance,
        appBar: AppBar(
          backgroundColor: p.brandNightBlue,
          foregroundColor: p.pureWhite,
          title: const Text('Struttura Drive'),
          actions: <Widget>[
            IconButton(
              tooltip: 'Aggiorna',
              onPressed: _loading ? null : () => _load(),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: TextField(
                controller: _search,
                onChanged: (String v) => setState(() => _query = v.trim()),
                style: TextStyle(color: p.pureWhite),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: here.kind == _Kind.root ? 'Cerca in tutto il catalogo' : 'Cerca in ${here.label}',
                  hintStyle: TextStyle(color: p.pureWhite.withValues(alpha: 0.5)),
                  prefixIcon: Icon(Icons.search_rounded, color: p.pureWhite.withValues(alpha: 0.7)),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () => setState(() {
                            _search.clear();
                            _query = '';
                          }),
                          icon: Icon(Icons.close_rounded, color: p.pureWhite.withValues(alpha: 0.7)),
                        ),
                  filled: true,
                  fillColor: p.pureWhite.withValues(alpha: 0.08),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
            ),
          ),
        ),
        floatingActionButton: canAdd && _query.isEmpty
            ? FloatingActionButton(
                tooltip: 'Aggiungi',
                onPressed: _busy ? null : () => _addMenu(here),
                child: const Icon(Icons.add_rounded),
              )
            : null,
        body: SafeArea(
          child: _loading && _current == null
              ? Center(child: CircularProgressIndicator(color: p.skyBlue))
              : _error != null && _current == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.pureWhite)),
                          const SizedBox(height: 12),
                          FilledButton(onPressed: () => _load(), child: const Text('Riprova')),
                        ]),
                      ),
                    )
                  : LayoutBuilder(builder: (BuildContext context, BoxConstraints box) {
                      final Widget main = Column(children: <Widget>[
                        if (_busy || _loading) LinearProgressIndicator(minHeight: 2, color: p.skyBlue),
                        if (_query.isEmpty)
                          _Crumbs(
                            trail: here.trail,
                            onTap: (_Node n) => setState(() => _current = n),
                          ),
                        Expanded(child: _content()),
                      ]);
                      if (box.maxWidth < 900) return main;
                      return Row(children: <Widget>[
                        SizedBox(
                          width: box.maxWidth >= 1300 ? 420 : 340,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border(right: BorderSide(color: p.pureWhite.withValues(alpha: 0.08))),
                            ),
                            child: _treePane(),
                          ),
                        ),
                        Expanded(child: main),
                      ]);
                    }),
        ),
      ),
    );
  }
}

class _Crumbs extends StatelessWidget {
  final List<_Node> trail;
  final void Function(_Node) onTap;

  const _Crumbs({required this.trail, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: trail.length,
        separatorBuilder: (_, _) => Icon(Icons.chevron_right_rounded, size: 16, color: p.pureWhite.withValues(alpha: 0.4)),
        itemBuilder: (BuildContext context, int i) {
          final _Node n = trail[trail.length - 1 - i];
          final bool last = i == 0;
          return ActionChip(
            onPressed: last ? null : () => onTap(n),
            label: Text(n.label, maxLines: 1, overflow: TextOverflow.ellipsis),
            labelStyle: TextStyle(color: p.pureWhite, fontSize: 12, fontWeight: last ? FontWeight.w700 : FontWeight.w400),
            backgroundColor: last ? p.skyBlue.withValues(alpha: 0.22) : p.pureWhite.withValues(alpha: 0.06),
            side: BorderSide.none,
            visualDensity: VisualDensity.compact,
          );
        },
      ),
    );
  }
}

class _DrivePicker extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> Function(String?) load;
  final bool Function(Map<String, dynamic>) isFolder;
  final String target;

  const _DrivePicker({required this.load, required this.isFolder, required this.target});

  @override
  State<_DrivePicker> createState() => _DrivePickerState();
}

class _DrivePickerState extends State<_DrivePicker> {
  final List<(String?, String)> _trail = <(String?, String)>[(null, 'Drive')];
  final Map<String, Map<String, dynamic>> _selected = <String, Map<String, dynamic>>{};
  List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<Map<String, dynamic>> items = await widget.load(_trail.last.$1);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e, 'Cartella non letta');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.85,
      child: Column(children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
          child: Row(children: <Widget>[
            IconButton(
              onPressed: _trail.length == 1
                  ? null
                  : () {
                      _trail.removeLast();
                      _open();
                    },
              icon: Icon(Icons.arrow_back_rounded, color: p.pureWhite),
            ),
            Expanded(
              child: Text(_trail.last.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.pureWhite, fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Icon(Icons.arrow_forward_rounded, size: 16, color: p.pureWhite.withValues(alpha: 0.5)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(widget.target,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.adminGreen)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: <Widget>[
            ChoiceChip(label: const Text('Drive'), selected: true, onSelected: (_) {}),
            const SizedBox(width: 8),
            ChoiceChip(label: const Text('MEGA · in arrivo'), selected: false, onSelected: null),
          ]),
        ),
        if (_loading) LinearProgressIndicator(minHeight: 2, color: p.skyBlue),
        const Divider(height: 1),
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: p.pureWhite)))
              : ListView(children: <Widget>[
                  for (final Map<String, dynamic> e in _items)
                    _tile(e, p),
                ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: <Widget>[
              Expanded(
                child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annulla')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _selected.isEmpty ? null : () => Navigator.of(context).pop(_selected.values.toList()),
                  child: Text(_selected.isEmpty ? 'Importa' : 'Importa (${_selected.length})'),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _tile(Map<String, dynamic> e, AppPalette p) {
    final String id = '${e['id']}';
    final bool folder = widget.isFolder(e);
    final bool indexed = e['indexed'] == true;
    final bool google = '${e['mime_type'] ?? ''}'.startsWith('application/vnd.google-apps.') && !folder;
    final bool disabled = indexed || google;
    return ListTile(
      leading: Checkbox(
        value: _selected.containsKey(id),
        onChanged: disabled
            ? null
            : (bool? v) => setState(() {
                  if (v == true) {
                    _selected[id] = e;
                  } else {
                    _selected.remove(id);
                  }
                }),
      ),
      title: Row(children: <Widget>[
        Icon(folder ? Icons.folder_rounded : Icons.description_outlined,
            size: 18, color: folder ? p.adminAmber : p.skyBlue),
        const SizedBox(width: 8),
        Expanded(
          child: Text('${e['name']}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.pureWhite.withValues(alpha: disabled ? 0.45 : 1))),
        ),
      ]),
      subtitle: indexed
          ? Text('Già nel catalogo', style: SlText.muted(p))
          : google
              ? Text('Documento Google', style: SlText.muted(p))
              : null,
      trailing: folder ? Icon(Icons.chevron_right_rounded, color: p.pureWhite.withValues(alpha: 0.5)) : null,
      onTap: folder
          ? () {
              _trail.add((id, '${e['name']}'));
              _open();
            }
          : disabled
              ? null
              : () => setState(() {
                    if (_selected.containsKey(id)) {
                      _selected.remove(id);
                    } else {
                      _selected[id] = e;
                    }
                  }),
    );
  }
}

class _Progress {
  final ValueNotifier<String> status = ValueNotifier<String>('Preparo…');
  final ValueNotifier<double?> value = ValueNotifier<double?>(null);
  bool stop = false;

  void dispose() {
    status.dispose();
    value.dispose();
  }
}
