import 'package:flutter/material.dart';

import '../../developer/pages/developer_entry_page.dart';

import '../../material/admin/admin_material_storage_page.dart';

import '../../faq/admin_faq_moderation_page.dart';
import '../../dictionary/dictionary_moderation_page.dart';
import '../../calendar/calendar_home_page.dart';
import 'package:fe/quiz/exercises/teacher/exercise_subjects_page.dart';

import '../../quiz/teacher/question_moderation_page.dart';

import '../../services/api_service.dart';

import '../../theme/nightTheme.dart';

import 'admin_hub_page.dart';
import 'admin_app_updates_page.dart';
import 'admin_scene_page.dart';
import 'admin_access.dart';
import 'admin_roles_page.dart';
import 'admin_engagement_page.dart';
import '../../services/teacher_promotion_api_service.dart';

import 'admin_news_manage_page.dart';
import 'admin_notice_sources_page.dart';

import '../news/public_news_editor_page.dart';

import '../social_models.dart';

import 'admin_academic_paths_page.dart';
import 'admin_academic_catalog_page.dart';
import 'admin_medals_page.dart';
import 'admin_subjects_cfu_page.dart';
import 'admin_email_domains_page.dart';
import 'admin_user_blocks_page.dart';

import 'admin_grades_page.dart';

import 'admin_news_reports_page.dart';

import 'admin_public_news_reports_page.dart';

import 'admin_community_reports_page.dart';

import 'admin_reviews_page.dart';

import 'admin_security_page.dart';


import 'admin_teachers_page.dart';
import 'admin_teacher_promotions_page.dart';
import 'admin_institutional_tutors_page.dart';
import 'admin_student_verifications_page.dart';

import 'admin_teacher_assignments_page.dart';

import 'admin_user_page.dart';

class AdminPanelPage extends StatefulWidget {
  const AdminPanelPage({super.key});

  @override
  State<AdminPanelPage> createState() => _AdminPanelPageState();
}

class _AdminPanelPageState extends State<AdminPanelPage> {
  final ApiService _apiService = ApiService();

  bool _loading = true;

  bool _authorized = false;

  String? _error;

  String? _currentUserRole;

  bool get _isCreator => _currentUserRole == 'creator';

  bool get _isDeveloperSystem => _currentUserRole == 'devsyst';

  String get _roleLabel {
    if (_isCreator) return 'Creator';

    if (_isDeveloperSystem) return 'Developer';

    return 'Admin';
  }

  @override
  void initState() {
    super.initState();

    _verifyAccess();
  }

  Future<void> _verifyAccess() async {
    if (mounted) {
      setState(() {
        _loading = true;

        _error = null;
      });
    }

    try {
      String? currentUserRole;

      try {
        final SocialUser currentUser = await _apiService.getCurrentUser();

        currentUserRole = currentUser.role.trim().toLowerCase();
      } catch (_) {
        currentUserRole = null;
      }

      final bool isDeveloper = currentUserRole == 'devsyst';

      final bool authorized =
          isDeveloper || await _apiService.canAccessAdminPanel();

      // Aree concesse dal creator: il pannello mostra solo quelle.
      if (authorized && !isDeveloper) await AdminAccess.load();

      if (!mounted) return;

      setState(() {
        _authorized = authorized;

        _currentUserRole = currentUserRole;

        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _authorized = false;

        _currentUserRole = null;

        _loading = false;

        _error = _friendlyError(error);
      });
    }
  }

  Future<void> _openProtectedPage(Widget page) async {
    try {
      final bool authorized =
          _isDeveloperSystem || await _apiService.canAccessAdminPanel();

      if (!mounted) return;

      if (!authorized) {
        setState(() {
          _authorized = false;
        });

        return;
      }

      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => page));

