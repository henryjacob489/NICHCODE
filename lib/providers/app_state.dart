import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../core/digital_signature.dart';
import '../data/app_store.dart';
import '../data/demo_mode.dart';
import '../data/sync_service.dart';
import '../domain/assessment.dart';
import '../domain/curriculum.dart';
import '../domain/ranking.dart';
import '../domain/responsibility.dart';
import '../models/models.dart';

part 'app_state_persistence.dart';

class AuthResult {
  const AuthResult.ok() : error = null;
  const AuthResult.fail(this.error);
  final String? error;
  bool get ok => error == null;
}

class TeachingAssignment {
  const TeachingAssignment(this.subject, this.className);
  final String subject, className;

  @override
  bool operator ==(Object other) =>
      other is TeachingAssignment &&
      other.subject == subject &&
      other.className == className;

  @override
  int get hashCode => Object.hash(subject, className);
}

class PendingSubmission {
  const PendingSubmission(this.admission, this.studentName, this.subject);
  final String admission, studentName, subject;
}

class _LoginAttempts {
  int failures = 0;
  DateTime? lockedUntil;
}

/// School-wide data shared by all teachers on this device.
/// Persisted to school_global.json
class SchoolGlobal {
  // --- Identity ---
  String schoolCode = '';
  String schoolName = '';
  SchoolType _schoolType = SchoolType.secondary;
  SchoolType get schoolType => _schoolType;
  DateTime licenseExpiry = DateTime.fromMillisecondsSinceEpoch(0);

  // --- Admin ---
  String _adminUsername = 'admin';
  String _adminPasswordHash = '';

  // --- Branding ---
  String schoolStampBase64 = '';
  String principalSignatureBase64 = '';
  String adminPhotoBase64 = ''; // the admin's profile picture
  String? principalSignatureProof;

  // --- Grading & Assessment ---
  bool useCustomAssessment = false;
  bool useCustomGrading = false;
  final Map<Level, AssessmentScheme> _customSchemes = {
    for (final l in Level.values) l: AssessmentScheme.defaultFor(l),
  };
  String waecBounds = GradeScale.waecText;
  String customBounds =
      'A1(70-100), B2(60-69), B3(50-59), C4(45-49), C5(40-44), C6(35-39), D7(30-34), E8(20-29), F9(0-19)';

  // --- Academic Calendar ---
  String currentSession = '2026/2027';
  String currentTerm = 'First Term';
  // Each session and each term has its OWN open/ended status, so the admin can
  // end one term, go back to an earlier one, and come forward again.
  final Set<String> endedSessions = {}; // 'session'
  final Set<String> endedTerms = {}; // 'session|term'
  // Real dates entered by the admin: 'session|term' -> {begin, end} (ISO text).
  final Map<String, Map<String, String>> termDates = {};
  // 'session' -> {begin, end}
  final Map<String, Map<String, String>> sessionDates = {};

  bool get isSessionActive => !endedSessions.contains(currentSession);
  set isSessionActive(bool v) {
    if (v) {
      endedSessions.remove(currentSession);
    } else {
      endedSessions.add(currentSession);
    }
  }

  bool get isTermActive => !endedTerms.contains('$currentSession|$currentTerm');
  set isTermActive(bool v) {
    final key = '$currentSession|$currentTerm';
    if (v) {
      endedTerms.remove(key);
    } else {
      endedTerms.add(key);
    }
  }
  int currentWeek = 1;
  final List<Map<String, String>> academicHistory = [];

  // --- Teachers (directory, PINs, signatures) ---
  final List<Map<String, String>> teachers = [];

  // --- Students (roster) ---
  final List<Map<String, dynamic>> roster = [];

  // --- Class/Subject config ---
  final Map<String, List<String>> _classSubjects = {};
  final Map<String, AssessmentScheme> _subjectSchemes = {};
  final Map<String, Set<String>> selectedStudentsBySubject = {};

  // --- Houses, Hostels, Clubs ---
  final List<String> houses = [
    'Red House',
    'Blue House',
    'Green House',
    'Yellow House',
  ];
  final List<String> hostels = ['Boys Hostel', 'Girls Hostel'];
  final List<String> clubs = [
    'JETS Club',
    'Debate Club',
    'Sports Club',
    'Math Club',
    'Press Club',
  ];

  // --- Library & Announcements (school-wide) ---
  final List<TeachingMaterial> saved = [];
  final List<Announcement> announcements = [];

  // --- Timetables ---
  final List<ExamTimetable> timetables = [];

  // --- Responsibilities (who holds what) ---
  final ResponsibilityBook _book = ResponsibilityBook();

  // --- Assignments (teacher -> subject+class) ---
  final Map<String, List<TeachingAssignment>> _assignments = {};

  Map<String, List<TeachingAssignment>> get assignments => _assignments;

  // --- Attendance (school-wide, by week) ---
  final Map<int, Map<String, Map<String, bool?>>> weeklyAttendance = {};
  // Attendance of the terms NOT being worked on: 'session|term' -> weeks.
  // weeklyAttendance always holds the term that is currently selected.
  final Map<String, Map<int, Map<String, Map<String, bool?>>>> attendanceArchive = {};
  final Map<String, int> weekArchive = {};

  static Map<int, Map<String, Map<String, bool?>>> _copyAttendance(
    Map<int, Map<String, Map<String, bool?>>> src,
  ) => {
    for (final w in src.entries)
      w.key: {
        for (final st in w.value.entries) st.key: Map<String, bool?>.of(st.value),
      },
  };

  /// Puts the current term's register away and brings back the register of the
  /// term being switched to (or an empty one the first time).
  void _swapAttendance(String oldKey, String newKey) {
    attendanceArchive[oldKey] = _copyAttendance(weeklyAttendance);
    weekArchive[oldKey] = currentWeek;
    weeklyAttendance
      ..clear()
      ..addAll(_copyAttendance(attendanceArchive[newKey] ?? {}));
    currentWeek = weekArchive[newKey] ?? 1;
  }

  // --- Scores & Results (school-wide, but filtered by teacher) ---
  final Map<String, Map<String, int>> scoreBook = {};
  final List<SubjectResult> subjectResults = [];
  final List<TermResult> finalizedResults = [];

  // --- Remarks & Ratings (school-wide, keyed by term|admission) ---
  final Map<String, String> _formMasterRemarks = {};
  final Map<String, String> _houseMasterRemarks = {};
  final Map<String, String> _principalRemarks = {};
  final Map<String, Map<String, String>> _ratings = {};

  // --- Activity Log ---
  final List<ActivityEntry> activityLog = [];

  // --- Helper getters (delegated by AppState) ---
  bool get isActivated => schoolCode.isNotEmpty;
  bool get isLicenseValid => licenseExpiry.isAfter(DateTime.now());

  // --- Class arms ---
  // Every level (Primary 1, JSS 2, SS 3 ...) can have several arms: A, B, C or a
  // name such as "Science". With nothing configured each level has only arm A,
  // exactly as before. A class is still just a name like "JSS 1B", so students,
  // subjects, results, teachers and Form Masters all work for every arm.
  final Map<String, List<String>> classArms = {};

  List<String> get classBases => [
    if (_schoolType != SchoolType.secondary)
      ...List.generate(6, (i) => 'Primary ${i + 1}'),
    if (_schoolType != SchoolType.primary) ...const [
      'JSS 1',
      'JSS 2',
      'JSS 3',
      'SS 1',
      'SS 2',
      'SS 3',
    ],
  ];

  List<String> armsFor(String base) {
    final arms = classArms[base];
    return (arms == null || arms.isEmpty) ? <String>['A'] : List<String>.of(arms);
  }

  /// "JSS 1" + "B" -> "JSS 1B";  "SS 2" + "Science" -> "SS 2 Science".
  static String classNameFor(String base, String arm) =>
      arm.length == 1 ? '$base$arm' : '$base $arm';

  List<String> get availableClasses => [
    for (final base in classBases)
      for (final arm in armsFor(base)) classNameFor(base, arm),
  ];

