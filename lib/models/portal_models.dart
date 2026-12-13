/// The shapes the parent portal returns. Kept separate from the school models
/// because they are read-only server views, not the school's working copy.
library;

class ParentChild {
  const ParentChild({
    required this.admissionNo,
    required this.name,
    required this.className,
    this.latestSession = '',
    this.latestTerm = '',
  });

  final String admissionNo;
  final String name;
  final String className;
  final String latestSession;
  final String latestTerm;

  factory ParentChild.fromJson(Map<String, dynamic> json) => ParentChild(
        admissionNo: '${json['admission_no'] ?? ''}',
        name: '${json['name'] ?? ''}',
        className: '${json['class_name'] ?? ''}',
        latestSession: '${json['latest_session'] ?? ''}',
        latestTerm: '${json['latest_term'] ?? ''}',
      );
}

class ParentSession {
  const ParentSession({
    required this.token,
    required this.parentName,
    required this.loginId,
    required this.schoolCode,
    required this.schoolName,
    required this.mustChangePassword,
    required this.children,
  });

  final String token;
  final String parentName;
  final String loginId;
  final String schoolCode;
  final String schoolName;
  final bool mustChangePassword;
  final List<ParentChild> children;

  factory ParentSession.fromJson(Map<String, dynamic> json) => ParentSession(
        token: '${json['token'] ?? ''}',
        parentName: '${json['parent_name'] ?? ''}',
        loginId: '${json['login_id'] ?? ''}',
        schoolCode: '${json['school_code'] ?? ''}',
        schoolName: '${json['school_name'] ?? ''}',
        mustChangePassword: json['must_change_password'] == true,
        children: [
          for (final row in (json['children'] as List? ?? const []))
            if (row is Map) ParentChild.fromJson(Map<String, dynamic>.from(row)),
        ],
      );
}

class PortalSubject {
  const PortalSubject({
    required this.subject,
    required this.scores,
    required this.total,
    required this.grade,
    required this.remark,
  });

  final String subject;
  final Map<String, int> scores;
  final int total;
  final String grade;
  final String remark;

  factory PortalSubject.fromJson(Map<String, dynamic> json) => PortalSubject(
        subject: '${json['subject'] ?? ''}',
        scores: {
          for (final e in (json['scores'] as Map? ?? const {}).entries)
            '${e.key}': e.value is num ? (e.value as num).toInt() : int.tryParse('${e.value}') ?? 0,
        },
        total: json['total'] is num ? (json['total'] as num).toInt() : 0,
        grade: '${json['grade'] ?? ''}',
        remark: '${json['remark'] ?? ''}',
      );
}

class PortalResult {
  const PortalResult({
    required this.session,
    required this.term,
    required this.className,
    required this.average,
    required this.position,
    required this.version,
    required this.publishedBy,
    required this.publishedAt,
    required this.subjects,
    required this.remarks,
  });

  final String session;
  final String term;
  final String className;
  final double average;
  final int position;
  final int version;
  final String publishedBy;
  final String publishedAt;
  final List<PortalSubject> subjects;
  final Map<String, String> remarks;

  factory PortalResult.fromJson(Map<String, dynamic> json) => PortalResult(
        session: '${json['session'] ?? ''}',
        term: '${json['term'] ?? ''}',
        className: '${json['class_name'] ?? ''}',
        average: json['average'] is num ? (json['average'] as num).toDouble() : 0,
        position: json['position'] is num ? (json['position'] as num).toInt() : 0,
        version: json['version'] is num ? (json['version'] as num).toInt() : 1,
        publishedBy: '${json['published_by'] ?? ''}',
        publishedAt: '${json['published_at'] ?? ''}',
        subjects: [
          for (final row in (json['subjects'] as List? ?? const []))
            if (row is Map) PortalSubject.fromJson(Map<String, dynamic>.from(row)),
        ],
        remarks: {
          for (final e in (json['remarks'] as Map? ?? const {}).entries)
            '${e.key}': '${e.value}',
        },
      );
}

class PortalNotice {
  const PortalNotice({
    required this.title,
    required this.body,
    required this.className,
    required this.createdAt,
  });

  final String title;
  final String body;
  final String className;
  final String createdAt;

  factory PortalNotice.fromJson(Map<String, dynamic> json) => PortalNotice(
        title: '${json['title'] ?? ''}',
        body: '${json['body'] ?? ''}',
        className: '${json['class_name'] ?? ''}',
        createdAt: '${json['created_at'] ?? ''}',
      );
}

class PortalPaper {
  const PortalPaper({
    required this.subject,
    required this.classes,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.venue,
    required this.notes,
  });

  final String subject;
  final List<String> classes;
  final String date;
  final String startTime;
  final String endTime;
  final String venue;
  final String notes;

  factory PortalPaper.fromJson(Map<String, dynamic> json) => PortalPaper(
        subject: '${json['subject'] ?? ''}',
        classes: [for (final c in (json['classes'] as List? ?? const [])) '$c'],
        date: '${json['exam_date'] ?? ''}',
        startTime: '${json['start_time'] ?? ''}',
        endTime: '${json['end_time'] ?? ''}',
        venue: '${json['venue'] ?? ''}',
        notes: '${json['notes'] ?? ''}',
      );
}

class PortalTimetable {
  const PortalTimetable({
    required this.title,
    required this.session,
    required this.term,
    required this.instructions,
    required this.version,
    required this.publishedAt,
    required this.entries,
  });

  final String title;
  final String session;
  final String term;
  final String instructions;
  final int version;
  final String publishedAt;
  final List<PortalPaper> entries;

