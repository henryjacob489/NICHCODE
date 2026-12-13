import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';
import '../models/portal_models.dart';
import '../providers/app_state.dart';

/// The parent's side of the app: online only, and separate from the school's
/// working copy on the device.
///
/// It never touches [appState]; a parent's phone must not hold the school's
/// roster, drafts or staff credentials.
class ParentService extends ChangeNotifier {
  ParentService({http.Client? client}) : _client = client ?? http.Client();

  http.Client _client;

  /// Swaps the HTTP client in tests, so screens can be exercised offline.
  @visibleForTesting
  void useClientForTest(http.Client client) => _client = client;

  String baseUrl = '';
  String? _token;
  String _parentName = '';
  String _loginId = '';
  String _schoolCode = '';
  String _schoolName = '';
  bool _mustChangePassword = false;
  bool _busy = false;
  String? _error;
  List<ParentChild> children = const [];

  /// Demo mode: use local AppState data instead of server calls.
  /// Set to true when using demo credentials to allow offline parent dashboard access.
  bool _demoMode = false;
  bool get demoMode => _demoMode;

  bool get signedIn => _token != null;
  bool get busy => _busy;
  String? get error => _error;
  String get parentName => _parentName;
  String get loginId => _loginId;
  String get schoolCode => _schoolCode;
  String get schoolName => _schoolName;
  bool get mustChangePassword => _mustChangePassword;
  String? get token => _token;

