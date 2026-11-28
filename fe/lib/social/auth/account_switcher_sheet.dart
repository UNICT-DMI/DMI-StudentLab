import 'package:flutter/material.dart';

import 'package:fe/services/account_store.dart';
import 'package:fe/services/auth_service.dart';
import 'package:fe/services/auth_session.dart';
import 'package:fe/social/auth/login_page.dart';
import 'package:fe/social/social_models.dart';
import 'package:fe/social/widgets/studentlab_user_avatar.dart';
import 'package:fe/theme/app_palette.dart';

/// «Cambia account» / «Account salvati»: gli account salvati su questo
/// dispositivo (massimo 5).
///
/// - tocco su un account → ci si passa senza password (il token viene prima
///   verificato dal server);
/// - account con sessione scaduta → si apre l'accesso con l'email già scritta;
/// - ✕ → lo toglie dal dispositivo (su quello in uso equivale a «Esci»);
/// - «Aggiungi account» → accesso con un altro account, quello di prima resta;
/// - «Esci da tutti gli account» → per i dispositivi condivisi.
Future<void> showStudentLabAccountSwitcher(BuildContext context) async {
  await AccountStore.instance.load();
  if (!context.mounted) return;
  final AppPalette p = context.palette;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: p.eleganceDeepNavy,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (BuildContext sheetContext) => const _AccountSwitcher(),
  );
}

class _AccountSwitcher extends StatefulWidget {
  const _AccountSwitcher();

  @override
  State<_AccountSwitcher> createState() => _AccountSwitcherState();
}

class _AccountSwitcherState extends State<_AccountSwitcher> {
  final AuthService _auth = AuthService();
  int? _busyId;
  bool _busy = false;

  void _message(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openLogin({String? email}) async {
    final NavigatorState navigator = Navigator.of(context);
    navigator.pop();
    await navigator.push<SocialUser>(
      MaterialPageRoute<SocialUser>(builder: (_) => LoginPage(initialEmail: email)),
    );
  }

  Future<void> _switchTo(SavedAccount account) async {
    if (_busy) return;
    if (account.id == AuthSession.instance.currentUserId) {
      Navigator.pop(context);
      return;
    }
    if (account.expired) {
      await _openLogin(email: account.email);
      return;
    }
    setState(() {
      _busy = true;
      _busyId = account.id;
    });
    try {
      await _auth.switchAccount(account.id);
      if (!mounted) return;
      Navigator.pop(context);
      _message('Ora sei in ${account.name.isEmpty ? 'un altro account' : account.name}.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _busyId = null;
      });
      _message(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _remove(SavedAccount account) async {
    if (_busy) return;
    final bool current = account.id == AuthSession.instance.currentUserId;
    final bool ok = await _confirm(
      title: current ? 'Esci da questo account' : 'Togli l’account',
      text: current
          ? 'Esci da ${account.name} e lo togli da questo dispositivo. I file offline restano.'
          : 'Togli ${account.name} da questo dispositivo? Per rientrare servirà la password.',
      action: current ? 'Esci' : 'Togli',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await _auth.removeSavedAccount(account.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (current) Navigator.pop(context);
  }

  Future<void> _logoutAll() async {
    if (_busy) return;
    final bool ok = await _confirm(
      title: 'Esci da tutti gli account',
      text: 'Tutti gli account vengono tolti da questo dispositivo. Usalo sui dispositivi condivisi. I file offline restano.',
      action: 'Esci da tutti',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await _auth.logoutAll();
    if (!mounted) return;
    Navigator.pop(context);
    _message('Sei uscito da tutti gli account.');
  }

  Future<bool> _confirm({required String title, required String text, required String action}) async {
    final AppPalette p = context.palette;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: p.eleganceDeepNavy,
        title: Text(title, style: TextStyle(color: p.pureWhite)),
        content: Text(text, style: TextStyle(color: p.pureWhite.withValues(alpha: 0.65), height: 1.4)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annulla')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action, style: TextStyle(color: p.adminCoral)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return AnimatedBuilder(
      animation: AccountStore.instance,
      builder: (BuildContext context, _) {
        final List<SavedAccount> accounts = AccountStore.instance.accounts;
        final int? currentId = AuthSession.instance.currentUserId;
        final bool full = accounts.length >= AccountStore.maxAccounts;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.86),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                  child: Text('Account su questo dispositivo',
                      style: TextStyle(color: p.pureWhite, fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text('Tocca un account per passarci senza password.',
                      style: TextStyle(color: p.pureWhite.withValues(alpha: 0.58), fontSize: 12)),
                ),
                if (accounts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                    child: Text('Nessun account salvato.', style: TextStyle(color: p.pureWhite.withValues(alpha: 0.65))),
                  ),
                for (final SavedAccount a in accounts)
                  _AccountTile(
                    account: a,
                    current: a.id == currentId,
                    busy: _busyId == a.id,
                    enabled: !_busy,
                    onTap: () => _switchTo(a),
                    onRemove: () => _remove(a),
                  ),
                Divider(height: 1, color: p.pureWhite.withValues(alpha: 0.08)),
                ListTile(
                  enabled: !_busy,
                  leading: Icon(Icons.person_add_alt_1_rounded, color: p.skyBlue),
                  title: Text('Aggiungi account', style: TextStyle(color: p.skyBlue, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    full
                        ? 'Al massimo ${AccountStore.maxAccounts}: aggiungendone uno esce quello usato meno di recente'
                        : 'L’account attuale resta salvato',
                    style: TextStyle(color: p.pureWhite.withValues(alpha: 0.58), fontSize: 11),
                  ),
                  onTap: () => _openLogin(),
                ),
                if (accounts.isNotEmpty)
                  ListTile(
                    enabled: !_busy,
                    leading: Icon(Icons.logout_rounded, color: p.adminCoral),
                    title: Text('Esci da tutti gli account', style: TextStyle(color: p.adminCoral)),
                    onTap: _logoutAll,
                  ),
                const SizedBox(height: 6),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _AccountTile extends StatelessWidget {
  final SavedAccount account;
  final bool current;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _AccountTile({
    required this.account,
    required this.current,
    required this.busy,
    required this.enabled,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final String subtitle = account.expired
        ? 'Sessione scaduta · accedi di nuovo'
        : (current ? 'In uso · ${account.email}' : account.email);
    return ListTile(
      enabled: enabled,
      onTap: onTap,
      leading: Stack(clipBehavior: Clip.none, children: <Widget>[
        StudentLabUserAvatar(type: account.type, radius: 20),
        if (current)
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              decoration: BoxDecoration(color: p.eleganceDeepNavy, shape: BoxShape.circle),
              child: Icon(Icons.check_circle_rounded, color: p.availableGreen, size: 16),
            ),
          ),
      ]),
      title: Text(
        account.name.isEmpty ? account.email : account.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: p.pureWhite, fontWeight: current ? FontWeight.w700 : FontWeight.w500),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: account.expired ? p.adminCoral : p.pureWhite.withValues(alpha: 0.58),
          fontSize: 11,
        ),
      ),
      trailing: busy
          ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.skyBlue))
          : IconButton(
              tooltip: current ? 'Esci da questo account' : 'Togli dal dispositivo',
              icon: Icon(Icons.close_rounded, color: p.pureWhite.withValues(alpha: 0.45), size: 20),
              onPressed: enabled ? onRemove : null,
            ),
    );
  }
}
