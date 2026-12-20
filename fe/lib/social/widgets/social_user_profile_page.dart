import 'package:flutter/material.dart';

import '../../theme/nightTheme.dart';

import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/auth_session.dart';

import '../social_models.dart';

import '../message/contact_user_page.dart';

import '../reviews/user_reviews_section.dart';

import '../admin/academic_catalog_tools.dart' show catalogErrorText;
import 'academic_paths_page.dart';
import '../../quiz/game/game_badges_section.dart';
import '../../quiz/game/medal_widgets.dart';
import 'institutional_email_page.dart';
import 'student_verification_reply_page.dart';
import 'manage_profile_subjects_page.dart';

import 'teacher_assignment_page.dart';
import 'user_block_action.dart';
import '../auth/account_security_page.dart';
import '../widgets/studentlab_user_avatar.dart';
import '../../widgets/studentlab_ui/theme_picker.dart';

class SocialUserProfilePage extends StatefulWidget {
  final SocialUser user;

  const SocialUserProfilePage({super.key, required this.user});

  @override
  State<SocialUserProfilePage> createState() => _SocialUserProfilePageState();
}

class _SocialUserProfilePageState extends State<SocialUserProfilePage> {
  final AuthSession _session = AuthSession.instance;

  final AuthService _authService = AuthService();

  final ApiService _apiService = ApiService();

  late SocialUser _user;

  bool _refreshingProfile = false;
  bool _initialProfileLoading = false;
  bool _profileHydrated = false;
  bool _reportingProfile = false;
  bool _reportingError = false;
  bool _deletingAccount = false;
  bool _requestingBadge = false;
  bool _requestingTutor = false;

  @override
  void initState() {
    super.initState();

    _user = widget.user;

    if (_isOwnProfile) {
      _loadProfileFromBackend();
    } else {
      _profileHydrated = true;
    }
  }

  bool get _isAuthenticated {
    return _session.isAuthenticated;
  }

  bool get _isOwnProfile {
    return _session.currentUserId == _user.id;
  }

  bool get _isTeacher {
    return _user.type == SocialUserType.teacher;
  }

  List<SocialAcademicPath> get _additionalAcademicPaths {
    final SocialAcademicPath? headerPath =
        _user.primaryAcademicPath ?? _user.currentAcademicPath;

    if (headerPath == null) {
      return _academicPathsForDisplay;
    }

    return _academicPathsForDisplay
        .where((SocialAcademicPath path) => path.id != headerPath.id)
        .toList();
  }

  List<SocialSubject> get _helpSubjects {
    return _user.subjects
        .where((SocialSubject subject) => subject.canHelp)
        .toList();
  }

  List<SocialSubject> get _privateLessonSubjects {
    return _user.subjects
        .where((SocialSubject subject) => subject.canGivePrivateLessons)
        .toList();
  }

  List<SocialAcademicTitle> get _academicTitlesForDisplay {
    if (_isOwnProfile) {
      return _user.academicTitles;
    }

    return _user.academicTitles
        .where((SocialAcademicTitle title) => title.isVerified)
        .toList();
  }

  List<SocialAcademicPath> get _legacyGraduatedTitlesForDisplay {
    if (_user.academicTitles.isNotEmpty) {
      return const [];
    }

    return _user.academicPaths
        .where(
          (SocialAcademicPath path) =>
              path.status == AcademicPathStatus.graduated &&
              (_isOwnProfile || path.isVerified),
        )
        .toList();
  }