  String? addClassArm(String base, String arm) {
    if (!classBases.contains(base)) {
      return '$base is not a class level in this school.';
    }
    var name = arm.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) return 'Enter the arm, for example B.';
    if (name.length > 12) return 'Keep the arm name to 12 characters or fewer.';
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9 \-]*$').hasMatch(name)) {
      return 'Use letters, numbers, spaces or hyphens only.';
    }
    if (name.length == 1) name = name.toUpperCase();
    final arms = armsFor(base);
    if (arms.any((a) => a.toLowerCase() == name.toLowerCase())) {
      return '${classNameFor(base, name)} already exists.';
    }
    final sibling = classNameFor(base, arms.first);
    final created = classNameFor(base, name);
    classArms[base] = [...arms, name];
    // A new arm starts with the same subjects and mark splits as the first arm.
    final subjects = _classSubjects[sibling];
    if (subjects != null) _classSubjects[created] = List<String>.of(subjects);
    for (final e in _subjectSchemes.entries.toList()) {
      if (e.key.startsWith('$sibling|')) {
        _subjectSchemes['$created|${e.key.substring(sibling.length + 1)}'] = e.value;
      }
    }
    _log('admin', 'Added class $created');
    return null;
  }

  String? removeClassArm(String base, String arm) {
    final arms = armsFor(base);
    if (!arms.contains(arm)) return 'That arm does not exist.';
    if (arms.length == 1) return '$base needs at least one arm.';
    final cls = classNameFor(base, arm);
    if (getStudentsByClass(cls).isNotEmpty) {
      return '$cls still has students. Move or remove them first.';
    }
    if (subjectResults.any((r) => r.className == cls)) {
      return '$cls already has results, so it cannot be removed.';
    }
    if (_assignments.values.any((l) => l.any((a) => a.className == cls))) {
      return 'A teacher is assigned to $cls. Remove that assignment first.';
    }
    if (_book.holderOf(ResponsibilityType.formMaster, cls) != null) {
      return '$cls has a Form Master. Release that role first.';
    }
    classArms[base] = arms.where((a) => a != arm).toList();
    _classSubjects.remove(cls);
    _subjectSchemes.removeWhere((k, _) => k.startsWith('$cls|'));
    _log('admin', 'Removed class $cls');
    return null;
  }

  List<String> scopeOptions(ResponsibilityType type) => switch (type) {
    ResponsibilityType.formMaster => availableClasses,
    ResponsibilityType.houseMaster => houses,
    ResponsibilityType.hostelMaster => hostels,
    ResponsibilityType.socialClubMaster => clubs,
    _ => const <String>[],
  };

  List<String> subjectsForLevel(Level level) => switch (level) {
    Level.primary => primarySubjects,
    Level.jss => jssCatalogue,
    Level.sss => sssCatalogue,
  };

  List<String> get subjectCatalog {
    final out = <String>{};
    for (final l in activeLevels) {
      out.addAll(subjectsForLevel(l));
    }
    for (final c in availableClasses) {
      out.addAll(subjectListFor(c));
    }
    return out.toList();
  }

  List<Map<String, dynamic>> get availableSubjects {
    Iterable<Map<String, dynamic>> forClass(String cls) =>
        subjectsForLevel(levelOfClass(cls)).map<Map<String, dynamic>>(
          (n) => <String, dynamic>{
            'name': n,
            'class': cls,
            'students': getStudentsByClass(cls),
          },
        );
    return [
      if (_schoolType != SchoolType.secondary) ...forClass('Primary 1A'),
      if (_schoolType != SchoolType.primary) ...forClass('JSS 1A'),
      if (_schoolType != SchoolType.primary) ...forClass('SS 1A'),
    ];
  }

  List<String> classesForSubject(String subject) {
    final levels = <Level>{
      for (final l in Level.values)
        if (subjectsForLevel(l).contains(subject)) l,
    };
    final all = availableClasses;
    // A subject the admin added by hand is offered for the classes that list it.
    final listed = all.where((c) => subjectListFor(c).contains(subject)).toList();
    if (levels.isEmpty) return listed.isEmpty ? all : listed;
    return all
        .where((c) => levels.contains(levelOfClass(c)) || listed.contains(c))
        .toList();
  }

  List<Level> get activeLevels => switch (_schoolType) {
    SchoolType.primary => [Level.primary],
    SchoolType.secondary => [Level.jss, Level.sss],
    SchoolType.both => Level.values,
  };

  AssessmentScheme schemeFor(Level level) => useCustomAssessment
      ? _customSchemes[level]!
      : AssessmentScheme.defaultFor(level);
  AssessmentScheme schemeForClass(String className) =>
      schemeFor(levelOfClass(className));
  AssessmentScheme schemeForSubject(String className, String subject) =>
      _subjectSchemes['$className|$subject'] ?? schemeForClass(className);

  GradeScale scaleFor(Level level) {
    if (useCustomGrading) {
      final custom = GradeScale.tryParse(customBounds);
      if (custom != null && custom.validate() == null) return custom;
    }
    return GradeScale.defaultFor(level);
  }

  String gradeFor(int total, {String? className}) =>
      scaleFor(_levelOrDefault(className)).gradeFor(total);
  String remarkFor(String grade, {String? className}) =>
      scaleFor(_levelOrDefault(className)).remarkFor(grade);
  bool isFailGrade(String grade, {String? className}) =>
      scaleFor(_levelOrDefault(className)).isFail(grade);

  Level _levelOrDefault(String? className) =>
      className == null ? Level.jss : levelOfClass(className);

  List<Map<String, dynamic>> getStudentsByClass(String className) =>
      roster.where((s) => s['class'] == className).toList();

  Set<String> getSelectedStudents(String className, String subjectName) {
    final stored = selectedStudentsBySubject['$className|$subjectName'];
    if (stored != null) return Set<String>.of(stored);
    return getStudentsByClass(className)
        .map((s) => s['admission'].toString())
        .toSet();
  }

  void _includeInSelections(String className, String admission) {
    for (final entry in selectedStudentsBySubject.entries) {
      if (entry.key.startsWith('$className|')) entry.value.add(admission);
    }
  }

  void toggleStudentSelection(
    String className,
    String subjectName,
    String admissionNo,
  ) {
    final current = getSelectedStudents(className, subjectName);
    if (!current.remove(admissionNo)) current.add(admissionNo);
    selectedStudentsBySubject['$className|$subjectName'] = current;
  }

  void selectAllStudents(String className, String subjectName) {
    selectedStudentsBySubject['$className|$subjectName'] = getStudentsByClass(
      className,
    ).map((s) => s['admission'].toString()).toSet();
  }

  // --- Attendance (Form Master) ---
  void _ensureWeekData(int week, String adm) {
    weeklyAttendance.putIfAbsent(week, () => {});
    weeklyAttendance[week]!.putIfAbsent(
      adm,
      () => <String, bool?>{
        'Mon': null,
        'Tue': null,
        'Wed': null,
        'Thu': null,
        'Fri': null,
      },
    );
  }

  void toggleAttendance(int week, String adm, String day) {
    _ensureWeekData(week, adm);
    final current = weeklyAttendance[week]![adm]![day];
    weeklyAttendance[week]![adm]![day] = current == null
        ? true
        : (current == true ? false : null);
  }

  ({int present, int absent, int unmarked}) attendanceSummary(
    List<Map<String, dynamic>> students, {
    String? day,
  }) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
    final weekday = DateTime.now().weekday;
    final d = day ?? days[(weekday > 5 ? 5 : weekday) - 1];
    var present = 0, absent = 0, unmarked = 0;
    for (final s in students) {
      final v = weeklyAttendance[currentWeek]?[s['admission']]?[d];
      if (v == true) {
        present++;
      } else if (v == false) {
        absent++;
      } else {
        unmarked++;
      }
    }
    return (present: present, absent: absent, unmarked: unmarked);
  }

  void saveWeekAttendance(int week, List<Map<String, dynamic>> students) {
    for (final s in students) {
      final adm = s['admission'].toString();
      _ensureWeekData(week, adm);
      for (final day in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri']) {
        if (weeklyAttendance[week]![adm]![day] == null) {
          weeklyAttendance[week]![adm]![day] = false;
        }
      }
    }
  }

  // --- Scores, results, finalization ---
  Map<String, int> scoresFor(
    String admission,
    String subject,
    String className,
  ) {
    // Read from the results of the term being worked on. (scoreBook is not
    // kept per term, so it would show another term's scores after a switch.)
    for (final r in subjectResults) {
      if (r.admissionNo == admission &&
          r.subject == subject &&
          r.className == className &&
          r.session == currentSession &&
          r.term == currentTerm) {
        return Map<String, int>.from(r.scores);
      }
    }
    return <String, int>{};
  }

  bool _isFinalized(String admission, String className) => finalizedResults.any(
    (r) =>
        r.admissionNo == admission &&
        r.className == className &&
        r.session == currentSession &&
        r.term == currentTerm,
  );

  String? saveScores({
    required String admission,
    required String subject,
    required String className,
    required Map<String, int> scores,
    required bool draft,
  }) {
    if (!isSessionActive || !isTermActive) {
      return 'This session or term has ended. Scores can no longer be changed.';
    }
    if (!availableClasses.contains(className)) {
      return '$className is not a class in this school.';
    }
    final idx = roster.indexWhere((s) => s['admission'] == admission);
    if (idx == -1) return 'Student $admission was not found.';
    final student = roster[idx];
    if (student['class'] != className) {
      return '${student['name']} is not in $className.';
    }
    if (_isFinalized(admission, className)) {
      return 'Results for $className are already finalized. Ask the Form Master to reopen the class.';
    }

    final scheme = schemeForSubject(className, subject);
    final unknown = scores.keys.where((k) => !scheme.limits.containsKey(k));
    if (unknown.isNotEmpty) return 'Unknown score field: ${unknown.first}.';
    for (final e in scheme.limits.entries) {
      final v = scores[e.key] ?? 0;
      if (v < 0 || v > e.value) {
        return '${e.key.toUpperCase()} must be between 0 and ${e.value}.';
      }
    }
    final clean = <String, int>{
      for (final e in scheme.limits.entries) e.key: scores[e.key] ?? 0,
    };
    final total = clean.values.fold<int>(0, (a, b) => a + b);

    scoreBook['$className|$subject|$admission'] = Map<String, int>.of(clean);
    subjectResults.removeWhere(
      (r) =>
          r.admissionNo == admission &&
          r.subject == subject &&
          r.className == className &&
          r.session == currentSession &&
          r.term == currentTerm,
    );
    subjectResults.add(
      SubjectResult(
        admissionNo: admission,
        studentName: student['name'].toString(),
        subject: subject,
        className: className,
        session: currentSession,
        term: currentTerm,
        scores: Map<String, int>.of(clean),
        total: total,
        grade: gradeFor(total, className: className),
        isDraft: draft,
      ),
    );
    return null;
  }

  List<SubjectResult> resultsFor(
    String admission, {
    bool includeDrafts = true,
  }) {
    return subjectResults
        .where(
          (r) =>
              r.admissionNo == admission &&
              r.session == currentSession &&
              r.term == currentTerm &&
              (includeDrafts || !r.isDraft),
        )
        .toList();
  }

  List<SubjectResult> _submitted(String admission, String className) =>
      subjectResults
          .where(
            (r) =>
                r.admissionNo == admission &&
                r.className == className &&
                r.session == currentSession &&
                r.term == currentTerm &&
                !r.isDraft,
          )
          .toList();

  List<PendingSubmission> pendingSubmissions(String className) {
    final out = <PendingSubmission>[];
    for (final subject in subjectsTaughtIn(className)) {
      for (final adm in getSelectedStudents(className, subject)) {
        final done = subjectResults.any(
          (r) =>
              r.admissionNo == adm &&
              r.className == className &&
              r.subject == subject &&
              r.session == currentSession &&
              r.term == currentTerm &&
              !r.isDraft,
        );
        if (!done) {
          final s = roster.where((x) => x['admission'] == adm).firstOrNull;
          out.add(
            PendingSubmission(adm, s?['name']?.toString() ?? adm, subject),
          );
        }
      }
    }
    return out;
  }

  int finalizeClass(String className) {
    final averages = <String, double>{};
    for (final s in getStudentsByClass(className)) {
      final adm = s['admission'].toString();
      final rs = _submitted(adm, className);
      if (rs.isNotEmpty) {
        averages[adm] = rs.fold<int>(0, (a, r) => a + r.total) / rs.length;
      }
    }
    final ranked = rankByAverage(averages);
    for (final e in ranked) {
      final s = roster.firstWhere((x) => x['admission'] == e.id);
      final record = TermResult(
        admissionNo: e.id,
        studentName: s['name'].toString(),
        className: className,
        session: currentSession,
        term: currentTerm,
        subjectResults: _submitted(e.id, className),
        average: e.average,
        position: e.position,
      );
      final i = finalizedResults.indexWhere(
        (r) =>
            r.admissionNo == e.id &&
            r.className == className &&
            r.session == currentSession &&
            r.term == currentTerm,
      );
      if (i >= 0) {
        finalizedResults[i] = record;
      } else {
        finalizedResults.add(record);
      }
    }
    _log('admin', 'Finalized $className (${ranked.length} students ranked)');
    return ranked.length;
  }

  void reopenClass(String className) {
    finalizedResults.removeWhere(
      (r) =>
          r.className == className &&
          r.session == currentSession &&
          r.term == currentTerm,
    );
    _log('admin', 'Reopened $className for corrections');
  }

  TermResult? finalizedResultFor(String admission) {
    for (final r in finalizedResults) {
      if (r.admissionNo == admission &&
          r.session == currentSession &&
          r.term == currentTerm) {
        return r;
      }
    }
    return null;
  }

  List<TermResult> historyFor(String admission) =>
      finalizedResults.where((r) => r.admissionNo == admission).toList()
        ..sort((a, b) => b.finalizedAt.compareTo(a.finalizedAt));

  List<Map<String, dynamic>> publishPayloadFor(String className) {
    final out = <Map<String, dynamic>>[];
    for (final student in getStudentsByClass(className)) {
      final admission = student['admission'].toString();
      final results = _submitted(admission, className);
      if (results.isEmpty) continue;
      final record = finalizedResultFor(admission);
      final total = results.fold<int>(0, (a, r) => a + r.total);
      out.add({
        'admission_no': admission,
        'name': '${student['name']}',
        'class_name': className,
        'father_name': '${student['father'] ?? ''}',
        'whatsapp': '${student['whatsapp'] ?? ''}',
        'alt_phone': '${student['altPhone'] ?? ''}',
        'average': record?.average ?? (total / results.length),
        'position': record?.position ?? 0,
        'remarks': {
          'form_master': formMasterRemarkFor(admission),
          'principal': principalRemarkFor(admission),
        },
        'subjects': [
          for (final r in results)
            {
              'subject': r.subject,
              'scores': r.scores,
              'total': r.total,
              'grade': r.grade,
              'remark': remarkFor(r.grade, className: className),
            },
        ],
      });
    }
    return out;
  }

  // --- Report card details ---
  static const behaviourTraits = [
    'Punctuality',
    'Attendance in Class',
    'Attentiveness in Class',
    'Carrying out Assignments',
    'Participation in school',
    'Neatness',
    'Honesty',
    'Self Control',
    'Relationship with others',
    'Helping others',
    'Games - Sports',
    'Handling of Tools, Lab & Workshop',
  ];

  static const ratingGrades = ['-', 'A', 'B', 'C', 'D', 'E'];
  static const ratingKey =
      'A = Excellent\nB = Good\nC = Fair\nD = Poor\nE = Very Poor';

  Map<String, String> ratingsFor(String admission) => Map<String, String>.of(
    _ratings['$currentSession|$currentTerm|$admission'] ??
        const <String, String>{},
  );

  void setRating(String admission, String trait, String grade) {
    _ratings.putIfAbsent(
      '$currentSession|$currentTerm|$admission',
      () => <String, String>{},
    )[trait] = grade;
  }

  String formMasterRemarkFor(String admission) =>
      _formMasterRemarks['$currentSession|$currentTerm|$admission'] ?? '';

  void setFormMasterRemark(String admission, String text) {
    _formMasterRemarks['$currentSession|$currentTerm|$admission'] = text.trim();
  }

  String houseMasterRemarkFor(String admission) =>
      _houseMasterRemarks['$currentSession|$currentTerm|$admission'] ?? '';

  void setHouseMasterRemark(String admission, String text) {
    _houseMasterRemarks['$currentSession|$currentTerm|$admission'] = text
        .trim();
  }

  String principalRemarkFor(String admission) =>
      _principalRemarks['$currentSession|$currentTerm|$admission'] ?? '';

  void setPrincipalRemark(String admission, String text) {
    _principalRemarks['$currentSession|$currentTerm|$admission'] = text.trim();
  }

  // --- Card header details ---
  int get _sessionStartYear =>
      int.tryParse(currentSession.split('/').first) ?? DateTime.now().year;

  DateTime? _storedDate(Map<String, String>? entry, String key) {
    final v = entry?[key];
    return v == null ? null : DateTime.tryParse(v);
  }

  static String _dateOnly(DateTime d) =>
      DateTime(d.year, d.month, d.day).toIso8601String();

  // The admin's real dates win; the old fixed dates are only the fallback.
  DateTime get termBegins =>
      _storedDate(termDates['$currentSession|$currentTerm'], 'begin') ??
      switch (currentTerm) {
        'First Term' => DateTime(_sessionStartYear, 9, 15),
        'Second Term' => DateTime(_sessionStartYear + 1, 1, 12),
        _ => DateTime(_sessionStartYear + 1, 4, 20),
      };

  DateTime get termEnds =>
      _storedDate(termDates['$currentSession|$currentTerm'], 'end') ??
      switch (currentTerm) {
        'First Term' => DateTime(_sessionStartYear, 12, 18),
        'Second Term' => DateTime(_sessionStartYear + 1, 4, 10),
        _ => DateTime(_sessionStartYear + 1, 7, 25),
      };

  DateTime get sessionBegins =>
      _storedDate(sessionDates[currentSession], 'begin') ??
      DateTime(_sessionStartYear, 9, 15);

  DateTime get sessionEnds =>
      _storedDate(sessionDates[currentSession], 'end') ??
      DateTime(_sessionStartYear + 1, 7, 25);

  void setTermDates({DateTime? begin, DateTime? end}) {
    final key = '$currentSession|$currentTerm';
    final entry = Map<String, String>.of(termDates[key] ?? {});
    if (begin != null) entry['begin'] = _dateOnly(begin);
    if (end != null) entry['end'] = _dateOnly(end);
    termDates[key] = entry;
    _log('admin', 'Set dates for $currentTerm $currentSession');
  }

  void setSessionDates({DateTime? begin, DateTime? end}) {
    final entry = Map<String, String>.of(sessionDates[currentSession] ?? {});
    if (begin != null) entry['begin'] = _dateOnly(begin);
    if (end != null) entry['end'] = _dateOnly(end);
    sessionDates[currentSession] = entry;
    _log('admin', 'Set dates for session $currentSession');
  }

  int classSize(String className) => getStudentsByClass(className).length;

  List<String> subjectListFor(String className) {
    final configured = _classSubjects[className];
    if (configured != null && configured.isNotEmpty) {
      return List<String>.of(configured);
    }

    final catalogue = subjectsForLevel(levelOfClass(className));
    final found = <String>{
      ...subjectsTaughtIn(className),
      for (final r in subjectResults)
        if (r.className == className &&
            r.session == currentSession &&
            r.term == currentTerm)
          r.subject,
    };
    if (found.isEmpty) return List<String>.of(catalogue);
    final extras = found.where((s) => !catalogue.contains(s)).toList()..sort();
    return [
      for (final s in catalogue)
        if (found.contains(s)) s,
      ...extras,
    ];
  }

  Map<String, List<double?>> annualScoresFor(String admission) {
    final out = <String, List<double?>>{};
    for (final r in subjectResults) {
      if (r.admissionNo != admission ||
          r.session != currentSession ||
          r.isDraft) {
        continue;
      }
      final termIndex = const [
        'First Term',
        'Second Term',
        'Third Term',
      ].indexOf(r.term);
      if (termIndex == -1) continue;
      final slot = out.putIfAbsent(
        r.subject,
        () => List<double?>.filled(3, null),
      );
      slot[termIndex] = r.total.toDouble();
    }
    return out;
  }

  Map<String, double> annualClassAverages(String className) {
    final sums = <String, double>{};
    final counts = <String, int>{};
    for (final s in getStudentsByClass(className)) {
      for (final e in annualScoresFor(s['admission'].toString()).entries) {
        final present = e.value.whereType<double>().toList();
        if (present.isEmpty) continue;
        final avg = present.reduce((a, b) => a + b) / present.length;
        sums[e.key] = (sums[e.key] ?? 0) + avg;
        counts[e.key] = (counts[e.key] ?? 0) + 1;
      }
    }
    return {for (final e in sums.entries) e.key: e.value / counts[e.key]!};
  }

  // --- Teachers ---
  String _nextSeat() {
    var highest = 0;
    for (final t in teachers) {
      final n = int.tryParse(t['seat'] ?? '') ?? 0;
      if (n > highest) highest = n;
    }
    return (highest + 1).toString().padLeft(3, '0');
  }

  String? addTeacher(
    String name,
    String username,
    String pin,
    String subject,
    String seat,
  ) {
    final n = name.trim();
    final u = username.trim().toLowerCase().replaceAll(' ', '');
    if (n.isEmpty || u.isEmpty) return 'Name and username are required.';
    if (!isValidPin(pin.trim())) return 'PIN must be exactly 4 digits.';
    if (teachers.any((t) => t['username'] == u)) {
      return 'The username "$u" is already taken.';
    }
    final seatNo = seat.trim().isEmpty ? _nextSeat() : seat.trim();
    if (teachers.any((t) => t['seat'] == seatNo)) {
      return 'Seat $seatNo is already in use.';
    }
    teachers.add({
      'name': n,
      'username': u,
      'pinHash': _hashPin(pin.trim()),
      'subject': subject.trim().isEmpty ? 'Not set yet' : subject.trim(),
      'trcn': 'Not Provided',
      'seat': seatNo,
      'responsibility': 'Subject Teacher',
      'firstLogin': 'true',
    });
    _log('admin', 'Created teacher account $u');
    return null;
  }

  void deleteTeacher(int index) {
    if (index < 0 || index >= teachers.length) return;
    final u = teachers[index]['username']!;
    teachers.removeAt(index);
    _book.removeAllFor(u);
    _assignments.remove(u);
    _log('admin', 'Deleted teacher account $u');
  }

  String? resetTeacherPin(int index) {
    if (index < 0 || index >= teachers.length) return null;
    final newPin = _randomPin();
    teachers[index]['pinHash'] = _hashPin(newPin);
    _log('admin', 'Reset PIN for ${teachers[index]['username']}');
    return newPin;
  }

  // --- Responsibilities ---
  void _syncLabel(String username) {
    final i = teachers.indexWhere((t) => t['username'] == username);
    if (i == -1) return;
    final mine = _book.of(username);
    teachers[i]['responsibility'] = mine.isEmpty
        ? 'Subject Teacher'
        : mine.map((r) => r.label).join(', ');
  }

  ClaimResult _applyClaim(
    String username,
    ResponsibilityType type,
    String? scope, {
    required String actor,
    required bool override,
  }) {
    final s = scope?.trim() ?? '';
    if (type.needsScope && s.isNotEmpty && !scopeOptions(type).contains(s)) {
      return ClaimResult.failure(
        '"$s" is not a valid ${type.scopeLabel} for this school.',
      );
    }
    final result = _book.claim(
      username,
      type,
      scope: scope,
      adminOverride: override,
    );
    if (result.ok) {
      _syncLabel(username);
      final displaced = result.displacedUsername;
      if (displaced != null) _syncLabel(displaced);
      _log(actor, result.message);
    }
    return result;
  }

  ClaimResult claimResponsibility(ResponsibilityType type, {String? scope}) {
    return const ClaimResult.failure('Log in as a teacher first.');
  }

  ClaimResult adminAssignResponsibility(
    String username,
    ResponsibilityType type, {
    String? scope,
  }) {
    if (!teachers.any((t) => t['username'] == username)) {
      return const ClaimResult.failure('Teacher not found.');
    }
    return _applyClaim(username, type, scope, actor: 'admin', override: true);
  }

  bool releaseResponsibility(
    String username,
    ResponsibilityType type, {
    String? scope,
  }) {
    final removed = _book.release(username, type, scope: scope);
    if (removed) {
      _syncLabel(username);
      _log(
        'admin',
        'Released ${type.label}${scope == null ? '' : ' ($scope)'} ($username)',
      );
    }
    return removed;
  }

  ClaimResult updateTeacherRole(int index, String newRole, {String? scope}) {
    if (index < 0 || index >= teachers.length) {
      return const ClaimResult.failure('Teacher not found.');
    }
    final u = teachers[index]['username']!;
    if (newRole == 'Subject Teacher') {
      for (final r in _book.of(u)) {
        _book.release(u, r.type, scope: r.scope);
      }
      _syncLabel(u);
      _log('admin', 'Cleared responsibilities for $u');
      return const ClaimResult.success('Responsibilities cleared.');
    }
    final type = ResponsibilityType.values
        .where((t) => t.label == newRole)
        .firstOrNull;
    if (type == null) {
      return const ClaimResult.failure('Unknown responsibility.');
    }
    return adminAssignResponsibility(u, type, scope: scope);
  }

  // --- Library and announcements ---
  void addMaterial(TeachingMaterial material) {
    saved.insert(0, material);
  }

  void removeMaterial(TeachingMaterial material) {
    saved.remove(material);
  }

  String? addAnnouncement(
    String title,
    String body, {
    AnnouncementAudience audience = AnnouncementAudience.both,
    String className = '',
  }) {
    if (title.trim().isEmpty) return 'Enter a title first.';
    final entry = Announcement(
      title: title.trim(),
      body: body.trim(),
      date: 'Just now',
      audience: audience,
      className: className.trim(),
    );
    announcements.insert(0, entry);
    _log(
      'admin',
      'Announcement "${entry.title}" for ${audienceLabel(audience)}'
          '${entry.className.isEmpty ? '' : ' (${entry.className})'}',
    );
    return null;
  }

  List<Announcement> announcementsForParent(String childClass) =>
      announcements.where((a) => a.visibleToParentOf(childClass)).toList();

  List<Announcement> get announcementsForTeachers =>
      announcements.where((a) => a.isForTeachers).toList();

  // --- Examination timetables ---
  List<ExamTimetable> get publishedTimetables =>
      timetables.where((t) => t.published).toList();

  List<ExamTimetable> timetablesFor(Set<String> classes) => publishedTimetables
      .where(
        (t) => t.entries.any(
          (e) => e.classes.isEmpty || e.classes.any(classes.contains),
        ),
      )
      .toList();

  String? firstTimetableClash(List<TimetableEntry> entries) {
    for (var i = 0; i < entries.length; i++) {
      for (var j = i + 1; j < entries.length; j++) {
        if (entries[i].clashesWith(entries[j])) {
          final a = entries[i];
          final b = entries[j];
          final shared = a.classes.where(b.classes.contains).join(', ');
          return '${a.subject} and ${b.subject} overlap'
              '${shared.isEmpty ? '' : ' for $shared'} on ${a.dateLabel}.';
        }
      }
    }
    return null;
  }

  String? addTimetable(ExamTimetable timetable) {
    if (timetable.entries.isEmpty) return 'Add at least one examination paper.';
    final clash = firstTimetableClash(timetable.entries);
    if (clash != null) return clash;
    timetables.insert(0, timetable);
    _log('admin', 'Created examination timetable "${timetable.title}"');
    return null;
  }

  String? publishTimetable(String id) {
    final index = timetables.indexWhere((t) => t.id == id);
    if (index == -1) return 'Timetable not found.';
    final current = timetables[index];
    if (current.entries.isEmpty) return 'Add at least one examination paper.';
    final updated = current.copyWith(
      published: true,
      version: current.published ? current.version + 1 : 1,
    );
    timetables[index] = updated;
    _log(
      'admin',
      'Published examination timetable "${updated.title}" v${updated.version}',
    );
    return null;
  }

  void removeTimetable(String id) {
    final before = timetables.length;
    timetables.removeWhere((t) => t.id == id);
    if (timetables.length != before) {
      _log('admin', 'Deleted an examination timetable');
    }
  }

  void updateSessionStatus({bool? session, bool? term}) {
    if (session != null) isSessionActive = session;
    if (term != null) isTermActive = term;
    _log(
      'admin',
      'Session active: $isSessionActive, term active: $isTermActive',
    );
  }

  void updateSchool({String? schoolName, String? session, String? term}) {
    final oldKey = '$currentSession|$currentTerm';
    if (schoolName != null && schoolName.trim().isNotEmpty) {
      this.schoolName = schoolName.trim();
    }
    if (session != null && session != currentSession) {
      currentSession = session;
      _log('admin', 'Switched to session $session');
    }
    if (term != null && term != currentTerm) {
      currentTerm = term;
      _log('admin', 'Switched to $term');
    }
    final newKey = '$currentSession|$currentTerm';
    if (newKey != oldKey) {
      _swapAttendance(oldKey, newKey);
    }
  }

  void updateOfficialAssets({
    required String stampBase64,
    required String principalSignatureBase64,
  }) {
    schoolStampBase64 = stampBase64;
    this.principalSignatureBase64 = principalSignatureBase64;

    // Sign the principal signature image if provided
    if (principalSignatureBase64.isNotEmpty) {
      final imageBytes = base64Decode(principalSignatureBase64);
      unawaited(
        DigitalSignature.sign(
          signerId: 'principal',
          signerName: 'Principal',
          imageBytes: imageBytes,
        ).then((proof) {
          if (proof != null) {
            principalSignatureProof = jsonEncode(proof.toJson());
          }
        }),
      );
    } else {
      principalSignatureProof = null;
    }

    _log('admin', 'Updated official stamp and Principal signature');
  }

  // --- Helpers ---
  static bool isValidPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);
  static String _randomPin() =>
      (1000 + Random.secure().nextInt(9000)).toString();

  static String _hashPin(String pin) {
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final digest = sha256.convert([...salt, ...utf8.encode(pin)]);
    return 'sha256:${_hex(salt)}:${digest.toString()}';
  }

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  // --- Subject schemes ---
  String? saveSubjectScheme(
    String className,
    String subject,
    AssessmentScheme scheme,
  ) {
    if (!availableClasses.contains(className)) {
      return '$className is not a class in this school.';
    }
    final err = scheme.validate();
    if (err != null) return err;
    _subjectSchemes['$className|$subject'] = scheme;
    _log('admin', 'Set the assessment split for $subject ($className)');
    return null;
  }

  void clearSubjectScheme(String className, String subject) {
    if (_subjectSchemes.remove('$className|$subject') != null) {
      _log('admin', 'Reset the assessment split for $subject ($className)');
    }
  }

  List<Responsibility> responsibilitiesOf(String username) =>
      _book.of(username);
  String? responsibilityHolder(ResponsibilityType type, String scope) =>
      _book.holderOf(type, scope)?.username;

  String? get formMasterClass {
    for (final r in _book.all) {
      if (r.type == ResponsibilityType.formMaster) return r.scope;
    }
    return null;
  }

  bool hasCustomScheme(String className, String subject) =>
      _subjectSchemes.containsKey('$className|$subject');

  String? setClassSubjects(String className, List<String> subjects) {
    if (!availableClasses.contains(className)) {
      return '$className is not a class in this school.';
    }
    final clean = <String>[];
    for (final raw in subjects) {
      final name = raw.trim();
      if (name.isEmpty || clean.contains(name)) continue;
      clean.add(name);
    }
    if (clean.isEmpty) return 'A class needs at least one subject.';
    _classSubjects[className] = clean;
    _log('admin', 'Updated the subject list for $className');
    return null;
  }

  String? addClassSubject(String className, String subject) {
    final name = subject.trim();
    if (name.isEmpty) return 'Enter a subject name.';
    final list = List<String>.of(subjectListFor(className));
    if (list.any((s) => s.toLowerCase() == name.toLowerCase())) {
      return '$name is already on the list.';
    }
    list.add(name);
    return setClassSubjects(className, list);
  }

  String? removeClassSubject(String className, String subject) {
    final list = List<String>.of(subjectListFor(className))..remove(subject);
    if (list.isEmpty) return 'A class needs at least one subject.';
    return setClassSubjects(className, list);
  }

  void moveClassSubject(String className, String subject, int delta) {
    final list = List<String>.of(subjectListFor(className));
    final i = list.indexOf(subject);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= list.length) return;
    list[i] = list[j];
    list[j] = subject;
    _classSubjects[className] = list;
  }

  // --- Students ---
  static Map<String, dynamic> _studentRecord({
    required String name,
    required String admission,
    required String className,
    String studentId = '',
    String username = '',
    String pin = '',
    String gender = 'N/A',
    String dob = 'N/A',
    String parent = 'N/A',
    String father = '',
    String whatsapp = '',
    String altPhone = '',
    String address = '',
    String house = 'Unassigned',
    String socialClub = 'Unassigned',
    String hostel = 'Unassigned',
    String feesStatus = 'Unknown',
    bool present = true,
    bool isNewlyAdmitted = false,
    String formerSchool = '',
    String transferReason = '',
    String leavingReason = '',
    String medicalNote = '',
    String previousSchool = '',
    String state = 'N/A',
    String lga = 'N/A',
  }) => <String, dynamic>{
    'name': name,
    'admission': admission,
    'class': className,
    'present': present,
    'feesStatus': feesStatus,
    'gender': gender,
    'dob': dob,
    'parent': parent,
    'father': father,
    'whatsapp': whatsapp,
    'altPhone': altPhone,
    'studentId': studentId.isEmpty ? admission : studentId,
    'username': username,
    'pin': pin,
    'address': address,
    'medicalNote': medicalNote,
    'previousSchool': previousSchool,
    'state': state,
    'lga': lga,
    'status': 'Active',
    'isNewlyAdmitted': isNewlyAdmitted,
    'formerSchool': formerSchool,
    'transferReason': transferReason,
    'leavingReason': leavingReason,
    'house': house,
    'hostel': hostel,
    'socialClub': socialClub,
  };

  String? addStudent(
    String studentName,
    String admission, {
    Map<String, dynamic>? details,
    String? className,
  }) {
    final n = studentName.trim();
    final adm = admission.trim();
    if (n.isEmpty || adm.isEmpty) {
      return 'Name and admission number are required.';
    }
    if (roster.any(
      (s) => s['admission'].toString().toLowerCase() == adm.toLowerCase(),
    )) {
      return 'Admission number $adm already exists.';
    }
    final cls = className ?? 'Unassigned';
    if (cls != 'Unassigned' && !availableClasses.contains(cls)) {
      return '$cls is not a class in this school.';
    }
    String d(String k, String fallback) => (details?[k] ?? fallback).toString();

    var username = d('username', n.toLowerCase().replaceAll(' ', '.'));
    final base = username;
    var n2 = 2;
    while (roster.any((s) => s['username'] == username)) {
      username = '$base${n2++}';
    }

    roster.add(
      _studentRecord(
        name: n,
        admission: adm,
        className: cls,
        studentId: d('studentId', adm),
        username: username,
        pin: d('pin', _randomPin()),
        gender: d('gender', 'N/A'),
        dob: d('dob', 'N/A'),
        parent: d('parent', 'N/A'),
        father: d('father', ''),
        whatsapp: d('whatsapp', ''),
        altPhone: d('altPhone', ''),
        address: d('address', ''),
        medicalNote: d('medicalNote', ''),
        previousSchool: d('previousSchool', ''),
        state: d('state', 'N/A'),
        lga: d('lga', 'N/A'),
        isNewlyAdmitted: details?['isNewlyAdmitted'] == true,
        formerSchool: d('formerSchool', ''),
        transferReason: d('transferReason', ''),
        leavingReason: d('leavingReason', ''),
      ),
    );
    _includeInSelections(cls, adm);
    _ensureWeekData(currentWeek, adm);
    return null;
  }

  void updateStudentRecord(String admissionNo, Map<String, dynamic> updates) {
    final index = roster.indexWhere((s) => s['admission'] == admissionNo);
    if (index == -1) return;
    roster[index].addAll(Map<String, dynamic>.of(updates)..remove('admission'));
  }

  // --- Houses, hostels and clubs ---
  String? _memberKey(ResponsibilityType type) => switch (type) {
    ResponsibilityType.houseMaster => 'house',
    ResponsibilityType.hostelMaster => 'hostel',
    ResponsibilityType.socialClubMaster => 'socialClub',
    _ => null,
  };

  bool _mayManageScope(ResponsibilityType type, String scope) {
    return true; // Admin can manage all
  }

  List<Map<String, dynamic>> getStudentsByRoleScope(
    ResponsibilityType type,
    String scope,
  ) {
    final key = _memberKey(type);
    if (key == null) return <Map<String, dynamic>>[];
    return roster.where((s) => s[key] == scope).toList();
  }

  String? assignStudentToRoleScope(
    String admission,
    ResponsibilityType type,
    String scope,
  ) => _setMembership(admission, type, scope, add: true);

  String? removeStudentFromRoleScope(
    String admission,
    ResponsibilityType type,
    String scope,
  ) => _setMembership(admission, type, scope, add: false);

  String? _setMembership(
    String admission,
    ResponsibilityType type,
    String scope, {
    required bool add,
  }) {
    final key = _memberKey(type);
    if (key == null) return '${type.label} does not manage a student group.';
    if (!_mayManageScope(type, scope)) {
      return 'Only the ${type.label} of $scope can change its members.';
    }
    final i = roster.indexWhere((s) => s['admission'] == admission);
    if (i == -1) return 'Student not found.';
    roster[i][key] = add ? scope : 'Unassigned';
    _log(
      'admin',
      '${add ? 'Added' : 'Removed'} ${roster[i]['name']} ${add ? 'to' : 'from'} $scope',
    );
    return null;
  }

  void setFeesStatus(String admission, String status) {
    final i = roster.indexWhere((s) => s['admission'] == admission);
    if (i == -1) return;
    roster[i]['feesStatus'] = status;
  }

  // --- Subject list helpers ---
  Set<String> subjectsTaughtIn(String className) => {
    for (final list in _assignments.values)
      for (final a in list)
        if (a.className == className) a.subject,
  };

  // --- Logging ---
  void _log(String actor, String action) =>
      activityLog.insert(0, ActivityEntry(DateTime.now(), actor, action));

  // --- Grading Setup ---
  String? saveGradingSetup({
    required bool isCustomAssessment,
    required bool isCustomGrading,
    int? jA1,
    int? jA2,
    int? jT1,
    int? jT2,
    int? jEx,
    int? sA1,
    int? sA2,
    int? sT1,
    int? sT2,
    int? sEx,
    Map<Level, AssessmentScheme>? schemes,
    String? cBounds,
  }) {
    final next = Map<Level, AssessmentScheme>.of(_customSchemes);
    if (schemes != null) next.addAll(schemes);
    next[Level.jss] = next[Level.jss]!.copyWith(
      a1: jA1,
      a2: jA2,
      t1: jT1,
      t2: jT2,
      exam: jEx,
    );
    next[Level.sss] = next[Level.sss]!.copyWith(
      a1: sA1,
      a2: sA2,
      t1: sT1,
      t2: sT2,
      exam: sEx,
    );

    if (isCustomAssessment) {
      for (final level in activeLevels) {
        final err = next[level]!.validate();
        if (err != null) return '${levelLabel(level)}: $err';
      }
    }

    final bounds = (cBounds ?? customBounds).trim();
    if (isCustomGrading) {
      final scale = GradeScale.tryParse(bounds);
      if (scale == null) {
        return 'Grade bounds: use the form A1(70-100), B2(60-69), ...';
      }
      final err = scale.validate();
      if (err != null) return 'Grade bounds: $err';
    }

    if (isCustomAssessment) {
      _customSchemes
        ..clear()
        ..addAll(next);
    }
    useCustomAssessment = isCustomAssessment;
    useCustomGrading = isCustomGrading;
    if (isCustomGrading) customBounds = bounds;
    _log('admin', 'Updated grading and assessment setup');
    return null;
  }
}

