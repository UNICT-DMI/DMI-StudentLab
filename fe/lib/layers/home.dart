import 'dart\:async';

import 'package:flutter/material.dart';

import 'package:flutter/rendering.dart';

import 'package:fe/layers/homeLayer.dart';

import 'package:fe/material/StudentMaterialPage.dart';
import 'package:fe/material/share_intake.dart';

import 'package:fe/theme/nightTheme.dart';

import 'package:fe/services/api_service.dart';

import 'package:fe/services/auth_service.dart';

import 'package:fe/services/auth_session.dart';

import 'package:fe/services/pending_registration_store.dart';

import 'package:fe/social/social_models.dart';

import 'package:fe/social/auth/email_verification_page.dart';

import 'package:fe/social/social_page.dart';

import 'package:fe/social/auth/login_page.dart';

import 'package:fe/social/auth/registration_intro_page.dart';


import 'package:fe/social/message/message_page.dart';

import 'package:fe/social/notifications/notifications_page.dart';

import 'package:fe/social/admin/admin_panel_page.dart';

import 'package:fe/social/teacher/teacher_area_page.dart';


import 'package:fe/widgets/studentlab_ui/studentlab_nav.dart';
import 'package:fe/quiz/game/nav_class_emblem.dart';
import 'package:fe/widgets/studentlab_ui/account_menu.dart';
import 'package:fe/widgets/studentlab_ui/scene_backdrop.dart';

import 'package:fe/social/widgets/social_user_profile_page.dart';

class HomePage extends StatefulWidget {

  const HomePage({super.key});

  @override

