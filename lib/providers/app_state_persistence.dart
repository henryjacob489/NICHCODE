part of 'app_state.dart';

/// Serialises the whole working copy. Kept as a part of app_state.dart so it
/// can read the private collections without widening the class's API.
///
/// Version is bumped when the shape changes in a way that needs a migration.
const int _snapshotVersion = 1;

Map<String, dynamic> _appStateToJson(AppState s) => {
      'version': _snapshotVersion,
      'school': {
        'code': s.schoolCode,
        'name': s.schoolName,
        'type': s.school._schoolType.name,
        'licenseExpiry': s.licenseExpiry.toIso8601String(),
        'adminUsername': s._adminUsername,
        'adminPasswordHash': s._adminPasswordHash,
        'stampBase64': s.schoolStampBase64,
        'principalSignatureBase64': s.principalSignatureBase64,
        'adminPhotoBase64': s.school.adminPhotoBase64,
        'principalSignatureProof': s.school.principalSignatureProof,
      },
      // Auth state for admin only; teacher sessions use separate per-teacher files
      'auth': {
        'signedIn': s.signedIn && s.role == UserRole.admin,
        'username': s.role == UserRole.admin ? s._currentUsername : null,
        'role': s.role.name,
        'name': s.role == UserRole.admin ? s.name : null,
        'formMasterMode': s.isFormMasterMode,
      },
      'lock': {
        'isLocked': s.isLocked,
        'lastActiveTime': s._lastActiveTime?.toIso8601String(),
      },
      'session': {
        'session': s.currentSession,
        'term': s.currentTerm,
        'sessionActive': s.isSessionActive,
        'termActive': s.isTermActive,
        'week': s.currentWeek,
        'endedSessions': s.school.endedSessions.toList(),
        'endedTerms': s.school.endedTerms.toList(),
        'termDates': s.school.termDates,
        'sessionDates': s.school.sessionDates,
      },
      'grading': {
        'customAssessment': s.useCustomAssessment,
        'customGrading': s.useCustomGrading,
        'bounds': s.customBounds,
        'waecBounds': s.waecBounds,
        'schemes': {
          for (final e in s.school._customSchemes.entries) e.key.name: _schemeToJson(e.value),
        },
      },
      'teachers': [
        for (final t in s.school.teachers)
          {
            for (final e in t.entries) e.key: e.value,
            'signatureProof': t['signatureProof'] ?? '',
          },
      ],
      'responsibilities': [
        for (final r in s.school._book.all)
          {'username': r.username, 'type': r.type.name, 'scope': r.scope},
      ],
      'assignments': {
        for (final e in s.school._assignments.entries)
          e.key: [
            for (final a in e.value) {'subject': a.subject, 'class': a.className},
          ],
      },
      'students': s.school.roster,
      'classSubjects': s.school._classSubjects,
      'classArms': s.school.classArms,
      'subjectSchemes': {
        for (final e in s.school._subjectSchemes.entries) e.key: _schemeToJson(e.value),
      },
      'selections': {
        for (final e in s.school.selectedStudentsBySubject.entries) e.key: e.value.toList(),
      },
      'attendance': {
        for (final w in s.school.weeklyAttendance.entries)
          '${w.key}': {
            for (final st in w.value.entries)
              st.key: {for (final d in st.value.entries) d.key: d.value},
          },
      },
      'attendanceArchive': {
        for (final t in s.school.attendanceArchive.entries)
          t.key: {
            for (final w in t.value.entries)
              '${w.key}': {
                for (final st in w.value.entries)
                  st.key: {for (final d in st.value.entries) d.key: d.value},
              },
          },
      },
      'weekArchive': s.school.weekArchive,
      'scores': s.school.scoreBook,
      'subjectResults': [for (final r in s.school.subjectResults) _resultToJson(r)],
      'finalized': [
        for (final t in s.school.finalizedResults)
          {
            'admission': t.admissionNo,
            'name': t.studentName,
            'class': t.className,
            'session': t.session,
            'term': t.term,
            'average': t.average,
            'position': t.position,
            'finalizedAt': t.finalizedAt.toIso8601String(),
            'subjects': [for (final r in t.subjectResults) _resultToJson(r)],
          },
      ],
      'remarks': {
        'formMaster': s.school._formMasterRemarks,
        'houseMaster': s.school._houseMasterRemarks,
        'principal': s.school._principalRemarks,
      },
      'ratings': s.school._ratings,
      'library': [
        for (final m in s.school.saved)
          {
            'title': m.title,
            'subject': m.subject,
            'class': m.className,
            'topic': m.topic,
            'kind': m.kind.name,
            'content': m.content,
            'createdAt': m.createdAt.toIso8601String(),
          },
      ],
      'announcements': [
        for (final a in s.school.announcements)
          {
            'title': a.title,
            'body': a.body,
            'date': a.date,
            'audience': a.audience.name,
            'className': a.className,
          },
      ],
      'timetables': [
        for (final t in s.school.timetables)
          {
            'id': t.id,
            'title': t.title,
            'session': t.session,
            'term': t.term,
            'instructions': t.instructions,
            'published': t.published,
            'version': t.version,
            'serverId': t.serverId,
            'createdAt': t.createdAt.toIso8601String(),
            'entries': [
              for (final e in t.entries)
                {
                  'subject': e.subject,
                  'classes': e.classes,
                  'date': e.date.toIso8601String(),
                  'start': e.startTime,
                  'end': e.endTime,
                  'venue': e.venue,
                  'notes': e.notes,
                },
            ],
          },
      ],
      'log': [
        for (final e in s.school.activityLog)
          {'at': e.at.toIso8601String(), 'actor': e.actor, 'action': e.action},
      ],
      'academicHistory': s.school.academicHistory,
    };