/// Per-teacher private data. Persisted to teacher_`<username>`.json
class TeacherSession {
  // --- Identity ---
  String username = '';
  String name = 'Staff Member';
  String trcn = '';
  String signatureBase64 = '';
  String photoBase64 = ''; // profile picture (Base64 JPEG)
  String? signatureProof;
  String? pinHash; // not persisted locally, only on server

  // --- Assignments ---
  final List<TeachingAssignment> assignments = [];

  // --- Responsibilities ---
  String? formMasterClass;

  // --- Draft scores (unsubmitted CA) ---
  final Map<String, Map<String, int>> draftScores = {};

  // --- Submitted results (for this teacher) ---
  final List<SubjectResult> mySubjectResults = [];

  // --- Remarks (for own class) ---
  final Map<String, String> formMasterRemarks = {};
  final Map<String, String> houseMasterRemarks = {};
  final Map<String, String> principalRemarks = {};

  // --- Ratings (for own students) ---
  final Map<String, Map<String, String>> ratings = {};

  // --- UI State ---
  UserRole role = UserRole.teacher;
  bool isFormMasterMode = false;
  bool signedIn = false;

  // --- Computed getters ---
  List<String> get assignedSubjects {
    return assignments.map((a) => a.subject).toSet().toList();
  }

  List<Map<String, dynamic>> get myAssignments {
    return assignments
        .map<Map<String, dynamic>>(
          (a) => <String, dynamic>{
            'name': a.subject,
            'class': a.className,
            'students': [], // filled by AppState
          },
        )
        .toList();
  }