  List<SocialAcademicPath> get _academicPathsForDisplay {
    return _user.academicPaths.where((SocialAcademicPath path) {
      if (path.status == AcademicPathStatus.graduated) {
        return false;
      }

      if (_isOwnProfile) {
        return true;
      }

      return path.isVerified;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,

      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,

        foregroundColor: AppColors.pureWhite,

        elevation: 0,

        title: Text(_user.name, maxLines: 1, overflow: TextOverflow.ellipsis),

        actions: [
          if (_isOwnProfile)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: _confirmLogout,
                style: TextButton.styleFrom(foregroundColor: AppColors.redAccent),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Esci', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
        ],
      ),

      body: SafeArea(
        child: _isOwnProfile && !_profileHydrated
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),

                  child: ListView(
                    padding: const EdgeInsets.all(20),

                    children: [
                      _buildProfileHeader(),
                      if (_isOwnProfile && _user.role == 'student') ...[
                        const SizedBox(height: 16),
                        _buildStudentVerificationActions(),
                      ],

                      const SizedBox(height: 16),

                      if (!_isOwnProfile)
                        _isAuthenticated
                            ? Row(children: [
                                Expanded(child: _buildActions()),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ChallengeUserButton(
                                      userId: _user.id,
                                      userName: _user.name,
                                      userRole: _user.type == SocialUserType.teacher ? 'teacher' : 'student')),
                              ])
                            : _buildActions(),

                      if (!_isOwnProfile) const SizedBox(height: 18),

                      _buildAbout(),

                      const SizedBox(height: 16),


                      _buildAcademicTitles(),

                      const SizedBox(height: 16),

                      if (_additionalAcademicPaths.isNotEmpty) ...[
                        _buildAcademicPaths(),

                        const SizedBox(height: 16),
                      ],

                      if (_isTeacher) ...[
                        _buildTeacherAssignments(),

                        const SizedBox(height: 16),
                      ],

                      _buildSubjects(),

                      if (_helpSubjects.isNotEmpty) ...[
                        const SizedBox(height: 16),

                        _buildHelpSubjects(),
                      ],

                      if (_privateLessonSubjects.isNotEmpty) ...[
                        const SizedBox(height: 16),

                        _buildPrivateLessonSubjects(),
                      ],

                      const SizedBox(height: 16),

                      _buildAvailability(),

                      const SizedBox(height: 16),

                      _buildReviews(),

                      if (_isOwnProfile) ...[
                        const SizedBox(height: 18),

                        const StudentLabThemeSection(),

                        const SizedBox(height: 18),

                        _buildOwnAccountActions(),
                      ],

                      if (!_isOwnProfile && _isAuthenticated) ...[
                        const SizedBox(height: 20),

                        _buildReportProfile(),
                      ],

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  // Ateneo con dominio «studenti» (es. UNICT): email e codice, poi all'admin. Altrimenti: richiesta all'admin.
  Future<void> _startStudentVerification() async {
    setState(() => _requestingBadge = true);
    try {
      final Map<String, dynamic> me = await _apiService.getMyStudentVerification();
      final List<String> domains =
          (me['email_domains'] as List? ?? const <dynamic>[]).map((Object? d) => '$d').toList();
      if (!mounted) return;
      if (domains.isNotEmpty) {
        final bool? done = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
          builder: (_) => InstitutionalEmailPage(domains: domains)));
        if (done == true && mounted) setState(() => _user = _user.copyWith(studentVerificationStatus: 'pending'));
      } else {
        await _apiService.requestStudentVerification();
        if (mounted) setState(() => _user = _user.copyWith(studentVerificationStatus: 'pending'));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(catalogErrorText(error, 'Non è stato possibile avviare la verifica.'))));
      }
    } finally {
      if (mounted) setState(() => _requestingBadge = false);
    }
  }

  Widget _buildStudentVerificationActions() {
    final badgeStatus = _user.studentVerificationStatus;
    final tutorStatus = _user.institutionalTutorStatus;
    return Card(color: AppColors.eleganceMidnight, child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Verifiche del profilo', style: TextStyle(color: AppColors.pureWhite,
          fontSize: 17, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        ListTile(contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.verified_user_outlined, color: AppColors.materialSky),
          title: Text('Studente verificato', style: TextStyle(color: AppColors.pureWhite)),
          subtitle: Text(switch (badgeStatus) {
            'verified' => 'Profilo verificato dall’amministratore.',
            'pending' => 'Richiesta inviata: verifica in corso.',
            'info_requested' => 'L’amministratore ti ha chiesto alcune informazioni: tocca Rispondi.',
            'answered' => 'Risposta inviata: verifica in corso.',
            'rejected' => 'Verifica non approvata: puoi richiederla di nuovo.',
            'closed' => 'Richiesta chiusa senza risposta: puoi richiederla di nuovo.',
            _ => 'Verifica il tuo percorso.',
          }, style: TextStyle(color: AppColors.white70)),
          trailing: badgeStatus == 'info_requested'
              ? TextButton(onPressed: () async {
                  final bool? sent = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
                    builder: (_) => const StudentVerificationReplyPage()));
                  if (sent == true && mounted) {
                    setState(() => _user = _user.copyWith(studentVerificationStatus: 'answered'));
                  }
                }, child: const Text('Rispondi'))
              : badgeStatus == 'verified' || badgeStatus == 'pending' || badgeStatus == 'answered' ? null
              : TextButton(onPressed: _requestingBadge ? null : _startStudentVerification,
                  child: const Text('Verifica')),
        ),
        Divider(color: AppColors.white38),
        ListTile(contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.cast_for_education_outlined, color: AppColors.materialSky),
          title: Text('Tutoraggio UNICT', style: TextStyle(color: AppColors.pureWhite)),
          subtitle: Text(switch (tutorStatus) {
            'verified' => 'Tutor universitario verificato.',
            'pending' => 'Richiesta in verifica.',
            _ => 'Richiedi la verifica per offrire tutoraggio ufficiale UNICT. Serve un percorso UNICT attivo.',
          }, style: TextStyle(color: AppColors.white70)),
          trailing: tutorStatus == 'verified' || tutorStatus == 'pending' ? null
              : TextButton(onPressed: _requestingTutor ? null : () async {
                  setState(() => _requestingTutor = true);
                  try {
                    await _apiService.requestInstitutionalTutor();
                    if (mounted) setState(() => _user = _user.copyWith(institutionalTutorStatus: 'pending'));
                  } catch (error) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(error.toString())));
                  } finally {
                    if (mounted) setState(() => _requestingTutor = false);
                  }
                }, child: const Text('Richiedi')),
        ),
      ]),
    ));
  }

  Widget _buildOwnAccountActions() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 620;

        final Widget securityButton = OutlinedButton.icon(
          onPressed: _openAccountSecurity,
          icon: const Icon(Icons.manage_accounts_outlined),
          label: const Text('Account e sicurezza'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.materialSky,
            side: BorderSide(color: AppColors.skyBlue.withOpacity(0.26)),
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        );

        final Widget reportButton = OutlinedButton.icon(
          onPressed: _reportingError ? null : _reportError,
          icon: _reportingError
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.bug_report_outlined),
          label: Text(_reportingError ? 'Invio...' : 'Segnala un errore'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.materialSky,
            side: BorderSide(color: AppColors.skyBlue.withOpacity(0.26)),
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        );

        final Widget deleteButton = OutlinedButton.icon(
          onPressed: _deletingAccount ? null : _confirmDeleteAccount,
          icon: _deletingAccount
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.delete_forever_outlined),
          label: Text(_deletingAccount ? 'Eliminazione...' : 'Elimina account'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.redAccent,
            side: BorderSide(color: AppColors.redAccent.withOpacity(0.32)),
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        );

        if (compact) {
          return Column(
            children: [
              SizedBox(width: double.infinity, child: securityButton),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: reportButton),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: deleteButton),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: securityButton),
            const SizedBox(width: 10),
            Expanded(child: reportButton),
            const SizedBox(width: 10),
            Expanded(child: deleteButton),
          ],
        );
      },
    );
  }

  Widget _buildReportProfile() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.redAccent.withOpacity(0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, color: AppColors.redAccent, size: 18),
              SizedBox(width: 8),
              Text(
                'Sicurezza e moderazione',
                style: TextStyle(
                  color: AppColors.pureWhite,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
              'Il blocco nasconde i profili reciproci e impedisce i contatti. '
              'È una scelta personale e non invia una segnalazione agli amministratori.',
            style: TextStyle(
              color: AppColors.pureWhite.withOpacity(0.46),
              fontSize: 10,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 13),
          UserBlockAction(userId: _user.id, userName: _user.name),
          const SizedBox(height: 9),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _reportingProfile ? null : _reportProfile,
              icon: _reportingProfile
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.flag_outlined, size: 17),
              label: Text(
                _reportingProfile ? 'Invio segnalazione...' : 'Segnala profilo',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.redAccent,
                side: BorderSide(color: AppColors.redAccent.withOpacity(0.35)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeacherAssignments() {
    final List<TeacherAssignment> assignments = _isOwnProfile
        ? _user.teacherAssignments
        : _user.teacherAssignments
              .where(
                (TeacherAssignment assignment) =>
                    assignment.isVerified && assignment.isCurrent,
              )
              .toList();

    return _SectionCard(
      title: 'Insegnamenti',

      icon: Icons.cast_for_education_outlined,

      trailing: _isOwnProfile
          ? TextButton.icon(
              onPressed: _openTeacherAssignments,

              icon: const Icon(Icons.edit_outlined, size: 15),

              label: const Text('Modifica'),

              style: TextButton.styleFrom(
                foregroundColor: AppColors.materialSky,
              ),
            )
          : null,

      child: assignments.isEmpty
          ? Text(
              _isOwnProfile
                  ? 'Nessun insegnamento associato.'
                  : 'Nessun insegnamento verificato.',

              style: TextStyle(
                color: AppColors.pureWhite.withOpacity(0.40),

                fontSize: 11,
              ),
            )
          : Column(children: assignments.map(_buildTeacherAssignment).toList()),
    );
  }

  Widget _buildTeacherAssignment(TeacherAssignment assignment) {
    final SubjectOffering? offering = assignment.offering;

    final List<String> details = [];

    if (offering != null && offering.module.trim().isNotEmpty) {
      details.add(offering.module);
    }

    if (offering != null && offering.channel.trim().isNotEmpty) {
      details.add('Canale ${offering.channel}');
    }

    if (offering != null && offering.academicYear.trim().isNotEmpty) {
      details.add(offering.academicYear);
    }

    return Container(
      width: double.infinity,

      margin: const EdgeInsets.only(bottom: 9),

      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: AppColors.brandNightBlue,

        borderRadius: BorderRadius.circular(12),

        border: Border.all(color: AppColors.teacherIndigo.withOpacity(0.15)),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Icon(
                Icons.school_outlined,

                color: AppColors.skyBlue,

                size: 17,
              ),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  assignment.subject.name,

                  style: TextStyle(
                    color: AppColors.pureWhite,

                    fontSize: 12,

                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

              if (assignment.isVerified)
                _StatusBadge(
                  label: 'Verificato',

                  icon: Icons.verified_rounded,

                  color: AppColors.greenAccent,
                )
              else if (assignment.isPending)
                _StatusBadge(
                  label: 'In verifica',

                  icon: Icons.schedule_rounded,

                  color: AppColors.amber,
                )
              else if (assignment.isRejected)
                _StatusBadge(
                  label: 'Rifiutato',

                  icon: Icons.cancel_outlined,

                  color: AppColors.redAccent,
                ),
            ],
          ),

          if (details.isNotEmpty) ...[
            const SizedBox(height: 9),

            Wrap(
              spacing: 6,

              runSpacing: 6,

              children: details
                  .map(
                    (String detail) => _SmallBadge(
                      label: detail,

                      icon: Icons.account_tree_outlined,
                    ),
                  )
                  .toList(),
            ),
          ],

          if (_isOwnProfile) ...[
            const SizedBox(height: 8),

            Row(
              children: [
                Icon(
                  assignment.isCurrent
                      ? Icons.check_circle_outline_rounded
                      : Icons.history_rounded,

                  color: assignment.isCurrent
                      ? AppColors.greenAccent
                      : AppColors.pureWhite.withOpacity(0.35),

                  size: 13,
                ),

                const SizedBox(width: 5),

                Text(
                  assignment.isCurrent
                      ? 'Insegnamento attuale'
                      : 'Insegnamento passato',

                  style: TextStyle(
                    color: AppColors.pureWhite.withOpacity(0.45),

                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProfileHeader() {
    final SocialAcademicPath? primaryPath = _user.primaryAcademicPath;

    final SocialAcademicPath? currentPath = _user.currentAcademicPath;

    return Container(
      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,

        borderRadius: BorderRadius.circular(22),

        border: Border.all(
          color: (_isTeacher ? AppColors.teacherIndigo : AppColors.socialBlue)
              .withOpacity(0.25),
        ),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              StudentLabUserAvatar(type: _user.type, radius: 36),

              const SizedBox(width: 15),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      _user.name,

                      style: TextStyle(
                        color: AppColors.pureWhite,

                        fontSize: 21,

                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Wrap(
                      spacing: 6,

                      runSpacing: 6,

                      crossAxisAlignment: WrapCrossAlignment.center,

                      children: [
                        _RoleBadge(isTeacher: _isTeacher),

                        if (_isAuthenticated) ProfileClassName(key: ValueKey<String>('cn${_user.id}'), userId: _user.id),

                        if (_isTeacher && _user.isVerifiedTeacher)
                          _StatusBadge(
                            label: 'Docente verificato',

                            icon: Icons.verified_rounded,

                            color: AppColors.greenAccent,
                          ),

                        if (_user.isVerifiedStudent)
                          _StatusBadge(label: 'Studente verificato',
                            icon: Icons.verified_rounded, color: AppColors.greenAccent),

                        if (_user.isVerifiedInstitutionalTutor)
                          _StatusBadge(label: 'Tutor UNICT',
                            icon: Icons.verified_rounded, color: AppColors.greenAccent),

                        if (_isTeacher && _user.isTeacherPending)
                          _StatusBadge(
                            label: 'Verifica docente in corso',

                            icon: Icons.schedule_rounded,

                            color: AppColors.amber,
                          ),
                      ],
                    ),

                    const SizedBox(height: 7),

                    Text(
                      _user.email,

                      maxLines: 1,

                      overflow: TextOverflow.ellipsis,

                      style: TextStyle(
                        color: AppColors.pureWhite.withOpacity(0.42),

                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),

              if (_user.availableForHelp)
                const _AvailabilityBadge(available: true),
            ],
          ),

          if (primaryPath != null || currentPath != null) ...[
            const SizedBox(height: 20),

            Divider(height: 1, color: AppColors.pureWhite.withOpacity(0.07)),

            const SizedBox(height: 16),

            if (primaryPath != null)
              _buildPrimaryAcademicSummary(primaryPath)
            else if (currentPath != null)
              _buildPrimaryAcademicSummary(currentPath),

            if (_isOwnProfile) ...[
              const SizedBox(height: 8),

              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _refreshingProfile ? null : _openAcademicPaths,
                  icon: const Icon(Icons.edit_outlined, size: 14),
                  label: const Text('Modifica'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.materialSky,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ] else ...[
            const SizedBox(height: 20),

            Divider(height: 1, color: AppColors.pureWhite.withOpacity(0.07)),

            const SizedBox(height: 16),

            _InfoRow(
              icon: Icons.account_balance_outlined,

              label: 'Dipartimento',

              value: _user.department.isEmpty
                  ? 'Non specificato'
                  : _user.department,
            ),

            const SizedBox(height: 12),

            _InfoRow(
              icon: Icons.school_outlined,

              label: 'Corso',

              value: _user.course.isEmpty ? 'Non specificato' : _user.course,
            ),

            if (_isOwnProfile) ...[
              const SizedBox(height: 8),

              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _refreshingProfile ? null : _openAcademicPaths,
                  icon: const Icon(Icons.edit_outlined, size: 14),
                  label: const Text('Modifica'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.materialSky,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ],

          if (_isAuthenticated) ProfileMedalStack(key: ValueKey<String>('md${_user.id}'), userId: _user.id),
        ],
      ),
    );
  }

  Widget _buildPrimaryAcademicSummary(SocialAcademicPath path) {
    return Column(
      children: [
        if (path.university.isNotEmpty)
          _InfoRow(
            icon: Icons.account_balance_outlined,

            label: 'Ateneo',

            value: path.university,
          ),

        if (path.university.isNotEmpty) const SizedBox(height: 12),

        _InfoRow(
          icon: Icons.business_outlined,

          label: 'Dipartimento',

          value: path.department.isEmpty ? 'Non specificato' : path.department,
        ),

        const SizedBox(height: 12),

        _InfoRow(
          icon: Icons.school_outlined,

          label: 'Corso',

          value: _academicPathTitle(path),
        ),
      ],
    );
  }

  Widget _buildActions() {
    return ElevatedButton.icon(
            onPressed: _openMessages,

            icon: const Icon(Icons.chat_bubble_outline_rounded),

            label: const Text('Contatta'),

            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.socialBlue,

              foregroundColor: AppColors.pureWhite,

              padding: const EdgeInsets.symmetric(vertical: 13),

              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
    );
  }

  Widget _buildAbout() {
    return _SectionCard(
      title: 'Biografia',

      icon: Icons.badge_outlined,

      trailing: _isOwnProfile
          ? TextButton.icon(
              onPressed: _refreshingProfile ? null : _editBiography,
              icon: const Icon(Icons.edit_outlined, size: 15),
              label: const Text('Modifica'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.materialSky,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            )
          : null,

      child: Text(
        _user.description.isEmpty
            ? 'Questo utente non ha ancora aggiunto una descrizione.'
            : _user.description,

        style: TextStyle(
          color: AppColors.pureWhite.withOpacity(0.58),

          fontSize: 12,

          height: 1.5,
        ),
      ),
    );
  }

  Widget _buildAcademicTitles() {
    final List<SocialAcademicTitle> titles = _academicTitlesForDisplay;

    final List<SocialAcademicPath> legacyTitles =
        _legacyGraduatedTitlesForDisplay;

    return _SectionCard(
      title: 'Titoli conseguiti',

      icon: Icons.workspace_premium_outlined,

      child: titles.isEmpty && legacyTitles.isEmpty
          ? Text(
              _isOwnProfile
                  ? 'Nessun titolo accademico aggiunto.'
                  : 'Nessun titolo accademico verificato.',

              style: TextStyle(
                color: AppColors.pureWhite.withOpacity(0.40),

                fontSize: 11,
              ),
            )
          : Column(
              children: [
                ...titles.map(_buildAcademicTitle),

                ...legacyTitles.map(_buildLegacyAcademicTitle),
              ],
            ),
    );
  }

  Widget _buildAcademicTitle(SocialAcademicTitle title) {
    return Container(
      width: double.infinity,

      margin: const EdgeInsets.only(bottom: 10),

      padding: const EdgeInsets.all(13),

      decoration: BoxDecoration(
        color: AppColors.brandNightBlue,

        borderRadius: BorderRadius.circular(13),

        border: Border.all(
          color: title.isPrimary
              ? AppColors.amber.withOpacity(0.24)
              : AppColors.amber.withOpacity(0.10),
        ),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Icon(
                Icons.workspace_premium_outlined,

                color: AppColors.amber,

                size: 18,
              ),

              const SizedBox(width: 8),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      title.titleTypeLabel,

                      style: TextStyle(
                        color: AppColors.pureWhite,

                        fontSize: 12,

                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    if (title.course.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),

                      Text(
                        title.course,

                        style: TextStyle(
                          color: AppColors.pureWhite.withOpacity(0.58),

                          fontSize: 10,
                        ),
                      ),
                    ],

                    if (title.university.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),

                      Text(
                        title.university,

                        style: TextStyle(
                          color: AppColors.pureWhite.withOpacity(0.40),

                          fontSize: 9,
                        ),
                      ),
                    ],

                    if (title.department.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),

                      Text(
                        title.department,

                        style: TextStyle(
                          color: AppColors.pureWhite.withOpacity(0.34),

                          fontSize: 9,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (title.isPrimary)
                const _SmallBadge(
                  label: 'Principale',

                  icon: Icons.star_outline_rounded,
                ),
            ],
          ),

          const SizedBox(height: 10),

          Wrap(
            spacing: 6,

            runSpacing: 6,

            children: [
              _AcademicTitleVerificationBadge(title: title),

              if (title.graduationYear != null)
                _SmallBadge(
                  label: 'Conseguito ${title.graduationYear}',

                  icon: Icons.calendar_month_outlined,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegacyAcademicTitle(SocialAcademicPath path) {
    return Container(
      width: double.infinity,

      margin: const EdgeInsets.only(bottom: 10),

      padding: const EdgeInsets.all(13),

      decoration: BoxDecoration(
        color: AppColors.brandNightBlue,

        borderRadius: BorderRadius.circular(13),

        border: Border.all(
          color: path.isPrimary
              ? AppColors.amber.withOpacity(0.24)
              : AppColors.amber.withOpacity(0.10),
        ),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Icon(
                Icons.workspace_premium_outlined,

                color: AppColors.amber,

                size: 18,
              ),

              const SizedBox(width: 8),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      path.degreeType.trim().isEmpty
                          ? 'Titolo accademico'
                          : academicPathTypeLabel(path.degreeType),

                      style: TextStyle(
                        color: AppColors.pureWhite,

                        fontSize: 12,

                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    if (path.course.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),

                      Text(
                        path.course,

                        style: TextStyle(
                          color: AppColors.pureWhite.withOpacity(0.58),

                          fontSize: 10,
                        ),
                      ),
                    ],

                    if (path.university.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),

                      Text(
                        path.university,

                        style: TextStyle(
                          color: AppColors.pureWhite.withOpacity(0.40),

                          fontSize: 9,
                        ),
                      ),
                    ],

                    if (path.department.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),

                      Text(
                        path.department,

                        style: TextStyle(
                          color: AppColors.pureWhite.withOpacity(0.34),

                          fontSize: 9,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (path.isPrimary)
                const _SmallBadge(
                  label: 'Principale',

                  icon: Icons.star_outline_rounded,
                ),
            ],
          ),

          const SizedBox(height: 10),

          Wrap(
            spacing: 6,

            runSpacing: 6,

            children: [
              _DegreeVerificationBadge(path: path),

              if (path.graduationYear != null)
                _SmallBadge(
                  label: 'Conseguito ${path.graduationYear}',

                  icon: Icons.calendar_month_outlined,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAcademicPaths() {
    final List<SocialAcademicPath> paths = _additionalAcademicPaths;

    return _SectionCard(
      title: 'Altri percorsi accademici',

      icon: Icons.account_balance_outlined,

      trailing: _isOwnProfile
          ? TextButton.icon(
              onPressed: _refreshingProfile ? null : _openAcademicPaths,

              icon: const Icon(Icons.edit_outlined, size: 15),

              label: const Text('Modifica'),

              style: TextButton.styleFrom(
                foregroundColor: AppColors.materialSky,

                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            )
          : null,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          if (_refreshingProfile)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),

              child: LinearProgressIndicator(),
            ),

          if (paths.isEmpty)
            Text(
              _isOwnProfile
                  ? 'Nessun altro percorso accademico.'
                  : 'Nessun altro percorso accademico pubblico.',

              style: TextStyle(
                color: AppColors.pureWhite.withOpacity(0.40),

                fontSize: 11,
              ),
            )
          else
            ...paths.map(_buildAcademicPath),
        ],
      ),
    );
  }

  Widget _buildAcademicPath(SocialAcademicPath path) {
    return Container(
      width: double.infinity,

      margin: const EdgeInsets.only(bottom: 10),

      padding: const EdgeInsets.all(13),

      decoration: BoxDecoration(
        color: AppColors.brandNightBlue,

        borderRadius: BorderRadius.circular(13),

        border: Border.all(
          color: path.isPrimary
              ? AppColors.skyBlue.withOpacity(0.22)
              : AppColors.pureWhite.withOpacity(0.04),
        ),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Icon(
                Icons.school_outlined,

                color: AppColors.skyBlue,

                size: 18,
              ),

              const SizedBox(width: 8),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      _academicPathTitle(path),

                      style: TextStyle(
                        color: AppColors.pureWhite,

                        fontSize: 12,

                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    if (path.university.isNotEmpty) ...[
                      const SizedBox(height: 3),

                      Text(
                        path.university,

                        style: TextStyle(
                          color: AppColors.pureWhite.withOpacity(0.43),

                          fontSize: 9,
                        ),
                      ),
                    ],

                    if (path.department.isNotEmpty) ...[
                      const SizedBox(height: 2),

                      Text(
                        path.department,

                        style: TextStyle(
                          color: AppColors.pureWhite.withOpacity(0.35),

                          fontSize: 9,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (path.isPrimary)
                const _SmallBadge(
                  label: 'Principale',

                  icon: Icons.star_outline_rounded,
                ),
            ],
          ),

          const SizedBox(height: 10),

          Wrap(
            spacing: 6,

            runSpacing: 6,

            children: [
              _AcademicStatusBadge(path: path),

              if (path.isCurrent)
                const _SmallBadge(
                  label: 'Corrente',

                  icon: Icons.play_circle_outline_rounded,
                ),

              if (path.status == AcademicPathStatus.graduated)
                _DegreeVerificationBadge(path: path),

              if (path.startYear != null)
                _SmallBadge(
                  label: 'Dal ${path.startYear}',

                  icon: Icons.calendar_month_outlined,
                ),

              if (path.graduationYear != null)
                _SmallBadge(
                  label: 'Laurea ${path.graduationYear}',

                  icon: Icons.workspace_premium_outlined,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSubjects() {
    return _SectionCard(
      title: 'Materie',

      icon: Icons.menu_book_outlined,

      trailing: _isOwnProfile
          ? TextButton.icon(
              onPressed: _refreshingProfile ? null : _openSubjectsEditor,
              icon: const Icon(Icons.edit_outlined, size: 15),
              label: const Text('Modifica'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.materialSky,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
            )
          : null,

      child: _user.subjects.isEmpty
          ? Text(
              'Nessuna materia aggiunta.',

              style: TextStyle(
                color: AppColors.pureWhite.withOpacity(0.40),

                fontSize: 11,
              ),
            )
          : Column(children: _user.subjects.map(_buildSubject).toList()),
    );
  }

  Widget _buildHelpSubjects() {
    return _SectionCard(
      title: 'Può aiutarti in',

      icon: Icons.volunteer_activism_outlined,

      child: Column(
        children: _helpSubjects
            .map(
              (SocialSubject subject) => _buildOfferedSubject(
                subject: subject,

                type: _OfferedSubjectType.help,
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildPrivateLessonSubjects() {
    return _SectionCard(
      title: 'Lezioni private in',

      icon: Icons.cast_for_education_outlined,

      child: Column(
        children: _privateLessonSubjects
            .map(
              (SocialSubject subject) => _buildOfferedSubject(
                subject: subject,

                type: _OfferedSubjectType.privateLesson,
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildOfferedSubject({
    required SocialSubject subject,
    required _OfferedSubjectType type,
  }) {
    return Container(
      width: double.infinity,

      margin: const EdgeInsets.only(bottom: 8),

      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),

      decoration: BoxDecoration(
        color: AppColors.brandNightBlue,

        borderRadius: BorderRadius.circular(11),
      ),

      child: Row(
        children: [
          Icon(
            type == _OfferedSubjectType.help
                ? Icons.volunteer_activism_outlined
                : Icons.cast_for_education_outlined,

            color: AppColors.materialSky,

            size: 16,
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Text(
              subject.name,

              style: TextStyle(
                color: AppColors.pureWhite,

                fontSize: 11,

                fontWeight: FontWeight.w500,
              ),
            ),
          ),

          if (subject.isGradeVerified && subject.grade != null)
            _SmallBadge(
              label: '${subject.grade}/30',

              icon: Icons.verified_rounded,
            ),
        ],
      ),
    );
  }

  Widget _buildSubject(SocialSubject subject) {
    return Container(
      width: double.infinity,

      margin: const EdgeInsets.only(bottom: 9),

      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: AppColors.brandNightBlue,

        borderRadius: BorderRadius.circular(12),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Icon(
                Icons.menu_book_outlined,

                color: AppColors.skyBlue,

                size: 16,
              ),

              const SizedBox(width: 7),

              Expanded(
                child: Text(
                  subject.name,

                  style: TextStyle(
                    color: AppColors.pureWhite,

                    fontSize: 12,

                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

              if (subject.grade != null) _GradeBadge(subject: subject),
            ],
          ),

          if (subject.canHelp || subject.canGivePrivateLessons) ...[
            const SizedBox(height: 8),

            Wrap(
              spacing: 6,

              runSpacing: 6,

              children: [
                if (subject.canHelp)
                  const _SmallBadge(
                    label: 'Aiuto',

                    icon: Icons.volunteer_activism_outlined,
                  ),

                if (subject.canGivePrivateLessons)
                  const _SmallBadge(
                    label: 'Lezioni private',

                    icon: Icons.cast_for_education_outlined,
                  ),
              ],
            ),
          ],

          if (subject.note.isNotEmpty) ...[
            const SizedBox(height: 8),

            Text(
              subject.note,

              style: TextStyle(
                color: AppColors.pureWhite.withOpacity(0.46),

                fontSize: 10,

                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAvailability() {
    return _SectionCard(
      title: 'Disponibilità',

      icon: Icons.schedule_outlined,

      child: Column(
        children: [
          _AvailabilityRow(
            icon: Icons.volunteer_activism_outlined,

            title: 'Aiuto allo studio',

            value: _user.availableForHelp
                ? 'Disponibile ad aiutare'
                : 'Non disponibile ad aiutare',

            active: _user.availableForHelp,

            onEdit: _isOwnProfile ? _editHelpAvailability : null,
          ),

          const SizedBox(height: 12),

          _AvailabilityRow(
            icon: Icons.cast_for_education_outlined,

            title: 'Lezioni private',

            value: _user.availableForPrivateLessons
                ? 'Disponibile per lezioni private'
                : 'Non disponibile per lezioni private',

            active: _user.availableForPrivateLessons,

            onEdit: _isOwnProfile ? _editPrivateLessonsAvailability : null,
          ),
        ],
      ),
    );
  }

  Widget _buildReviews() {
    return UserReviewsSection(user: _user);
  }

  String _academicPathTitle(SocialAcademicPath path) {
    final String course = path.course.trim();

    final String degree = path.degreeType.trim();

    if (course.isNotEmpty && degree.isNotEmpty) {
      return '$course · ${academicPathTypeLabel(degree)}';
    }

    if (course.isNotEmpty) {
      return course;
    }

    if (degree.isNotEmpty) {
      return degree;
    }

    return 'Percorso accademico';
  }

  Future<void> _loadProfileFromBackend() async {
    if (!_isOwnProfile || _initialProfileLoading) {
      return;
    }

    setState(() {
      _initialProfileLoading = true;
    });

    try {
      final SocialUser user = await _apiService.getCurrentUser();

      final List<SocialAcademicPath> academicPaths = await _apiService
          .getUserAcademicPaths(user.id);

      if (!mounted) {
        return;
      }

      final SocialUser completeUser = user.copyWith(
        academicPaths: academicPaths,
      );

      setState(() {
        _user = completeUser;
        _profileHydrated = true;
      });

      _session.updateUser(completeUser);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _profileHydrated = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _initialProfileLoading = false;
        });
      }
    }
  }

  Future<void> _editBiography() async {
    if (!_isOwnProfile || _refreshingProfile || !_profileHydrated) {
      return;
    }

    final String? result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.eleganceDeepNavy,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheetContext) {
        return _BiographyEditorSheet(initialValue: _user.description);
      },
    );

    if (result == null || !mounted) {
      return;
    }

    await _updateOwnProfileField(description: result);
  }

  Future<void> _openSubjectsEditor() async {
    if (!_isOwnProfile || _refreshingProfile) {
      return;
    }

    final SocialUser? updatedUser = await Navigator.of(context)
        .push<SocialUser>(
          MaterialPageRoute(
            builder: (_) => ManageProfileSubjectsPage(user: _user),
          ),
        );

    if (!mounted) {
      return;
    }

    if (updatedUser != null) {
      setState(() {
        _user = updatedUser;
      });

      _session.updateUser(updatedUser);
      return;
    }

    await _refreshProfile();
  }

  Future<void> _editHelpAvailability() async {
    final bool? value = await _showAvailabilityEditor(
      title: 'Aiuto allo studio',
      description: 'Indica se sei disponibile ad aiutare altri studenti.',
      value: _user.availableForHelp,
    );

    if (value == null || !mounted || value == _user.availableForHelp) {
      return;
    }

    await _updateOwnProfileField(availableForHelp: value);
  }

  Future<void> _editPrivateLessonsAvailability() async {
    final bool? value = await _showAvailabilityEditor(
      title: 'Lezioni private',
      description: 'Indica se sei disponibile per lezioni private.',
      value: _user.availableForPrivateLessons,
    );

    if (value == null ||
        !mounted ||
        value == _user.availableForPrivateLessons) {
      return;
    }

    await _updateOwnProfileField(availableForPrivateLessons: value);
  }

  Future<bool?> _showAvailabilityEditor({
    required String title,
    required String description,
    required bool value,
  }) async {
    if (!_isOwnProfile || _refreshingProfile) {
      return null;
    }

    bool currentValue = value;

    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.eleganceDeepNavy,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Modifica $title',
                      style: TextStyle(
                        color: AppColors.pureWhite,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 6),

                    Text(
                      description,
                      style: TextStyle(
                        color: AppColors.pureWhite.withOpacity(0.45),
                        fontSize: 10,
                      ),
                    ),

                    const SizedBox(height: 14),

                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: currentValue,
                      activeThumbColor: AppColors.greenAccent,
                      title: Text(
                        currentValue ? 'Disponibile' : 'Non disponibile',
                        style: TextStyle(
                          color: currentValue
                              ? AppColors.greenAccent
                              : AppColors.pureWhite,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onChanged: (bool newValue) {
                        setSheetState(() {
                          currentValue = newValue;
                        });
                      },
                    ),

                    const SizedBox(height: 10),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                          },
                          child: const Text('Annulla'),
                        ),

                        const SizedBox(width: 6),

                        ElevatedButton(
                          onPressed: () {
                            Navigator.pop(sheetContext, currentValue);
                          },
                          child: const Text('Salva'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _updateOwnProfileField({
    String? description,
    bool? availableForHelp,
    bool? availableForPrivateLessons,
  }) async {
    if (!_isOwnProfile || _refreshingProfile) {
      return;
    }

    setState(() {
      _refreshingProfile = true;
    });

    try {
      final SocialUser updatedUser = await _apiService.updateSocialUser(
        userId: _user.id,
        description: description,
        availableForHelp: availableForHelp,
        availableForPrivateLessons: availableForPrivateLessons,
      );

      if (!mounted) {
        return;
      }

      final SocialUser completeUser = updatedUser.copyWith(
        academicPaths: _user.academicPaths,
        academicTitles: _user.academicTitles,
        subjects: _user.subjects,
        teacherAssignments: _user.teacherAssignments,
        reviews: _user.reviews,
      );

      setState(() {
        _user = completeUser;
      });

      _session.updateUser(completeUser);
    } catch (_) {
      if (!mounted) {
        return;
      }
    } finally {
      if (mounted) {
        setState(() {
          _refreshingProfile = false;
        });
      }
    }
  }

  Future<void> _openAcademicPaths() async {
    if (!_isOwnProfile) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AcademicPathsPage(
          initialUser: _user,
          initialPaths: _user.academicPaths,
        ),
      ),
    );

    if (!mounted) {
      return;
    }

    await _refreshProfile();
  }

  Future<void> _openTeacherAssignments() async {
    if (!_isOwnProfile || !_isTeacher) {
      return;
    }

    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const TeacherAssignmentsPage()));

    if (!mounted) {
      return;
    }

    await _refreshProfile();
  }

  Future<void> _refreshProfile() async {
    if (!_isOwnProfile || _refreshingProfile) {
      return;
    }

    setState(() {
      _refreshingProfile = true;
    });

    try {
      final SocialUser updatedUser = await _apiService.getCurrentUser();

      final List<SocialAcademicPath> academicPaths = await _apiService
          .getUserAcademicPaths(updatedUser.id);

      if (!mounted) {
        return;
      }

      final SocialUser completeUser = updatedUser.copyWith(
        academicPaths: academicPaths,
      );

      setState(() {
        _user = completeUser;
      });

      _session.updateUser(completeUser);
    } catch (_) {
      if (!mounted) {
        return;
      }
    } finally {
      if (mounted) {
        setState(() {
          _refreshingProfile = false;
        });
      }
    }
  }

  Future<void> _openMessages() async {
    if (!_isAuthenticated) {
      _showAuthenticationRequired();
      return;
    }

    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => ContactUserPage(user: _user)));
  }


  Future<void> _openAccountSecurity() async {
    if (!_isOwnProfile || !_isAuthenticated) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AccountSecurityPage()),
    );

    if (!mounted) {
      return;
    }

    await _refreshProfile();
  }

  Future<void> _reportProfile() async {
    if (!_isAuthenticated) {
      _showAuthenticationRequired();
      return;
    }

    if (_reportingProfile) {
      return;
    }

    final TextEditingController controller = TextEditingController();
    String reason = 'fake_profile';

    final bool? submitted = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.eleganceDeepNavy,
              title: Text(
                'Segnala profilo',
                style: TextStyle(color: AppColors.pureWhite),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: reason,
                      isExpanded: true,
                      dropdownColor: AppColors.eleganceDeepNavy,
                      decoration: const InputDecoration(labelText: 'Motivo'),
                      items: const [
                        DropdownMenuItem(
                          value: 'fake_profile',
                          child: Text('Profilo falso'),
                        ),
                        DropdownMenuItem(
                          value: 'false_information',
                          child: Text('Informazioni false o errate'),
                        ),
                        DropdownMenuItem(
                          value: 'inappropriate_behavior',
                          child: Text('Comportamento inappropriato'),
                        ),
                        DropdownMenuItem(
                          value: 'spam',
                          child: Text('Spam o pubblicità'),
                        ),
                        DropdownMenuItem(
                          value: 'offensive_content',
                          child: Text('Contenuto offensivo'),
                        ),
                        DropdownMenuItem(
                          value: 'harassment',
                          child: Text('Molestie'),
                        ),
                        DropdownMenuItem(
                          value: 'impersonation',
                          child: Text('Furto di identità'),
                        ),
                        DropdownMenuItem(value: 'other', child: Text('Altro')),
                      ],
                      onChanged: (String? value) {
                        if (value == null) {
                          return;
                        }

                        setDialogState(() {
                          reason = value;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: controller,
                      maxLines: 4,
                      maxLength: 5000,
                      style: TextStyle(color: AppColors.pureWhite),
                      decoration: const InputDecoration(
                        labelText: 'Descrizione',
                        hintText: 'Descrivi il problema...',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Annulla'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, true);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.redAccent,
                    foregroundColor: AppColors.white,
                  ),
                  child: const Text('Invia segnalazione'),
                ),
              ],
            );
          },
        );
      },
    );

    final String description = controller.text.trim();
    controller.dispose();

    if (submitted != true || !mounted) {
      return;
    }

    setState(() {
      _reportingProfile = true;
    });

    try {
      await _apiService.createUserReport(
        reportedUserId: _user.id,
        reason: reason,
        description: description,
      );

      if (!mounted) {
        return;
      }

      _showMessage(
        'Segnalazione inviata. Verrà esaminata dalla moderazione di StudentLab.',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      final String error = e.toString().toLowerCase();

      if (error.contains('409') || error.contains('già una segnalazione')) {
        _showMessage('Hai già una segnalazione attiva per questo profilo.');
      } else {
        _showMessage(_cleanError(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          _reportingProfile = false;
        });
      }
    }
  }

  Future<void> _reportError() async {
    if (!_isAuthenticated || _reportingError) {
      return;
    }

    final TextEditingController controller = TextEditingController();
    String category = 'personal_data';

    final bool? submitted = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.eleganceDeepNavy,
              title: Text(
                'Segnala un errore',
                style: TextStyle(color: AppColors.pureWhite),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Segnala un problema relativo al tuo profilo o ai tuoi dati accademici.',
                      style: TextStyle(
                        color: AppColors.pureWhite.withOpacity(0.55),
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      value: category,
                      isExpanded: true,
                      dropdownColor: AppColors.eleganceDeepNavy,
                      decoration: const InputDecoration(labelText: 'Categoria'),
                      items: const [
                        DropdownMenuItem(
                          value: 'personal_data',
                          child: Text('Dati personali'),
                        ),
                        DropdownMenuItem(
                          value: 'biography',
                          child: Text('Biografia'),
                        ),
                        DropdownMenuItem(
                          value: 'academic_path',
                          child: Text('Percorso accademico'),
                        ),
                        DropdownMenuItem(
                          value: 'academic_titles',
                          child: Text('Titoli accademici'),
                        ),
                        DropdownMenuItem(
                          value: 'degree_verification',
                          child: Text('Verifica laurea/titolo'),
                        ),
                        DropdownMenuItem(
                          value: 'subject',
                          child: Text('Materia'),
                        ),
                        DropdownMenuItem(
                          value: 'grade_verification',
                          child: Text('Verifica voto'),
                        ),
                        DropdownMenuItem(
                          value: 'teacher_assignment',
                          child: Text('Insegnamento docente'),
                        ),
                        DropdownMenuItem(
                          value: 'teacher_verification',
                          child: Text('Verifica docente'),
                        ),
                        DropdownMenuItem(
                          value: 'availability',
                          child: Text('Disponibilità'),
                        ),
                        DropdownMenuItem(value: 'news', child: Text('Avvisi')),
                        DropdownMenuItem(
                          value: 'groups',
                          child: Text('Gruppi'),
                        ),
                        DropdownMenuItem(
                          value: 'materials',
                          child: Text('Materiali'),
                        ),
                        DropdownMenuItem(value: 'quiz', child: Text('Quiz')),
                        DropdownMenuItem(value: 'tutor', child: Text('Tutor')),
                        DropdownMenuItem(
                          value: 'messages',
                          child: Text('Messaggi'),
                        ),
                        DropdownMenuItem(
                          value: 'notifications',
                          child: Text('Notifiche'),
                        ),
                        DropdownMenuItem(
                          value: 'account_security',
                          child: Text('Account e sicurezza'),
                        ),
                        DropdownMenuItem(
                          value: 'performance',
                          child: Text('Prestazioni e caricamento'),
                        ),
                        DropdownMenuItem(value: 'other', child: Text('Altro')),
                      ],
                      onChanged: (String? value) {
                        if (value == null) {
                          return;
                        }

                        setDialogState(() {
                          category = value;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: controller,
                      maxLines: 5,
                      maxLength: 5000,
                      style: TextStyle(color: AppColors.pureWhite),
                      decoration: const InputDecoration(
                        labelText: 'Descrizione errore',
                        hintText: 'Descrivi cosa non è corretto...',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Annulla'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (controller.text.trim().isEmpty) {
                      return;
                    }

                    Navigator.pop(dialogContext, true);
                  },
                  child: const Text('Invia'),
                ),
              ],
            );
          },
        );
      },
    );

    final String description = controller.text.trim();
    controller.dispose();

    if (submitted != true || !mounted) {
      return;
    }

    setState(() {
      _reportingError = true;
    });

    try {
      await _apiService.createProfileErrorReport(
        category: category,
        description: description,
      );

      if (!mounted) {
        return;
      }

      _showMessage('Segnalazione inviata correttamente.');
    } catch (e) {
      if (!mounted) {
        return;
      }

      final String error = e.toString().toLowerCase();

      if (error.contains('409') || error.contains('già una segnalazione')) {
        _showMessage('Hai già una segnalazione attiva per questa categoria.');
      } else {
        _showMessage(_cleanError(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          _reportingError = false;
        });
      }
    }
  }

  Future<void> _confirmDeleteAccount() async {
    if (!_isAuthenticated || !_isOwnProfile || _deletingAccount) {
      return;
    }

    final TextEditingController noteController = TextEditingController();

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.eleganceDeepNavy,
          title: Text(
            'Elimina account',
            style: TextStyle(color: AppColors.redAccent),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'L’eliminazione dell’account è permanente. '
                  'StudentLab verificherà prima eventuali gruppi di cui sei proprietario. '
                  'La stessa procedura personale è disponibile per studenti, docenti, admin e creator.',
                  style: TextStyle(
                    color: AppColors.pureWhite.withOpacity(0.62),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: noteController,
                  maxLines: 3,
                  maxLength: 5000,
                  style: TextStyle(color: AppColors.pureWhite),
                  decoration: const InputDecoration(
                    labelText: 'Nota facoltativa',
                    hintText: 'Puoi indicarci il motivo della cancellazione...',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Annulla'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: Text(
                'Continua',
                style: TextStyle(color: AppColors.redAccent),
              ),
            ),
          ],
        );
      },
    );

    final String note = noteController.text.trim();
    noteController.dispose();

    if (confirmed != true || !mounted) {
      return;
    }

    setState(() {
      _deletingAccount = true;
    });

    try {
      await _apiService.createAccountDeletionRequest(
        reason: 'user_request',
        note: note,
      );

      final Map<String, dynamic> detail = await _apiService
          .getMyAccountDeletionDetail();

      if (!mounted) {
        return;
      }

      final bool canDeleteImmediately =
          detail['can_delete_immediately'] == true;

      final dynamic ownedGroupsValue = detail['owned_groups'];
      final List<dynamic> ownedGroups = ownedGroupsValue is List
          ? ownedGroupsValue
          : const [];

      if (!canDeleteImmediately) {
        _showMessage(
          ownedGroups.isNotEmpty
              ? 'Richiesta registrata. Prima dell’eliminazione devi trasferire '
                    'la proprietà dei gruppi che possiedi.'
              : 'Richiesta registrata. L’account non è ancora pronto per '
                    'l’eliminazione definitiva.',
        );
        return;
      }

      final bool? finalConfirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) {
          return AlertDialog(
            backgroundColor: AppColors.eleganceDeepNavy,
            title: Text(
              'Conferma eliminazione definitiva',
              style: TextStyle(color: AppColors.redAccent),
            ),
            content: Text(
              'Non risultano vincoli pendenti. Vuoi eliminare definitivamente '
              'il tuo account StudentLab?',
              style: TextStyle(
                color: AppColors.pureWhite.withOpacity(0.62),
                height: 1.4,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Non ora'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, true);
                },
                child: Text(
                  'Elimina definitivamente',
                  style: TextStyle(color: AppColors.redAccent),
                ),
              ),
            ],
          );
        },
      );

      if (finalConfirmed != true || !mounted) {
        return;
      }

      await _apiService.completeAccountDeletion();
      await _authService.logout();

      if (!mounted) {
        return;
      }

      _showMessage('Account eliminato.');

      Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
    } catch (e) {
      if (!mounted) {
        return;
      }

      final String error = e.toString().toLowerCase();

      if (error.contains('409') ||
          error.contains('grupp') ||
          error.contains('ownership')) {
        _showMessage(
          'Prima di eliminare l’account devi completare il trasferimento '
          'dei gruppi di cui sei proprietario.',
        );
      } else {
        _showMessage(_cleanError(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          _deletingAccount = false;
        });
      }
    }
  }

  Future<void> _confirmLogout() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,

      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.eleganceDeepNavy,

          title: Text(
            'Esci da StudentLab',

            style: TextStyle(color: AppColors.pureWhite),
          ),

          content: Text(
            'Vuoi disconnetterti dal tuo account?',

            style: TextStyle(color: AppColors.pureWhite.withOpacity(0.60)),
          ),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },

              child: const Text('Annulla'),
            ),

            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },

              child: Text(
                'Esci',

                style: TextStyle(color: AppColors.redAccent),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    await _logout();
  }

  Future<void> _logout() async {
    try {
      await _authService.logout();

      if (!mounted) {
        return;
      }

      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showMessage(_cleanError(e));
    }
  }

  void _showAuthenticationRequired() {
    _showMessage('Accedi a StudentLab per utilizzare questa funzione.');
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _cleanError(Object error) {
    final String message = error.toString().toLowerCase();

    if (message.contains('401') || message.contains('unauthorized')) {
      return 'La sessione non è più valida. Accedi nuovamente a StudentLab.';
    }

    if (message.contains('403') || message.contains('forbidden')) {
      return 'Non hai i permessi necessari per questa operazione.';
    }

    if (message.contains('404') || message.contains('not found')) {
      return 'Il contenuto richiesto non è più disponibile.';
    }

    if (message.contains('socket') ||
        message.contains('network') ||
        message.contains('connection') ||
        message.contains('timeout') ||
        message.contains('host lookup')) {
      return 'Non è stato possibile contattare StudentLab. Controlla la connessione e riprova.';
    }

    if (message.contains('409') || message.contains('conflict')) {
      return 'Non è stato possibile completare l’operazione perché i dati risultano già aggiornati o presenti.';
    }

    if (message.contains('422') ||
        message.contains('validation') ||
        message.contains('invalid')) {
      return 'Alcune informazioni non risultano valide. Controlla i dati e riprova.';
    }

    if (message.contains('429') ||
        message.contains('too many') ||
        message.contains('rate limit')) {
      return 'Sono state effettuate troppe richieste in poco tempo. Riprova tra qualche momento.';
    }

    if (message.contains('500') ||
        message.contains('502') ||
        message.contains('503') ||
        message.contains('504')) {
      return 'StudentLab è temporaneamente non disponibile. Riprova tra qualche momento.';
    }

    return 'Non è stato possibile completare l’operazione. Riprova.';
  }
}

enum _OfferedSubjectType { help, privateLesson }

class _BiographyEditorSheet extends StatefulWidget {
  final String initialValue;

  const _BiographyEditorSheet({required this.initialValue});

  @override
  State<_BiographyEditorSheet> createState() => _BiographyEditorSheetState();
}

class _BiographyEditorSheetState extends State<_BiographyEditorSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }

  void _closeWithValue(String value) {
    FocusScope.of(context).unfocus();

    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final double keyboard = MediaQuery.of(context).viewInsets.bottom;

    final double maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Modifica biografia',
                style: TextStyle(
                  color: AppColors.pureWhite,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Modifica soltanto la descrizione visibile nel tuo profilo.',
                style: TextStyle(
                  color: AppColors.pureWhite.withValues(alpha: 0.45),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _controller,
                minLines: 4,
                maxLines: 8,
                maxLength: 1000,
                autofocus: true,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                style: TextStyle(color: AppColors.pureWhite),
                decoration: const InputDecoration(
                  labelText: 'Biografia',
                  hintText: 'Racconta qualcosa di te...',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (widget.initialValue.trim().isNotEmpty)
                    TextButton.icon(
                      onPressed: () {
                        _closeWithValue('');
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: const Text('Rimuovi'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.redAccent,
                      ),
                    ),
                  TextButton(
                    onPressed: () {
                      FocusScope.of(context).unfocus();

                      Navigator.of(context).pop();
                    },
                    child: const Text('Annulla'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      _closeWithValue(_controller.text.trim());
                    },
                    child: const Text('Salva'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;

  final IconData icon;

  final Widget child;

  final Widget? trailing;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(17),

      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,

        borderRadius: BorderRadius.circular(18),

        border: Border.all(color: AppColors.skyBlue.withOpacity(0.10)),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.skyBlue, size: 19),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  title,

                  style: TextStyle(
                    color: AppColors.pureWhite,

                    fontSize: 14,

                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

              if (trailing != null) trailing!,
            ],
          ),

          const SizedBox(height: 14),

          child,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;

  final String label;

  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.materialSky, size: 18),

        const SizedBox(width: 9),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Text(
                label,

                style: TextStyle(color: AppColors.white38, fontSize: 9),
              ),

              const SizedBox(height: 2),

              Text(
                value,

                style: TextStyle(color: AppColors.white70, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AvailabilityBadge extends StatelessWidget {
  final bool available;

  const _AvailabilityBadge({required this.available});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.circle,
          color: available ? AppColors.greenAccent : AppColors.white30,
          size: 8,
        ),
        const SizedBox(width: 5),
        Text(
          available ? 'Disponibile' : 'Non disponibile',
          style: TextStyle(
            color: available ? AppColors.greenAccent : AppColors.white38,
            fontSize: 9,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _AvailabilityRow extends StatelessWidget {
  final IconData icon;

  final String title;

  final String value;

  final bool active;

  final VoidCallback? onEdit;

  const _AvailabilityRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.active,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,

          color: active ? AppColors.greenAccent : AppColors.white30,

          size: 15,
        ),

        const SizedBox(width: 9),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Text(
                title,

                style: TextStyle(
                  color: AppColors.pureWhite,

                  fontSize: 11,

                  fontWeight: FontWeight.w500,
                ),
              ),

              const SizedBox(height: 2),

              Text(
                value,

                style: TextStyle(
                  color: AppColors.pureWhite.withOpacity(0.42),

                  fontSize: 9,
                ),
              ),
            ],
          ),
        ),

        if (onEdit != null) ...[
          const SizedBox(width: 8),

          TextButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 14),
            label: const Text('Modifica'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.materialSky,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      ],
    );
  }
}

class _SmallBadge extends StatelessWidget {
  final String label;

  final IconData icon;

  const _SmallBadge({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),

      decoration: BoxDecoration(
        color: AppColors.skyBlue.withOpacity(0.10),

        borderRadius: BorderRadius.circular(8),
      ),

      child: Row(
        mainAxisSize: MainAxisSize.min,

        children: [
          Icon(icon, color: AppColors.materialSky, size: 11),

          const SizedBox(width: 4),

          Text(
            label,

            style: TextStyle(
              color: AppColors.materialSky,

              fontSize: 8,

              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  final bool isTeacher;

  const _RoleBadge({required this.isTeacher});

  @override
  Widget build(BuildContext context) {
    final Color color = isTeacher
        ? AppColors.teacherIndigo
        : AppColors.studentBlue;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isTeacher ? Icons.cast_for_education_outlined : Icons.school_outlined,
          color: color,
          size: 13,
        ),
        const SizedBox(width: 4),
        Text(
          isTeacher ? 'Insegnante' : 'Studente',
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;

  final IconData icon;

  final Color color;

  const _StatusBadge({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),

      decoration: BoxDecoration(
        color: color.withOpacity(0.10),

        borderRadius: BorderRadius.circular(8),
      ),

      child: Row(
        mainAxisSize: MainAxisSize.min,

        children: [
          Icon(icon, color: color, size: 12),

          const SizedBox(width: 4),

          Text(
            label,

            style: TextStyle(
              color: color,

              fontSize: 8,

              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _AcademicStatusBadge extends StatelessWidget {
  final SocialAcademicPath path;

  const _AcademicStatusBadge({required this.path});

  String get label {
    switch (path.status) {
      case AcademicPathStatus.enrolled:
        return 'Studente';

      case AcademicPathStatus.graduated:
        return 'Laureato';

      case AcademicPathStatus.suspended:
        return 'Percorso sospeso';

      case AcademicPathStatus.withdrawn:
        return 'Percorso interrotto';

      case AcademicPathStatus.transferred:
        return 'Trasferito';
    }
  }

  IconData get icon {
    switch (path.status) {
      case AcademicPathStatus.enrolled:
        return Icons.school_outlined;

      case AcademicPathStatus.graduated:
        return Icons.workspace_premium_outlined;

      case AcademicPathStatus.suspended:
        return Icons.pause_circle_outline_rounded;

      case AcademicPathStatus.withdrawn:
        return Icons.remove_circle_outline;

      case AcademicPathStatus.transferred:
        return Icons.swap_horiz_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SmallBadge(label: label, icon: icon);
  }
}

class _AcademicTitleVerificationBadge extends StatelessWidget {
  final SocialAcademicTitle title;

  const _AcademicTitleVerificationBadge({required this.title});

  @override
  Widget build(BuildContext context) {
    switch (title.verificationStatus) {
      case AcademicTitleVerificationStatus.verified:
        return _StatusBadge(
          label: 'Titolo verificato',

          icon: Icons.verified_rounded,

          color: AppColors.greenAccent,
        );

      case AcademicTitleVerificationStatus.pending:
        return _StatusBadge(
          label: 'Verifica titolo in corso',

          icon: Icons.schedule_rounded,

          color: AppColors.amber,
        );

      case AcademicTitleVerificationStatus.rejected:
        return _StatusBadge(
          label: 'Titolo non verificato',

          icon: Icons.cancel_outlined,

          color: AppColors.redAccent,
        );

      case AcademicTitleVerificationStatus.notRequired:
        return const SizedBox.shrink();
    }
  }
}

class _DegreeVerificationBadge extends StatelessWidget {
  final SocialAcademicPath path;

  const _DegreeVerificationBadge({required this.path});

  @override
  Widget build(BuildContext context) {
    switch (path.verificationStatus) {
      case AcademicPathVerificationStatus.verified:
        return _StatusBadge(
          label: 'Laurea verificata',

          icon: Icons.verified_rounded,

          color: AppColors.greenAccent,
        );

      case AcademicPathVerificationStatus.pending:
        return _StatusBadge(
          label: 'Verifica laurea in corso',

          icon: Icons.schedule_rounded,

          color: AppColors.amber,
        );

      case AcademicPathVerificationStatus.rejected:
        return _StatusBadge(
          label: 'Laurea non verificata',

          icon: Icons.cancel_outlined,

          color: AppColors.redAccent,
        );

      case AcademicPathVerificationStatus.notRequired:
        return const SizedBox.shrink();
    }
  }
}

class _GradeBadge extends StatelessWidget {
  final SocialSubject subject;

  const _GradeBadge({required this.subject});

  @override
  Widget build(BuildContext context) {
    final int? grade = subject.grade;

    if (grade == null) {
      return const SizedBox.shrink();
    }

    switch (subject.gradeVerificationStatus) {
      case GradeVerificationStatus.verified:
        return _StatusBadge(
          label: '$grade/30',

          icon: Icons.verified_rounded,

          color: AppColors.greenAccent,
        );

      case GradeVerificationStatus.pending:
        return _StatusBadge(
          label: '$grade/30',

          icon: Icons.schedule_rounded,

          color: AppColors.amber,
        );

      case GradeVerificationStatus.rejected:
        return _StatusBadge(
          label: '$grade/30',

          icon: Icons.cancel_outlined,

          color: AppColors.redAccent,
        );

      case GradeVerificationStatus.none:
        return _SmallBadge(
          label: '$grade/30',

          icon: Icons.workspace_premium_outlined,
        );
    }
  }
}
