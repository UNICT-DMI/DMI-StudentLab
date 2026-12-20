import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/api_service.dart';
import '../../services/auth_session.dart';
import '../../services/public_news_api_service.dart';
import '../../theme/nightTheme.dart';
import '../social_models.dart';
import 'models/public_news.dart';
import 'models/dmi_external_notice.dart';
import 'public_news_editor_page.dart';

class InstitutionalNewsPage extends StatefulWidget {
  final bool embedded;

  const InstitutionalNewsPage({
    super.key,
    this.embedded = false,
  });

  @override
  State<InstitutionalNewsPage> createState() => _InstitutionalNewsPageState();
}

class _InstitutionalNewsPageState extends State<InstitutionalNewsPage> {
  final PublicNewsApiService _newsApi = PublicNewsApiService();
  final ApiService _apiService = ApiService();
  final AuthSession _session = AuthSession.instance;
  final TextEditingController _searchController = TextEditingController();

  List<PublicNews> _items = [];
  List<DmiExternalNotice> _officialNotices = [];
  List<String> _availableTeachers = [];
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _total = 0;
  int _offset = 0;
  static const int _limit = 50;

  String? _selectedUniversity;
  String? _selectedDepartment;
  String? _selectedCourse;
  String? _selectedTeacher;
  String? _selectedSubjectName;
  int? _selectedSubjectId;

  // Computer: «Tutti», «Docenti» (avvisi dei docenti) o «Ufficiali» (tutto il resto).
  String _type = _typeAll;
  // Numero di avvisi per corso, calcolato quando è scelto il dipartimento senza corso.
  Map<String, int> _courseCounts = <String, int>{};
  // Ultima visita alla pagina: gli avvisi più recenti hanno il pallino rosso.
  DateTime? _lastVisit;

  SocialUser? get _currentUser => _session.currentUser;
  bool get _isGuest => _session.isGuest || !_session.isAuthenticated;

  bool get _canPublish {
    final SocialUser? user = _currentUser;
    if (user == null || !user.isActive) return false;
    final String role = user.role.trim().toLowerCase();
    return role == 'admin' ||
        role == 'creator' ||
        (user.isTeacher && user.isVerifiedTeacher);
  }

  bool get _isAdminPublisher {
    final String role = _currentUser?.role.trim().toLowerCase() ?? '';
    return role == 'admin' || role == 'creator';
  }

  String _universityKey(String value) {
    final String text = value.trim().toLowerCase();
    return text == 'unict' || text.contains('università di catania') ||
            text.contains('università degli studi di catania')
        ? 'unict' : text;
  }

  String _departmentKey(String value) {
    final String text = value.trim().toLowerCase();
    final String? alias = _departmentAlias[text];
    if (alias != null) return alias;
    if (text == 'dmi' || text.contains('matematica e informatica')) return 'dmi';
    if (text == 'dsbga' || text.contains('scienze biologiche, geologiche')) return 'dsbga';
    return text;
  }

  String _courseKey(String value) {
    final String text = value.trim().toLowerCase();
    if (RegExp(r'\blm[ -]?40\b').hasMatch(text) || text.contains('matematica magistrale')) return 'lm-40';
    if (RegExp(r'\blm[ -]?18\b').hasMatch(text) || text.contains('informatica magistrale')) return 'lm-18';
    if (RegExp(r'\bl[ -]?35\b').hasMatch(text) || text == 'matematica') return 'l-35';
    if (RegExp(r'\bl[ -]?13\b').hasMatch(text) || text == 'scienze biologiche') return 'l-13';
    if (RegExp(r'\bl[ -]?31\b').hasMatch(text) || text == 'informatica' ||
        text == 'scienze e tecnologie informatiche') return 'l-31';
    final RegExpMatch? generic = RegExp(r'\b(lm|l)[ -]?(\d{1,3})\b').firstMatch(text);
    if (generic != null) return '${generic.group(1)}-${generic.group(2)}';
    return text;
  }

  String _courseLabel(String value) {
    final String? fromSources = _sourceCourses[_courseKey(value)];
    if (fromSources != null) return fromSources;
    const Map<String, String> names = {
      'l-31': 'Informatica L-31', 'lm-18': 'Informatica magistrale (LM-18)',
      'l-35': 'Matematica L-35', 'lm-40': 'Matematica magistrale (LM-40)',
      'l-13': 'Scienze Biologiche L-13',
    };
    return names[_courseKey(value)] ?? value.trim();
  }

  String _teacherKey(String value) => value.trim().toLowerCase()
      .replaceFirst(RegExp(r'^(?:(?:prof(?:\.ssa|essoressa|essore|ssa)?|dott(?:\.ssa|oressa|ore|ssa)?)\.?\s+)+'), '')
      .replaceAll(RegExp(r'[^a-zà-ÿ0-9]+'), ' ')
      .trim();

  // Fonti degli avvisi dal server: codice → nome di dipartimenti e corsi.
  Map<String, String> _sourceDepartments = <String, String>{};
  Map<String, String> _sourceCourses = <String, String>{};
  final Map<String, String> _departmentAlias = <String, String>{};

  Future<void> _loadSources() async {
    try {
      final List<Map<String, dynamic>> rows = await _newsApi.getNoticeSources();
      final Map<String, String> departments = <String, String>{};
      final Map<String, String> courses = <String, String>{};
      for (final Map<String, dynamic> row in rows) {
        final String dept = '${row['department'] ?? ''}'.trim();
        final String deptName = '${row['department_name'] ?? ''}'.trim();
        final String course = '${row['course'] ?? ''}'.trim();
        final String courseName = '${row['course_name'] ?? ''}'.trim();
        if (dept.isNotEmpty) {
          _departmentAlias[dept.toLowerCase()] = dept.toLowerCase();
          if (deptName.isNotEmpty) _departmentAlias[deptName.toLowerCase()] = dept.toLowerCase();
          departments[dept.toLowerCase()] = deptName.isEmpty ? dept : deptName;
        }
        if (course.isNotEmpty) {
          courses[course.toLowerCase()] = courseName.isEmpty ? course : courseName;
          _courseDepartment[course.toLowerCase()] = dept.toLowerCase();
        }
      }
      if (!mounted || departments.isEmpty) return;
      setState(() {
        _sourceDepartments = departments;
        _sourceCourses = courses;
      });
    } catch (_) {
      // Senza l'elenco restano i filtri di sempre.
    }
  }