void _appStateFromJson(AppState s, Map<String, dynamic> json) {
  final school = _map(json['school']);
  if (school.isNotEmpty) {
    s.schoolCode = _str(school['code'], s.schoolCode);
    s.schoolName = _str(school['name'], s.schoolName);
    s.school._schoolType = _enumValue(SchoolType.values, school['type'], s.school._schoolType);
    s.licenseExpiry = _date(school['licenseExpiry'], s.licenseExpiry);
    s._adminUsername = _str(school['adminUsername'], s._adminUsername);
    s._adminPasswordHash = _str(school['adminPasswordHash'], s._adminPasswordHash);
    s.schoolStampBase64 = _str(school['stampBase64'], s.schoolStampBase64);
    s.principalSignatureBase64 = _str(school['principalSignatureBase64'], s.principalSignatureBase64);
    s.school.adminPhotoBase64 = _str(school['adminPhotoBase64'], s.school.adminPhotoBase64);
  }

  final auth = _map(json['auth']);
  if (auth.isNotEmpty) {
    // Only restore admin auth state from main JSON; teacher sessions use per-teacher files
    final role = _enumValue(UserRole.values, auth['role'], UserRole.teacher);
    if (role == UserRole.admin) {
      s.signedIn = _bool(auth['signedIn'], false);
      s.role = UserRole.admin;
      s._currentUsername = auth['username']?.toString();
      s.name = _str(auth['name'], s.name);
      s.isFormMasterMode = _bool(auth['formMasterMode'], false);
    } else {
      // Teacher auth will be loaded from their private file on login
      s.signedIn = false;
      s.role = UserRole.teacher;
      s._currentUsername = null;
      s.name = 'Staff Member';
      s.isFormMasterMode = false;
    }
  }

  // Restore lock state so the lock screen appears after app restart
  final lock = _map(json['lock']);
  if (lock.isNotEmpty) {
    s._isLocked = _bool(lock['isLocked'], false);
    s._lastActiveTime = _date(lock['lastActiveTime']);
  }

  final session = _map(json['session']);
  if (session.isNotEmpty) {
    s.currentSession = _str(session['session'], s.currentSession);
    s.currentTerm = _str(session['term'], s.currentTerm);
    s.isSessionActive = _bool(session['sessionActive'], s.isSessionActive);
    s.isTermActive = _bool(session['termActive'], s.isTermActive);
    s.currentWeek = _int(session['week'], s.currentWeek);

    // Per-session / per-term status and the admin's real dates.
    Map<String, Map<String, String>> dates(dynamic v) {
      final out = <String, Map<String, String>>{};
      if (v is Map) {
        v.forEach((k, val) {
          if (val is Map) {
            out['$k'] = {for (final e in val.entries) '${e.key}': '${e.value}'};
          }
        });
      }
      return out;
    }

    final endedSessions = session['endedSessions'];
    if (endedSessions is List) {
      s.school.endedSessions
        ..clear()
        ..addAll(endedSessions.map((e) => '$e'));
    }
    final endedTerms = session['endedTerms'];
    if (endedTerms is List) {
      s.school.endedTerms
        ..clear()
        ..addAll(endedTerms.map((e) => '$e'));
    }
    s.school.termDates
      ..clear()
      ..addAll(dates(session['termDates']));
    s.school.sessionDates
      ..clear()
      ..addAll(dates(session['sessionDates']));
  }

  final grading = _map(json['grading']);
  if (grading.isNotEmpty) {
    s.school.useCustomAssessment = _bool(grading['customAssessment'], s.school.useCustomAssessment);
    s.school.useCustomGrading = _bool(grading['customGrading'], s.school.useCustomGrading);
    s.school.customBounds = _str(grading['bounds'], s.school.customBounds);
    // waecBounds is a getter from SchoolGlobal (constant), don't restore
    final schemes = _map(grading['schemes']);
    if (schemes.isNotEmpty) {
      s.school._customSchemes.clear();
      for (final level in Level.values) {
        final raw = schemes[level.name];
        if (raw is Map) {
          s.school._customSchemes[level] = _schemeFromJson(Map<String, dynamic>.from(raw));
        }
      }
      for (final level in Level.values) {
        s.school._customSchemes.putIfAbsent(level, () => AssessmentScheme.defaultFor(level));
      }
    }
  }

  if (json['teachers'] is List) {
    s.school.teachers
      ..clear()
      ..addAll([
        for (final t in _list(json['teachers']))
          {for (final e in t.entries) e.key: '${e.value}'},
      ]);
  }

  if (json['responsibilities'] is List) {
    s.school._book.clear();
    for (final r in _list(json['responsibilities'])) {
      final username = _str(r['username'], '');
      if (username.isEmpty) continue;
      final type = _enumValue(ResponsibilityType.values, r['type'], ResponsibilityType.librarian);
      final scope = r['scope'];
      s.school._book.claim(
        username,
        type,
        scope: scope == null ? null : '$scope',
        adminOverride: true,
      );
    }
  }

  final assignments = _map(json['assignments']);
  if (assignments.isNotEmpty) {
    s.school._assignments
      ..clear()
      ..addAll({
        for (final e in assignments.entries)
          e.key: [
            for (final a in _list(e.value))
              TeachingAssignment(_str(a['subject'], ''), _str(a['class'], '')),
          ]..removeWhere((a) => a.subject.isEmpty || a.className.isEmpty),
      });
  }

  if (json['students'] is List) {
    s.school.roster
      ..clear()
      ..addAll([for (final st in _list(json['students'])) Map<String, dynamic>.from(st)]);
  }

  // Class arms (A, B, C ...). Nothing saved means one arm "A" per level.
  s.school.classArms
    ..clear()
    ..addAll({
      for (final e in _map(json['classArms']).entries)
        e.key: _strings(e.value).where((a) => a.trim().isNotEmpty).toList(),
    });

  final classSubjects = _map(json['classSubjects']);
  if (classSubjects.isNotEmpty) {
    s.school._classSubjects
      ..clear()
      ..addAll({
        for (final e in classSubjects.entries) e.key: _strings(e.value),
      });
  }

  final subjectSchemes = _map(json['subjectSchemes']);
  if (subjectSchemes.isNotEmpty) {
    s.school._subjectSchemes
      ..clear()
      ..addAll({
        for (final e in subjectSchemes.entries)
          if (e.value is Map) e.key: _schemeFromJson(_map(e.value)),
      });
  }

  final selections = _map(json['selections']);
  if (selections.isNotEmpty) {
    s.school.selectedStudentsBySubject
      ..clear()
      ..addAll({
        for (final e in selections.entries) e.key: {for (final v in _strings(e.value)) v},
      });
  }

  final attendance = _map(json['attendance']);
  if (attendance.isNotEmpty) {
    s.school.weeklyAttendance.clear();
    for (final week in attendance.entries) {
      final weekNo = int.tryParse(week.key);
      if (weekNo == null) continue;
      s.school.weeklyAttendance[weekNo] = {
        for (final st in _map(week.value).entries)
          st.key: {
            for (final d in _map(st.value).entries)
              d.key: d.value is bool ? d.value as bool : null,
          },
      };
    }
  }

  // Registers of the other terms (so each term keeps its own attendance).
  s.school.attendanceArchive.clear();
  for (final t in _map(json['attendanceArchive']).entries) {
    final weeks = <int, Map<String, Map<String, bool?>>>{};
    for (final week in _map(t.value).entries) {
      final weekNo = int.tryParse(week.key);
      if (weekNo == null) continue;
      weeks[weekNo] = {
        for (final st in _map(week.value).entries)
          st.key: {
            for (final d in _map(st.value).entries)
              d.key: d.value is bool ? d.value as bool : null,
          },
      };
    }
    s.school.attendanceArchive[t.key] = weeks;
  }
  s.school.weekArchive
    ..clear()
    ..addAll({
      for (final e in _map(json['weekArchive']).entries) e.key: _int(e.value, 1),
    });

  final scores = _map(json['scores']);
  if (scores.isNotEmpty) {
    s.school.scoreBook
      ..clear()
      ..addAll({
        for (final e in scores.entries)
          e.key: {for (final c in _map(e.value).entries) c.key: _int(c.value)},
      });
  }

  if (json['subjectResults'] is List) {
    s.school.subjectResults
      ..clear()
      ..addAll([for (final r in _list(json['subjectResults'])) _resultFromJson(r)]);
  }

  if (json['finalized'] is List) {
    s.school.finalizedResults
      ..clear()
      ..addAll([
        for (final t in _list(json['finalized']))
          TermResult(
            admissionNo: _str(t['admission'], ''),
            studentName: _str(t['name'], ''),
            className: _str(t['class'], ''),
            session: _str(t['session'], ''),
            term: _str(t['term'], ''),
            subjectResults: [
              for (final r in _list(t['subjects'])) _resultFromJson(r),
            ],
            average: _double(t['average']),
            position: _int(t['position'], 1),
            finalizedAt: _date(t['finalizedAt']),
          ),
      ]);
  }

  final remarks = _map(json['remarks']);
  if (remarks.isNotEmpty) {
    s.school._formMasterRemarks
      ..clear()
      ..addAll(_stringMap(remarks['formMaster']));
    s.school._houseMasterRemarks
      ..clear()
      ..addAll(_stringMap(remarks['houseMaster']));
    s.school._principalRemarks
      ..clear()
      ..addAll(_stringMap(remarks['principal']));
  }

  final ratings = _map(json['ratings']);
  if (ratings.isNotEmpty) {
    s.school._ratings
      ..clear()
      ..addAll({
        for (final e in ratings.entries) e.key: _stringMap(e.value),
      });
  }

  if (json['library'] is List) {
    s.school.saved
      ..clear()
      ..addAll([
        for (final m in _list(json['library']))
          TeachingMaterial(
            title: _str(m['title'], ''),
            subject: _str(m['subject'], ''),
            className: _str(m['class'], ''),
            topic: _str(m['topic'], ''),
            kind: _enumValue(MaterialKind.values, m['kind'], MaterialKind.lessonNote),
            content: _str(m['content'], ''),
            createdAt: _date(m['createdAt']),
          ),
      ]);
  }

  if (json['announcements'] is List) {
    s.school.announcements
      ..clear()
      ..addAll([
        for (final a in _list(json['announcements']))
          Announcement(
            title: _str(a['title'], ''),
            body: _str(a['body'], ''),
            date: _str(a['date'], ''),
            audience: _enumValue(AnnouncementAudience.values, a['audience'], AnnouncementAudience.both),
            className: _str(a['className'], ''),
          ),
      ]);
  }

  if (json['timetables'] is List) {
    s.school.timetables
      ..clear()
      ..addAll([
        for (final t in _list(json['timetables']))
          ExamTimetable(
            id: _str(t['id'], ''),
            title: _str(t['title'], ''),
            session: _str(t['session'], s.currentSession),
            term: _str(t['term'], s.currentTerm),
            instructions: _str(t['instructions'], ''),
            published: _bool(t['published'], false),
            version: _int(t['version'], 1),
            createdAt: _date(t['createdAt']),
            entries: [
              for (final e in _list(t['entries']))
                TimetableEntry(
                  subject: _str(e['subject'], ''),
                  classes: _strings(e['classes']),
                  date: _date(e['date']),
                  startTime: _str(e['start'], ''),
                  endTime: _str(e['end'], ''),
                  venue: _str(e['venue'], ''),
                  notes: _str(e['notes'], ''),
                ),
            ],
          )..serverId = _str(t['serverId'], ''),
      ]);
  }

  if (json['log'] is List) {
    s.school.activityLog
      ..clear()
      ..addAll([
        for (final e in _list(json['log']))
          ActivityEntry(_date(e['at']), _str(e['actor'], ''), _str(e['action'], '')),
      ]);
  }

  if (json['academicHistory'] is List) {
    s.school.academicHistory
      ..clear()
      ..addAll([
        for (final h in _list(json['academicHistory']))
          {for (final e in h.entries) e.key: '${e.value}'},
      ]);
  }
}

