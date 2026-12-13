import 'dart:async';
import 'dart:io' show Socket;
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../models/portal_models.dart';
import '../providers/app_state.dart';
import 'api_client.dart';
import 'app_store.dart';
import 'demo_mode.dart';

enum SyncOutcome { success, notSignedIn, busy, offline, conflictResolved, licenceExpired, refused }

/// Current connectivity state derived from sync activity.
enum ConnectivityStatus { online, offline, syncing, unknown }

/// Keeps this device and the school's server in step.
///
/// The model is deliberately plain: the phone owns the working copy and the
/// server keeps a numbered snapshot of it. A push names the version we last
/// saw, so the server can refuse a device that has fallen behind instead of
/// letting it overwrite another phone's work.
class SyncService extends ChangeNotifier {
  SyncService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;
  AppStore? _store;

  String? _token;
  ApiSession? _session;
  String _deviceId = '';
  int _version = 0;
  int _teacherVersion = 0; // Version for teacher-specific data
  bool _dirty = true;
  bool _teacherDirty = true; // Teacher data has pending changes
  bool _busy = false;
  bool _applyingRemote = false;
  String? _lastError;
  DateTime? _lastSyncedAt;
  String _role = '';
  String _accountName = '';
  String _schoolCode = '';
  String _currentTeacherUsername = '';

  // Live check of the school server: null = not checked yet.
  bool? _reachable;
  Timer? _probeTimer;
  bool _probing = false;

  // Automatic sync: send changes by themselves once the server can be reached.
  bool autoSyncEnabled = true;
  DateTime? _lastLocalChangeAt;
  DateTime _nextAutoSync = DateTime.fromMillisecondsSinceEpoch(0);

  String get baseUrl => _api.baseUrl;
  bool get signedIn => _token != null;
  bool get busy => _busy;
  bool get hasPendingChanges => _dirty;
  bool get hasTeacherPendingChanges => _teacherDirty;
  int get version => _version;
  int get teacherVersion => _teacherVersion;
  String get deviceId => _deviceId;
  String get role => _role;
  String get accountName => _accountName;
  String get currentTeacherUsername => _currentTeacherUsername;
  ApiSession? get session => _session;
  String? get lastError => _lastError;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  /// Connectivity shown by the dot. A live check of the server (every 30
  /// seconds, and after every sync) decides it; the old sync-message rules
  /// are only a fallback until the first check has finished.
  ConnectivityStatus get connectivityStatus {
    if (!signedIn) return ConnectivityStatus.unknown;
    if (busy) return ConnectivityStatus.syncing;
    if (_reachable == false) return ConnectivityStatus.offline;
    if (_reachable == true) return ConnectivityStatus.online;
    if (lastError != null && lastError!.toLowerCase().contains('offline')) return ConnectivityStatus.offline;
    if (lastError != null && lastError!.toLowerCase().contains('cannot reach')) return ConnectivityStatus.offline;
    if (lastError != null && lastError!.toLowerCase().contains('timeout')) return ConnectivityStatus.offline;
    return ConnectivityStatus.online;
  }

