import 'package:flutter/material.dart';

import 'package:fe/services/account_store.dart';
import 'package:fe/social/auth/account_switcher_sheet.dart';
import 'package:fe/social/social_models.dart';
import 'package:fe/social/widgets/studentlab_user_avatar.dart';
import 'package:fe/theme/app_palette.dart';

import 'studentlab_ui.dart';
import 'theme_picker.dart';

/// Azioni del menu account. Ogni pagina passa le sue (aprono le stesse
/// pagine dappertutto); il menu, le voci e lo stile sono uno solo.
class StudentLabAccountMenuActions {
  /// Ospite → «Accedi».
  final Future<void> Function() onLogin;

  /// Ospite → «Registrati».
  final Future<void> Function() onRegister;

  final VoidCallback onProfile;
  final VoidCallback onColleagues;
  final VoidCallback onGroups;
  final VoidCallback onTeacherArea;
  final VoidCallback onAdminPanel;

  /// Chiamata dopo la conferma «Esci».
  final Future<void> Function() onLogout;

  const StudentLabAccountMenuActions({
    required this.onLogin,
    required this.onRegister,
    required this.onProfile,
    required this.onColleagues,
    required this.onGroups,
    required this.onTeacherArea,
    required this.onAdminPanel,
    required this.onLogout,
  });
}

/// Menu account di StudentLab, uguale in tutte le pagine.
///
/// - **Ospite:** Accedi · Registrati · Tema dell'app.
/// - **Ospite con account salvati:** anche «Account salvati».
/// - **Con l'account:** Profilo · Tema dell'app · Colleghi · Gruppi ·
///   (Area docente) · (Admin Panel) · Cambia account · Esci.
///
/// Colori dalla palette del tema scelto. Le voci «Area docente» e
/// «Admin Panel» compaiono solo se la pagina le abilita: i permessi veri
/// restano controllati dal server quando si apre la pagina.
Future<void> showStudentLabAccountMenu(
  BuildContext context, {
  required SocialUser? user,
  required StudentLabAccountMenuActions actions,
  bool showTeacherArea = false,
  bool showAdminPanel = false,
}) {
  final AppPalette p = context.palette;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: p.eleganceDeepNavy,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (BuildContext sheetContext) {
      void go(VoidCallback action) {
        Navigator.pop(sheetContext);
        action();
      }

      final List<Widget> items = user == null
          ? <Widget>[
              StudentLabMenuTile(
                icon: Icons.login_rounded,
                label: 'Accedi',
                subtitle: 'Accedi al tuo account StudentLab',
                onTap: () => go(() => actions.onLogin()),
              ),
              StudentLabMenuTile(
                icon: Icons.person_add_alt_1_rounded,
                label: 'Registrati',
                subtitle: 'Crea il tuo profilo StudentLab',
                onTap: () => go(() => actions.onRegister()),
              ),
              if (!AccountStore.instance.isEmpty)
                StudentLabMenuTile(
                  icon: Icons.switch_account_rounded,
                  label: 'Account salvati',
                  subtitle: 'Rientra in un account di questo dispositivo',
                  onTap: () => go(() => showStudentLabAccountSwitcher(context)),
                ),
              StudentLabMenuTile(
                icon: Icons.palette_outlined,
                label: 'Tema dell’app',
                subtitle: 'Colori, mascotte e logo',
                onTap: () => go(() => showStudentLabThemeSheet(context)),
              ),
            ]
          : <Widget>[
              StudentLabMenuTile(
                icon: Icons.person_outline_rounded,
                label: 'Profilo',
                subtitle: 'Visualizza il tuo profilo StudentLab',
                onTap: () => go(actions.onProfile),
              ),
              StudentLabMenuTile(
                icon: Icons.palette_outlined,
                label: 'Tema dell’app',
                subtitle: 'Colori, mascotte e logo',
                onTap: () => go(() => showStudentLabThemeSheet(context)),
              ),
              StudentLabMenuTile(
                icon: Icons.people_outline_rounded,
                label: 'Colleghi',
                subtitle: 'Studenti e insegnanti StudentLab',
                onTap: () => go(actions.onColleagues),
              ),
              StudentLabMenuTile(
                icon: Icons.groups_2_outlined,
                label: 'Gruppi',
                subtitle: 'I tuoi gruppi e quelli pubblici',
                onTap: () => go(actions.onGroups),
              ),
              if (showTeacherArea)
                StudentLabMenuTile(
                  icon: Icons.cast_for_education_outlined,
                  tone: SlTone.success,
                  label: 'Area docente',
                  subtitle: 'Materiali e strumenti docente',
                  onTap: () => go(actions.onTeacherArea),
                ),
              if (showAdminPanel)
                StudentLabMenuTile(
                  icon: Icons.admin_panel_settings_outlined,
                  tone: SlTone.success,
                  label: 'Admin Panel',
                  subtitle: 'Gestione e strumenti amministrativi',
                  onTap: () => go(actions.onAdminPanel),
                ),
              StudentLabMenuTile(
                icon: Icons.switch_account_rounded,
                label: 'Cambia account',
                subtitle: 'Passa a un altro account o aggiungine uno',
                onTap: () => go(() => showStudentLabAccountSwitcher(context)),
              ),
              Divider(height: 1, color: p.pureWhite.withValues(alpha: 0.08)),
              StudentLabMenuTile(
                icon: Icons.logout_rounded,
                label: 'Esci',
                danger: true,
                showArrow: false,
                onTap: () => go(() => _confirmLogout(context, actions.onLogout)),
              ),
            ];

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.86),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              const SizedBox(height: 8),
              _MenuHeader(user: user),
              Divider(height: 1, color: p.pureWhite.withValues(alpha: 0.08)),
              ...items,
              const SizedBox(height: 6),
            ]),
          ),
        ),
      );
    },
  );
}

