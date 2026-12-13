import 'dart:convert';

import 'package:http/http.dart' as http;
import '../models/portal_models.dart';

/// Thin client for the Teacher's Aid API. No Flutter imports, so it can be
/// tested against a mock HTTP client without a device.
class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? defaultBaseUrl;

  /// Android emulators reach the host machine on 10.0.2.2. A real phone needs
  /// the server's LAN address; the Sync screen lets you change it at runtime.
  // Your emulator keeps using http://10.0.2.2:8000. For the published app build
  // with:  --dart-define=API_URL=https://api.teacheraid.com.ng
  static const String defaultBaseUrl =
      String.fromEnvironment('API_URL', defaultValue: 'https://nichtech.com.ng');

  final http.Client _client;
  String _baseUrl;

  String get baseUrl => _baseUrl;
  set baseUrl(String value) => _baseUrl = value.trim().replaceAll(RegExp(r'/+$'), '');

  static const Duration _timeout = Duration(seconds: 20);

  Future<ApiSession> login({
    required String schoolCode,
    required String username,
    required String pin,
    required String role,
  }) async {
    final response = await _post('/auth/login', null, {
      'school_code': schoolCode,
      'username': username,
      'pin': pin,
      'role': role,
    });
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    return ApiSession.fromJson(_decodeMap(response.body));
  }

  Future<ApiSession> me(String token) async {
    final response = await _get('/auth/me', token);
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    final body = _decodeMap(response.body);
    return ApiSession(
      token: token,
      role: (body['role'] ?? '').toString(),
      username: (body['username'] ?? '').toString(),
      displayName: (body['display_name'] ?? '').toString(),
      schoolCode: (body['school_code'] ?? '').toString(),
      schoolName: (body['school_name'] ?? '').toString(),
      schoolType: (body['school_type'] ?? '').toString(),
      licenseExpiresAt: DateTime.tryParse('${body['license_expires_at']}'),
      licenseValid: body['license_valid'] == true,
      trcn: (body['trcn'] ?? '').toString(),
      trcnStatus: (body['trcn_status'] ?? '').toString(),
      syncVersion: body['sync_version'] is int ? body['sync_version'] as int : 0,
    );
  }

  /// Returns the new server version. Throws [SyncConflict] when another device
  /// has moved the state on, so the caller can pull and retry.
  Future<int> push({
    required String token,
    required String deviceId,
    required int baseVersion,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _post('/sync/push', token, {
      'device_id': deviceId,
      'base_version': baseVersion,
      'payload': payload,
    });
    if (response.statusCode == 409) {
      final detail = _decodeMap(response.body)['detail'];
      final current = detail is Map ? detail['current_version'] : null;
      throw SyncConflict(current is int ? current : null, _message(response.body));
    }
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    final body = _decodeMap(response.body);
    return body['version'] is int ? body['version'] as int : baseVersion + 1;
  }

  Future<PullResult> pull({required String token, required int since}) async {
    final response = await _get('/sync/pull?since=$since', token);
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    final body = _decodeMap(response.body);
    final payload = body['payload'];
    return PullResult(
      version: body['version'] is int ? body['version'] as int : since,
      payload: payload is Map ? Map<String, dynamic>.from(payload) : null,
    );
  }

  /// Push teacher private data to server
  Future<int> teacherPush({
    required String token,
    required String username,
    required String deviceId,
    required int baseVersion,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _post('/sync/teacher/push', token, {
      'username': username,
      'device_id': deviceId,
      'base_version': baseVersion,
      'payload': payload,
    });
    if (response.statusCode == 409) {
      final detail = _decodeMap(response.body)['detail'];
      final current = detail is Map ? detail['current_version'] : null;
      throw SyncConflict(current is int ? current : null, _message(response.body));
    }
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    final body = _decodeMap(response.body);
    return body['version'] is int ? body['version'] as int : baseVersion + 1;
  }

  /// Pull teacher private data from server
  Future<PullResult> teacherPull({
    required String token,
    required String username,
    required int since,
  }) async {
    final response = await _get('/sync/teacher/pull?username=${Uri.encodeComponent(username)}&since=$since', token);
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    final body = _decodeMap(response.body);
    final payload = body['payload'];
    return PullResult(
      version: body['version'] is int ? body['version'] as int : since,
      payload: payload is Map ? Map<String, dynamic>.from(payload) : null,
    );
  }

  /// School identity plus staff, for a device that has just been activated.
  Future<SchoolInfo> schoolConfig(String token) async {
    final response = await _get('/schools/config', token);
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    return SchoolInfo.fromJson(_decodeMap(response.body));
  }

  /// Creates a staff account on the server with the PIN hashed there.
  Future<void> addStaff({
    required String token,
    required String name,
    required String username,
    required String pin,
    String trcn = '',
    String seat = '',
  }) async {
    final response = await _post('/schools/staff', token, {
      'name': name,
      'username': username,
      'pin': pin,
      'trcn': trcn,
      'seat': seat,
    });
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
  }

  Future<void> resetStaffPin({
    required String token,
    required String username,
    required String pin,
  }) async {
    final response = await _post('/schools/staff/$username/pin', token, {'pin': pin});
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
  }

  /// Creates a portal announcement. Parents see it when [audience] includes
  /// them and the class matches (or is empty).
  Future<void> publishAnnouncement({
    required String token,
    required String title,
    required String body,
    required String audience,
    String className = '',
  }) async {
    final response = await _post('/portal/announcements', token, {
      'title': title,
      'body': body,
      'audience': audience,
      'class_name': className,
    });
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
  }

  /// Creates a timetable on the portal. Returns its id.
  Future<String> createTimetable({
    required String token,
    required String title,
    required String session,
    required String term,
    required List<Map<String, dynamic>> entries,
    required bool publish,
    String instructions = '',
  }) async {
    final response = await _post('/portal/timetables', token, {
      'title': title,
      'session': session,
      'term': term,
      'instructions': instructions,
      'entries': entries,
      'publish': publish,
    });
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    return (_decodeMap(response.body)['id'] ?? '').toString();
  }

  /// Republishes an existing timetable, which the server records as a revision.
  Future<void> republishTimetable({required String token, required String id}) async {
    final response = await _post('/portal/timetables/$id/publish', token, {});
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
  }

  /// Sends approved results to the parent portal, returning the one-time parent
  /// credentials the school needs to hand out.
  Future<List<Map<String, dynamic>>> publishResults({
    required String token,
    required String session,
    required String term,
    required List<Map<String, dynamic>> students,
  }) async {
    final response = await _post('/portal/publish', token, {
      'session': session,
      'term': term,
      'students': students,
    });
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    return _credentials(response.body);
  }

  /// Lists all parent portal accounts for the authenticated admin's school.
  Future<List<ParentAccount>> fetchParentAccounts(String token) async {
    final response = await _get('/portal/parents', token);
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return const [];
    return [for (final row in decoded) if (row is Map) ParentAccount.fromJson(Map<String, dynamic>.from(row))];
  }

  /// Resets a parent portal account password and returns the temporary credentials.
  Future<ParentPasswordResetResult> resetParentPassword(String token, String loginId) async {
    final response = await _post('/portal/parents/${Uri.encodeComponent(loginId.trim())}/reset-password', token, {});
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, _message(response.body));
    }
    return ParentPasswordResetResult.fromJson(_decodeMap(response.body));
  }

  static List<Map<String, dynamic>> _credentials(String body) {
    final raw = _decodeMap(body)['credentials'];
    return [
      for (final row in (raw as List? ?? const []))
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  void close() => _client.close();

  Future<http.Response> _get(String path, String? token) => _client
      .get(Uri.parse('$_baseUrl$path'), headers: _headers(token))
      .timeout(_timeout);

  Future<http.Response> _post(String path, String? token, Map<String, dynamic> body) =>
      _client
          .post(
            Uri.parse('$_baseUrl$path'),
            headers: _headers(token),
            body: jsonEncode(body),
          )
          .timeout(_timeout);

  Map<String, String> _headers(String? token) => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static Map<String, dynamic> _decodeMap(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static String _message(String body) {
    final decoded = _decodeMap(body);
    final detail = decoded['detail'];
    if (detail is String) return detail;
    if (detail is Map && detail['message'] != null) return '${detail['message']}';
    return 'The server refused the request.';
  }
}

class ApiSession {
  const ApiSession({
    required this.token,
    required this.role,
    required this.username,
    required this.displayName,
    required this.schoolCode,
    required this.schoolName,
    required this.schoolType,
    required this.licenseValid,
    required this.trcn,
    required this.trcnStatus,
    required this.syncVersion,
    this.licenseExpiresAt,
  });

  final String token;
  final String role;
  final String username;
  final String displayName;
  final String schoolCode;
  final String schoolName;
  final String schoolType;
  final bool licenseValid;
  final String trcn;
  final String trcnStatus;
  final int syncVersion;
  final DateTime? licenseExpiresAt;

  factory ApiSession.fromJson(Map<String, dynamic> json) => ApiSession(
        token: (json['token'] ?? '').toString(),
        role: (json['role'] ?? '').toString(),
        username: (json['username'] ?? '').toString(),
        displayName: (json['display_name'] ?? '').toString(),
        schoolCode: (json['school_code'] ?? '').toString(),
        schoolName: (json['school_name'] ?? '').toString(),
        schoolType: (json['school_type'] ?? '').toString(),
        licenseValid: json['license_valid'] == true,
        trcn: '',
        trcnStatus: '',
        syncVersion: 0,
        licenseExpiresAt: DateTime.tryParse('${json['license_expires_at']}'),
      );
}

class PullResult {
  const PullResult({required this.version, this.payload});
  final int version;
  final Map<String, dynamic>? payload;
}

/// What `/schools/config` returns: the school and its staff.
class SchoolInfo {
  const SchoolInfo({
    required this.code,
    required this.name,
    required this.type,
    required this.licenseValid,
    required this.staff,
    this.licenseExpiresAt,
  });

  final String code;
  final String name;
  final String type;
  final bool licenseValid;
  final DateTime? licenseExpiresAt;
  final List<Map<String, String>> staff;

  factory SchoolInfo.fromJson(Map<String, dynamic> json) => SchoolInfo(
        code: (json['code'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        type: (json['type'] ?? 'secondary').toString(),
        licenseValid: json['license_valid'] == true,
        licenseExpiresAt: DateTime.tryParse('${json['license_expires_at']}'),
        staff: [
          for (final raw in (json['staff'] as List? ?? const []))
            if (raw is Map)
              {
                'name': '${raw['name'] ?? ''}',
                'username': '${raw['username'] ?? ''}',
                'trcn': '${raw['trcn'] ?? ''}',
                'seat': '${raw['seat'] ?? ''}',
                'trcn_status': '${raw['trcn_status'] ?? ''}',
              },
        ],
      );
}

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  bool get isUnauthorized => statusCode == 401;
  bool get isLicenceExpired => statusCode == 403;

  @override
  String toString() => message;
}

/// The server had newer data than this device. [currentVersion] is what it holds.
class SyncConflict extends ApiException {
  SyncConflict(this.currentVersion, String message) : super(409, message);
  final int? currentVersion;
}