  State<HomePage> createState() => _HomePageState();

}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {

  final AuthSession _authSession = AuthSession.instance;

  final AuthService _authService = AuthService();

  final ApiService _apiService = ApiService();

  final PendingRegistrationStore _pendingStore = PendingRegistrationStore();

  PendingRegistration? _pendingToResume;

  VerifiedRegistrationBanner? _verifiedBanner;

  Timer? _verifiedBannerTimer;

  bool _resumingRegistration = false;

  bool _restoringSession = true;

  bool _loadingPermissions = false;

  bool _loadingNotifications = false;

  bool _adminAccess = false;

  bool _teacherAccess = false;

  // ignore: unused_field
  int _unreadNotificationCount = 0;

  bool _navbarVisible = true;

  // v45: utente dell'ultimo aggiornamento, per accorgersi del cambio account.
  int? _lastAuthUserId;

  @override

  void initState() {

super.initState();

    // La scena sullo sfondo compare da qui in poi (non durante caricamento e accesso).
    WidgetsBinding.instance.addPostFrameCallback((_) => StudentLabSceneSettings.show());

    WidgetsBinding.instance.addObserver(this);

    _authSession.addListener(_onAuthChanged);

    ShareIntake.instance.addListener(_onShareIntake);
    unawaited(ShareIntake.instance.start());

    _restoreSession();

  }

  @override

  void dispose() {

    WidgetsBinding.instance.removeObserver(this);

    _verifiedBannerTimer?.cancel();

    _authSession.removeListener(_onAuthChanged);
    ShareIntake.instance.removeListener(_onShareIntake);

super.dispose();

  }

  @override

  void didChangeAppLifecycleState(AppLifecycleState state) {

    if (state == AppLifecycleState.resumed && mounted) {

      unawaited(_refreshRegistrationBanners());

    }

  }


  // Condividi → StudentLab (v44): file arrivati da altre app.
  bool _openingShared = false;

  Future<void> _onShareIntake() async {
    if (!mounted || _openingShared || !ShareIntake.instance.hasPending) {
      return;
    }
    _openingShared = true;
    try {
      // Si aspetta la sessione (al massimo 6 secondi), così il file va
      // nelle dispense dell'account giusto.
      final DateTime deadline = DateTime.now().add(const Duration(seconds: 6));
      while (mounted && _restoringSession && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      if (!mounted) {
        return;
      }
      if (ShareIntake.instance.takeTextRejected()) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('StudentLab accetta file condivisi, non testi o link.')),
        );
      }
      final List<SharedIncomingFile> files = ShareIntake.instance.takeFiles();
      if (files.isEmpty) {
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => StudentMaterialPage(sharedFiles: files)),
      );
    } finally {
      _openingShared = false;
      if (mounted && ShareIntake.instance.hasPending) {
        unawaited(_onShareIntake());
      }
    }
  }

  void _onAuthChanged() {

    if (!mounted) {

      return;

    }

    setState(() {});

    if (!_authSession.isAuthenticated) {

      setState(() {

        _adminAccess = false;

        _teacherAccess = false;

        _unreadNotificationCount = 0;
        StudentLabNavCounters.instance.notifications = 0;

      });

      return;

    }

    // Cambio account: via subito permessi e notifiche dell'account di prima.
    final int? authUserId = _authSession.currentUserId;
    if (authUserId != _lastAuthUserId) {
      _lastAuthUserId = authUserId;
      setState(() {
        _adminAccess = false;
        _teacherAccess = false;
        _unreadNotificationCount = 0;
        StudentLabNavCounters.instance.notifications = 0;
      });
    }

    _pendingToResume = null;

    unawaited(_refreshVerifiedBanner());

    unawaited(Future.wait([_loadPermissions(), _loadUnreadNotifications()]));

  }

  Future<void> _restoreSession() async {

    try {

      await _authService.restoreSession();

      if (_authSession.isAuthenticated) {

        await Future.wait([_loadPermissions(), _loadUnreadNotifications()]);

      }

      await _handlePendingRegistration();

      await _refreshVerifiedBanner();

    } catch (_) {

      if (mounted) {

        setState(() {

          _adminAccess = false;

          _teacherAccess = false;

          _unreadNotificationCount = 0;
        StudentLabNavCounters.instance.notifications = 0;

        });

      }

    } finally {

      if (!mounted) {

        return;

      }

      setState(() {

        _restoringSession = false;

      });

    }

  }

  Future<void> _refreshRegistrationBanners() async {

    await _handlePendingRegistration();

    await _refreshVerifiedBanner();

    if (mounted) {

      setState(() {});

    }

  }

  Future<void> _handlePendingRegistration() async {

    if (_authSession.isAuthenticated) {

      final PendingRegistration? pending = await _pendingStore.load();

      if (pending != null) {

        await _authService.completeProfileExtras(pending.draft);

        await _pendingStore.clear();

      }

      _pendingToResume = null;

      return;

    }

    _pendingToResume = await _pendingStore.load();

  }

  Future<void> _refreshVerifiedBanner() async {

    _verifiedBanner = await _pendingStore.loadVerifiedBanner(DateTime.now());

    _scheduleVerifiedBannerExpiry();

  }

  void _scheduleVerifiedBannerExpiry() {

    _verifiedBannerTimer?.cancel();

    final VerifiedRegistrationBanner? banner = _verifiedBanner;

    if (banner == null) {

      return;

    }

    final DateTime expiresAt =

        banner.verifiedAt.add(PendingRegistrationStore.verifiedBannerTtl);

    final Duration remaining = expiresAt.difference(DateTime.now());

    if (remaining <= Duration.zero) {

      _verifiedBanner = null;

      unawaited(_pendingStore.clearVerifiedBanner());

      return;

    }

    _verifiedBannerTimer = Timer(remaining, () async {

      await _pendingStore.clearVerifiedBanner();

      if (mounted) {

        setState(() {

          _verifiedBanner = null;

        });

      }

    });

  }

  Future<void> _dismissVerifiedBanner() async {

    _verifiedBannerTimer?.cancel();

    await _pendingStore.clearVerifiedBanner();

    if (mounted) {

      setState(() {

        _verifiedBanner = null;

      });

    }

  }

  Future<void> _resumePendingRegistration() async {

    final PendingRegistration? pending = _pendingToResume;

    if (pending == null || _resumingRegistration || !mounted) {

      return;

    }

    _resumingRegistration = true;

    try {

      final SocialUser? user = await Navigator.of(context).push<SocialUser>(

        MaterialPageRoute(

          builder: (_) => EmailVerificationPage(

            registrationId: pending.registrationId,

            email: pending.email,

            expiresIn: 0,

            draft: pending.draft,

            onRegistrationUpdated: (String registrationId, String email) {

              _pendingStore.updateIdentity(

                registrationId: registrationId,

                email: email,

              );

            },

            onCancel: () => _pendingStore.clear(),

          ),

        ),

      );

      if (user != null) {

        await _authService.completeProfileExtras(pending.draft);

      }

    } finally {

      _resumingRegistration = false;

      _pendingToResume = null;

      await _handlePendingRegistration();

      await _refreshVerifiedBanner();

      if (mounted) {

        setState(() {});

      }

    }

  }

  Future<void> _loadPermissions() async {

    if (!_authSession.isAuthenticated) {

      if (mounted) {

        setState(() {

          _adminAccess = false;

          _teacherAccess = false;

        });

      }

      return;

    }

    if (_loadingPermissions) {

      return;

    }

    _loadingPermissions = true;

    try {

      final bool isDeveloperSystem =

          _currentUser?.role.trim().toLowerCase() == 'devsyst';

      final List<bool> permissions = await Future.wait<bool>([

        _apiService.canAccessAdminPanel(),

        _apiService.canAccessTeacherArea(),

      ]);

      if (!mounted) {

        return;

      }

      setState(() {

        _adminAccess = isDeveloperSystem || permissions[0];

        _teacherAccess = permissions[1];

      });

    } catch (_) {

      if (!mounted) {

        return;

      }

      setState(() {

        _adminAccess = false;

        _teacherAccess = false;

      });

    } finally {

      _loadingPermissions = false;

    }

  }

  Future<void> _loadUnreadNotifications() async {

    if (!_isAuthenticated) {

      if (mounted) {

        setState(() {

          _unreadNotificationCount = 0;
        StudentLabNavCounters.instance.notifications = 0;

        });

      }

      return;

    }

    if (_loadingNotifications) {

      return;

    }

    _loadingNotifications = true;

    try {

      final int count = await _apiService.getUnreadNotificationCount();

      if (!mounted) {

        return;

      }

      setState(() {

        _unreadNotificationCount = count;
        StudentLabNavCounters.instance.notifications = count;

      });

    } catch (_) {

      if (!mounted) {

        return;

      }

      setState(() {

        _unreadNotificationCount = 0;
        StudentLabNavCounters.instance.notifications = 0;

      });

    } finally {

      _loadingNotifications = false;

    }

  }

  bool get _isAuthenticated {

    return _authSession.isAuthenticated;

  }

  SocialUser? get _currentUser {

    return _authSession.currentUser;

  }

  String get _displayName {

    final SocialUser? user = _currentUser;

    if (user == null) {

      return 'Utente';

    }

    if (user.firstName.isNotEmpty) {

      return user.firstName;

    }

    if (user.name.isNotEmpty) {

      return user.name;

    }

    return 'Utente';

  }

  @override

  Widget build(BuildContext context) {

    return Scaffold(

      backgroundColor: AppColors.darkElegance,

      body: SafeArea(

        bottom: false,

        child: Column(

          children: [

            AnimatedSize(

              duration: const Duration(milliseconds: 220),

              curve: Curves.easeOutCubic,

              alignment: Alignment.topCenter,

              child: _navbarVisible ? _buildNavbar() : const SizedBox.shrink(),

            ),

            _buildRegistrationBanners(),

            Expanded(

              child: NotificationListener<UserScrollNotification>(

                onNotification: _handleHomeScroll,

                child: HomeLayer(),

              ),

            ),

          ],

        ),

      ),

    );

  }

  Widget _buildRegistrationBanners() {

    final PendingRegistration? pending = _pendingToResume;

    final VerifiedRegistrationBanner? verified = _verifiedBanner;

    final List<Widget> banners = [];

    if (pending != null && !_isAuthenticated) {

      banners.add(_pendingEmailBanner(pending));

    }

    if (verified != null) {

      banners.add(_verifiedEmailBanner(verified));

    }

    if (banners.isEmpty) {

      return const SizedBox.shrink();

    }

    return Padding(

      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),

      child: Column(

        mainAxisSize: MainAxisSize.min,

        children: banners,

      ),

    );

  }

  Widget _pendingEmailBanner(PendingRegistration pending) {

    return Container(

      margin: const EdgeInsets.only(bottom: 8),

      decoration: BoxDecoration(

        color: AppColors.amber.withValues(alpha: 0.10),

        borderRadius: BorderRadius.circular(14),

        border: Border.all(color: AppColors.amber.withValues(alpha: 0.30)),

      ),

      child: Material(

        color: Colors.transparent,

        child: InkWell(

          borderRadius: BorderRadius.circular(14),

          onTap: _resumingRegistration ? null : _resumePendingRegistration,

          child: Padding(

            padding: const EdgeInsets.all(12),

            child: Row(

              children: [

                Icon(

                  Icons.mark_email_unread_outlined,

                  color: AppColors.amber,

                ),

                const SizedBox(width: 12),

                Expanded(

                  child: Column(

                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [

                      Text(

                        'Conferma la tua email',

                        style: TextStyle(

                          color: AppColors.pureWhite,

                          fontWeight: FontWeight.bold,

                          fontSize: 14,

                        ),

                      ),

                      const SizedBox(height: 2),

                      Text(

                        'Verifica ${pending.email} per completare la registrazione.',

                        style: TextStyle(

                          color: AppColors.pureWhite.withValues(alpha: 0.60),

                          fontSize: 12,

                        ),

                      ),

                    ],

                  ),

                ),

                const SizedBox(width: 8),

                _resumingRegistration

                    ? SizedBox(

                        width: 18,

                        height: 18,

                        child: CircularProgressIndicator(

                          strokeWidth: 2,

                          color: AppColors.amber,

                        ),

                      )

                    : Icon(

                        Icons.chevron_right_rounded,

                        color: AppColors.amber,

                      ),

              ],

            ),

          ),

        ),

      ),

    );

  }

  Widget _verifiedEmailBanner(VerifiedRegistrationBanner banner) {

    return Container(

      margin: const EdgeInsets.only(bottom: 8),

      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(

        color: AppColors.green.withValues(alpha: 0.10),

        borderRadius: BorderRadius.circular(14),

        border: Border.all(color: AppColors.green.withValues(alpha: 0.30)),

      ),

      child: Row(

        children: [

          Icon(

            Icons.verified_outlined,

            color: AppColors.green,

          ),

          const SizedBox(width: 12),

          Expanded(

            child: Text(

              'Account verificato con successo.',

              style: TextStyle(

                color: AppColors.pureWhite,

                fontWeight: FontWeight.w600,

                fontSize: 14,

              ),

            ),

          ),

          IconButton(

            tooltip: 'Chiudi',

            icon: Icon(

              Icons.close_rounded,

              color: AppColors.pureWhite.withValues(alpha: 0.60),

              size: 20,

            ),

            onPressed: _dismissVerifiedBanner,

          ),

        ],

      ),

    );

  }

  /// Sottotitolo del logo: percorso dell'utente, oppure il dipartimento predefinito.
  String get _navbarSubtitle {
    final SocialUser? user = _currentUser;
    if (user == null) return 'DMI · UniCT';
    final List<String> parts = <String>[
      if (user.department.trim().isNotEmpty) user.department.trim(),
      if (user.university.trim().isNotEmpty) user.university.trim(),
    ];
    return parts.isEmpty ? 'DMI · UniCT' : parts.join(' · ');
  }

  Widget _buildNavbar() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final bool compactAccount = width < 720;
        final bool hideSubtitle = width < 480;
        final bool hideWordmark = width < 360;

        return Container(
          height: 64,
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.eleganceMidnight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.skyBlue.withValues(alpha: 0.14)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SlBrandMark(
                    compact: hideWordmark,
                    subtitle: hideSubtitle ? null : _navbarSubtitle,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (_restoringSession)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.skyBlue),
                  ),
                )
              else if (_isAuthenticated) ...[
                StudentLabNavActions(
                  onMessages: _openMessages,
                  onNotifications: _openNotifications,
                  barColor: AppColors.eleganceMidnight,
                ),
                if (_currentUser != null) ...[
                  Container(
                    width: 1,
                    height: 28,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: AppColors.pureWhite.withValues(alpha: 0.10),
                  ),
                  const NavClassEmblem(),
                  const SizedBox(width: 6),
                  SlAccountButton(
                    user: _currentUser!,
                    name: _displayName,
                    compact: compactAccount,
                    onPressed: _showUserMenu,
                  ),
                ],
              ] else ...[
                SlGuestAccountButton(onPressed: _showGuestMenu, compact: compactAccount),
              ],
            ],
          ),
        );
      },
    );
  }

  bool _handleHomeScroll(UserScrollNotification notification) {

    if (notification.metrics.pixels <= 8) {

      if (!_navbarVisible && mounted) setState(() => _navbarVisible = true);

      return false;

    }

    if (notification.direction == ScrollDirection.reverse && _navbarVisible) {

      setState(() => _navbarVisible = false);

    } else if (notification.direction == ScrollDirection.forward &&

        !_navbarVisible) {

      setState(() => _navbarVisible = true);

    }

    return false;

  }

  Future<void> _openGuestLogin() async {

    final SocialUser? user = await Navigator.of(

      context,

    ).push<SocialUser>(MaterialPageRoute(builder: (_) => const LoginPage()));

    if (!mounted || user == null) {

      return;

    }

    _authSession.updateUser(user);

    await Future.wait([_loadPermissions(), _loadUnreadNotifications()]);

  }


  Future<void> _openGuestRegistration() async {

    final SocialUser? user = await Navigator.of(context).push<SocialUser>(

      MaterialPageRoute(

        builder: (_) => const RegistrationIntroPage(),

      ),

    );

    if (!mounted || user == null) {

      return;

    }

    _authSession.updateUser(user);

    await Future.wait([_loadPermissions(), _loadUnreadNotifications()]);

  }

  void _showGuestMenu() {
    showStudentLabAccountMenu(context, user: null, actions: _accountMenuActions);
  }

  /// v40: azioni del menu account condiviso (stesse voci in tutte le pagine).
  StudentLabAccountMenuActions get _accountMenuActions => StudentLabAccountMenuActions(
        onLogin: _openGuestLogin,
        onRegister: _openGuestRegistration,
        onProfile: _openProfile,
        onColleagues: _openUsersDirectory,
        onGroups: _openGroupsDirectory,
        onTeacherArea: _openTeacherArea,
        onAdminPanel: _openAdminPanel,
        onLogout: _logout,
      );

  Future<void> _openMessages() async {

    if (!_isAuthenticated) {

      return;

    }

    await Navigator.of(

      context,

    ).push(MaterialPageRoute(builder: (_) => const MessagesPage()));

  }

  Future<void> _openNotifications() async {

    if (!_isAuthenticated) {

      return;

    }

    await Navigator.of(

      context,

    ).push(MaterialPageRoute(builder: (_) => const NotificationsPage()));

    if (!mounted) {

      return;

    }

    await _loadUnreadNotifications();

  }

  Future<void> _openProfile() async {

    if (!_isAuthenticated) {

      return;

    }

    SocialUser? user = _currentUser;

    if (user == null) {

      try {

        user = await _apiService.getCurrentUser();

        if (!mounted) {

          return;

        }

        _authSession.updateUser(user);

      } catch (_) {

        return;

      }

    }

    await Navigator.of(context).push(

      MaterialPageRoute(builder: (_) => SocialUserProfilePage(user: user!)),

    );

  }

  Future<void> _openGroupsDirectory() async {

    if (!_isAuthenticated) {

      return;

    }

    await Navigator.of(context).push(

      MaterialPageRoute(

        builder: (_) =>

            const SocialPage(startDestination: SocialStartDestination.groups),

      ),

    );

  }

  Future<void> _openUsersDirectory() async {

    if (!_isAuthenticated) {

      return;

    }

    await Navigator.of(context).push(

      MaterialPageRoute(

        builder: (_) => const SocialPage(

          startDestination: SocialStartDestination.colleagues,

        ),

      ),

    );

  }

  Future<void> _openAdminPanel() async {

    if (!_isAuthenticated) {

      return;

    }

    try {

      final bool isDeveloperSystem =

          _currentUser?.role.trim().toLowerCase() == 'devsyst';

      final bool authorized =

          isDeveloperSystem || await _apiService.canAccessAdminPanel();

      if (!mounted) {

        return;

      }

      if (!authorized) {

        setState(() {

          _adminAccess = false;

        });

        return;

      }

      await Navigator.of(

        context,

      ).push(MaterialPageRoute(builder: (_) => const AdminPanelPage()));

      if (!mounted) {

        return;

      }

      await _loadPermissions();

    } catch (_) {

      if (!mounted) {

        return;

      }

      setState(() {

        _adminAccess = false;

      });

    }

  }

  Future<void> _openTeacherArea() async {

    if (!_isAuthenticated) {

      return;

    }

    try {

      final bool authorized = await _apiService.canAccessTeacherArea();

      if (!mounted) {

        return;

      }

      if (!authorized) {

        setState(() {

          _teacherAccess = false;

        });

        return;

      }

      await Navigator.of(

        context,

      ).push(MaterialPageRoute(builder: (_) => const TeacherAreaPage()));

      if (!mounted) {

        return;

      }

      await _loadPermissions();

    } catch (_) {

      if (!mounted) {

        return;

      }

      setState(() {

        _teacherAccess = false;

      });

    }

  }

  Future<void> _logout() async {

    try {

      await _authService.logout();

      if (!mounted) {

        return;

      }

      setState(() {

        _adminAccess = false;

        _teacherAccess = false;

        _unreadNotificationCount = 0;
        StudentLabNavCounters.instance.notifications = 0;

      });

    } catch (_) {

      return;

    }

  }

  void _showUserMenu() {
    final SocialUser? user = _currentUser;
    if (user == null) {
      _showGuestMenu();
      return;
    }
    final String role = user.role.trim().toLowerCase();
    showStudentLabAccountMenu(
      context,
      user: user,
      actions: _accountMenuActions,
      showTeacherArea: _teacherAccess || user.type == SocialUserType.teacher,
      showAdminPanel: _adminAccess || role == 'admin' || role == 'creator' || role == 'devsyst',
    );
  }

}