  factory PortalTimetable.fromJson(Map<String, dynamic> json) => PortalTimetable(
        title: '${json['title'] ?? ''}',
        session: '${json['session'] ?? ''}',
        term: '${json['term'] ?? ''}',
        instructions: '${json['instructions'] ?? ''}',
        version: json['version'] is num ? (json['version'] as num).toInt() : 1,
        publishedAt: '${json['published_at'] ?? ''}',
        entries: [
          for (final row in (json['entries'] as List? ?? const []))
            if (row is Map) PortalPaper.fromJson(Map<String, dynamic>.from(row)),
        ],
      );
}

class PortalNotification {
  const PortalNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.createdAt,
    required this.read,
  });

  final String id;
  final String title;
  final String body;
  final String kind;
  final String createdAt;
  final bool read;

  PortalNotification copyWith({bool? read}) => PortalNotification(
        id: id,
        title: title,
        body: body,
        kind: kind,
        createdAt: createdAt,
        read: read ?? this.read,
      );

  factory PortalNotification.fromJson(Map<String, dynamic> json) =>
      PortalNotification(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? ''}',
        body: '${json['body'] ?? ''}',
        kind: '${json['kind'] ?? ''}',
        createdAt: '${json['created_at'] ?? ''}',
        read: json['read'] == true,
      );
}

class AttendanceRecord {
  const AttendanceRecord({
    required this.id,
    required this.admissionNo,
    required this.studentName,
    required this.className,
    required this.session,
    required this.term,
    required this.date,
    required this.status,
    required this.remark,
    required this.recordedBy,
    required this.createdAt,
  });

  final String id;
  final String admissionNo;
  final String studentName;
  final String className;
  final String session;
  final String term;
  final String date;
  final String status;
  final String remark;
  final String recordedBy;
  final String createdAt;

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) =>
      AttendanceRecord(
        id: '${json['id'] ?? ''}',
        admissionNo: '${json['admission_no'] ?? ''}',
        studentName: '${json['student_name'] ?? ''}',
        className: '${json['class_name'] ?? ''}',
        session: '${json['session'] ?? ''}',
        term: '${json['term'] ?? ''}',
        date: '${json['date'] ?? ''}',
        status: '${json['status'] ?? 'present'}',
        remark: '${json['remark'] ?? ''}',
        recordedBy: '${json['recorded_by'] ?? ''}',
        createdAt: '${json['created_at'] ?? ''}',
      );
}

class AttendanceSummary {
  const AttendanceSummary({
    required this.admissionNo,
    required this.studentName,
    required this.className,
    required this.totalDays,
    required this.presentDays,
    required this.absentDays,
    required this.lateDays,
    required this.excusedDays,
    required this.attendanceRate,
    required this.records,
  });

  final String admissionNo;
  final String studentName;
  final String className;
  final int totalDays;
  final int presentDays;
  final int absentDays;
  final int lateDays;
  final int excusedDays;
  final double attendanceRate;
  final List<AttendanceRecord> records;

  factory AttendanceSummary.fromJson(Map<String, dynamic> json) =>
      AttendanceSummary(
        admissionNo: '${json['admission_no'] ?? ''}',
        studentName: '${json['student_name'] ?? ''}',
        className: '${json['class_name'] ?? ''}',
        totalDays: json['total_days'] is num ? (json['total_days'] as num).toInt() : 0,
        presentDays: json['present_days'] is num ? (json['present_days'] as num).toInt() : 0,
        absentDays: json['absent_days'] is num ? (json['absent_days'] as num).toInt() : 0,
        lateDays: json['late_days'] is num ? (json['late_days'] as num).toInt() : 0,
        excusedDays: json['excused_days'] is num ? (json['excused_days'] as num).toInt() : 0,
        attendanceRate: json['attendance_rate'] is num ? (json['attendance_rate'] as num).toDouble() : 0.0,
        records: [
          for (final row in (json['records'] as List? ?? const []))
            if (row is Map) AttendanceRecord.fromJson(Map<String, dynamic>.from(row)),
        ],
      );
}

class ParentAccount {
  const ParentAccount({
    required this.loginId,
    required this.name,
    required this.whatsapp,
    required this.active,
    required this.mustChangePassword,
    required this.children,
  });


  final String loginId;
  final String name;
  final String whatsapp;
  final bool active;
  final bool mustChangePassword;
  final List<ParentChild> children;

  factory ParentAccount.fromJson(Map<String, dynamic> json) => ParentAccount(
        loginId: '${json['login_id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        whatsapp: '${json['whatsapp'] ?? ''}',
        active: json['active'] == true,
        mustChangePassword: json['must_change_password'] == true,
        children: [
          for (final row in (json['children'] as List? ?? const []))
            if (row is Map) ParentChild.fromJson(Map<String, dynamic>.from(row)),
        ],
      );
}

class ParentPasswordResetResult {
  const ParentPasswordResetResult({
    required this.loginId,
    required this.parentName,
    required this.whatsapp,
    required this.tempPassword,
    required this.mustChangePassword,
  });


  final String loginId;
  final String parentName;
  final String whatsapp;
  final String tempPassword;
  final bool mustChangePassword;

  factory ParentPasswordResetResult.fromJson(Map<String, dynamic> json) => ParentPasswordResetResult(
        loginId: '${json['login_id'] ?? ''}',
        parentName: '${json['parent_name'] ?? ''}',
        whatsapp: '${json['whatsapp'] ?? ''}',
        tempPassword: '${json['temp_password'] ?? ''}',
        mustChangePassword: json['must_change_password'] == true,
      );
}