  final Map<String, String> _courseDepartment = <String, String>{};

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    _applyMyPath();
    _loadSources();
    _loadLastVisit();
    _load();
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    setState(_applyMyPath);
    _loadLastVisit();
    _load();
  }

  void _applyMyPath() {
    final SocialUser? user = _currentUser;
    if (user == null) {
      _selectedUniversity = null;
      _selectedDepartment = null;
      _selectedCourse = null;
      _selectedTeacher = null;
      _selectedSubjectName = null;
      _selectedSubjectId = null;
      return;
    }

    _selectedUniversity =
        user.university.trim().isEmpty ? null : user.university.trim();
    _selectedDepartment =
        user.department.trim().isEmpty ? null : user.department.trim();
    _selectedCourse =
        user.course.trim().isEmpty ? null : _courseLabel(user.course);
    _selectedTeacher = null;
    _selectedSubjectName = null;
    _selectedSubjectId = null;
  }

  Future<void> _load() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
      _offset = 0;
    });

    try {
      final Future<List<DmiExternalNotice>> officialFuture = _newsApi.getDmiNotices(
        university: _selectedUniversity, department: _selectedDepartment,
        course: _selectedCourse)
          .catchError((Object _) => <DmiExternalNotice>[]);
      final PublicNewsFeedResult result = await _newsApi.getFeed(
        search: _searchController.text,
        university: _selectedUniversity ?? '',
        department: _selectedDepartment ?? '',
        course: _selectedCourse ?? '',
        teacher: _selectedTeacher,
        subjectId: _selectedSubjectId,
        limit: _limit,
        offset: 0,
      );
      final List<DmiExternalNotice> official = await officialFuture;

      if (!mounted) return;

      List<PublicNews> items = result.items;
      items = items.where(_matchesAcademicScope).toList();
      final String? manualSubject =
          _selectedSubjectId == null ? _selectedSubjectName : null;

      if (manualSubject != null && manualSubject.trim().isNotEmpty) {
        final String wanted = manualSubject.trim().toLowerCase();
        items = items
            .where((PublicNews news) => news.subjectName.trim().toLowerCase() == wanted)
            .toList();
      }

      setState(() {
        _items = items;
        _availableTeachers = _selectedCourse == null
            ? []
            : _selectedTeacher != null
            ? _availableTeachers
            : ({for (final notice in official)
                if ((notice.teacher ?? '').trim().isNotEmpty)
                  _teacherKey(notice.teacher!): notice.teacher!.trim(),
                for (final news in result.items)
                  if (news.author.isVerifiedTeacher && _matchesCourseOnly(news))
                    _teacherKey(news.author.fullName): news.author.fullName,
              }.values.toList()..sort());
        _officialNotices = official.where(_matchesOfficialNotice).toList();
        _total = manualSubject == null ? result.total : items.length;
        _offset = result.items.length;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _friendlyError(error);
      });
    }
  }

  bool _matchesOfficialNotice(DmiExternalNotice notice) {
    if (_selectedTeacher != null && _teacherKey(notice.teacher ?? '') != _teacherKey(_selectedTeacher!)) {
      return false;
    }
    // Dipartimento e corso li decide il server dalla pagina elenco di provenienza.
    final String? noticeCourse = (notice.course ?? '').trim().isEmpty ? null : _courseKey(notice.course!);
    final String? noticeDepartment =
        (notice.department ?? '').trim().isEmpty ? null : _departmentKey(notice.department!);
    if (_selectedCourse != null) {
      if (noticeCourse == null || _courseKey(_selectedCourse!) != noticeCourse) return false;
      if (_selectedDepartment != null &&
          (noticeDepartment == null || _departmentKey(_selectedDepartment!) != noticeDepartment)) {
        return false;
      }
    } else if (_selectedDepartment != null) {
      // Dipartimento: gli avvisi del dipartimento e di tutti i suoi corsi.
      if (noticeDepartment == null || _departmentKey(_selectedDepartment!) != noticeDepartment) return false;
    } else if (noticeCourse != null || noticeDepartment != null) {
      return false;
    }
    final String search = _searchController.text.trim().toLowerCase();
    return search.isEmpty || '${notice.title} ${notice.content} ${notice.teacher ?? ''}'.toLowerCase().contains(search);
  }

  bool _matchesAcademicScope(PublicNews news) {
    if (_selectedTeacher != null && (!news.author.isVerifiedTeacher ||
        _teacherKey(news.author.fullName) != _teacherKey(_selectedTeacher!))) {
      return false;
    }
    if (_selectedCourse != null) {
      return (news.targetType == 'course' || news.targetType == 'subject') &&
          _matchesCourseOnly(news);
    }
    if (_selectedDepartment != null) {
      // Dipartimento: news del dipartimento e di tutti i suoi corsi e materie.
      return const {'department', 'course', 'subject'}.contains(news.targetType) &&
          _departmentKey(news.departmentCode.isNotEmpty ? news.departmentCode : news.department) ==
              _departmentKey(_selectedDepartment!);
    }
    return news.targetType == 'all' || news.targetType == 'university';
  }

  bool _matchesCourseOnly(PublicNews news) => _selectedCourse != null &&
      _courseKey(news.courseCode.isNotEmpty ? news.courseCode : news.course) ==
          _courseKey(_selectedCourse!);

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _items.length >= _total) return;

    setState(() {
      _loadingMore = true;
    });

    try {
      final PublicNewsFeedResult result = await _newsApi.getFeed(
        search: _searchController.text,
        university: _selectedUniversity ?? '',
        department: _selectedDepartment ?? '',
        course: _selectedCourse ?? '',
        teacher: _selectedTeacher,
        subjectId: _selectedSubjectId,
        limit: _limit,
        offset: _offset,
      );

      if (!mounted) return;

      final Map<int, PublicNews> merged = {
        for (final PublicNews item in _items) item.id: item,
      };
      for (final PublicNews item in result.items) {
        merged[item.id] = item;
      }

      final List<PublicNews> values = merged.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      setState(() {
        _items = values.where(_matchesAcademicScope).toList();
        _total = result.total;
        _offset = result.offset + result.items.length;
      });
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) {
        setState(() {
          _loadingMore = false;
        });
      }
    }
  }

  List<String> get _universities {
    final Map<String, String> values = {'unict': 'Università di Catania'};
    final String current = _currentUser?.university.trim() ?? '';
    if (current.isNotEmpty) values.putIfAbsent(_universityKey(current), () => current);
    for (final PublicNews news in _items) {
      if (news.university.trim().isNotEmpty) {
        values.putIfAbsent(_universityKey(news.university), () => news.university.trim());
      }
    }
    return values.values.toList()..sort();
  }

  List<String> get _departments {
    final Map<String, String> values = _sourceDepartments.isNotEmpty
        ? Map<String, String>.of(_sourceDepartments)
        : <String, String>{
            'dmi': 'Dipartimento di Matematica e Informatica',
            'dsbga': 'Dipartimento di Scienze Biologiche, Geologiche e Ambientali',
          };
    final String current = _currentUser?.department.trim() ?? '';
    if (current.isNotEmpty) values.putIfAbsent(_departmentKey(current), () => current);
    for (final PublicNews news in _items) {
      if (_selectedUniversity != null &&
          _universityKey(news.university) != _universityKey(_selectedUniversity!)) {
        continue;
      }
      if (news.department.trim().isNotEmpty) {
        values.putIfAbsent(_departmentKey(news.department), () => news.department.trim());
      }
    }
    return values.values.toList()..sort();
  }

  List<String> get _courses {
    final Map<String, String> values = {};
    if (_sourceCourses.isNotEmpty) {
      _sourceCourses.forEach((String code, String name) {
        if (_selectedDepartment == null ||
            _courseDepartment[code] == _departmentKey(_selectedDepartment!)) {
          values[code] = name;
        }
      });
    } else if (_selectedDepartment == null || _departmentKey(_selectedDepartment!) == 'dmi') {
      values.addAll(const {'l-31': 'Informatica L-31',
        'lm-18': 'Informatica magistrale (LM-18)',
        'l-35': 'Matematica L-35', 'lm-40': 'Matematica magistrale (LM-40)'});
    }
    if (_sourceCourses.isEmpty &&
        (_selectedDepartment == null || _departmentKey(_selectedDepartment!) == 'dsbga')) {
      values['l-13'] = 'Scienze Biologiche L-13';
    }
    final String current = _currentUser?.course.trim() ?? '';
    if (current.isNotEmpty && (_selectedDepartment == null ||
        _departmentKey(_currentUser?.department ?? '') == _departmentKey(_selectedDepartment!))) {
      values.putIfAbsent(_courseKey(current), () => _courseLabel(current));
    }
    for (final PublicNews news in _items) {
      if (_selectedDepartment != null &&
          _departmentKey(news.department) != _departmentKey(_selectedDepartment!)) {
        continue;
      }
      if (news.course.trim().isNotEmpty) {
        values.putIfAbsent(_courseKey(news.course), () => _courseLabel(news.course));
      }
    }
    return values.values.toList()..sort();
  }

  Future<void> _selectStringFilter({
    required String title,
    required List<String> values,
    required String? selected,
    required ValueChanged<String?> onSelected,
  }) async {
    final TextEditingController manualController =
        TextEditingController(text: selected ?? '');
    String query = '';

    final String? result = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.eleganceDeepNavy,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final String normalized = query.trim().toLowerCase();
            final List<String> visible = values
                .where((String value) =>
                    normalized.isEmpty || value.toLowerCase().contains(normalized))
                .toList();

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  16,
                  18,
                  18 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.68,
                  child: Column(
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
                      const SizedBox(height: 12),
                      TextField(
                        style: TextStyle(color: AppColors.pureWhite),
                        decoration: const InputDecoration(
                          hintText: 'Cerca tra i suggerimenti...',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        onChanged: (String value) {
                          setSheetState(() {
                            query = value;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      ListTile(
                        leading: Icon(
                          Icons.filter_alt_off_outlined,
                          color: AppColors.white54,
                        ),
                        title: Text(
                          'Qualsiasi',
                          style: TextStyle(color: AppColors.pureWhite),
                        ),
                        onTap: () => Navigator.pop(sheetContext, ''),
                      ),
                      Expanded(
                        child: ListView(
                          children: [
                            for (final String value in visible)
                              ListTile(
                                leading: Icon(
                                  Icons.auto_awesome_outlined,
                                  color: AppColors.materialSky,
                                ),
                                title: Text(
                                  value,
                                  style: TextStyle(color: AppColors.pureWhite),
                                ),
                                trailing: selected == value
                                    ? Icon(
                                        Icons.check_rounded,
                                        color: AppColors.greenAccent,
                                      )
                                    : null,
                                onTap: () => Navigator.pop(sheetContext, value),
                              ),
                            Divider(color: AppColors.white10),
                            Padding(
                              padding: EdgeInsets.only(top: 8, bottom: 8),
                              child: Text(
                                'Oppure inserisci manualmente',
                                style: TextStyle(
                                  color: AppColors.white54,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            TextField(
                              controller: manualController,
                              style: TextStyle(color: AppColors.pureWhite),
                              decoration: const InputDecoration(
                                labelText: 'Valore manuale',
                                prefixIcon: Icon(Icons.edit_outlined),
                              ),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              onPressed: () {
                                Navigator.pop(
                                  sheetContext,
                                  manualController.text.trim(),
                                );
                              },
                              child: const Text('Usa valore manuale'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    manualController.dispose();
    if (result == null || !mounted) return;
    onSelected(result.trim().isEmpty ? null : result.trim());
    await _load();
  }

  Future<void> _restoreMyPath() async {
    setState(_applyMyPath);
    await _load();
  }

  Future<void> _openPublisher() async {
    if (!_canPublish) return;

    bool? created;
    if (_isAdminPublisher) {
      created = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => const PublicNewsEditorPage.admin(),
        ),
      );
    } else {
      List<Map<String, dynamic>> subjects = [];
      try {
        subjects = await _apiService.getTeacherSubjects();
      } catch (_) {}

      if (!mounted) return;
      created = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => PublicNewsEditorPage.teacher(subjects: subjects),
        ),
      );
    }

    if (created == true && mounted) {
      await _load();
    }
  }

  // ===== Ultima visita: pallino rosso sugli avvisi nuovi (data salvata sul dispositivo) =====

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  String get _visitKey => 'avvisi_ultima_visita_${_currentUser?.id ?? 'ospite'}';

  Future<void> _loadLastVisit() async {
    try {
      final String key = _visitKey;
      final DateTime? previous = DateTime.tryParse(await _storage.read(key: key) ?? '');
      await _storage.write(key: key, value: DateTime.now().toIso8601String());
      if (mounted) setState(() => _lastVisit = previous);
    } catch (_) {
      // Senza memoria del dispositivo non si mostrano i pallini.
    }
  }

  bool _isNew(_Entry entry) {
    final DateTime? last = _lastVisit;
    if (last == null) return false;
    final DmiExternalNotice? official = entry.official;
    if (official != null) {
      // Gli avvisi ufficiali hanno solo il giorno: nuovi se pubblicati dopo il giorno dell'ultima visita.
      return official.publishedOn.isAfter(DateTime(last.year, last.month, last.day));
    }
    return entry.news!.createdAt.isAfter(last);
  }

  // ===== Elenco unico: avvisi ufficiali e avvisi StudentLab insieme, per data =====

  List<_Entry> get _entries {
    final List<_Entry> values = <_Entry>[
      for (final DmiExternalNotice notice in _officialNotices) _Entry.official(notice),
      for (final PublicNews news in _items) _Entry.news(news),
    ];
    values.sort((_Entry a, _Entry b) => b.date.compareTo(a.date));
    return values;
  }

  /// Sul computer: «Docenti» = avvisi dei docenti, «Ufficiali» = tutto il resto.
  List<_Entry> _visibleEntries(bool wide) {
    final List<_Entry> all = _entries;
    if (!wide || _type == _typeAll) return all;
    return all.where((_Entry e) => _type == _typeTeachers ? e.isTeacher : !e.isTeacher).toList();
  }

  String _codeFor(_Entry entry) {
    final DmiExternalNotice? official = entry.official;
    final String course = official != null
        ? (official.course ?? '')
        : (entry.news!.courseCode.isNotEmpty ? entry.news!.courseCode : entry.news!.course);
    if (course.trim().isNotEmpty) return _courseKey(course).toUpperCase();
    final String department = official != null
        ? (official.department ?? '')
        : (entry.news!.departmentCode.isNotEmpty ? entry.news!.departmentCode : entry.news!.department);
    if (department.trim().isNotEmpty) return _shortDepartment(department);
    return '';
  }

  String _shortDepartment(String value) {
    final String key = _departmentKey(value);
    return key.length <= 8 ? key.toUpperCase() : value.trim();
  }

  String _timeLabel(_Entry entry) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime date = entry.date;
    final DateTime day = DateTime(date.year, date.month, date.day);
    final int days = today.difference(day).inDays;
    if (days <= 0) {
      return entry.official != null
          ? 'oggi'
          : '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    if (days == 1) return 'ieri';
    if (days < 7) return const <String>['lun', 'mar', 'mer', 'gio', 'ven', 'sab', 'dom'][date.weekday - 1];
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}'
        '${date.year == now.year ? '' : '/${date.year}'}';
  }

  // ===== Filtri =====

  void _clearFrom(int level) {
    setState(() {
      if (level <= 0) _selectedUniversity = null;
      if (level <= 1) {
        _selectedDepartment = null;
        _courseCounts = <String, int>{};
      }
      if (level <= 2) _selectedCourse = null;
      _selectedTeacher = null;
      _selectedSubjectName = null;
      _selectedSubjectId = null;
    });
    _load();
  }

  Future<void> _pickUniversity() => _selectStringFilter(
        title: 'Seleziona ateneo',
        values: _universities,
        selected: _selectedUniversity,
        onSelected: (String? value) => setState(() {
          _selectedUniversity = value;
          _selectedDepartment = null;
          _selectedCourse = null;
          _selectedTeacher = null;
          _selectedSubjectName = null;
          _selectedSubjectId = null;
        }),
      );

  Future<void> _pickDepartment() => _selectStringFilter(
        title: 'Seleziona dipartimento',
        values: _departments,
        selected: _selectedDepartment,
        onSelected: (String? value) => setState(() {
          _selectedDepartment = value;
          _courseCounts = <String, int>{};
          _selectedCourse = null;
          _selectedTeacher = null;
          _selectedSubjectName = null;
          _selectedSubjectId = null;
        }),
      );

  Future<void> _pickCourse() => _selectStringFilter(
        title: 'Seleziona corso',
        values: _courses,
        selected: _selectedCourse,
        onSelected: (String? value) => setState(() {
          _selectedCourse = value;
          _selectedTeacher = null;
          _selectedSubjectName = null;
          _selectedSubjectId = null;
        }),
      );

  Future<void> _pickTeacher() => _selectStringFilter(
        title: 'Seleziona docente',
        values: _availableTeachers,
        selected: _selectedTeacher,
        onSelected: (String? value) => setState(() => _selectedTeacher = value),
      );

  Future<void> _selectCourseDirect(String? course) async {
    setState(() {
      _selectedCourse = course;
      _selectedTeacher = null;
      _selectedSubjectName = null;
      _selectedSubjectId = null;
    });
    await _load();
  }

  Future<void> _selectTeacherDirect(String? teacher) async {
    setState(() => _selectedTeacher = teacher);
    await _load();
  }

  // ===== Pagina =====

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: AppColors.brandNightBlue,
              foregroundColor: AppColors.pureWhite,
              title: const Text('Avvisi'),
            ),
      floatingActionButton: _canPublish
          ? FloatingActionButton.extended(
              onPressed: _openPublisher,
              backgroundColor:
                  _isAdminPublisher ? AppColors.socialBlue : AppColors.teacherIndigo,
              foregroundColor: AppColors.pureWhite,
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Pubblica'),
            )
          : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide = constraints.maxWidth >= 900;
            final Widget list = RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(wide ? 24 : 18, 18, wide ? 24 : 18, 90),
                children: [
                  Text(
                    'Avvisi StudentLab',
                    style: TextStyle(
                      color: AppColors.pureWhite,
                      fontSize: wide ? 24 : 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Avvisi ufficiali dell’ateneo e dei docenti, e comunicazioni di StudentLab.',
                    style: TextStyle(color: AppColors.white54, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  if (!wide) ...[
                    _buildSearchBar(),
                    const SizedBox(height: 10),
                    _buildPathChips(),
                    const SizedBox(height: 6),
                  ] else
                    _buildCountLine(),
                  ..._buildContent(wide),
                ],
              ),
            );
            if (!wide) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: list,
                ),
              );
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 300, child: _buildSidebar()),
                    VerticalDivider(width: 1, color: AppColors.white10),
                    Expanded(child: list),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return TextField(
      controller: _searchController,
      onSubmitted: (_) => _load(),
      style: TextStyle(color: AppColors.pureWhite),
      decoration: InputDecoration(
        hintText: 'Cerca titolo, docente, materia…',
        hintStyle: TextStyle(color: AppColors.pureWhite.withValues(alpha: 0.35)),
        prefixIcon: Icon(Icons.search_rounded, color: AppColors.skyBlue),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Cancella ricerca',
                onPressed: () {
                  _searchController.clear();
                  _load();
                },
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: AppColors.eleganceMidnight,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  /// «Il mio percorso» e il percorso a briciole Ateneo › Dipartimento › Corso (✕ toglie quel livello).
  Widget _buildPathChips() {
    final Widget separator = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.white38),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_currentUser != null) ...[
          _Crumb(
            icon: Icons.star_rounded,
            label: 'Il mio percorso',
            gold: true,
            onTap: _restoreMyPath,
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 6,
          children: [
            _Crumb(
              icon: Icons.account_balance_outlined,
              label: _selectedUniversity ?? 'Ateneo',
              active: _selectedUniversity != null,
              onTap: _pickUniversity,
              onClear: _selectedUniversity == null ? null : () => _clearFrom(0),
            ),
            separator,
            _Crumb(
              label: _selectedDepartment == null
                  ? 'Dipartimento'
                  : _shortDepartment(_selectedDepartment!),
              active: _selectedDepartment != null,
              onTap: _pickDepartment,
              onClear: _selectedDepartment == null ? null : () => _clearFrom(1),
            ),
            separator,
            _Crumb(
              label: _selectedCourse ?? 'Tutti i corsi',
              active: _selectedCourse != null,
              onTap: _pickCourse,
              onClear: _selectedCourse == null ? null : () => _clearFrom(2),
            ),
            if (_selectedCourse != null && _availableTeachers.isNotEmpty) ...[
              const SizedBox(width: 8),
              _Crumb(
                icon: Icons.person_search_outlined,
                label: _selectedTeacher ?? 'Docente',
                active: _selectedTeacher != null,
                onTap: _pickTeacher,
                onClear: _selectedTeacher == null ? null : () => _selectTeacherDirect(null),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// Computer: colonna dei filtri con il numero di avvisi per voce.
  Widget _buildSidebar() {
    final List<_Entry> all = _entries;
    final int teachers = all.where((_Entry e) => e.isTeacher).length;
    final Map<String, int> perCourse = <String, int>{};
    for (final _Entry entry in all) {
      final String code = _codeFor(entry);
      if (code.isNotEmpty) perCourse[code] = (perCourse[code] ?? 0) + 1;
    }
    if (_selectedDepartment != null && _selectedCourse == null) {
      _courseCounts = perCourse;
    }

    return Container(
      color: AppColors.eleganceSoftNight,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
        children: [
          _buildSearchBar(),
          const SizedBox(height: 12),
          _buildPathChips(),
          if (_selectedDepartment != null) ...[
            const _SideHeading('CORSI'),
            _SideOption(
              label: 'Tutti i corsi',
              count: _selectedCourse == null ? all.length : null,
              selected: _selectedCourse == null,
              onTap: () => _selectCourseDirect(null),
            ),
            for (final String course in _courses)
              _SideOption(
                label: course,
                count: _courseCounts[_courseKey(course).toUpperCase()],
                selected: _selectedCourse != null && _courseKey(_selectedCourse!) == _courseKey(course),
                onTap: () => _selectCourseDirect(course),
              ),
          ],
          const _SideHeading('TIPO'),
          _SideOption(
            label: 'Tutti',
            count: all.length,
            selected: _type == _typeAll,
            onTap: () => setState(() => _type = _typeAll),
          ),
          _SideOption(
            label: 'Docenti',
            count: teachers,
            selected: _type == _typeTeachers,
            onTap: () => setState(() => _type = _typeTeachers),
          ),
          _SideOption(
            label: 'Ufficiali',
            count: all.length - teachers,
            selected: _type == _typeOfficial,
            onTap: () => setState(() => _type = _typeOfficial),
          ),
          const _SideHeading('DOCENTE'),
          if (_selectedCourse == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text('Scegli prima un corso',
                  style: TextStyle(color: AppColors.white38, fontSize: 12.5)),
            )
          else if (_availableTeachers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text('Nessun docente con avvisi',
                  style: TextStyle(color: AppColors.white38, fontSize: 12.5)),
            )
          else ...[
            _SideOption(
              label: 'Tutti i docenti',
              selected: _selectedTeacher == null,
              onTap: () => _selectTeacherDirect(null),
            ),
            for (final String teacher in _availableTeachers)
              _SideOption(
                label: teacher,
                selected: _selectedTeacher != null && _teacherKey(_selectedTeacher!) == _teacherKey(teacher),
                onTap: () => _selectTeacherDirect(teacher),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCountLine() {
    if (_loading || _error != null) return const SizedBox(height: 4);
    final List<_Entry> entries = _visibleEntries(true);
    final int fresh = entries.where(_isNew).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        '${entries.length} ${entries.length == 1 ? 'avviso' : 'avvisi'}'
        '${fresh > 0 ? ' · $fresh ${fresh == 1 ? 'nuovo' : 'nuovi'}' : ''}',
        style: TextStyle(color: AppColors.white54, fontSize: 12.5),
      ),
    );
  }

  List<Widget> _buildContent(bool wide) {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 70),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (_error != null) {
      return [
        _StateCard(
          icon: Icons.error_outline_rounded,
          title: 'Impossibile caricare gli avvisi',
          message: _error!,
          actionLabel: 'Riprova',
          onAction: _load,
        ),
      ];
    }

    final List<_Entry> entries = _visibleEntries(wide);
    if (entries.isEmpty) return [const SizedBox(height: 8), _buildEmpty(wide)];

    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final List<_Entry> pinned = entries.where((_Entry e) => e.pinned).toList()
      ..sort((_Entry a, _Entry b) => b.pinnedAt!.compareTo(a.pinnedAt!));
    final List<_Entry> rest = entries.where((_Entry e) => !e.pinned).toList();
    final Map<String, List<_Entry>> groups = <String, List<_Entry>>{
      'OGGI': <_Entry>[],
      'QUESTA SETTIMANA': <_Entry>[],
      'PRIMA': <_Entry>[],
    };
    for (final _Entry entry in rest) {
      final DateTime day = DateTime(entry.date.year, entry.date.month, entry.date.day);
      final int days = today.difference(day).inDays;
      groups[days <= 0 ? 'OGGI' : days < 7 ? 'QUESTA SETTIMANA' : 'PRIMA']!.add(entry);
    }

    return [
      if (pinned.isNotEmpty) ...[
        const SizedBox(height: 10),
        _grid(pinned, wide),
      ],
      for (final MapEntry<String, List<_Entry>> group in groups.entries)
        if (group.value.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(
              group.key,
              style: TextStyle(
                color: AppColors.white54,
                fontSize: 11.5,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _grid(group.value, wide),
        ],
      if (_items.length < _total) ...[
        const SizedBox(height: 6),
        Center(
          child: OutlinedButton(
            onPressed: _loadingMore ? null : _loadMore,
            child: Text(_loadingMore ? 'Caricamento…' : 'Carica altri avvisi'),
          ),
        ),
      ],
    ];
  }

  /// Telefono: una colonna. Computer: due colonne.
  Widget _grid(List<_Entry> entries, bool wide) {
    if (!wide) {
      return Column(
        children: [
          for (final _Entry entry in entries)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: _tile(entry)),
        ],
      );
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final _Entry entry in entries) SizedBox(width: width, child: _tile(entry)),
          ],
        );
      },
    );
  }

  Widget _tile(_Entry entry) {
    final PublicNews? news = entry.news;
    final DmiExternalNotice? official = entry.official;
    final bool canPin = !_isGuest && _isAdminPublisher;
    final List<PopupMenuEntry<String>> menu = <PopupMenuEntry<String>>[
      if (canPin)
        PopupMenuItem<String>(
          value: 'pin',
          child: Text(entry.pinned ? 'Togli da «In evidenza»' : 'Metti in evidenza'),
        ),
      if (!_isGuest && news != null) ...[
        if (news.canReport) const PopupMenuItem<String>(value: 'report', child: Text('Segnala')),
        if (news.canBlockAuthor)
          const PopupMenuItem<String>(value: 'block', child: Text('Blocca autore')),
        if (news.canModerate)
          const PopupMenuItem<String>(value: 'moderate', child: Text('Rimuovi come moderatore')),
        if (news.canDelete)
          PopupMenuItem<String>(
            value: 'delete',
            child: Text('Elimina', style: TextStyle(color: AppColors.redAccent)),
          ),
      ],
    ];

    return _NoticeTile(
      kind: entry.kind,
      code: _codeFor(entry),
      pinned: entry.pinned,
      isNew: _isNew(entry),
      time: _timeLabel(entry),
      title: official?.title ?? news!.title,
      content: official?.content ?? news!.content,
      meta: official != null
          ? ((official.teacher ?? '').trim().isNotEmpty
              ? official.teacher!.trim()
              : 'Fonte: ${Uri.tryParse(official.originalUrl)?.host ?? official.sourceLabel}')
          : '${news!.author.fullName} · ${news.author.roleLabel}',
      menu: menu,
      onMenu: (String value) {
        if (value == 'pin') _togglePin(entry);
        if (news == null) return;
        if (value == 'report') _report(news);
        if (value == 'block') _block(news);
        if (value == 'moderate') _moderate(news);
        if (value == 'delete') _delete(news);
      },
      onOpen: () {
        if (official != null) {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => _DmiNoticeDetailPage(notice: official),
          ));
        } else {
          _openDetail(news!);
        }
      },
    );
  }

  /// Nessun avviso: invece di una pagina vuota propone il livello sopra.
  Widget _buildEmpty(bool wide) {
    if (wide && _type != _typeAll && _entries.isNotEmpty) {
      return _StateCard(
        icon: Icons.filter_alt_off_outlined,
        title: 'Nessun avviso di questo tipo',
        message: 'Con questi filtri ci sono solo avvisi di un altro tipo.',
        actionLabel: 'Mostra tutti',
        onAction: () => setState(() => _type = _typeAll),
      );
    }
    String? label;
    VoidCallback? action;
    if (_selectedTeacher != null) {
      label = 'Vedi tutti i docenti del corso';
      action = () => _selectTeacherDirect(null);
    } else if (_selectedCourse != null) {
      label = _selectedDepartment != null
          ? 'Vedi tutti i corsi di ${_shortDepartment(_selectedDepartment!)}'
          : 'Togli il filtro del corso';
      action = () => _clearFrom(2);
    } else if (_selectedDepartment != null) {
      label = 'Vedi gli avvisi dell’ateneo';
      action = () => _clearFrom(1);
    }
    return _StateCard(
      icon: Icons.newspaper_outlined,
      title: 'Nessun avviso',
      message: _searchController.text.trim().isNotEmpty
          ? 'Nessun avviso contiene «${_searchController.text.trim()}».'
          : 'Non ci sono avvisi per questa scelta.',
      actionLabel: label,
      onAction: action,
    );
  }

  Future<void> _togglePin(_Entry entry) async {
    final bool pinned = !entry.pinned;
    try {
      await _newsApi.setPinned(
        id: entry.official?.id ?? entry.news!.id,
        official: entry.official != null,
        pinned: pinned,
      );
      await _load();
      _showMessage(pinned ? 'Avviso messo in evidenza.' : 'Avviso tolto da «In evidenza».');
    } catch (error) {
      _showMessage(_friendlyError(error));
    }
  }

  Future<void> _openDetail(PublicNews news) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublicNewsDetailPage(news: news, isGuest: _isGuest),
      ),
    );
  }

  Future<void> _delete(PublicNews news) async {
    final bool confirmed = await _confirm(
      title: 'Elimina avviso',
      message: 'Vuoi eliminare questo avviso?',
      action: 'Elimina',
    );
    if (!confirmed) return;

    try {
      await _newsApi.delete(news.id);
      await _load();
      _showMessage('Avviso eliminato.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    }
  }

  Future<void> _moderate(PublicNews news) async {
    final TextEditingController controller = TextEditingController();
    final String? reason = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.eleganceDeepNavy,
        title: Text(
          'Rimuovi avviso',
          style: TextStyle(color: AppColors.pureWhite),
        ),
        content: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          style: TextStyle(color: AppColors.pureWhite),
          decoration: const InputDecoration(labelText: 'Motivo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () {
              final String value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(dialogContext, value);
            },
            child: Text(
              'Rimuovi',
              style: TextStyle(color: AppColors.redAccent),
            ),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null) return;

    try {
      await _newsApi.moderate(newsId: news.id, reason: reason);
      await _load();
      _showMessage('Avviso rimosso.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    }
  }

  Future<void> _report(PublicNews news) async {
    final _ReportDraft? draft = await showModalBottomSheet<_ReportDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.eleganceDeepNavy,
      builder: (_) => const _PublicNewsReportSheet(),
    );
    if (draft == null) return;

    try {
      await _newsApi.report(
        newsId: news.id,
        reason: draft.reason,
        description: draft.description,
      );
      _showMessage('Segnalazione inviata.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    }
  }

  Future<void> _block(PublicNews news) async {
    final bool confirmed = await _confirm(
      title: 'Blocca utente',
      message:
          'Non vedrai più gli avvisi pubblicati da ${news.author.fullName}. Vuoi continuare?',
      action: 'Blocca',
    );
    if (!confirmed) return;

    try {
      await _newsApi.blockAuthor(news.authorUserId);
      await _load();
      _showMessage('Utente bloccato.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async {
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.eleganceDeepNavy,
        title: Text(title, style: TextStyle(color: AppColors.pureWhite)),
        content: Text(message, style: TextStyle(color: AppColors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action, style: TextStyle(color: AppColors.redAccent)),
          ),
        ],
      ),
    );
    return result == true;
  }

  String _friendlyError(Object error) {
    final String value = error.toString().toLowerCase();
    if (value.contains('401')) return 'La sessione non è più valida. Accedi nuovamente.';
    if (value.contains('403')) return 'Non hai i permessi necessari per questa operazione.';
    if (value.contains('404')) return 'L’avviso non è più disponibile.';
    if (value.contains('409')) return 'Questa operazione è già stata registrata.';
    if (value.contains('socket') ||
        value.contains('network') ||
        value.contains('connection') ||
        value.contains('timeout')) {
      return 'Non è stato possibile connettersi a StudentLab. Controlla la connessione e riprova.';
    }
    return 'Non è stato possibile completare l’operazione. Riprova.';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

String _dmiDate(DateTime date) => '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

class _DmiNoticeDetailPage extends StatelessWidget {
  final DmiExternalNotice notice;

  const _DmiNoticeDetailPage({required this.notice});

  List<Widget> _formattedContent() {
    // La fonte fornisce talvolta testo senza ritorni a capo. Separiamo i
    // canali e le coppie matricola/esito conservando integralmente i valori.
    final String content = notice.content.replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    final RegExp channel = RegExp(r'\bCanale\s+[A-Z]{1,3}(?:\s*[-/]\s*[A-Z]{1,3})?\b', caseSensitive: false);
    final RegExp tableHeading = RegExp(r'\bMatricola\s+(?:Lab(?:oratorio)?|Esito|Voto|Risultato)\b', caseSensitive: false);
    final RegExp tableRow = RegExp(
      r'\b(\d{7,10})\s+(Non\s+ammess[oaie]|Ammess[oaie]|Non\s+idone[oaie]|Idone[oaie]|Assente|Ritirat[oaie]|Superato|Non\s+superato|\d{1,2}(?:[.,]\d{1,2})?(?:/30)?)\b',
      caseSensitive: false,
    );
    final matches = channel.allMatches(content).toList();
    final parts = <Widget>[];
    void addParagraph(String value) {
      final String formatted = value.trim().replaceAllMapped(
        RegExp(r'(\b\d{7,10}\s*[:–-]\s*[^\s,;]+)(?=\s+\d{7,10}\b)'),
        (match) => '${match.group(1)}\n',
      );
      if (formatted.isEmpty) return;
      parts.add(Padding(padding: const EdgeInsets.only(bottom: 14),
        child: SelectableText(formatted, style: TextStyle(color: AppColors.pureWhite, height: 1.65))));
    }
    void addBody(String value) {
      int cursor = 0;
      int searchFrom = 0;
      while (searchFrom < value.length) {
        final heading = tableHeading.allMatches(value, searchFrom).firstOrNull;
        if (heading == null) break;
        final rows = <RegExpMatch>[];
        int after = heading.end;
        while (true) {
          final match = tableRow.allMatches(value, after).firstOrNull;
          if (match == null || value.substring(after, match.start).trim().isNotEmpty) break;
          rows.add(match);
          after = match.end;
        }
        if (rows.isEmpty) {
          searchFrom = heading.end;
          continue;
        }
        addParagraph(value.substring(cursor, heading.start));
        parts.add(Padding(padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Text(heading.group(0)!, style: TextStyle(color: AppColors.materialSky,
            fontSize: 14, fontWeight: FontWeight.w700))));
        parts.add(Padding(padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final row in rows)
              Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
                SizedBox(width: 112, child: SelectableText(row.group(1)!,
                  style: TextStyle(color: AppColors.pureWhite))),
                Expanded(child: SelectableText(row.group(2)!,
                  style: TextStyle(color: AppColors.pureWhite))),
              ])),
          ])));
        cursor = after;
        searchFrom = after;
      }
      addParagraph(value.substring(cursor));
    }
    if (matches.isEmpty) {
      addBody(content);
    } else {
      addBody(content.substring(0, matches.first.start));
      for (int i = 0; i < matches.length; i++) {
        parts.add(Padding(padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: Text(matches[i].group(0)!, style: TextStyle(color: AppColors.materialSky,
            fontSize: 14, fontWeight: FontWeight.w700))));
        addBody(content.substring(matches[i].end,
          i + 1 < matches.length ? matches[i + 1].start : content.length));
      }
    }
    return parts;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(backgroundColor: AppColors.brandNightBlue, foregroundColor: AppColors.pureWhite,
        title: const Text('Avviso')),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(notice.title, style: TextStyle(color: AppColors.pureWhite, fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text(notice.sourceLabel, style: TextStyle(color: AppColors.materialSky)),
          if (notice.teacher != null && notice.teacher!.trim().isNotEmpty)
            Text(notice.teacher!, style: TextStyle(color: AppColors.white70)),
          Text(_dmiDate(notice.publishedOn), style: TextStyle(color: AppColors.white54)),
          const SizedBox(height: 22),
          ..._formattedContent(),
          const SizedBox(height: 28),
          Divider(color: AppColors.white38),
          Text('Fonte: ${notice.sourceLabel}', style: TextStyle(color: AppColors.white70)),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(
            onPressed: () async {
              final Uri? url = Uri.tryParse(notice.originalUrl);
              if (url == null || url.scheme != 'https' ||
                  url.host.isEmpty) return;
              if (!await launchUrl(url, mode: LaunchMode.externalApplication) && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossibile aprire l’avviso originale.')));
              }
            },
            icon: const Icon(Icons.open_in_new), label: const Text('Apri avviso originale'),
          )),
        ]),
      ))),
    );
  }
}

