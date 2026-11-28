import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_palette.dart';
import 'theme_controller.dart';

/// Come si personalizza l'aspetto. L'`id` è salvato sul dispositivo.
enum StudentLabLookMode {
  coordinated('coordinated', 'Tutto coordinato', 'Il tema sceglie colori, mascotte, logo e icona'),
  brand('brand', 'Marchio unito', 'Colori a parte · mascotte e logo insieme · icona a parte'),
  separate('separate', 'Tutto separato', 'Colori, mascotte, logo e icona ognuno per conto suo');

  const StudentLabLookMode(this.id, this.label, this.description);

  final String id;
  final String label;
  final String description;

  static StudentLabLookMode fromId(String? id) =>
      StudentLabLookMode.values.firstWhere((m) => m.id == id, orElse: () => StudentLabLookMode.coordinated);
}

/// Una scelta per mascotte, logo o icona: un tema oppure un set di icone.
class StudentLabLookVariant {
  final String id;
  final String label;
  final bool isSet;

  const StudentLabLookVariant(this.id, this.label, {this.isSet = false});
}

/// Aspetto dell'app: oltre al tema dei colori ([StudentLabThemeController]),
/// mascotte, logo e icona sul telefono si possono scegliere a parte.
///
/// Flusso:
/// 1. [load] legge modo e scelte salvate su questo dispositivo;
/// 2. [mascotId], [logoId] e [iconId] dicono quale variante usare, secondo il
///    modo: in «Tutto coordinato» seguono il tema dei colori; in «Marchio
///    unito» mascotte e logo sono una sola scelta; in «Tutto separato» ognuno
///    ha la sua. Una scelta vuota (`null`) vuol dire «come i colori»
///    (per l'icona: «come il logo»);
/// 3. [StudentLabBrand] e [StudentLabAppIcon] leggono questi valori;
/// 4. a ogni cambio l'app si ridisegna, come quando cambi tema.
///
/// I set Rosso, Blu e Verde (cartelle `assets/icons/set*`) valgono per logo e
/// icona: per la mascotte ci sono solo le versioni dei temi.
class StudentLabLook extends ChangeNotifier {
  StudentLabLook._();

  static final StudentLabLook instance = StudentLabLook._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _kMode = 'studentlab.look.mode';
  static const String _kMascot = 'studentlab.look.mascot';
  static const String _kLogo = 'studentlab.look.logo';
  static const String _kIcon = 'studentlab.look.icon';

  /// Set di icone dentro l'app (logo in `assets/brand/`, icona Android come alias).
  static const List<StudentLabLookVariant> iconSets = <StudentLabLookVariant>[
    StudentLabLookVariant('set_rosso', 'Rosso', isSet: true),
    StudentLabLookVariant('set_blu', 'Blu', isSet: true),
    StudentLabLookVariant('set_verde', 'Verde', isSet: true),
  ];

  static List<StudentLabLookVariant> get themeVariants =>
      StudentLabTheme.values.map((t) => StudentLabLookVariant(t.id, t.label)).toList();

  static bool isSet(String id) => iconSets.any((v) => v.id == id);
  static bool isTheme(String id) => StudentLabTheme.values.any((t) => t.id == id);

  StudentLabLookMode _mode = StudentLabLookMode.coordinated;
  String? _mascot;
  String? _logo;
  String? _icon;

  StudentLabLookMode get mode => _mode;

  /// Scelte salvate (null = segue).
  String? get mascotChoice => _mascot;
  String? get logoChoice => _logo;
  String? get iconChoice => _icon;

  String get _themeId => StudentLabThemeController.instance.theme.id;

  /// Variante della mascotte (sempre un tema).
  String get mascotId => switch (_mode) {
        StudentLabLookMode.coordinated => _themeId,
        _ => _mascot ?? _themeId,
      };

  /// Variante del logo dentro l'app (tema o set).
  String get logoId => switch (_mode) {
        StudentLabLookMode.coordinated => _themeId,
        StudentLabLookMode.brand => mascotId,
        StudentLabLookMode.separate => _logo ?? _themeId,
      };

  /// Variante dell'icona sul telefono e nella scheda del browser.
  String get iconId => switch (_mode) {
        StudentLabLookMode.coordinated => _themeId,
        _ => _icon ?? logoId,
      };

  Future<void> load() async {
    try {
      _mode = StudentLabLookMode.fromId(await _storage.read(key: _kMode));
      _mascot = _valid(await _storage.read(key: _kMascot), allowSets: false);
      _logo = _valid(await _storage.read(key: _kLogo), allowSets: true);
      _icon = _valid(await _storage.read(key: _kIcon), allowSets: true);
    } catch (_) {
      _mode = StudentLabLookMode.coordinated;
    }
    StudentLabThemeController.instance.addListener(notifyListeners);
    notifyListeners();
  }

  static String? _valid(String? id, {required bool allowSets}) {
    if (id == null || id.isEmpty) return null;
    if (isTheme(id) || (allowSets && isSet(id))) return id;
    return null;
  }

  Future<void> setMode(StudentLabLookMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    await _save(_kMode, mode.id);
  }

  /// In «Marchio unito» questa è la scelta di mascotte e logo insieme.
  Future<void> setMascot(String? id) async {
    _mascot = _valid(id, allowSets: false);
    await _save(_kMascot, _mascot);
  }

  Future<void> setLogo(String? id) async {
    _logo = _valid(id, allowSets: true);
    await _save(_kLogo, _logo);
  }

  Future<void> setIcon(String? id) async {
    _icon = _valid(id, allowSets: true);
    await _save(_kIcon, _icon);
  }

  Future<void> _save(String key, String? value) async {
    notifyListeners();
    _rebuildEverything();
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (_) {
      // Resta applicato fino alla chiusura dell'app.
    }
  }

  /// Come per il tema: ogni widget rilegge mascotte e logo.
  void _rebuildEverything() {
    final Element? root = WidgetsBinding.instance.rootElement;
    if (root == null) return;
    void mark(Element element) {
      element.markNeedsBuild();
      element.visitChildren(mark);
    }
    root.visitChildren(mark);
  }

  // --- Immagini ------------------------------------------------------------

  /// Percorso dell'immagine `name` (es. `favicon`, `student_profile`) per la
  /// variante `id`. Notte usa gli originali; i set hanno solo il logo.
  static String assetFor(String id, String name, String original) {
    if (id == 'notte') return original;
    if (isSet(id)) return name == 'favicon' ? 'assets/brand/${id}_logo.png' : original;
    return 'assets/mascot/themes/${id}_$name.webp';
  }

  static String logoPreview(String id) => assetFor(id, 'favicon', 'assets/icons/favicon.png');

  static String mascotPreview(String id) =>
      assetFor(id, 'student_profile', 'assets/mascot/student_profile.png');

  static String labelOf(String id) {
    for (final StudentLabLookVariant v in iconSets) {
      if (v.id == id) return 'Set ${v.label}';
    }
    return StudentLabTheme.fromId(id).label;
  }
}