  bool get isFormMaster => formMasterClass != null;

  List<Map<String, dynamic>> get formMasterRoster {
    final c = formMasterClass;
    return c == null ? <Map<String, dynamic>>[] : []; // filled by AppState
  }

  // Persistence helpers
  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'name': name,
      'trcn': trcn,
      'signatureBase64': signatureBase64,
      'photoBase64': photoBase64,
      'signatureProof': signatureProof,
      'assignments': [
        for (final a in assignments)
          {'subject': a.subject, 'class': a.className},
      ],
      'formMasterClass': formMasterClass,
      'draftScores': {for (final e in draftScores.entries) e.key: e.value},
      'mySubjectResults': [for (final r in mySubjectResults) _resultToJson(r)],
      'formMasterRemarks': formMasterRemarks,
      'houseMasterRemarks': houseMasterRemarks,
      'principalRemarks': principalRemarks,
      'ratings': ratings,
      'role': role.name,
      'isFormMasterMode': isFormMasterMode,
      'signedIn': signedIn,
    };
  }

  void restoreFrom(Map<String, dynamic> json) {
    username = json['username']?.toString() ?? '';
    name = json['name']?.toString() ?? 'Staff Member';
    trcn = json['trcn']?.toString() ?? '';
    signatureBase64 = json['signatureBase64']?.toString() ?? '';
    photoBase64 = json['photoBase64']?.toString() ?? '';
    signatureProof = json['signatureProof']?.toString();
    formMasterClass = json['formMasterClass']?.toString();

    final assignmentsJson = json['assignments'];
    if (assignmentsJson is List) {
      assignments
        ..clear()
        ..addAll([
          for (final a in assignmentsJson)
            if (a is Map)
              TeachingAssignment(
                a['subject']?.toString() ?? '',
                a['class']?.toString() ?? '',
              ),
        ]);
    }

    final draftScoresJson = json['draftScores'];
    if (draftScoresJson is Map) {
      draftScores
        ..clear()
        ..addAll({
          for (final e in draftScoresJson.entries)
            e.key: Map<String, int>.from(e.value as Map),
        });
    }

    final mySubjectResultsJson = json['mySubjectResults'];
    if (mySubjectResultsJson is List) {
      mySubjectResults
        ..clear()
        ..addAll([for (final r in mySubjectResultsJson) _resultFromJson(r)]);
    }

    formMasterRemarks.clear();
    formMasterRemarks.addAll(
      Map<String, String>.from(json['formMasterRemarks'] ?? {}),
    );
    houseMasterRemarks.clear();
    houseMasterRemarks.addAll(
      Map<String, String>.from(json['houseMasterRemarks'] ?? {}),
    );
    principalRemarks.clear();
    principalRemarks.addAll(
      Map<String, String>.from(json['principalRemarks'] ?? {}),
    );

    final ratingsJson = json['ratings'];
    if (ratingsJson is Map) {
      ratings
        ..clear()
        ..addAll({
          for (final e in ratingsJson.entries)
            e.key: Map<String, String>.from(e.value as Map),
        });
    }

    role = _enumValue(UserRole.values, json['role'], UserRole.teacher);
    isFormMasterMode = json['isFormMasterMode'] == true;
    signedIn = json['signedIn'] == true;
  }

  /// Saves this teacher session to a named store (e.g., teacher_`<username>`.json)
  Future<void> saveToStore(AppStore store) async {
    await store.write(toJson());
  }

  /// Loads this teacher session from a named store
  Future<void> loadFromStore(AppStore store) async {
    final data = await store.read();
    if (data != null) {
      restoreFrom(data);
    }
  }
}