class PublicNewsDetailPage extends StatelessWidget {
  final PublicNews news;
  final bool isGuest;

  const PublicNewsDetailPage({
    super.key,
    required this.news,
    required this.isGuest,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkElegance,
      appBar: AppBar(
        backgroundColor: AppColors.brandNightBlue,
        foregroundColor: AppColors.pureWhite,
        title: const Text('Avviso'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _PublicNewsCard(
                  news: news,
                  isGuest: isGuest,
                  expanded: true,
                ),
],
            ),
          ),
        ),
      ),
    );
  }
}

class _PublicNewsCard extends StatelessWidget {
  final PublicNews news;
  final bool isGuest;
  final bool expanded;

  const _PublicNewsCard({
    required this.news,
    required this.isGuest,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.skyBlue.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.brandNightBlue,
                child: Text(
                  _initials(news.author.fullName),
                  style: TextStyle(
                    color: AppColors.skyBlue,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      news.author.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.pureWhite,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      news.author.roleLabel,
                      style: TextStyle(
                        color: AppColors.materialSky,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _formatDate(news.createdAt),
                      style: TextStyle(color: AppColors.white38, fontSize: 9),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            news.academicContext,
            maxLines: expanded ? null : 2,
            overflow: expanded ? null : TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.materialSky,
              fontSize: 10,
              fontWeight: FontWeight.w500,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            news.title,
            maxLines: expanded ? null : 2,
            overflow: expanded ? null : TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.pureWhite,
              fontSize: 15,
              fontWeight: FontWeight.bold,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            news.content,
            maxLines: expanded ? null : 6,
            overflow: expanded ? null : TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.pureWhite.withValues(alpha: 0.78),
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  String _initials(String name) {
    final List<String> parts =
        name.trim().split(RegExp(r'\s+')).where((value) => value.isNotEmpty).toList();
    if (parts.isEmpty) return 'S';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String _formatDate(DateTime value) {
    final DateTime date = value.toLocal();
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year} · '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }
}

class _StateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _StateCard({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.eleganceMidnight,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.white30, size: 40),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.pureWhite,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.white54, fontSize: 10),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class _PublicNewsReportSheet extends StatefulWidget {
  const _PublicNewsReportSheet();

  @override
  State<_PublicNewsReportSheet> createState() => _PublicNewsReportSheetState();
}

class _PublicNewsReportSheetState extends State<_PublicNewsReportSheet> {
  final TextEditingController _controller = TextEditingController();
  String _reason = 'spam';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Segnala avviso',
                style: TextStyle(
                  color: AppColors.pureWhite,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _reason,
                dropdownColor: AppColors.eleganceDeepNavy,
                items: const [
                  DropdownMenuItem(value: 'spam', child: Text('Spam')),
                  DropdownMenuItem(
                    value: 'harassment',
                    child: Text('Molestie o comportamento offensivo'),
                  ),
                  DropdownMenuItem(
                    value: 'hate',
                    child: Text('Contenuto discriminatorio'),
                  ),
                  DropdownMenuItem(
                    value: 'privacy',
                    child: Text('Violazione della privacy'),
                  ),
                  DropdownMenuItem(
                    value: 'illegal_content',
                    child: Text('Contenuto illecito'),
                  ),
                  DropdownMenuItem(value: 'other', child: Text('Altro')),
                ],
                onChanged: (String? value) {
                  if (value != null) setState(() => _reason = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                minLines: 3,
                maxLines: 6,
                maxLength: 1000,
                style: TextStyle(color: AppColors.pureWhite),
                decoration: const InputDecoration(labelText: 'Dettagli facoltativi'),
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(
                    context,
                    _ReportDraft(
                      reason: _reason,
                      description: _controller.text.trim(),
                    ),
                  );
                },
                child: const Text('Invia segnalazione'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportDraft {
  final String reason;
  final String description;

  const _ReportDraft({
    required this.reason,
    required this.description,
  });
}

// ===== Avvisi: elenco unico, schede e filtri =====

const String _typeAll = 'tutti';
const String _typeTeachers = 'docenti';
const String _typeOfficial = 'ufficiali';

enum _Kind { official, teacher, studentlab }

/// Un avviso dell'elenco: ufficiale (preso dai siti dell'ateneo) oppure pubblicato su StudentLab.
class _Entry {
  final DmiExternalNotice? official;
  final PublicNews? news;

  const _Entry.official(DmiExternalNotice this.official) : news = null;
  const _Entry.news(PublicNews this.news) : official = null;

  DateTime get date => official?.publishedOn ?? news!.createdAt;
  bool get pinned => official?.isPinned ?? news!.isPinned;
  DateTime? get pinnedAt => official?.pinnedAt ?? news!.pinnedAt;
  bool get isTeacher => official != null ? official!.isTeacher : news!.author.isVerifiedTeacher;

  _Kind get kind {
    if (isTeacher) return _Kind.teacher;
    return official != null ? _Kind.official : _Kind.studentlab;
  }
}

class _NoticeTile extends StatelessWidget {
  final _Kind kind;
  final String code;
  final bool pinned;
  final bool isNew;
  final String time;
  final String title;
  final String content;
  final String meta;
  final List<PopupMenuEntry<String>> menu;
  final ValueChanged<String> onMenu;
  final VoidCallback onOpen;

  const _NoticeTile({
    required this.kind,
    required this.code,
    required this.pinned,
    required this.isNew,
    required this.time,
    required this.title,
    required this.content,
    required this.meta,
    required this.menu,
    required this.onMenu,
    required this.onOpen,
  });

  Color get _accent {
    if (pinned) return AppColors.amber;
    switch (kind) {
      case _Kind.official:
        return AppColors.blueAccent;
      case _Kind.teacher:
        return AppColors.teacherIndigo;
      case _Kind.studentlab:
        return AppColors.green;
    }
  }

  String get _kindLabel {
    switch (kind) {
      case _Kind.official:
        return 'Ufficiale';
      case _Kind.teacher:
        return 'Docente';
      case _Kind.studentlab:
        return 'StudentLab';
    }
  }

  Color get _kindColor {
    switch (kind) {
      case _Kind.official:
        return AppColors.blueAccent;
      case _Kind.teacher:
        return AppColors.teacherIndigo;
      case _Kind.studentlab:
        return AppColors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.eleganceMidnight,
          border: Border(left: BorderSide(color: _accent, width: 4)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(13, 11, 6, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (pinned) _Tag(label: '📌 In evidenza', color: AppColors.amber),
                            _Tag(label: _kindLabel, color: _kindColor),
                            if (code.isNotEmpty) _Tag(label: code, color: AppColors.white54),
                          ],
                        ),
                      ),
                      if (isNew)
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(left: 8, right: 4),
                          decoration: BoxDecoration(color: AppColors.redAccent, shape: BoxShape.circle),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(left: 8, right: 4),
                          child: Text(time, style: TextStyle(color: AppColors.white38, fontSize: 11)),
                        ),
                      if (menu.isNotEmpty)
                        SizedBox(
                          width: 30,
                          height: 26,
                          child: PopupMenuButton<String>(
                            tooltip: 'Azioni',
                            padding: EdgeInsets.zero,
                            iconSize: 18,
                            color: AppColors.eleganceDeepNavy,
                            icon: Icon(Icons.more_vert_rounded, color: AppColors.white54),
                            onSelected: onMenu,
                            itemBuilder: (_) => menu,
                          ),
                        )
                      else
                        const SizedBox(width: 6),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.pureWhite,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        height: 1.3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      content,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.white70, fontSize: 12.5, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.white54, fontSize: 11.5),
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

class _Tag extends StatelessWidget {
  final String label;
  final Color color;

  const _Tag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Un livello del percorso a briciole: tocca per scegliere, ✕ per togliere il filtro.
class _Crumb extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool active;
  final bool gold;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _Crumb({
    this.icon,
    required this.label,
    this.active = false,
    this.gold = false,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final Color foreground = gold
        ? AppColors.amber
        : active
            ? AppColors.pureWhite
            : AppColors.white60;
    final Color background = gold
        ? AppColors.amber.withValues(alpha: 0.12)
        : active
            ? AppColors.skyBlue.withValues(alpha: 0.22)
            : AppColors.eleganceMidnight;
    return Material(
      color: background,
      shape: StadiumBorder(
        side: BorderSide(
          color: gold
              ? AppColors.amber.withValues(alpha: 0.35)
              : AppColors.skyBlue.withValues(alpha: active ? 0.40 : 0.14),
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(11, 7, onClear == null ? 12 : 6, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 190),
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 12.5,
                    fontWeight: active || gold ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (onClear != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: onClear,
                  customBorder: const CircleBorder(),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close_rounded, size: 15, color: foreground),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SideHeading extends StatelessWidget {
  final String text;

  const _SideHeading(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 18, 10, 6),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.white54,
          fontSize: 11.5,
          letterSpacing: 1.4,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SideOption extends StatelessWidget {
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  const _SideOption({
    required this.label,
    this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.skyBlue.withValues(alpha: 0.20) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? AppColors.pureWhite : AppColors.white70,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (count != null)
                Text('$count', style: TextStyle(color: AppColors.white54, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