  void _startProbing() {
    _probeTimer?.cancel();
    _probeTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(checkConnection()),
    );
    unawaited(checkConnection());
  }

  /// Opens a quick connection to the school server to see if it answers.
  /// Does nothing until this device is signed in to the server.
  Future<void> checkConnection() async {
    if (_token == null || _probing) return;
    _probing = true;
    bool? result;
    try {
      var uri = Uri.parse(_api.baseUrl);
      if (uri.host.isEmpty) uri = Uri.parse('https://${_api.baseUrl}');
      if (uri.host.isEmpty) {
        result = null;
      } else {
        final port = uri.hasPort ? uri.port : (uri.scheme == 'http' ? 80 : 443);
        final socket = await Socket.connect(
          uri.host,
          port,
          timeout: const Duration(seconds: 4),
        );
        socket.destroy();
        result = true;
      }
    } catch (_) {
      result = false;
    } finally {
      _probing = false;
    }
    if (result != _reachable) {
      _reachable = result;
      notifyListeners();
    }
    unawaited(_maybeAutoSync());
  }

  /// Sends pending changes by itself, but only when it is safe to:
  /// - the server answered the last check,
  /// - this phone has already synced once by hand (so a brand-new device can
  ///   never push an empty copy over the school's data),
  /// - something really changed on this phone,
  /// - the user has stopped editing for 20 seconds,
  /// - and a failed attempt waits 2 minutes before trying again.
  Future<void> _maybeAutoSync() async {
    if (!autoSyncEnabled || _token == null || _busy || _applyingRemote) return;
    if (_reachable != true || _lastSyncedAt == null) return;
    final changedAt = _lastLocalChangeAt;
    if (changedAt == null || (!_dirty && !_teacherDirty)) return;
    final now = DateTime.now();
    if (now.difference(changedAt) < const Duration(seconds: 20)) return;
    if (now.isBefore(_nextAutoSync)) return;
    final outcome = await syncNow();
    final ok = outcome == SyncOutcome.success ||
        outcome == SyncOutcome.conflictResolved;
    _nextAutoSync = DateTime.now().add(
      ok ? const Duration(seconds: 15) : const Duration(minutes: 2),
    );
  }

  @override
  void dispose() {
    _probeTimer?.cancel();
    super.dispose();
  }

  Future<void> restore(AppStore store) async {
    _store = store;
    try {
      final data = await store.read();
      if (data != null) {
        final url = data['baseUrl']?.toString();
        if (url != null && url.isNotEmpty) _api.baseUrl = url;
        _token = data['token']?.toString();
        _deviceId = (data['deviceId'] ?? '').toString();
        _version = data['version'] is int ? data['version'] as int : 0;
        _teacherVersion = data['teacherVersion'] is int ? data['teacherVersion'] as int : 0;
        _role = (data['role'] ?? '').toString();
        _accountName = (data['accountName'] ?? '').toString();
        _schoolCode = (data['schoolCode'] ?? '').toString();
        _currentTeacherUsername = (data['currentTeacherUsername'] ?? '').toString();
        final synced = data['lastSyncedAt'];
        if (synced is String) _lastSyncedAt = DateTime.tryParse(synced);
      }
    } catch (_) {
      // A missing or unreadable sync file just means "not configured yet".
    }

    if (_deviceId.isEmpty) {
      _deviceId = 'dev-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(9999)}';
    }
    appState.addListener(_onLocalChange);
    await _persist();
    notifyListeners();
    _startProbing();
  }

  void _onLocalChange() {
    if (_applyingRemote) return;
    _dirty = true;
    _lastLocalChangeAt = DateTime.now();
    // Also mark teacher data as dirty if we're a teacher
    if (_role == 'teacher' && _currentTeacherUsername.isNotEmpty) {
      _teacherDirty = true;
    }
  }

  /// Call when teacher-specific data changes (draft scores, remarks, ratings, etc.)
  void markTeacherDataChanged() {
    if (_role == 'teacher' && _currentTeacherUsername.isNotEmpty) {
      _teacherDirty = true;
      _lastLocalChangeAt = DateTime.now();
    }
  }

  Future<void> setBaseUrl(String url) async {
    _api.baseUrl = url;
    await _persist();
    notifyListeners();
  }

  Future<bool> signIn({
    required String schoolCode,
    required String username,
    required String pin,
    required String role,
  }) async {
    // The offline training demo must never connect to a school's server.
    if (DemoMode.active) {
      _lastError = 'Syncing is switched off in demo mode.';
      notifyListeners();
      return false;
    }
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      final session = await _api.login(
        schoolCode: schoolCode,
        username: username,
        pin: pin,
        role: role,
      );
      _token = session.token;
      _session = session;
      _role = session.role;
      _accountName = session.displayName;
      // A different school starts its own version sequence: comparing this
      // device's old cursor against another school's data would be nonsense.
      if (_schoolCode != session.schoolCode) {
        _schoolCode = session.schoolCode;
        _version = 0;
        _teacherVersion = 0;
        _dirty = true;
        _teacherDirty = true;
        // The new school has never been synced from this phone, so nothing may
        // be sent automatically until the first sync is done by hand.
        _lastSyncedAt = null;
      }
      // Track current teacher for teacher-specific sync
      if (role == 'teacher') {
        _currentTeacherUsername = username;
      } else {
        _currentTeacherUsername = '';
      }
      await _persist();
      unawaited(checkConnection());
      return true;
    } on ApiException catch (e) {
      _lastError = e.message;
      return false;
    } catch (_) {
      _lastError = 'Cannot reach the server. Check the address and the connection.';
      _reachable = false;
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _token = null;
    _session = null;
    _role = '';
    _accountName = '';
    _currentTeacherUsername = '';
    _lastError = null;
    _reachable = null;
    await _persist();
    notifyListeners();
  }

  /// Pulls the server's copy without pushing. Used when a device has just been
  /// activated, where pushing first would be wrong.
  Future<SyncOutcome> pullNow() async {
    if (_token == null) return SyncOutcome.notSignedIn;
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      await _pull();
      _lastSyncedAt = DateTime.now();
      _reachable = true;
      await _persist();
      return SyncOutcome.success;
    } on ApiException catch (e) {
      _lastError = e.message;
      return e.isLicenceExpired ? SyncOutcome.licenceExpired : SyncOutcome.refused;
    } catch (_) {
      _lastError = 'Cannot reach the server.';
      _reachable = false;
      return SyncOutcome.offline;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Mirrors a teacher created on the phone onto the server. Silent on failure:
  /// the teacher still exists locally, and the next sync carries them.
  Future<void> registerTeacher({
    required String name,
    required String username,
    required String pin,
    String trcn = '',
    String seat = '',
  }) async {
    final token = _token;
    if (token == null) return;
    try {
      await _api.addStaff(
        token: token,
        name: name,
        username: username,
        pin: pin,
        trcn: trcn,
        seat: seat,
      );
    } catch (_) {
      // Offline or already present: the local account is unaffected.
    }
  }

  Future<void> resetTeacherPin({required String username, required String pin}) async {
    final token = _token;
    if (token == null) return;
    try {
      await _api.resetStaffPin(token: token, username: username, pin: pin);
    } catch (_) {
      // Best effort; the local PIN has already changed.
    }
  }

  /// Sends a notice to the parent portal. Silent when offline: the notice is
  /// still in the school's own list and goes to parents on the next publish.
  Future<void> publishAnnouncementToPortal(Announcement announcement) async {
    final token = _token;
    if (token == null) return;
    try {
      await _api.publishAnnouncement(
        token: token,
        title: announcement.title,
        body: announcement.body,
        audience: announcement.audience.name,
        className: announcement.className,
      );
    } catch (_) {
      // Parents will not see it until this device is online again.
    }
  }

  /// Publishes a timetable, or republishes it when it already exists on the
  /// server. Returns the server id so the local copy can remember it.
  Future<String?> publishTimetableToPortal(ExamTimetable timetable) async {
    final token = _token;
    if (token == null) return null;
    String two(int value) => value.toString().padLeft(2, '0');
    final entries = [
      for (final entry in timetable.entries)
        {
          'subject': entry.subject,
          'classes': entry.classes,
          'exam_date': '${entry.date.year}-${two(entry.date.month)}-${two(entry.date.day)}',
          'start_time': entry.startTime,
          'end_time': entry.endTime,
          'venue': entry.venue,
          'notes': entry.notes,
        },
    ];
    try {
      final existing = timetable.serverId;
      if (existing != null && existing.isNotEmpty) {
        await _api.republishTimetable(token: token, id: existing);
        return existing;
      }
      return await _api.createTimetable(
        token: token,
        title: timetable.title,
        session: timetable.session,
        term: timetable.term,
        entries: entries,
        publish: true,
        instructions: timetable.instructions,
      );
    } catch (_) {
      return null;
    }
  }

  /// Sends approved results to the parent portal. Returns the one-time parent
  /// logins the school must hand out, or null when the call did not go through.
  Future<List<Map<String, dynamic>>?> publishResultsToPortal({
    required String session,
    required String term,
    required List<Map<String, dynamic>> students,
  }) async {
    final token = _token;
    if (token == null) return null;
    try {
      return await _api.publishResults(
        token: token,
        session: session,
        term: term,
        students: students,
      );
    } catch (_) {
      return null;
    }
  }

  /// Lists all parent portal accounts for the authenticated school, surfacing
  /// clear [ApiException] messages when offline or rejected by the server.
  Future<List<ParentAccount>> fetchParentAccounts() async {
    final token = _token;
    if (token == null) {
      throw ApiException(401, 'Sign in to the server first.');
    }
    try {
      return await _api.fetchParentAccounts(token);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        0,
        'The server took too long to respond. Check the connection and try again.',
      );
    } catch (_) {
      throw ApiException(
        0,
        'Cannot reach the server. Check the address and the connection.',
      );
    }
  }

  /// Resets a parent portal account password and returns the temporary
  /// credentials, surfacing clear [ApiException] messages on failure.
  Future<ParentPasswordResetResult> resetParentPassword(String loginId) async {
    final token = _token;
    if (token == null) {
      throw ApiException(401, 'Sign in to the server first.');
    }
    try {
      return await _api.resetParentPassword(token, loginId);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        0,
        'The server took too long to respond. Check the connection and try again.',
      );
    } catch (_) {
      throw ApiException(
        0,
        'Cannot reach the server. Check the address and the connection.',
      );
    }
  }

  /// Pushes local changes when there are any, otherwise pulls what exists.
  Future<SyncOutcome> syncNow() async {
    if (_token == null) return SyncOutcome.notSignedIn;
    if (_busy) return SyncOutcome.busy;

    _busy = true;
    _lastError = null;
    notifyListeners();
    var outcome = SyncOutcome.success;
    try {
      if (_dirty) {
        try {
          await _push();
        } on SyncConflict {
          // Someone else pushed while we were offline: take their version,
          // then put ours on top of it.
          await _pull();
          await _push();
          outcome = SyncOutcome.conflictResolved;
        }
        _dirty = false;
      } else {
        await _pull();
      }
      // Also sync teacher data if we're a teacher
      if (_role == 'teacher' && _currentTeacherUsername.isNotEmpty) {
        await syncTeacherData();
      }
      _lastSyncedAt = DateTime.now();
      _reachable = true;
      await _persist();
    } on ApiException catch (e) {
      _lastError = e.message;
      outcome = e.isLicenceExpired ? SyncOutcome.licenceExpired : SyncOutcome.refused;
    } catch (_) {
      _lastError = 'Cannot reach the server. Check the address and the connection.';
      _reachable = false;
      outcome = SyncOutcome.offline;
    } finally {
      _busy = false;
      notifyListeners();
    }
    return outcome;
  }

  /// Sync teacher-specific private data
  Future<SyncOutcome> syncTeacherData() async {
    if (_token == null || _currentTeacherUsername.isEmpty) return SyncOutcome.notSignedIn;
    if (_busy) return SyncOutcome.busy;

    var outcome = SyncOutcome.success;
    try {
      if (_teacherDirty) {
        try {
          await _pushTeacherData();
        } on SyncConflict {
          await _pullTeacherData();
          await _pushTeacherData();
          outcome = SyncOutcome.conflictResolved;
        }
        _teacherDirty = false;
      } else {
        await _pullTeacherData();
      }
    } on ApiException catch (e) {
      _lastError = e.message;
      outcome = e.isLicenceExpired ? SyncOutcome.licenceExpired : SyncOutcome.refused;
    } catch (_) {
      _lastError = 'Cannot reach the server. Check the address and the connection.';
      _reachable = false;
      outcome = SyncOutcome.offline;
    }
    return outcome;
  }

  Future<void> _push() async {
    _version = await _api.push(
      token: _token!,
      deviceId: _deviceId,
      baseVersion: _version,
      payload: appState.toJson(),
    );
  }

  Future<void> _pull() async {
    final result = await _api.pull(token: _token!, since: _version);
    if (result.payload == null || result.version <= _version) return;
    _applyingRemote = true;
    try {
      appState.restoreFrom(result.payload!);
    } finally {
      _applyingRemote = false;
    }
    _version = result.version;
    _dirty = false;
    unawaited(appState.refreshSignatureVerification());
  }

  Future<void> _pushTeacherData() async {
    final teacherData = appState.teacher.toJson();
    _teacherVersion = await _api.teacherPush(
      token: _token!,
      username: _currentTeacherUsername,
      deviceId: _deviceId,
      baseVersion: _teacherVersion,
      payload: teacherData,
    );
  }

  Future<void> _pullTeacherData() async {
    final result = await _api.teacherPull(token: _token!, username: _currentTeacherUsername, since: _teacherVersion);
    if (result.payload == null || result.version <= _teacherVersion) return;
    _applyingRemote = true;
    try {
      appState.teacher.restoreFrom(result.payload!);
    } finally {
      _applyingRemote = false;
    }
    _teacherVersion = result.version;
    _teacherDirty = false;
  }

  Future<void> _persist() async {
    final store = _store;
    if (store == null) return;
    try {
      await store.write({
        'baseUrl': _api.baseUrl,
        'token': _token,
        'deviceId': _deviceId,
        'version': _version,
        'teacherVersion': _teacherVersion,
        'role': _role,
        'accountName': _accountName,
        'schoolCode': _schoolCode,
        'currentTeacherUsername': _currentTeacherUsername,
        'lastSyncedAt': _lastSyncedAt?.toIso8601String(),
      });
    } catch (_) {
      // Sync configuration is not worth crashing a screen over.
    }
  }
}

final syncService = SyncService();
