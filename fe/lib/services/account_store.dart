import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../social/social_models.dart';

/// Un account salvato su questo dispositivo.
///
/// Il token resta solo nella memoria sicura (Keystore / Keychain; sul web
/// quella del browser) e non compare mai a schermo o nei messaggi.
class SavedAccount {
  final int id;
  final String name;
  final String email;
  final String role;
  final String typeName;
  final String token;
  final int lastUsedMs;
  final bool expired;

  const SavedAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.typeName,
    required this.token,
    required this.lastUsedMs,
    this.expired = false,
  });

  SocialUserType? get type {
    for (final SocialUserType t in SocialUserType.values) {
      if (t.name == typeName) return t;
    }
    return null;
  }

  SavedAccount copyWith({String? token, int? lastUsedMs, bool? expired, String? name, String? email, String? role, String? typeName}) {
    return SavedAccount(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      typeName: typeName ?? this.typeName,
      token: token ?? this.token,
      lastUsedMs: lastUsedMs ?? this.lastUsedMs,
      expired: expired ?? this.expired,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        'type': typeName,
        'token': token,
        'last_used': lastUsedMs,
        'expired': expired,
      };

  static SavedAccount? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final int? id = raw['id'] is int ? raw['id'] as int : int.tryParse('${raw['id']}');
    final String token = '${raw['token'] ?? ''}';
    if (id == null || token.isEmpty) return null;
    return SavedAccount(
      id: id,
      name: '${raw['name'] ?? ''}',
      email: '${raw['email'] ?? ''}',
      role: '${raw['role'] ?? ''}',
      typeName: '${raw['type'] ?? ''}',
      token: token,
      lastUsedMs: raw['last_used'] is int ? raw['last_used'] as int : 0,
      expired: raw['expired'] == true,
    );
  }
}

/// Elenco degli account salvati sul dispositivo (massimo [maxAccounts]).
///
/// Flusso: [AuthSession.setSession] → [remember]; «Cambia account» →
/// AuthService.switchAccount; «Esci» → [forget] dell'account in uso;
/// «Esci da tutti gli account» → [forgetAll]; token rifiutato dal server →
/// [markExpired] (l'account resta in elenco, serve di nuovo la password).
class AccountStore extends ChangeNotifier {
  AccountStore._();

  static final AccountStore instance = AccountStore._();

  static const String _key = 'studentlab_saved_accounts';
  static const int maxAccounts = 5;

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  List<SavedAccount> _accounts = <SavedAccount>[];
  bool _loaded = false;

  /// Dal più usato di recente.
  List<SavedAccount> get accounts {
    final List<SavedAccount> list = List<SavedAccount>.of(_accounts);
    list.sort((SavedAccount a, SavedAccount b) => b.lastUsedMs.compareTo(a.lastUsedMs));
    return List<SavedAccount>.unmodifiable(list);
  }

  bool get isEmpty => _accounts.isEmpty;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final String? raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return;
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) return;
      _accounts = decoded.map(SavedAccount.fromJson).whereType<SavedAccount>().toList();
      notifyListeners();
    } catch (e) {
      debugPrint('ACCOUNT STORE: elenco non leggibile, si riparte vuoto');
      _accounts = <SavedAccount>[];
    }
  }

  SavedAccount? byId(int id) {
    for (final SavedAccount a in _accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  SavedAccount? byToken(String token) {
    for (final SavedAccount a in _accounts) {
      if (a.token == token) return a;
    }
    return null;
  }

  /// Salva (o aggiorna) l'account appena entrato e lo segna come il più recente.
  Future<void> remember(SocialUser user, String token) async {
    await load();
    final SavedAccount fresh = SavedAccount(
      id: user.id,
      name: user.name,
      email: user.email,
      role: user.role,
      typeName: user.type.name,
      token: token,
      lastUsedMs: DateTime.now().millisecondsSinceEpoch,
    );
    _accounts.removeWhere((SavedAccount a) => a.id == user.id);
    _accounts.add(fresh);
    // Oltre il massimo esce quello usato meno di recente.
    while (_accounts.length > maxAccounts) {
      SavedAccount oldest = _accounts.first;
      for (final SavedAccount a in _accounts) {
        if (a.id != user.id && a.lastUsedMs < oldest.lastUsedMs) oldest = a;
      }
      if (oldest.id == user.id) break;
      _accounts.remove(oldest);
    }
    await _save();
  }

  Future<void> markExpired(int id) async {
    await load();
    final int i = _accounts.indexWhere((SavedAccount a) => a.id == id);
    if (i < 0 || _accounts[i].expired) return;
    _accounts[i] = _accounts[i].copyWith(expired: true);
    await _save();
  }

  Future<void> forget(int id) async {
    await load();
    _accounts.removeWhere((SavedAccount a) => a.id == id);
    await _save();
  }

  Future<void> forgetAll() async {
    _accounts = <SavedAccount>[];
    _loaded = true;
    await _storage.delete(key: _key);
    notifyListeners();
  }

  Future<void> _save() async {
    await _storage.write(
      key: _key,
      value: jsonEncode(_accounts.map((SavedAccount a) => a.toJson()).toList()),
    );
    notifyListeners();
  }
}