// --- value helpers -----------------------------------------------------------

Map<String, dynamic> _schemeToJson(AssessmentScheme s) => {
      'a1': s.a1,
      'a2': s.a2,
      't1': s.t1,
      't2': s.t2,
      'exam': s.exam,
    };

AssessmentScheme _schemeFromJson(Map<String, dynamic> m) => AssessmentScheme(
      a1: _int(m['a1']),
      a2: _int(m['a2']),
      t1: _int(m['t1']),
      t2: _int(m['t2']),
      exam: _int(m['exam']),
    );

Map<String, dynamic> _resultToJson(SubjectResult r) => {
      'admission': r.admissionNo,
      'name': r.studentName,
      'subject': r.subject,
      'class': r.className,
      'session': r.session,
      'term': r.term,
      'scores': r.scores,
      'total': r.total,
      'grade': r.grade,
      'draft': r.isDraft,
      'recordedBy': r.recordedByUsername,
      'updatedAt': r.updatedAt.toIso8601String(),
    };

SubjectResult _resultFromJson(Map<String, dynamic> m) => SubjectResult(
      admissionNo: _str(m['admission'], ''),
      studentName: _str(m['name'], ''),
      subject: _str(m['subject'], ''),
      className: _str(m['class'], ''),
      session: _str(m['session'], ''),
      term: _str(m['term'], ''),
      scores: {for (final e in _map(m['scores']).entries) e.key: _int(e.value)},
      total: _int(m['total']),
      grade: _str(m['grade'], '-'),
      isDraft: _bool(m['draft'], true),
      recordedByUsername: _str(m['recordedBy'], ''),
      updatedAt: _date(m['updatedAt']),
    );

Map<String, dynamic> _map(Object? v) =>
    v is Map ? {for (final e in v.entries) '${e.key}': e.value} : <String, dynamic>{};

List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? [for (final e in v) if (e is Map) _map(e)] : <Map<String, dynamic>>[];

List<String> _strings(Object? v) =>
    v is List ? [for (final e in v) if (e != null) '$e'] : <String>[];

Map<String, String> _stringMap(Object? v) => {
      for (final e in _map(v).entries) e.key: '${e.value ?? ''}',
    };

String _str(Object? v, String fallback) => v == null ? fallback : '$v';

int _int(Object? v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('$v') ?? fallback;
}

double _double(Object? v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  return double.tryParse('$v') ?? fallback;
}

bool _bool(Object? v, [bool fallback = false]) => v is bool ? v : '$v' == 'true';

DateTime _date(Object? v, [DateTime? fallback]) =>
    DateTime.tryParse('$v') ?? fallback ?? DateTime.now();

T _enumValue<T extends Enum>(List<T> values, Object? name, T fallback) {
  final wanted = '$name';
  for (final v in values) {
    if (v.name == wanted) return v;
  }
  return fallback;
}