/// In-memory prototype state. Every public method that the screens already
/// call keeps its name; several now return an error message (null = success)
/// instead of failing silently. Credentials are checked locally for the
/// prototype only; the real check moves to the backend.
class AppState extends ChangeNotifier {
  // Composed state
  final SchoolGlobal school = SchoolGlobal();
  TeacherSession? _teacher;
  final SyncService syncService = SyncService();

  TeacherSession get teacher => _teacher ??= TeacherSession();

  // Delegate getters to SchoolGlobal
  String get schoolCode => school.schoolCode;
  set schoolCode(String v) => school.schoolCode = v;
  String get schoolName => school.schoolName;
  set schoolName(String v) => school.schoolName = v;
  SchoolType get schoolType => school.schoolType;
  DateTime get licenseExpiry => school.licenseExpiry;
  set licenseExpiry(DateTime v) => school.licenseExpiry = v;
  String get _adminUsername => school._adminUsername;
  set _adminUsername(String v) => school._adminUsername = v;
  String get _adminPasswordHash => school._adminPasswordHash;
  set _adminPasswordHash(String v) => school._adminPasswordHash = v;
  String get schoolStampBase64 => school.schoolStampBase64;
  set schoolStampBase64(String v) => school.schoolStampBase64 = v;
  String get principalSignatureBase64 => school.principalSignatureBase64;
  set principalSignatureBase64(String v) => school.principalSignatureBase64 = v;
  String? get principalSignatureProof => school.principalSignatureProof;
  set principalSignatureProof(String? v) => school.principalSignatureProof = v;

  bool get isActivated => school.isActivated;
  bool get isLicenseValid => school.isLicenseValid;

  // Delegate getters to TeacherSession
  UserRole get role => teacher.role;
  set role(UserRole v) => teacher.role = v;
  String get name => teacher.name;
  set name(String v) => teacher.name = v;
  String? get _currentUsername =>
      teacher.username.isEmpty ? null : teacher.username;
  set _currentUsername(String? v) => teacher.username = v ?? '';
  bool get isFormMasterMode => teacher.isFormMasterMode;
  set isFormMasterMode(bool v) => teacher.isFormMasterMode = v;
  bool get signedIn => teacher.signedIn;
  set signedIn(bool v) => teacher.signedIn = v;
  int get currentWeek => school.currentWeek;
  set currentWeek(int v) => school.currentWeek = v;
  String get currentSession => school.currentSession;
  set currentSession(String v) => school.currentSession = v;
  String get currentTerm => school.currentTerm;
  set currentTerm(String v) => school.currentTerm = v;
  bool get isSessionActive => school.isSessionActive;
  set isSessionActive(bool v) => school.isSessionActive = v;
  bool get isTermActive => school.isTermActive;
  set isTermActive(bool v) => school.isTermActive = v;

  /// Whether the current teacher needs to complete first-time setup
  bool get isFirstLogin {
    final u = _currentUsername;
    if (u == null) return false;
    final idx = school.teachers.indexWhere((t) => t['username'] == u);
    if (idx == -1) return false;
    return school.teachers[idx]['firstLogin'] == 'true';
  }

  // Delegate getters to SchoolGlobal
  List<Map<String, String>> get teachers => school.teachers;
  List<Map<String, dynamic>> get roster => school.roster;
  List<String> get availableClasses => school.availableClasses;
  List<String> get classBases => school.classBases;
  List<String> armsFor(String base) => school.armsFor(base);
  static String classNameFor(String base, String arm) =>
      SchoolGlobal.classNameFor(base, arm);

  String? addClassArm(String base, String arm) {
    final err = school.addClassArm(base, arm);
    if (err == null) {
      notifyListeners();
    }
    return err;
  }

  String? removeClassArm(String base, String arm) {
    final err = school.removeClassArm(base, arm);
    if (err == null) {
      notifyListeners();
    }
    return err;
  }
  List<Map<String, String>> get academicHistory => school.academicHistory;
  Map<int, Map<String, Map<String, bool?>>> get weeklyAttendance =>
      school.weeklyAttendance;
  Map<String, Map<String, int>> get scoreBook => school.scoreBook;
  List<SubjectResult> get subjectResults => school.subjectResults;
  List<TermResult> get finalizedResults => school.finalizedResults;
  List<TeachingMaterial> get saved => school.saved;
  List<Announcement> get announcements => school.announcements;
  List<ExamTimetable> get timetables => school.timetables;
  List<ActivityEntry> get activityLog => school.activityLog;
  List<String> get subjectCatalog => school.subjectCatalog;
  List<Map<String, dynamic>> get availableSubjects => school.availableSubjects;
  List<String> subjectsForLevel(Level level) => school.subjectsForLevel(level);
  List<String> classesForSubject(String subject) =>
      school.classesForSubject(subject);
  DateTime get termBegins => school.termBegins;
  DateTime get termEnds => school.termEnds;
  int classSize(String className) => school.classSize(className);
  String gradeFor(int total, {String? className}) =>
      school.gradeFor(total, className: className);
  bool isFailGrade(String grade, {String? className}) =>
      school.isFailGrade(grade, className: className);

  // Delegate methods to SchoolGlobal
  List<Map<String, dynamic>> getStudentsByClass(String className) =>
      school.getStudentsByClass(className);
  String? addStudent(
    String studentName,
    String admission, {
    Map<String, dynamic>? details,
    String? className,
  }) {
    final err = school.addStudent(
      studentName,
      admission,
      details: details,
      className: className,
    );
    // Tell the screens (and so the saver) that the roster changed.
    if (err == null) {
      notifyListeners();
    }
    return err;
  }

  void updateStudentRecord(String admissionNo, Map<String, dynamic> updates) {
    school.updateStudentRecord(admissionNo, updates);
    notifyListeners();
  }
  List<String> scopeOptions(ResponsibilityType type) =>
      school.scopeOptions(type);
  List<Map<String, dynamic>> getStudentsByRoleScope(
    ResponsibilityType type,
    String scope,
  ) => school.getStudentsByRoleScope(type, scope);
  String? assignStudentToRoleScope(
    String admission,
    ResponsibilityType type,
    String scope,
  ) => school.assignStudentToRoleScope(admission, type, scope);
  String? removeStudentFromRoleScope(
    String admission,
    ResponsibilityType type,
    String scope,
  ) => school.removeStudentFromRoleScope(admission, type, scope);
  void setFeesStatus(String admission, String status) =>
      school.setFeesStatus(admission, status);
  Set<String> getSelectedStudents(String className, String subjectName) =>
      school.getSelectedStudents(className, subjectName);
  void toggleStudentSelection(
    String className,
    String subjectName,
    String admissionNo,
  ) => school.toggleStudentSelection(className, subjectName, admissionNo);
  void selectAllStudents(String className, String subjectName) =>
      school.selectAllStudents(className, subjectName);
  void setCurrentWeek(int week) {
    school.currentWeek = week;
    notifyListeners();
  }

  void toggleAttendance(int week, String adm, String day) {
    school.toggleAttendance(week, adm, day);
    notifyListeners();
  }

  ({int present, int absent, int unmarked}) attendanceSummary(
    List<Map<String, dynamic>> students, {
    String? day,
  }) => school.attendanceSummary(students, day: day);
  void saveWeekAttendance(int week) {
    school.saveWeekAttendance(week, formMasterRoster);
    notifyListeners();
  }

  Map<String, int> scoresFor(
    String admission,
    String subject,
    String className,
  ) => school.scoresFor(admission, subject, className);
  String? saveScores({
    required String admission,
    required String subject,
    required String className,
    required Map<String, int> scores,
    required bool draft,
  }) {
    final err = school.saveScores(
      admission: admission,
      subject: subject,
      className: className,
      scores: scores,
      draft: draft,
    );
    // Without this nothing told the app to write the scores to disk, so a
    // saved draft only lived in memory until some unrelated change saved it.
    if (err == null) {
      notifyListeners();
    }
    return err;
  }
  List<SubjectResult> resultsFor(
    String admission, {
    bool includeDrafts = true,
  }) => school.resultsFor(admission, includeDrafts: includeDrafts);
  List<PendingSubmission> pendingSubmissions(String className) =>
      school.pendingSubmissions(className);
  int finalizeClass(String className) => school.finalizeClass(className);
  void reopenClass(String className) => school.reopenClass(className);
  TermResult? finalizedResultFor(String admission) =>
      school.finalizedResultFor(admission);
  List<TermResult> historyFor(String admission) => school.historyFor(admission);
  List<Map<String, dynamic>> publishPayloadFor(String className) =>
      school.publishPayloadFor(className);
  String formMasterRemarkFor(String admission) =>
      school.formMasterRemarkFor(admission);
  String houseMasterRemarkFor(String admission) =>
      school.houseMasterRemarkFor(admission);
  String principalRemarkFor(String admission) =>
      school.principalRemarkFor(admission);
  Map<String, String> ratingsFor(String admission) =>
      school.ratingsFor(admission);
  void setRating(String admission, String trait, String grade) =>
      school.setRating(admission, trait, grade);
  void setFormMasterRemark(String admission, String text) =>
      school.setFormMasterRemark(admission, text);
  void setHouseMasterRemark(String admission, String text) =>
      school.setHouseMasterRemark(admission, text);
  void setPrincipalRemark(String admission, String text) =>
      school.setPrincipalRemark(admission, text);
  List<String> subjectListFor(String className) =>
      school.subjectListFor(className);
  // Every change to a class's subject list must tell the app (so screens
  // redraw and the change is saved), otherwise a new subject stays invisible.
  String? setClassSubjects(String className, List<String> subjects) {
    final err = school.setClassSubjects(className, subjects);
    if (err == null) {
      notifyListeners();
    }
    return err;
  }

  String? addClassSubject(String className, String subject) {
    final err = school.addClassSubject(className, subject);
    if (err == null) {
      notifyListeners();
    }
    return err;
  }

  String? removeClassSubject(String className, String subject) {
    final err = school.removeClassSubject(className, subject);
    if (err == null) {
      notifyListeners();
    }
    return err;
  }

  void moveClassSubject(String className, String subject, int delta) {
    school.moveClassSubject(className, subject, delta);
    notifyListeners();
  }
  Map<String, List<double?>> annualScoresFor(String admission) =>
      school.annualScoresFor(admission);
  Map<String, double> annualClassAverages(String className) =>
      school.annualClassAverages(className);
  String? saveGradingSetup({
    required bool isCustomAssessment,
    required bool isCustomGrading,
    int? jA1,
    int? jA2,
    int? jT1,
    int? jT2,
    int? jEx,
    int? sA1,
    int? sA2,
    int? sT1,
    int? sT2,
    int? sEx,
    Map<Level, AssessmentScheme>? schemes,
    String? cBounds,
  }) => school.saveGradingSetup(
    isCustomAssessment: isCustomAssessment,
    isCustomGrading: isCustomGrading,
    jA1: jA1,
    jA2: jA2,
    jT1: jT1,
    jT2: jT2,
    jEx: jEx,
    sA1: sA1,
    sA2: sA2,
    sT1: sT1,
    sT2: sT2,
    sEx: sEx,
    schemes: schemes,
    cBounds: cBounds,
  );
  String? saveSubjectScheme(
    String className,
    String subject,
    AssessmentScheme scheme,
  ) => school.saveSubjectScheme(className, subject, scheme);
  void clearSubjectScheme(String className, String subject) =>
      school.clearSubjectScheme(className, subject);
  void addMaterial(TeachingMaterial material) => school.addMaterial(material);
  void removeMaterial(TeachingMaterial material) =>
      school.removeMaterial(material);
  String? addAnnouncement(
    String title,
    String body, {
    AnnouncementAudience audience = AnnouncementAudience.both,
    String className = '',
  }) => school.addAnnouncement(
    title,
    body,
    audience: audience,
    className: className,
  );
  List<Announcement> announcementsForParent(String childClass) =>
      school.announcementsForParent(childClass);
  List<Announcement> get announcementsForTeachers =>
      school.announcementsForTeachers;
  List<ExamTimetable> get publishedTimetables => school.publishedTimetables;
  List<ExamTimetable> timetablesFor(Set<String> classes) =>
      school.timetablesFor(classes);
  String? firstTimetableClash(List<TimetableEntry> entries) =>
      school.firstTimetableClash(entries);
  String? addTimetable(ExamTimetable timetable) =>
      school.addTimetable(timetable);
  String? publishTimetable(String id) => school.publishTimetable(id);
  void removeTimetable(String id) => school.removeTimetable(id);
  void updateSessionStatus({bool? session, bool? term}) {
    school.updateSessionStatus(session: session, term: term);
    notifyListeners();
  }