Future<void> _confirmLogout(BuildContext context, Future<void> Function() onLogout) async {
  final AppPalette p = context.palette;
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      backgroundColor: p.eleganceDeepNavy,
      title: Text('Disconnetti account', style: TextStyle(color: p.pureWhite)),
      content: Text(
        'Vuoi davvero uscire dal tuo account StudentLab? I file scaricati offline non verranno eliminati.',
        style: TextStyle(color: p.pureWhite.withValues(alpha: 0.65), height: 1.4),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annulla')),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text('Esci', style: TextStyle(color: p.adminCoral)),
        ),
      ],
    ),
  );
  if (confirmed == true) await onLogout();
}

class _MenuHeader extends StatelessWidget {
  final SocialUser? user;
  const _MenuHeader({required this.user});

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final SocialUser? u = user;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
      child: Row(children: <Widget>[
        StudentLabUserAvatar(type: u?.type, radius: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(
              u == null ? 'Ospite' : u.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.pureWhite, fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 3),
            Text(
              u == null ? 'Profilo temporaneo StudentLab' : u.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.pureWhite.withValues(alpha: 0.58), fontSize: 11),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Voce del menu account (e di altri menu dal basso): icona, titolo, descrizione.
class StudentLabMenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final SlTone tone;
  final bool danger;
  final bool showArrow;

  const StudentLabMenuTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.tone = SlTone.info,
    this.danger = false,
    this.showArrow = true,
  });

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final Color iconColor = danger ? p.adminCoral : tone.resolve(p);
    return ListTile(
      minLeadingWidth: 28,
      leading: Icon(icon, color: iconColor),
      title: Text(label,
          style: TextStyle(color: danger ? p.adminCoral : p.pureWhite, fontWeight: FontWeight.w500)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: TextStyle(color: p.pureWhite.withValues(alpha: 0.58), fontSize: 11)),
      trailing: showArrow
          ? Icon(Icons.arrow_forward_ios_rounded, color: p.pureWhite.withValues(alpha: 0.3), size: 14)
          : null,
      onTap: onTap,
    );
  }
}