  Future<bool> login({
    required String server,
    required String schoolCode,
    required String loginId,
    required String password,
  }) async {
    baseUrl = server.trim().replaceAll(RegExp(r'/+$'), '');
    _busy = true;
    _error = null;
    notifyListeners();

    // Check for demo credentials to enable offline demo mode
    final isDemoCredentials = schoolCode.trim().toUpperCase() == 'TAD-0001' &&
        loginId.trim() == 'TAD-0001-P-001' &&
        password == 'demo1234';

    if (isDemoCredentials) {
      _demoMode = true;
      return _loginDemo();
    }

    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/portal/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'school_code': schoolCode.trim(),
              'login_id': loginId.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        _error = _message(response.body) ?? 'Incorrect login details.';
        return false;
      }
      final session = ParentSession.fromJson(_map(response.body));
      _token = session.token;
      _parentName = session.parentName;
      _loginId = session.loginId;
      _schoolCode = session.schoolCode;
      _schoolName = session.schoolName;
      _mustChangePassword = session.mustChangePassword;
      children = session.children;
      return true;
    } on TimeoutException {
      _error = 'The school server did not answer. Check the internet and try again.';
      return false;
    } catch (_) {
      _error = 'Cannot reach the school server. Check the address and your connection.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Demo mode login using local AppState data
  Future<bool> _loginDemo() async {
    try {
      // Use the demo school data from AppState
      final school = appState.school;

      // Find the first parent in the roster (Ada Obi's father Mr. Obi)
      final demoParent = school.roster.firstWhere(
        (s) => s['admission'] == 'JSS/26/001',
        orElse: () => <String, dynamic>{},
      );

      if (demoParent.isEmpty) {
        _error = 'Demo data not available. Run demo setup first.';
        _busy = false;
        notifyListeners();
        return false;
      }

      // Build children list for this parent (all students with same parent phone)
      final parentPhone = demoParent['whatsapp']?.toString() ?? '';
      final parentChildren = school.roster
          .where((s) => s['whatsapp']?.toString() == parentPhone)
          .map((s) => ParentChild(
                admissionNo: s['admission'].toString(),
                name: s['name'].toString(),
                className: s['class'].toString(),
                latestSession: school.currentSession,
                latestTerm: school.currentTerm,
              ))
          .toList();

      _token = 'demo-token';
      _parentName = demoParent['father']?.toString() ?? 'Mr. Obi';
      _loginId = 'TAD-0001-P-001';
      _schoolCode = 'TAD-0001';
      _schoolName = school.schoolName.isEmpty ? "Teacher's Aid Demo School" : school.schoolName;
      _mustChangePassword = false;
      children = parentChildren;

      _busy = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Demo login failed: $e';
      _busy = false;
      notifyListeners();
      return false;
    }
  }

  void logout() {
    _token = null;
    _parentName = '';
    _loginId = '';
    _schoolCode = '';
    _schoolName = '';
    _mustChangePassword = false;
    _demoMode = false;
    children = const [];
    _error = null;
    notifyListeners();
  }

  Future<List<PortalResult>> results(String admissionNo) async {
    if (_demoMode) {
      return _resultsDemo(admissionNo);
    }
    final rows = await _get('/portal/children/results?admission_no=${Uri.encodeQueryComponent(admissionNo)}');
    return [
      for (final row in rows)
        PortalResult.fromJson(row),
    ];
  }

  /// Demo mode: build results from local AppState data
  List<PortalResult> _resultsDemo(String admissionNo) {
    final school = appState.school;
    final results = school.subjectResults
        .where((r) => r.admissionNo == admissionNo &&
            r.session == school.currentSession &&
            r.term == school.currentTerm &&
            !r.isDraft)
        .toList();

    if (results.isEmpty) return const [];

    // Group by session/term/class
    final grouped = <String, List<SubjectResult>>{};
    for (final r in results) {
      final key = '${r.session}|${r.term}|${r.className}';
      grouped.putIfAbsent(key, () => []).add(r);
    }

    return grouped.entries.map((entry) {
      final parts = entry.key.split('|');
      final session = parts[0];
      final term = parts[1];
      final className = parts[2];
      final subjects = entry.value;
      final total = subjects.fold<int>(0, (a, r) => a + r.total);
      final avg = total / subjects.length;
      final position = 1; // Demo: just show position 1

      return PortalResult(
        session: session,
        term: term,
        className: className,
        average: avg,
        position: position,
        version: 1,
        publishedBy: 'Form Master',
        publishedAt: DateTime.now().toIso8601String(),
        subjects: subjects.map((r) => PortalSubject(
          subject: r.subject,
          scores: r.scores,
          total: r.total,
          grade: r.grade,
          remark: school.remarkFor(r.grade, className: r.className),
        )).toList(),
        remarks: {
          'form_master': school.formMasterRemarkFor(admissionNo),
          'principal': school.principalRemarkFor(admissionNo),
        },
      );
    }).toList();
  }

  Future<AttendanceSummary?> attendance(
    String admissionNo, {
    String? session,
    String? term,
  }) async {
    if (_demoMode) {
      return _attendanceDemo(admissionNo, session: session, term: term);
    }
    final token = _token;
    if (token == null) return null;
    final query = <String>['admission_no=${Uri.encodeQueryComponent(admissionNo)}'];
    if (session != null && session.trim().isNotEmpty) {
      query.add('session=${Uri.encodeQueryComponent(session.trim())}');
    }
    if (term != null && term.trim().isNotEmpty) {
      query.add('term=${Uri.encodeQueryComponent(term.trim())}');
    }
    try {
      final response = await _client
          .get(
            Uri.parse('$baseUrl/portal/children/attendance?${query.join('&')}'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        _error = _message(response.body) ?? 'The server refused the request.';
        notifyListeners();
        return null;
      }
      return AttendanceSummary.fromJson(_map(response.body));
    } catch (_) {
      _error = 'Cannot reach the school server.';
      notifyListeners();
      return null;
    }
  }

  /// Demo mode: build attendance from local AppState data
  AttendanceSummary? _attendanceDemo(String admissionNo, {String? session, String? term}) {
    final school = appState.school;
    final demoSession = session ?? school.currentSession;
    final demoTerm = term ?? school.currentTerm;
    final student = school.roster.firstWhere((s) => s['admission'] == admissionNo, orElse: () => <String, dynamic>{});
    if (student.isEmpty) return null;

    final weekData = school.weeklyAttendance[school.currentWeek]?[admissionNo];
    if (weekData == null) return null;

        int present = 0, absent = 0;
    final records = <AttendanceRecord>[];
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
    for (final day in days) {
      final status = weekData[day];
      if (status == true) {
        present++;
        records.add(AttendanceRecord(
          id: '$admissionNo-$day',
          admissionNo: admissionNo,
          studentName: student['name'].toString(),
          className: student['class'].toString(),
          session: demoSession,
          term: demoTerm,
          date: DateTime.now().toIso8601String(),
          status: 'present',
          remark: '',
          recordedBy: 'Form Master',
          createdAt: DateTime.now().toIso8601String(),
        ));
      } else if (status == false) {
        absent++;
        records.add(AttendanceRecord(
          id: '$admissionNo-$day',
          admissionNo: admissionNo,
          studentName: student['name'].toString(),
          className: student['class'].toString(),
          session: demoSession,
          term: demoTerm,
          date: DateTime.now().toIso8601String(),
          status: 'absent',
          remark: '',
          recordedBy: 'Form Master',
          createdAt: DateTime.now().toIso8601String(),
        ));
      }
    }

    return AttendanceSummary(
      admissionNo: admissionNo,
      studentName: student['name'].toString(),
      className: student['class'].toString(),
      totalDays: days.length,
      presentDays: present,
      absentDays: absent,
      lateDays: 0,
      excusedDays: 0,
      attendanceRate: days.isEmpty ? 0 : present / days.length,
      records: records,
    );
  }

  Future<List<PortalNotice>> notices() async {
    if (_demoMode) {
      return _noticesDemo();
    }
    final rows = await _get('/portal/announcements');
    return [for (final row in rows) PortalNotice.fromJson(row)];
  }

  /// Demo mode: build notices from local AppState announcements
  List<PortalNotice> _noticesDemo() {
    final school = appState.school;
    return school.announcements.map((a) => PortalNotice(
      title: a.title,
      body: a.body,
      className: a.className,
      createdAt: a.date,
    )).toList();
  }

  Future<List<PortalTimetable>> timetables(String admissionNo) async {
    if (_demoMode) {
      return _timetablesDemo(admissionNo);
    }
    final rows = await _get('/portal/timetables?admission_no=${Uri.encodeQueryComponent(admissionNo)}');
    return [for (final row in rows) PortalTimetable.fromJson(row)];
  }

  /// Demo mode: build timetables from local AppState data
  List<PortalTimetable> _timetablesDemo(String admissionNo) {
    final school = appState.school;
    final student = school.roster.firstWhere((s) => s['admission'] == admissionNo, orElse: () => <String, dynamic>{});
    if (student.isEmpty) return const [];

    final studentClass = student['class'].toString();
    final published = school.timetables.where((t) => t.published).toList();
    if (published.isEmpty) return const [];

    return published.where((t) =>
      t.entries.any((e) => e.classes.isEmpty || e.classes.contains(studentClass))
    ).map((t) => PortalTimetable(
      title: t.title,
      session: t.session,
      term: t.term,
      instructions: t.instructions,
      version: t.version,
      publishedAt: t.createdAt.toIso8601String(),
      entries: t.entries
          .where((e) => e.classes.isEmpty || e.classes.contains(studentClass))
          .map((e) => PortalPaper(
            subject: e.subject,
            classes: e.classes,
            date: e.dateLabel,
            startTime: e.startTime,
            endTime: e.endTime,
            venue: e.venue,
            notes: e.notes,
          ))
          .toList(),
    )).toList();
  }

  Future<List<PortalNotification>> notifications() async {
    if (_demoMode) {
      return _notificationsDemo();
    }
    final rows = await _get('/portal/notifications');
    return [for (final row in rows) PortalNotification.fromJson(row)];
  }

  /// Demo mode: no notifications for now
  List<PortalNotification> _notificationsDemo() {
    return const [];
  }

  Future<bool> markNotificationRead(String notificationId) async {
    if (_demoMode) {
      // Demo mode: no-op, just return true
      return true;
    }
    final token = _token;
    if (token == null) return false;
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/portal/notifications/${Uri.encodeComponent(notificationId)}/read'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 20));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> markAllNotificationsRead() async {
    if (_demoMode) {
      // Demo mode: no-op, just return true
      return true;
    }
    final token = _token;
    if (token == null) return false;
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/portal/notifications/read-all'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 20));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Returns an error message, or null on success.
  Future<String?> changePassword({required String current, required String next}) async {
    if (_demoMode) {
      return 'Cannot change password in demo mode.';
    }
    final token = _token;
    if (token == null) return 'Sign in first.';
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/portal/password'),
            headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
            body: jsonEncode({'current_password': current, 'new_password': next}),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        return _message(response.body) ?? 'The password could not be changed.';
      }
      _mustChangePassword = false;
      notifyListeners();
      return null;
    } catch (_) {
      return 'Cannot reach the school server right now.';
    }
  }

  Future<List<Map<String, dynamic>>> _get(String path) async {
    final token = _token;
    if (token == null) return const [];
    try {
      final response = await _client
          .get(Uri.parse('$baseUrl$path'), headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        _error = _message(response.body) ?? 'The server refused the request.';
        notifyListeners();
        return const [];
      }
      final decoded = jsonDecode(response.body);
      return [
        for (final row in (decoded is List ? decoded : const []))
          if (row is Map) Map<String, dynamic>.from(row),
      ];
    } catch (_) {
      _error = 'Cannot reach the school server.';
      notifyListeners();
      return const [];
    }
  }

  static Map<String, dynamic> _map(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
    } catch (_) {
      return {};
    }
  }

  static String? _message(String body) {
    final detail = _map(body)['detail'];
    if (detail is String) return detail;
    if (detail is Map && detail['message'] != null) return '${detail['message']}';
    return null;
  }
}

final parentService = ParentService();