  void updateSchool({String? schoolName, String? session, String? term}) {
    school.updateSchool(schoolName: schoolName, session: session, term: term);
    notifyListeners();
  }

  DateTime get sessionBegins => school.sessionBegins;
  DateTime get sessionEnds => school.sessionEnds;
  void setTermDates({DateTime? begin, DateTime? end}) {
    school.setTermDates(begin: begin, end: end);
    notifyListeners();
  }

  void setSessionDates({DateTime? begin, DateTime? end}) {
    school.setSessionDates(begin: begin, end: end);
    notifyListeners();
  }
  void _log(String actor, String action) => school._log(actor, action);
  String? addTeacher(
    String name,
    String username,
    String pin,
    String subject,
    String seat,
  ) => school.addTeacher(name, username, pin, subject, seat);
  void deleteTeacher(int index) => school.deleteTeacher(index);
  String? resetTeacherPin(int index) => school.resetTeacherPin(index);

  ({String? error, List<String> notices}) completeTeacherSetup({
    required String newPin,
    required String newName,
    required String trcn,
    String? signatureBase64,
    required List<TeachingAssignment> assignments,
    List<(ResponsibilityType, String?)> responsibilities = const [],
  }) {
    const none = <String>[];
    final username = _currentUsername;
    if (username == null || username.isEmpty) {
      return (error: 'Log in as a teacher first.', notices: none);
    }

    final idx = school.teachers.indexWhere((t) => t['username'] == username);
    if (idx == -1) {
      return (error: 'Teacher account not found.', notices: none);
    }

    if (!SchoolGlobal.isValidPin(newPin)) {
      return (error: 'PIN must be exactly 4 digits.', notices: none);
    }

    final notices = <String>[];
    if (assignments.isEmpty) {
      notices.add(
        'No teaching assignments added. You can add them later from your dashboard.',
      );
    }
    if (signatureBase64 == null || signatureBase64.isEmpty) {
      notices.add(
        'No signature captured. Required for official result sheets.',
      );
    }

    // Update teacher record in school
    school.teachers[idx]['pinHash'] = _hashPin(newPin);
    school.teachers[idx]['name'] = newName;
    school.teachers[idx]['trcn'] = trcn.isEmpty ? 'Not Provided' : trcn;
    school.teachers[idx]['firstLogin'] = 'false';
    school.teachers[idx]['signatureBase64'] = signatureBase64 ?? '';

    // Update the live teacher session too, so the profile shows it at once
    if (teacher.username == username) {
      teacher.signatureBase64 = signatureBase64 ?? '';
      teacher.trcn = trcn;
      if (newName.isNotEmpty) {
        teacher.name = newName;
      }
    }

    // Sign the signature image if provided
    if (signatureBase64 != null && signatureBase64.isNotEmpty) {
      final imageBytes = base64Decode(signatureBase64);
      unawaited(
        DigitalSignature.sign(
          signerId: username,
          signerName: newName,
          imageBytes: imageBytes,
        ).then((proof) {
          if (proof != null) {
            school.teachers[idx]['signatureProof'] = jsonEncode(proof.toJson());
            if (teacher.username == username) {
              teacher.signatureProof = jsonEncode(proof.toJson());
            }
            notifyListeners();
            unawaited(saveCurrentTeacherSession());
          }
        }),
      );
    }

    // Store assignments
    school._assignments[username] = List<TeachingAssignment>.from(assignments);

    // Refresh the live teacher session so the dashboard sees them right away
    teacher.assignments
      ..clear()
      ..addAll(assignments);

    // Handle responsibilities
    for (final (type, scope) in responsibilities) {
      school._applyClaim(
        username,
        type,
        scope,
        actor: username,
        override: false,
      );
    }
    school._syncLabel(username);
    _refreshFormMasterClass();

    // Update teacher's private session data
    _log(username, 'Completed first-time setup');

    notifyListeners();
    unawaited(saveCurrentTeacherSession());
    return (error: null, notices: notices);
  }

  List<Responsibility> responsibilitiesOf(String username) =>
      school.responsibilitiesOf(username);
  String? responsibilityHolder(ResponsibilityType type, String scope) =>
      school.responsibilityHolder(type, scope);
  /// The class this signed-in teacher is Form Master of (null when none).
  void _refreshFormMasterClass() {
    String? c;
    for (final r in school.responsibilitiesOf(teacher.username)) {
      if (r.type == ResponsibilityType.formMaster) {
        c = r.scope;
        break;
      }
    }
    teacher.formMasterClass = c;
  }

  /// A signed-in teacher claims a responsibility for themselves. (The school
  /// object cannot do this: it does not know who is signed in, and always
  /// answered "Log in as a teacher first".)
  ClaimResult claimResponsibility(ResponsibilityType type, {String? scope}) {
    final u = teacher.username;
    if (!signedIn || role != UserRole.teacher || u.isEmpty) {
      return const ClaimResult.failure('Log in as a teacher first.');
    }
    final result = school._applyClaim(
      u,
      type,
      scope,
      actor: u,
      override: false,
    );
    if (result.ok) {
      _refreshFormMasterClass();
      notifyListeners();
      unawaited(saveNow());
    }
    return result;
  }
  ClaimResult adminAssignResponsibility(
    String username,
    ResponsibilityType type, {
    String? scope,
  }) => school.adminAssignResponsibility(username, type, scope: scope);
  bool releaseResponsibility(
    String username,
    ResponsibilityType type, {
    String? scope,
  }) {
    final removed = school.releaseResponsibility(username, type, scope: scope);
    if (removed) {
      if (username == teacher.username) {
        _refreshFormMasterClass();
      }
      notifyListeners();
      unawaited(saveNow());
    }
    return removed;
  }
  ClaimResult updateTeacherRole(int index, String newRole, {String? scope}) =>
      school.updateTeacherRole(index, newRole, scope: scope);

  // Delegate grading config to SchoolGlobal
  bool get useCustomAssessment => school.useCustomAssessment;
  set useCustomAssessment(bool v) => school.useCustomAssessment = v;
  bool get useCustomGrading => school.useCustomGrading;
  set useCustomGrading(bool v) => school.useCustomGrading = v;
  String get waecBounds => school.waecBounds;
  String get customBounds => school.customBounds;
  set customBounds(String v) => school.customBounds = v;
  List<Level> get activeLevels => school.activeLevels;

  AssessmentScheme schemeFor(Level level) => school.schemeFor(level);
  AssessmentScheme schemeForClass(String className) =>
      school.schemeForClass(className);
  AssessmentScheme schemeForSubject(String className, String subject) =>
      school.schemeForSubject(className, subject);
  bool hasCustomScheme(String className, String subject) =>
      school.hasCustomScheme(className, subject);

  int get activeJssA1 => schemeFor(Level.jss).a1;
  int get activeJssA2 => schemeFor(Level.jss).a2;
  int get activeJssT1 => schemeFor(Level.jss).t1;
  int get activeJssT2 => schemeFor(Level.jss).t2;
  int get activeJssExam => schemeFor(Level.jss).exam;
  int get activeSsA1 => schemeFor(Level.sss).a1;
  int get activeSsA2 => schemeFor(Level.sss).a2;
  int get activeSsT1 => schemeFor(Level.sss).t1;
  int get activeSsT2 => schemeFor(Level.sss).t2;
  int get activeSsExam => schemeFor(Level.sss).exam;

  GradeScale scaleFor(Level level) => school.scaleFor(level);

  // Delegate to TeacherSession
  List<String> get assignedSubjects => teacher.assignedSubjects;
  List<Map<String, dynamic>> get myAssignments => teacher.myAssignments;
  bool get isFormMaster => teacher.isFormMaster;
  String? get formMasterClass => teacher.formMasterClass;
  List<Map<String, dynamic>> get formMasterRoster {
    final c = teacher.formMasterClass;
    return c == null ? <Map<String, dynamic>>[] : school.getStudentsByClass(c);
  }

  String get teacherUsername => teacher.username;
  String get teacherTrcn => teacher.trcn;
  String get teacherSignatureBase64 => teacher.signatureBase64;

  /// Profile picture (Base64 JPEG) of whoever is signed in; '' when none.
  String get profilePhotoBase64 =>
      role == UserRole.admin ? school.adminPhotoBase64 : teacher.photoBase64;

  void updateProfilePhoto(String value) {
    if (role == UserRole.admin) {
      school.adminPhotoBase64 = value;
      notifyListeners();
      unawaited(saveNow());
      return;
    }
    teacher.photoBase64 = value;
    final i = _myDirectoryIndex;
    if (i != -1) {
      school.teachers[i]['photoBase64'] = value;
    }
    notifyListeners();
    unawaited(saveCurrentTeacherSession());
  }

  int get _myDirectoryIndex => teacher.username.isEmpty
      ? -1
      : school.teachers.indexWhere((t) => t['username'] == teacher.username);

  /// Saves the signature on the live session AND in the staff directory (the
  /// copy the results compiler reads), then writes both to disk.
  void updateTeacherSignature(String value) {
    teacher.signatureBase64 = value;
    final i = _myDirectoryIndex;
    if (i != -1) {
      school.teachers[i]['signatureBase64'] = value;
    }
    notifyListeners();
    unawaited(saveCurrentTeacherSession());

    // Sign the signature image if provided
    if (value.isNotEmpty) {
      final imageBytes = base64Decode(value);
      unawaited(
        DigitalSignature.sign(
          signerId: teacher.username,
          signerName: teacher.name,
          imageBytes: imageBytes,
        ).then((proof) {
          if (proof != null) {
            final proofJson = jsonEncode(proof.toJson());
            school.teachers[i]['signatureProof'] = proofJson;
            teacher.signatureProof = proofJson;
            notifyListeners();
            unawaited(saveCurrentTeacherSession());
          }
        }),
      );
    } else {
      // Clear proof when signature is removed
      if (i != -1) {
        school.teachers[i]['signatureProof'] = '';
      }
      teacher.signatureProof = null;
      notifyListeners();
      unawaited(saveCurrentTeacherSession());
    }
  }

  /// Saves the TRCN on the live session and in the staff directory.
  void updateTeacherTrcn(String value) {
    final v = value.trim();
    teacher.trcn = v;
    final i = _myDirectoryIndex;
    if (i != -1) {
      school.teachers[i]['trcn'] = v.isEmpty ? 'Not Provided' : v;
    }
    notifyListeners();
    unawaited(saveCurrentTeacherSession());
  }

  /// Signature saved for a teacher account ('' when none was captured).
  String teacherSignatureFor(String username) {
    final i = school.teachers.indexWhere((t) => t['username'] == username);
    if (i == -1) return '';
    return (school.teachers[i]['signatureBase64'] ?? '').toString();
  }

  /// Signature of whoever teaches [subject] in [className] ('' when none).
  /// For the signature column of the results compiler.
  String subjectTeacherSignature(String className, String subject) {
    for (final e in school._assignments.entries) {
      final teaches = e.value.any(
        (a) => a.subject == subject && a.className == className,
      );
      if (teaches) {
        final sig = teacherSignatureFor(e.key);
        if (sig.isNotEmpty) return sig;
      }
    }
    return '';
  }

  /// Username of whoever teaches [subject] in [className] (null when none).
  String? subjectTeacherUsername(String className, String subject) {
    for (final e in school.assignments.entries) {
      final teaches = e.value.any(
        (a) => a.subject == subject && a.className == className,
      );
      if (teaches) return e.key;
    }
    return null;
  }

  /// The staff directory is the master copy of a teacher's TRCN and
  /// signature. A private session file, or a sync from the server, may carry
  /// older (or empty) values, so after loading either one this puts the
  /// directory values back on the live session and fills any gap the other way.
  void _hydrateTeacherIdentity(String username) {
    final i = school.teachers.indexWhere((t) => t['username'] == username);
    if (i == -1) return;
    final rec = school.teachers[i];
    final dirSig = (rec['signatureBase64'] ?? '').toString();
    if (dirSig.isNotEmpty) {
      teacher.signatureBase64 = dirSig;
    } else if (teacher.signatureBase64.isNotEmpty) {
      rec['signatureBase64'] = teacher.signatureBase64;
    }
    final dirProof = (rec['signatureProof'] ?? '').toString();
    if (dirProof.isNotEmpty) {
      teacher.signatureProof = dirProof;
    } else if (teacher.signatureProof != null && teacher.signatureProof!.isNotEmpty) {
      rec['signatureProof'] = teacher.signatureProof!;
    }
    final dirTrcn = (rec['trcn'] ?? '').toString();
    if (dirTrcn.isNotEmpty && dirTrcn != 'Not Provided') {
      teacher.trcn = dirTrcn;
    } else if (teacher.trcn.isNotEmpty) {
      rec['trcn'] = teacher.trcn;
    }
    final dirPhoto = (rec['photoBase64'] ?? '').toString();
    if (dirPhoto.isNotEmpty) {
      teacher.photoBase64 = dirPhoto;
    } else if (teacher.photoBase64.isNotEmpty) {
      rec['photoBase64'] = teacher.photoBase64;
    }
  }
  void updateOfficialAssets({
    required String stampBase64,
    required String principalSignatureBase64,
  }) {
    school.updateOfficialAssets(
      stampBase64: stampBase64,
      principalSignatureBase64: principalSignatureBase64,
    );
    notifyListeners();
  }