      if (mounted) await _verifyAccess();
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Non è stato possibile aprire questa sezione. Riprova.';
      });
    }
  }

  Future<void> _openDeveloperArea() async {
    if (!mounted) return;

    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const DeveloperEntryPage()));

    if (mounted) {
      await _verifyAccess();
    }
  }



  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.darkElegance,

        body: Center(
          child: CircularProgressIndicator(color: AppColors.skyBlue),
        ),
      );
    }

    if (!_authorized) {
      return _AdminAccessDeniedPage(error: _error, onRetry: _verifyAccess);
    }

    return Scaffold(
      backgroundColor: AppColors.darkElegance,

      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,

        foregroundColor: AppColors.pureWhite,

        elevation: 0,

        title: Text(
          'Admin Panel · $_roleLabel',

          style: const TextStyle(fontWeight: FontWeight.w600),
        ),

        actions: [
          IconButton(
            tooltip: 'Verifica accesso',

            onPressed: _verifyAccess,

            icon: const Icon(Icons.verified_user_outlined),
          ),
        ],
      ),

      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),

            child: RefreshIndicator(
              onRefresh: _verifyAccess,

              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),

                padding: const EdgeInsets.all(20),

                children: [
                  _buildHeader(),

                  const SizedBox(height: 28),

                  const _AdminSectionTitle(
                    title: 'Da fare',
                    subtitle: 'Tutto ciò che aspetta una decisione: verifiche, domande, recensioni e segnalazioni.',
                  ),
                  const SizedBox(height: 14),
                  _buildTodoGrid(),
                  const SizedBox(height: 30),
                  const _AdminSectionTitle(
                    title: 'Per argomento',
                    subtitle: 'Ogni argomento raccoglie in un punto tutte le sue azioni.',
                  ),
                  const SizedBox(height: 14),
                  _buildTopicsGrid(),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(22),

      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,

        borderRadius: BorderRadius.circular(20),

        border: Border.all(color: AppColors.greenAccent.withValues(alpha: 0.14)),
      ),

      child: Row(
        children: [
          Container(
            width: 60,

            height: 60,

            decoration: BoxDecoration(
              color: AppColors.greenAccent.withValues(alpha: 0.08),

              borderRadius: BorderRadius.circular(17),
            ),

            child: Icon(
              Icons.admin_panel_settings_outlined,

              color: AppColors.greenAccent,

              size: 31,
            ),
          ),

          const SizedBox(width: 15),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  'Amministrazione StudentLab',

                  style: TextStyle(
                    color: AppColors.pureWhite,

                    fontSize: 19,

                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  'Pubblicazione, moderazione, storage, assistenza e gestione della piattaforma.',

                  style: TextStyle(
                    color: AppColors.pureWhite.withValues(alpha: 0.50),

                    fontSize: 11,

                    height: 1.4,
                  ),
                ),

                if (_currentUserRole != null) ...[
                  const SizedBox(height: 9),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,

                      vertical: 5,
                    ),

                    decoration: BoxDecoration(
                      color: AppColors.greenAccent.withValues(alpha: 0.08),

                      borderRadius: BorderRadius.circular(9),

                      border: Border.all(
                        color: AppColors.greenAccent.withValues(alpha: 0.18),
                      ),
                    ),

                    child: Row(
                      mainAxisSize: MainAxisSize.min,

                      children: [
                        Icon(
                          Icons.workspace_premium_outlined,

                          color: AppColors.greenAccent,

                          size: 14,
                        ),

                        SizedBox(width: 6),

                        Text(
                          _roleLabel,

                          style: TextStyle(
                            color: AppColors.greenAccent,

                            fontSize: 10,

                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openHub({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<AdminHubGroup> groups,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminHubPage(
          title: title,
          subtitle: subtitle,
          icon: icon,
          groups: groups,
          onOpen: _openProtectedPage,
        ),
      ),
    );
  }

  Future<int?> Function() _countOf(Future<List<dynamic>> Function() load) => () async => (await load()).length;

  // ---------------------------------------------------------------- voci condivise
  // Le stesse voci compaiono in «Da fare» (con il contatore) e nella sezione
  // del loro argomento: la pagina aperta è sempre la stessa.

  AdminHubEntry get _promotionsEntry => AdminHubEntry(
        icon: Icons.upgrade_rounded,
        title: 'Promozioni a docente',
        description: 'Studenti che chiedono di diventare docenti.',
        builder: (_) => const AdminTeacherPromotionsPage(),
        count: _countOf(() => TeacherPromotionApiService().adminList()),
      );

  AdminHubEntry get _teachersEntry => AdminHubEntry(
        icon: Icons.cast_for_education_outlined,
        title: 'Docenti',
        description: 'Account docente da verificare.',
        builder: (_) => const AdminTeachersPage(),
        count: _countOf(_apiService.getPendingTeachers),
      );

  AdminHubEntry get _assignmentsEntry => AdminHubEntry(
        icon: Icons.assignment_turned_in_outlined,
        title: 'Insegnamenti dei docenti',
        description: 'Materie dichiarate dai docenti da confermare.',
        builder: (_) => const AdminTeacherAssignmentsPage(),
        count: _countOf(_apiService.getPendingTeacherAssignments),
      );

  AdminHubEntry get _studentsEntry => AdminHubEntry(
        icon: Icons.badge_outlined,
        title: 'Studenti',
        description: 'Richieste di verifica dei profili studente.',
        builder: (_) => const AdminStudentVerificationsPage(),
        count: _countOf(_apiService.getPendingStudentVerifications),
      );

  AdminHubEntry get _tutorsEntry => AdminHubEntry(
        icon: Icons.verified_outlined,
        title: 'Tutor UNICT',
        description: 'Studenti che chiedono il badge di tutor verificato.',
        builder: (_) => const AdminInstitutionalTutorsPage(),
        count: _countOf(_apiService.getPendingInstitutionalTutors),
      );

  AdminHubEntry get _gradesEntry => AdminHubEntry(
        icon: Icons.workspace_premium_outlined,
        title: 'Voti',
        description: 'Voti dichiarati dagli studenti.',
        builder: (_) => const AdminGradesPage(),
        count: _countOf(_apiService.getPendingGrades),
      );

  AdminHubEntry get _pathsEntry => AdminHubEntry(
        icon: Icons.account_balance_outlined,
        title: 'Percorsi accademici',
        description: 'Lauree e percorsi (triennale, magistrale) da verificare.',
        builder: (_) => const AdminAcademicPathsPage(),
        count: _countOf(_apiService.getPendingAcademicPaths),
      );

  AdminHubEntry get _coursesEntry => AdminHubEntry(
        icon: Icons.add_link_rounded,
        title: 'Corsi da associare',
        description: 'Corsi dichiarati che non sono nel catalogo, e corsi aggiunti con passi ancora da fare.',
        builder: (_) => const AdminAcademicCatalogPage(),
        count: _countOf(() => _apiService.getAcademicCatalogRequests(admin: true)),
      );

  AdminHubEntry get _questionsEntry => AdminHubEntry(
        icon: Icons.quiz_outlined,
        title: 'Domande proposte e segnalate',
        description: 'Proposte degli studenti e domande segnalate: correggi, approva o rifiuta.',
        builder: (_) => const QuestionModerationPage.admin(),
      );

  AdminHubEntry get _faqEntry => AdminHubEntry(
        icon: Icons.live_help_outlined,
        title: 'Domande della community',
        description: 'Domande, risposte e racconti d’esame da controllare prima della pubblicazione.',
        builder: (_) => const AdminFaqModerationPage(),
      );

  AdminHubEntry get _reviewsEntry => AdminHubEntry(
        icon: Icons.rate_review_outlined,
        title: 'Recensioni',
        description: 'Approva, rifiuta e nascondi le recensioni.',
        builder: (_) => const AdminReviewsPage(),
        count: _countOf(_apiService.getPendingReviews),
      );

  AdminHubEntry get _newsReportsEntry => AdminHubEntry(
        icon: Icons.flag_outlined,
        title: 'News segnalate',
        description: 'Segnalazioni degli utenti sulle news pubbliche.',
        builder: (_) => const AdminPublicNewsReportsPage(),
      );

  List<AdminHubEntry> get _reportEntries => <AdminHubEntry>[
        AdminHubEntry(
          icon: Icons.person_off_outlined,
          title: 'Utenti segnalati',
          description: 'Profili segnalati, motivazioni e stato della moderazione.',
          builder: (_) => const AdminUserReportsPage(),
          count: _countOf(_apiService.getPendingUserReports),
        ),
        AdminHubEntry(
          icon: Icons.groups_2_outlined,
          title: 'Gruppi segnalati',
          description: 'Gruppi segnalati e stato della moderazione.',
          builder: (_) => const AdminGroupReportsPage(),
          count: _countOf(_apiService.getPendingGroupReports),
        ),
        AdminHubEntry(
          icon: Icons.report_problem_outlined,
          title: 'Contenuti dei gruppi',
          description: 'Messaggi e file dei gruppi segnalati.',
          builder: (_) => const AdminGroupContentReportsPage(),
          count: _countOf(_apiService.getPendingGroupContentReports),
        ),
        AdminHubEntry(
          icon: Icons.forum_outlined,
          title: 'Bacheche e messaggi',
          description: 'Avvisi, news di gruppo e messaggi privati segnalati, aperti col consenso del segnalante.',
          builder: (_) => const AdminNewsReportsPage(),
        ),
        _newsReportsEntry,
      ];

  // ---------------------------------------------------------------- Da fare
  Widget _buildTodoGrid() {
    return _AdminGrid(
      children: [
        _AdminModuleCard(
          icon: Icons.inbox_outlined,
          title: 'Da fare',
          description: 'Coda unica: verifiche, promozioni, domande, recensioni e segnalazioni, con il numero in attesa.',
          onTap: () => _openHub(
            title: 'Da fare',
            subtitle: 'Tutto ciò che aspetta una decisione. Il numero indica quante richieste sono in attesa.',
            icon: Icons.inbox_outlined,
            groups: [
              AdminHubGroup(title: 'Verifiche e ruoli', entries: [
                _promotionsEntry,
                _teachersEntry,
                _assignmentsEntry,
                _studentsEntry,
                _tutorsEntry,
                _gradesEntry,
                _pathsEntry,
                _coursesEntry,
              ]),
              AdminHubGroup(title: 'Contenuti da approvare', entries: [
                _questionsEntry,
                _faqEntry,
                _reviewsEntry,
              ]),
              AdminHubGroup(title: 'Segnalazioni', entries: _reportEntries),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- per argomento
  Widget _buildTopicsGrid() {
    return _AdminGrid(
      children: [
        _AdminModuleCard(
          icon: Icons.extension_outlined,
          title: 'Esercizi',
          description: 'Banca domande, proposte e segnalate, assegnazioni di quiz e ripassi, dizionario.',
          onTap: () => _openHub(
            title: 'Esercizi',
            subtitle: 'Tutto ciò che riguarda quiz, ripassi ed esercizi, in un punto solo.',
            icon: Icons.extension_outlined,
            groups: [
              AdminHubGroup(entries: [
                AdminHubEntry(
                  icon: Icons.library_books_outlined,
                  title: 'Banca domande e assegnazioni',
                  description: 'Domande di ogni materia; assegna quiz e piani di ripasso a studenti e gruppi.',
                  builder: (_) => const ExerciseSubjectsPage(adminMode: true),
                ),
                _questionsEntry,
                AdminHubEntry(
                  icon: Icons.menu_book_outlined,
                  title: 'Dizionario',
                  description: 'Termini da moderare, fonti, revisione tra anni e affidamento ai docenti.',
                  builder: (_) => const DictionaryModerationPage(),
                ),
                const AdminHubEntry.comingSoon(
                  icon: Icons.insights_outlined,
                  title: 'Risultati e analisi',
                  description: 'Andamento di quiz e ripassi per materia, corso e anno.',
                ),
                const AdminHubEntry.comingSoon(
                  icon: Icons.timer_outlined,
                  title: 'Simulazione esami',
                  description: 'Tracce, soluzioni e tempi d’esame per materia (oggi dal riquadro in Home).',
                ),
              ]),
            ],
          ),
        ),
        _AdminModuleCard(
          icon: Icons.cloud_outlined,
          title: 'Materiale',
          description: 'Struttura (ateneo → dipartimento → corso → anno → materia), carica, proposte, richieste e spazio.',
          onTap: () => _openProtectedPage(const AdminMaterialStoragePage()),
        ),
        _AdminModuleCard(
          icon: Icons.account_balance_outlined,
          title: 'Istituzione',
          description: 'News, calendario, domande della community, atenei, dipartimenti e corsi.',
          onTap: () => _openHub(
            title: 'Istituzione',
            subtitle: 'Ciò che riguarda l’ateneo e i dipartimenti: comunicazioni, calendario e catalogo dei corsi.',
            icon: Icons.account_balance_outlined,
            groups: [
              AdminHubGroup(title: 'News', entries: [
                AdminHubEntry(
                  icon: Icons.edit_note_rounded,
                  title: 'Pubblica news',
                  description: 'Crea una comunicazione con destinatari accademici.',
                  builder: (_) => const PublicNewsEditorPage.admin(),
                ),
                AdminHubEntry(
                  icon: Icons.fact_check_outlined,
                  title: 'Gestisci news',
                  description: 'Elenco di lavoro (non il feed degli studenti): apri, rimuovi, elimina, blocca autore.',
                  builder: (_) => const AdminNewsManagePage(),
                ),
                _newsReportsEntry,
                AdminHubEntry(
                  icon: Icons.rss_feed_rounded,
                  title: 'Fonti degli avvisi',
                  description: 'Pagine elenco dei siti di ateneo, dipartimenti e corsi da cui arrivano gli avvisi.',
                  builder: (_) => const AdminNoticeSourcesPage(),
                ),
              ]),
              AdminHubGroup(title: 'Calendario e domande', entries: [
                AdminHubEntry(
                  icon: Icons.edit_calendar_outlined,
                  title: 'Calendario accademico',
                  description: 'Lezioni, sessioni, appelli, festività e chiusure; import da PDF, CSV, iCal e web.',
                  builder: (_) => const CalendarHomePage(),
                ),
                _faqEntry,
              ]),
              AdminHubGroup(title: 'Catalogo', entries: [
                _coursesEntry,
                AdminHubEntry(
                  icon: Icons.scale_outlined,
                  title: 'Peso delle materie (CFU)',
                  description: 'I CFU pesano i punti delle Esercitazioni: 6 CFU ×1, 9 CFU ×1,5, 12 CFU ×2.',
                  builder: (_) => const AdminSubjectsCfuPage(),
                ),
                AdminHubEntry(
                  icon: Icons.workspace_premium_outlined,
                  title: 'Medaglie',
                  description: 'Medaglie per argomento: come si ottengono, argomenti, dipendenze e visibilità.',
                  builder: (_) => const AdminMedalsPage(),
                ),
                AdminHubEntry(
                  icon: Icons.alternate_email_rounded,
                  title: 'Domini email degli atenei',
                  description: 'Con un dominio studenti la verifica del profilo passa dall\'email dell\'ateneo.',
                  builder: (_) => const AdminEmailDomainsPage(),
                ),
                const AdminHubEntry.comingSoon(
                  icon: Icons.domain_add_outlined,
                  title: 'Atenei, dipartimenti e corsi',
                  description: 'Aggiungi un dipartimento o un corso: vale per le materie e per le news.',
                ),
              ]),
            ],
          ),
        ),
        _AdminModuleCard(
          icon: Icons.manage_accounts_outlined,
          title: 'Account',
          description: 'Utenti (disattiva, elimina), continuità di accesso, verifiche, promozioni a docente, tutor e recensioni.',
          onTap: () => _openHub(
            title: 'Account',
            subtitle: 'Gestione degli account e delle verifiche dei profili.',
            icon: Icons.manage_accounts_outlined,
            groups: [
              AdminHubGroup(title: 'Utenti', entries: [
                AdminHubEntry(
                  icon: Icons.manage_accounts_outlined,
                  title: 'Utenti',
                  description: 'Visualizza, abilita, disabilita ed elimina gli account.',
                  builder: (_) => const AdminUsersPage(),
                ),
                AdminHubEntry(
                  icon: Icons.block_rounded,
                  title: 'Blocchi tra utenti',
                  description: 'Chi ha bloccato chi, quando e perché; sblocca per conto dell\'utente.',
                  builder: (_) => const AdminUserBlocksPage(),
                  count: _countOf(() => _apiService.getAdminUserBlocks()),
                ),
                AdminHubEntry(
                  icon: Icons.local_fire_department_outlined,
                  title: 'Continuità di accesso',
                  description: 'Giorni di fila in cui ogni utente usa l’app, record e punti.',
                  builder: (_) => const AdminEngagementPage(),
                ),
                const AdminHubEntry.comingSoon(
                  icon: Icons.person_add_alt_1_outlined,
                  title: 'Crea account',
                  description: 'L’utente riceve l’email per scegliere la password: l’admin non la vede mai.',
                ),
                const AdminHubEntry.comingSoon(
                  icon: Icons.mail_outline_rounded,
                  title: 'Email all’utente',
                  description: 'Richieste e chiarimenti da studentlabdmi@gmail.com, con le risposte nella scheda.',
                ),
              ]),
              AdminHubGroup(title: 'Verifiche', entries: [
                _promotionsEntry,
                _teachersEntry,
                _assignmentsEntry,
                _studentsEntry,
                _tutorsEntry,
                _gradesEntry,
                _pathsEntry,
                _coursesEntry,
              ]),
              AdminHubGroup(title: 'Recensioni', entries: [_reviewsEntry]),
            ],
          ),
        ),
        _AdminModuleCard(
          icon: Icons.system_update_outlined,
          title: 'Aggiornamenti dell’app',
          description: 'Versione più recente e minima, avvisi di aggiornamento e link per Android, computer e APK.',
          onTap: () => _openProtectedPage(const AdminAppUpdatesPage()),
        ),
        _AdminModuleCard(
          icon: Icons.landscape_outlined,
          title: 'Sfondo dell\u2019app',
          description: 'Quanto si vede la scena (Etna, università, Liotru, mare) nei temi chiari e scuri.',
          onTap: () => _openProtectedPage(const AdminScenePage()),
        ),
        _AdminModuleCard(
          icon: Icons.admin_panel_settings_outlined,
          title: 'Ruoli e permessi',
          description: 'Cosa può gestire ogni admin.',
          onTap: () => _openProtectedPage(const AdminRolesPage()),
        ),
        _AdminModuleCard(
          icon: Icons.shield_outlined,
          title: 'Sicurezza',
          description: 'Autorizzazioni e controlli di sicurezza della piattaforma.',
          onTap: () => _openProtectedPage(const AdminSecurityPage()),
        ),
        _AdminModuleCard(
          icon: Icons.developer_mode_outlined,
          title: 'Developer & System',
          description: 'Architettura, repository, flussi e strumenti tecnici StudentLab.',
          onTap: _openDeveloperArea,
        ),
      ],
    );
  }

  String _friendlyError(Object error) {
    final String message = error.toString().toLowerCase();

    if (message.contains('401') || message.contains('unauthorized')) {
      return 'La sessione non è più valida. Accedi nuovamente a StudentLab.';
    }

    if (message.contains('403') || message.contains('forbidden')) {
      return 'Questa sessione non dispone dei permessi amministrativi.';
    }

    if (message.contains('network') ||
        message.contains('socket') ||
        message.contains('connection') ||
        message.contains('timeout') ||
        message.contains('host lookup')) {
      return 'Non è stato possibile verificare i permessi. Controlla la connessione e riprova.';
    }

    return 'Non è stato possibile verificare l’accesso amministrativo.';
  }
}

class _AdminGrid extends StatelessWidget {
  final List<Widget> children;

  const _AdminGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth >= 900
            ? 3
            : constraints.maxWidth >= 560
            ? 2
            : 1;

        return GridView.count(
          crossAxisCount: columns,

          shrinkWrap: true,

          physics: const NeverScrollableScrollPhysics(),

          crossAxisSpacing: 12,

          mainAxisSpacing: 12,

          mainAxisExtent: 190,

          // Solo i riquadri delle aree concesse (il creator li vede tutti).
          children: children
              .where((Widget w) => w is! _AdminModuleCard || AdminAccess.showsTitle(w.title))
              .toList(),
        );
      },
    );
  }
}

class _AdminSectionTitle extends StatelessWidget {
  final String title;

  final String subtitle;

  const _AdminSectionTitle({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Text(
          title,

          style: TextStyle(
            color: AppColors.pureWhite,

            fontSize: 18,

            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 4),

        Text(
          subtitle,

          style: TextStyle(
            color: AppColors.pureWhite.withValues(alpha: 0.45),

            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _AdminModuleCard extends StatelessWidget {
  final IconData icon;

  final String title;

  final String description;

  final VoidCallback onTap;


  const _AdminModuleCard({
    required this.icon,

    required this.title,

    required this.description,

    required this.onTap,

  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,

      child: InkWell(
        onTap: onTap,

        borderRadius: BorderRadius.circular(17),

        child: Container(
          padding: const EdgeInsets.all(16),

          decoration: BoxDecoration(
            color: AppColors.eleganceMidnight,

            borderRadius: BorderRadius.circular(17),

            border: Border.all(
              color: AppColors.skyBlue.withValues(alpha: 0.10),
            ),
          ),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Row(
                children: [
                  Container(
                    width: 42,

                    height: 42,

                    decoration: BoxDecoration(
                      color: AppColors.brandNightBlue,

                      borderRadius: BorderRadius.circular(12),
                    ),

                    child: Icon(icon, color: AppColors.skyBlue, size: 22),
                  ),

                  const Spacer(),

                  Icon(
                      Icons.arrow_forward_ios_rounded,

                      color: AppColors.white30,

                      size: 14,
                    ),
                ],
              ),

              const SizedBox(height: 13),

              Text(
                title,

                style: TextStyle(
                  color: AppColors.pureWhite,

                  fontSize: 14,

                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 5),

              Expanded(
                child: Text(
                  description,

                  style: TextStyle(
                    color: AppColors.white54,

                    fontSize: 10,

                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminAccessDeniedPage extends StatelessWidget {
  final String? error;

  final Future<void> Function() onRetry;

  const _AdminAccessDeniedPage({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,

      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,

        foregroundColor: AppColors.pureWhite,

        title: const Text('Admin Panel'),
      ),

      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),

          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),

            child: Container(
              width: double.infinity,

              padding: const EdgeInsets.all(26),

              decoration: BoxDecoration(
                color: AppColors.eleganceMidnight,

                borderRadius: BorderRadius.circular(20),

                border: Border.all(
                  color: AppColors.redAccent.withValues(alpha: 0.16),
                ),
              ),

              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  Icon(
                    Icons.gpp_bad_outlined,

                    color: AppColors.redAccent,

                    size: 44,
                  ),

                  const SizedBox(height: 18),

                  Text(
                    'Accesso non autorizzato',

                    textAlign: TextAlign.center,

                    style: TextStyle(
                      color: AppColors.pureWhite,

                      fontSize: 19,

                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 9),

                  Text(
                    error ??
                        'Il server non ha autorizzato questa sessione ad accedere alle funzioni amministrative.',

                    textAlign: TextAlign.center,

                    style: TextStyle(
                      color: AppColors.white54,

                      fontSize: 11,

                      height: 1.45,
                    ),
                  ),

                  const SizedBox(height: 18),

                  OutlinedButton.icon(
                    onPressed: onRetry,

                    icon: const Icon(Icons.refresh_rounded),

                    label: const Text('Riprova'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