  void toggleFormMasterMode() {
    teacher.isFormMasterMode = !teacher.isFormMasterMode;
    notifyListeners();
  }

  // --- Digital Signature Verification ---
  final Map<String, bool> _sigVerified = {};

  /// Returns true if the signature for [signerId] has been verified.
  bool isSignatureVerified(String signerId) => _sigVerified[signerId] ?? false;

  /// Re-verifies all stored signatures and updates the verification map.
  /// Call after restore, after login, and after sync.
  Future<void> refreshSignatureVerification() async {
    final verified = <String, bool>{};

    // Verify teacher signatures
    for (final teacher in school.teachers) {
      final username = teacher['username']?.toString() ?? '';
      final sigBase64 = teacher['signatureBase64']?.toString() ?? '';
      final proofJson = teacher['signatureProof']?.toString() ?? '';
      if (username.isNotEmpty && sigBase64.isNotEmpty && proofJson.isNotEmpty) {
        try {
          final proof = SignatureProof.fromJson(jsonDecode(proofJson));
          final imageBytes = base64Decode(sigBase64);
          final ok = await DigitalSignature.verify(
            proof: proof,
            signerId: username,
            imageBytes: imageBytes,
          );
          verified[username] = ok;
        } catch (_) {
          verified[username] = false;
        }
      }
    }

    // Verify principal signature
    final principalSig = principalSignatureBase64;
    final principalProof = principalSignatureProof;
    if (principalSig.isNotEmpty && principalProof != null && principalProof.isNotEmpty) {
      try {
        final proof = SignatureProof.fromJson(jsonDecode(principalProof));
        final imageBytes = base64Decode(principalSig);
        final ok = await DigitalSignature.verify(
          proof: proof,
          signerId: 'principal',
          imageBytes: imageBytes,
        );
        verified['principal'] = ok;
      } catch (_) {
        verified['principal'] = false;
      }
    }

    _sigVerified
      ..clear()
      ..addAll(verified);
    notifyListeners();
  }

  /// Returns a caption string like `Digitally signed - <name>, <d/m/yyyy> - <code>`
  /// only if the signature is verified; otherwise returns null.
  String? signatureCaptionFor(String? signerId) {
    if (signerId == null || !isSignatureVerified(signerId)) return null;

    if (signerId == 'principal') {
      final proofJson = principalSignatureProof;
      if (proofJson == null || proofJson.isEmpty) return null;
      try {
        final proof = SignatureProof.fromJson(jsonDecode(proofJson));
        final date = DateTime.parse(proof.signedAt);
        return 'Digitally signed - ${proof.signerName}, ${date.day}/${date.month}/${date.year} - ${proof.code}';
      } catch (_) {
        return null;
      }
    }

    // Teacher
    final idx = school.teachers.indexWhere((t) => t['username'] == signerId);
    if (idx == -1) return null;
    final proofJson = school.teachers[idx]['signatureProof']?.toString() ?? '';
    if (proofJson.isEmpty) return null;
    try {
      final proof = SignatureProof.fromJson(jsonDecode(proofJson));
      final date = DateTime.parse(proof.signedAt);
      return 'Digitally signed - ${proof.signerName}, ${date.day}/${date.month}/${date.year} - ${proof.code}';
    } catch (_) {
      return null;
    }
  }

  void updateName(String value) {
    if (value.trim().isNotEmpty) {
      teacher.name = value.trim();
      final i = _myDirectoryIndex;
      if (i != -1) {
        school.teachers[i]['name'] = teacher.name;
      }
      notifyListeners();
    }
  }

  // --- Vendor provisioning ---
  void applyVendorProvisioning({
    required String code,
    required String schoolName,
    required SchoolType type,
    required String adminUsername,
    required String adminPassword,
    required DateTime licenseExpiry,
  }) {
    school.schoolCode = code.trim().toUpperCase();
    school.schoolName = schoolName.trim();
    school._schoolType = type;
    school._adminUsername = adminUsername.trim().toLowerCase();
    school._adminPasswordHash = _hashPin(adminPassword);
    school.licenseExpiry = licenseExpiry;
    notifyListeners();
  }

  // --- Activate this device ---
  void activate({
    required String code,
    required String name,
    required SchoolType type,
    required DateTime expiresAt,
    required String adminUsername,
    required String adminPin,
  }) {
    final next = code.trim().toUpperCase();
    if (school.schoolCode.isNotEmpty &&
        school.schoolCode.toUpperCase() != next) {
      _clearWorkingCopy();
      school.activityLog.insert(
        0,
        ActivityEntry(DateTime.now(), 'system', 'Switched to school $next'),
      );
    }
    school.schoolCode = next;
    school.schoolName = name.trim().isEmpty ? school.schoolCode : name.trim();
    school._schoolType = type;
    school._adminUsername = adminUsername.trim().toLowerCase();
    if (adminPin.isNotEmpty) school._adminPasswordHash = _hashPin(adminPin);
    school.licenseExpiry = expiresAt;
    notifyListeners();
  }

  // --- Clear everything that belongs to a school, keeping device settings ---
  void _clearWorkingCopy() {
    school.teachers.clear();
    school._book.clear();
    school._assignments.clear();
    school.roster.clear();
    school.selectedStudentsBySubject.clear();
    school.weeklyAttendance.clear();
    school.attendanceArchive.clear();
    school.weekArchive.clear();
    school.scoreBook.clear();
    school.subjectResults.clear();
    school.finalizedResults.clear();
    school._ratings.clear();
    school._formMasterRemarks.clear();
    school._houseMasterRemarks.clear();
    school._principalRemarks.clear();
    school.saved.clear();
    school.announcements.clear();
    school._classSubjects.clear();
    school._subjectSchemes.clear();
    school.classArms.clear();
    school.schoolStampBase64 = '';
    school.principalSignatureBase64 = '';
    school.adminPhotoBase64 = '';
    school.currentWeek = 1;
    teacher.isFormMasterMode = false;
    teacher.username = '';
    teacher.signedIn = false;
  }

  // --- Sign in as ---
  void signInAs({
    required String username,
    required String displayName,
    required UserRole role,
  }) {
    teacher.role = role;
    teacher.username = role == UserRole.admin ? '' : username;
    teacher.name = displayName.trim().isEmpty ? username : displayName;
    teacher.signedIn = true;
    teacher.isFormMasterMode = false;
    notifyListeners();
  }

  // --- SHA-256 helpers ---
  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static String _hashPin(String pin) {
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final digest = sha256.convert([...salt, ...utf8.encode(pin)]);
    return 'sha256:${_hex(salt)}:${digest.toString()}';
  }

  static bool _pinMatches(String pin, String? stored) {
    if (stored == null || stored.isEmpty) return false;
    final parts = stored.split(':');
    if (parts.length != 3) return false;
    try {
      final salt = [
        for (var i = 0; i < parts[1].length; i += 2)
          int.parse(parts[1].substring(i, i + 2), radix: 16),
      ];
      return sha256.convert([...salt, ...utf8.encode(pin)]).toString() ==
          parts[2];
    } catch (_) {
      return false;
    }
  }

  // --- Login protection ---
  static const int maxLoginAttempts = 5;
  static const Duration lockDuration = Duration(minutes: 1);
  final Map<String, _LoginAttempts> _attempts = {};

  String? _gate(String key) {
    if (!school.isLicenseValid) {
      return 'This school\'s license has expired. Contact your vendor.';
    }
    final until = _attempts[key]?.lockedUntil;
    if (until != null && DateTime.now().isBefore(until)) {
      return 'Too many attempts. Try again in ${until.difference(DateTime.now()).inSeconds + 1} seconds.';
    }
    return null;
  }

  void _recordFailure(String key) {
    final a = _attempts.putIfAbsent(key, () => _LoginAttempts());
    a.failures++;
    if (a.failures >= maxLoginAttempts) {
      a.lockedUntil = DateTime.now().add(lockDuration);
      a.failures = 0;
    }
  }

  bool _codeMatches(String code) =>
      code.trim().toUpperCase() == school.schoolCode.toUpperCase();

  // --- Login Admin ---
  Future<AuthResult> loginAdmin({
    required String schoolCode,
    required String username,
    required String password,
  }) async {
    final u = username.trim().toLowerCase();
    final key = 'admin|${schoolCode.trim().toUpperCase()}|$u';
    final blocked = _gate(key);
    if (blocked != null) return AuthResult.fail(blocked);
    if (!(_codeMatches(schoolCode) &&
        u == school._adminUsername &&
        _pinMatches(password, school._adminPasswordHash))) {
      _recordFailure(key);
      return const AuthResult.fail(
        'Incorrect school code, username or password.',
      );
    }
    _attempts.remove(key);
    _currentUsername = null;
    role = UserRole.admin;
    name = 'School Administrator';
    isFormMasterMode = false;
    signedIn = true;
    _log('admin', 'Administrator signed in');
    notifyListeners();
    unawaited(refreshSignatureVerification());
    return const AuthResult.ok();
  }

  // --- Login Teacher ---
  Future<AuthResult> loginTeacher({
    required String schoolCode,
    required String username,
    required String pin,
  }) async {
    final u = username.trim().toLowerCase();
    final key = 'teacher|${schoolCode.trim().toUpperCase()}|$u';
    final blocked = _gate(key);
    if (blocked != null) return AuthResult.fail(blocked);
    final idx = school.teachers.indexWhere((t) => t['username'] == u);
    if (!(_codeMatches(schoolCode) &&
        idx != -1 &&
        _pinMatches(pin, school.teachers[idx]['pinHash']))) {
      _recordFailure(key);
      return const AuthResult.fail('Incorrect school code, username or PIN.');
    }
    _attempts.remove(key);
    teacher.username = u;
    teacher.role = UserRole.teacher;
    teacher.name = school.teachers[idx]['name']!;
    teacher.isFormMasterMode = false;
    teacher.signedIn = true;

    // Load teacher's assignments and form master class
    teacher.assignments
      ..clear()
      ..addAll(school._assignments[u] ?? []);
    _refreshFormMasterClass();

    // Another teacher may have used this phone before: start from a clean
    // identity so their signature, TRCN or picture can never carry over.
    teacher.trcn = '';
    teacher.signatureBase64 = '';
    teacher.signatureProof = null;
    teacher.photoBase64 = '';

    // Load teacher's private data from per-teacher store
    if (_store != null) {
      _teacherStore = _store!.named(DemoMode.scoped('teacher_$u.json'));
      await teacher.loadFromStore(_teacherStore!);
    }
    _hydrateTeacherIdentity(u);

    // Sync teacher data from server if sync is configured
    if (syncService.signedIn &&
        syncService.role == 'teacher' &&
        syncService.currentTeacherUsername == u) {
      try {
        await syncService.syncTeacherData();
      } catch (_) {
        // Sync failed silently; local data takes precedence
      }
    }

    _hydrateTeacherIdentity(u);
    unawaited(_saveResumeSession());
    notifyListeners();
    unawaited(refreshSignatureVerification());
    return const AuthResult.ok();
  }

  // --- Logout ---
  void logout() async {
    // Push teacher's private data to server before clearing
    if (syncService.signedIn &&
        syncService.role == 'teacher' &&
        syncService.currentTeacherUsername.isNotEmpty) {
      try {
        await syncService.syncTeacherData();
      } catch (_) {
        // Sync failed silently; local save still happens
      }
    }

    // Save teacher's private data to local store
    if (_teacherStore != null && teacher.username.isNotEmpty) {
      await teacher.saveToStore(_teacherStore!);
    }
    teacher.username = '';
    teacher.isFormMasterMode = false;
    teacher.signedIn = false;
    teacher.assignments.clear();
    teacher.formMasterClass = null;
    _teacherStore = null;
    // Also unlock the app so lock screen dismisses and navigation can transition to login
    _isLocked = false;
    _lockTimer?.cancel();
    _lockTimer = null;
    await _saveResumeSession();
    notifyListeners();
  }

  // --- App Lock (auto-lock on background/inactivity) ---
  /// Default lock timeout: 2 minutes of inactivity or when app goes to background
  static const Duration defaultLockTimeout = Duration(minutes: 2);
  Duration _lockTimeout = defaultLockTimeout;
  DateTime? _lastActiveTime;
  bool _isLocked = false;
  Timer? _lockTimer;

  Duration get lockTimeout => _lockTimeout;
  set lockTimeout(Duration v) {
    _lockTimeout = v;
    notifyListeners();
  }

  bool get isLocked => _isLocked;

  /// Called when user interacts with the app to reset the inactivity timer
  void recordActivity() {
    _lastActiveTime = DateTime.now();
    _startLockTimer();
  }

  /// Start (or restart) the periodic auto-lock timer.
  void _startLockTimer() {
    _lockTimer?.cancel();
    _lockTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (shouldAutoLock) {
        lockApp();
      }
    });
  }

  /// Lock the app immediately (e.g., when going to background)
  void lockApp() {
    if (signedIn && !_isLocked) {
      _isLocked = true;
      notifyListeners();
    }
  }

  /// Check if lock timeout has been exceeded
  bool get shouldAutoLock {
    if (!signedIn || _isLocked || _lastActiveTime == null) return false;
    return DateTime.now().difference(_lastActiveTime!) > _lockTimeout;
  }

  /// Attempt to unlock with PIN (teacher) or password (admin)
  Future<AuthResult> unlock({required String pinOrPassword}) async {
    if (!_isLocked) return const AuthResult.ok();

    if (role == UserRole.teacher) {
      // Verify teacher PIN against stored hash
      final u = teacher.username;
      final idx = school.teachers.indexWhere((t) => t['username'] == u);
      if (idx != -1 &&
          _pinMatches(pinOrPassword, school.teachers[idx]['pinHash'])) {
        _isLocked = false;
        _lastActiveTime = DateTime.now();
        notifyListeners();
        return const AuthResult.ok();
      }
      return const AuthResult.fail('Incorrect PIN.');
    } else if (role == UserRole.admin) {
      // Verify admin password
      if (_pinMatches(pinOrPassword, school._adminPasswordHash)) {
        _isLocked = false;
        _lastActiveTime = DateTime.now();
        notifyListeners();
        return const AuthResult.ok();
      }
      return const AuthResult.fail('Incorrect password.');
    }
    return const AuthResult.fail('Unable to unlock.');
  }

  // --- Behaviour traits ---
  static const behaviourTraits = [
    'Punctuality',
    'Attendance in Class',
    'Attentiveness in Class',
    'Carrying out Assignments',
    'Participation in school',
    'Neatness',
    'Honesty',
    'Self Control',
    'Relationship with others',
    'Helping others',
    'Games - Sports',
    'Handling of Tools, Lab & Workshop',
  ];

  // --- Rating grades ---
  static const ratingGrades = ['-', 'A', 'B', 'C', 'D', 'E'];
  static const ratingKey =
      'A = Excellent\nB = Good\nC = Fair\nD = Poor\nE = Very Poor';

  // --- Predefined remark options ---
  static const formMasterRemarkOptions = [
    'Excellent progress this term',
    'Very good effort and improvement',
    'Good progress, keep it up',
    'Satisfactory performance',
    'Needs to apply more effort',
    'Capable of better results',
    'Should concentrate more in class',
    'Needs to complete assignments on time',
    'Shows great potential',
    'Consistent and hardworking',
    'Active participant in lessons',
    'Well behaved and respectful',
    'Needs to improve attendance',
    'Should ask questions when unclear',
    'Good teamwork and leadership',
    'Organised and punctual',
    'Needs to improve handwriting',
    'Should revise more at home',
    'Promising academic ability',
    'Maintains good standard',
  ];

  static const houseMasterRemarkOptions = [
    'Excellent conduct in the hostel',
    'Well behaved and cooperative',
    'Keeps dormitory clean and tidy',
    'Respectful to house staff and peers',
    'Participates well in house activities',
    'Good time management',
    'Needs to improve punctuality',
    'Should keep surroundings neater',
    'Needs better self-discipline',
    'Friendly and helpful to others',
    'Follows house rules well',
    'Needs to be more responsible',
    'Exemplary hostel behaviour',
    'Shows leadership in the house',
    'Should improve personal hygiene',
  ];

  static const principalRemarkOptions = [
    'Outstanding character and academics',
    'A credit to the school',
    'Very good overall performance',
    'Good progress, recommended for promotion',
    'Satisfactory — promoted to next class',
    'Needs to work harder for promotion',
    'Conditionally promoted — improve next term',
    'Disciplined and well mannered',
    'Shows leadership qualities',
    'Active in extracurricular activities',
    'Should improve attendance and punctuality',
    'Needs closer supervision',
    'Capable of excellence with more effort',
    'Well rounded student',
    'Recommended for honours/awards',
    'Should focus on character development',
  ];

  // --- Persistence ---
  AppStore? _store;
  AppStore? _teacherStore; // Per-teacher private store
  bool _persistQueued = false;

  // --- Load/save ---
  Future<void> restore(AppStore store) async {
    try {
      final data = await store.read();
      if (data != null) restoreFrom(data);
    } catch (_) {
      // Storage unavailable or a file from an older build: start on the seeds.
    }
    _store = store;
    await _resumeLockedSession(store);
    await refreshSignatureVerification();
    notifyListeners();
  }

  /// A reopened app must not drop a signed-in user onto the login screen or
  /// straight into the dashboard: the previous session comes back LOCKED, and
  /// the lock screen asks for the PIN (teacher) or password (admin).
  Future<void> _resumeLockedSession(AppStore store) async {
    try {
      if (!signedIn) {
        // Admin sessions come back with the main file; a teacher's session is
        // remembered in its own small file.
        final r = await store.named(DemoMode.scoped('session_resume.json')).read();
        if (r != null && r['signedIn'] == true && r['role'] == 'teacher') {
          final u = (r['username'] ?? '').toString();
          final idx = school.teachers.indexWhere((t) => t['username'] == u);
          if (u.isNotEmpty && idx != -1) {
            teacher.role = UserRole.teacher;
            teacher.username = u;
            teacher.name = school.teachers[idx]['name']!;
            teacher.isFormMasterMode = false;
            teacher.signedIn = true;
            teacher.assignments
              ..clear()
              ..addAll(school._assignments[u] ?? []);
            _refreshFormMasterClass();
            teacher.trcn = '';
            teacher.signatureBase64 = '';
            teacher.signatureProof = null;
            teacher.photoBase64 = '';
            _teacherStore = store.named(DemoMode.scoped('teacher_$u.json'));
            await teacher.loadFromStore(_teacherStore!);
            _hydrateTeacherIdentity(u);
          }
        }
      }
      if (signedIn) {
        _isLocked = true;
        _lastActiveTime = DateTime.now();
      }
    } catch (_) {
      // No saved session: the app simply opens on the normal start screen.
    }
  }

  /// Remembers which teacher was signed in, so the app can reopen locked.
  Future<void> _saveResumeSession() async {
    final store = _store;
    if (store == null) return;
    try {
      await store.named(DemoMode.scoped('session_resume.json')).write(<String, dynamic>{
        'signedIn': signedIn,
        'role': role.name,
        'username': role == UserRole.teacher ? teacher.username : '',
      });
    } catch (_) {
      // Not being able to remember the session only means a normal login.
    }
  }

  // --- Save now ---
  Future<void> saveNow() async {
    final store = _store;
    if (store == null) return;
    await store.write(toJson());
    await _saveResumeSession();
    final ts = _teacherStore;
    if (ts != null && teacher.username.isNotEmpty) {
      await teacher.saveToStore(ts);
    }
    // If we have a teacher session, also mark their data as changed for sync
    if (role == UserRole.teacher && _currentUsername != null) {
      syncService.markTeacherDataChanged();
    }
  }

  /// Saves current teacher's private data to their per-teacher store
  Future<void> saveCurrentTeacherSession() async {
    if (_teacherStore != null && teacher.username.isNotEmpty) {
      await teacher.saveToStore(_teacherStore!);
    }
    // Also mark teacher data as changed for server sync
    syncService.markTeacherDataChanged();
  }

  // --- Coalesce bursts ---
  void _schedulePersist() {
    final store = _store;
    if (store == null || _persistQueued) return;
    _persistQueued = true;
    Future<void>.delayed(const Duration(milliseconds: 400), () async {
      _persistQueued = false;
      try {
        await store.write(toJson());
      } catch (_) {
        // Losing one write is better than crashing the screen the user is on;
        // the next change retries.
      }
    });
  }

  Map<String, dynamic> toJson() => _appStateToJson(this);

  void restoreFrom(Map<String, dynamic> json) => _appStateFromJson(this, json);

  @override
  void notifyListeners() {
    super.notifyListeners();
    _schedulePersist();
  }

  // --- Construction ---

  AppState();

  factory AppState.demo() => AppState()..loadDemo();

  void loadDemo() {
    schoolCode = 'TAD-0001';
    schoolName = "Teacher's Aid Demo School";
    school._schoolType = SchoolType.secondary;
    licenseExpiry = DateTime.now().add(const Duration(days: 45));
    _adminUsername = 'admin';
    _adminPasswordHash = _hashPin('admin123');

    school.teachers
      ..clear()
      ..addAll([
        {
          'name': 'Alex Morgan',
          'username': 'alex.morgan',
          'pinHash': _hashPin('1234'),
          'subject': 'Not set yet',
          'trcn': 'TRCN/2019/00123',
          'seat': '001',
          'responsibility': 'Subject Teacher',
          'firstLogin': 'true',
        },
        {
          'name': 'Grace Okafor',
          'username': 'grace.okafor',
          'pinHash': _hashPin('5678'),
          'subject': 'Not set yet',
          'trcn': 'Not Provided',
          'seat': '002',
          'responsibility': 'Subject Teacher',
          'firstLogin': 'true',
        },
        {
          'name': 'Daniel Yusuf',
          'username': 'daniel.yusuf',
          'pinHash': _hashPin('9012'),
          'subject': 'Not set yet',
          'trcn': 'TRCN/2021/00456',
          'seat': '003',
          'responsibility': 'Subject Teacher',
          'firstLogin': 'true',
        },
      ]);

    school._book.clear();
    school._book.claim(
      'alex.morgan',
      ResponsibilityType.formMaster,
      scope: 'JSS 1A',
    );
    for (final t in school.teachers) {
      school._syncLabel(t['username']!);
    }

    school.roster
      ..clear()
      ..addAll([
        SchoolGlobal._studentRecord(
          name: 'Ada Obi',
          admission: 'JSS/26/001',
          className: 'JSS 1A',
          studentId: 'STU001',
          username: 'ada.obi',
          pin: '1234',
          gender: 'Female',
          dob: '12/05/2014',
          parent: 'Mr. Obi - 08012345678',
          father: 'Mr. Obi',
          whatsapp: '08012345678',
          address: 'Jos, Plateau State',
          house: 'Red House',
          socialClub: 'JETS Club',
          feesStatus: 'Paid',
        ),
        SchoolGlobal._studentRecord(
          name: 'Bola Adeyemi',
          admission: 'JSS/26/002',
          className: 'JSS 1A',
          studentId: 'STU002',
          username: 'bola.adeyemi',
          pin: '1234',
          gender: 'Male',
          dob: '23/09/2013',
          parent: 'Mrs. Adeyemi - 08087654321',
          father: 'Mr. Adeyemi',
          whatsapp: '08087654321',
          address: 'Jos, Plateau State',
          house: 'Blue House',
          socialClub: 'Debate Club',
          feesStatus: 'Owing',
        ),
        SchoolGlobal._studentRecord(
          name: 'Chidi Okonkwo',
          admission: 'JSS/26/003',
          className: 'JSS 1A',
          studentId: 'STU003',
          username: 'chidi.okonkwo',
          pin: '1234',
          gender: 'Male',
          dob: '05/01/2014',
          parent: 'Mr. Okonkwo - 08055555555',
          father: 'Mr. Okonkwo',
          whatsapp: '08055555555',
          address: 'Jos, Plateau State',
          house: 'Green House',
          socialClub: 'Sports Club',
          feesStatus: 'Owing',
          present: false,
        ),
        SchoolGlobal._studentRecord(
          name: 'Musa Ibrahim',
          admission: 'JSS/26/004',
          className: 'JSS 1A',
          studentId: 'STU004',
          username: 'musa.ibrahim',
          pin: '1234',
          gender: 'Male',
          dob: '18/11/2014',
          parent: 'Alhaji Ibrahim - 08099999999',
          father: 'Alhaji Ibrahim',
          whatsapp: '08099999999',
          address: 'Jos, Plateau State',
          house: 'Yellow House',
          socialClub: 'Math Club',
          feesStatus: 'Paid',
        ),
      ]);

    school.saved
      ..clear()
      ..add(
        TeachingMaterial(
          title: 'Introduction to Fractions',
          subject: 'Mathematics',
          className: 'JSS 1A',
          topic: 'Fractions',
          kind: MaterialKind.lessonNote,
          content: 'A fraction represents a part of a whole...',
        ),
      );

    school.announcements
      ..clear()
      ..add(
        Announcement(
          title: 'Mid-Term Break Approaching',
          body: 'Please ensure all CA scores are uploaded before Friday.',
          date: 'Today, 08:00 AM',
        ),
      );

    school.academicHistory
      ..clear()
      ..addAll([
        {'session': '2025/2026', 'term': 'Third Term', 'status': 'Archived'},
        {'session': '2025/2026', 'term': 'Second Term', 'status': 'Archived'},
        {'session': '2025/2026', 'term': 'First Term', 'status': 'Archived'},
      ]);

    for (final s in school.roster) {
      school._ensureWeekData(1, s['admission'].toString());
    }
    notifyListeners();
  }

  // Sync hooks
  Future<void> Function(Announcement announcement)? onAnnouncementPublished;
  Future<String?> Function(ExamTimetable timetable)? onTimetablePublished;

  Future<void> Function(String name, String username, String pin, String trcn)?
  onTeacherCreated;
  Future<void> Function(String username, String newPin)? onTeacherPinReset;
}

final appState = AppState();
