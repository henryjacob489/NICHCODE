enum UserRole { teacher, formMaster, admin }
enum MaterialKind { lessonNote, lessonPlan, examQuestions }
enum SchoolType { primary, secondary, both }

enum MediaType { image, diagram, chart, latex }

/// Who a school notice is for. Parents only ever see [parents] and [both].
enum AnnouncementAudience { parents, teachers, both }

String audienceLabel(AnnouncementAudience audience) => switch (audience) {
      AnnouncementAudience.parents => 'Parents',
      AnnouncementAudience.teachers => 'Teachers',
      AnnouncementAudience.both => 'Parents & teachers',
    };

String roleLabel(UserRole role) => switch (role) {
  UserRole.teacher => 'Teacher',
  UserRole.formMaster => 'Form Master',
  UserRole.admin => 'Administrator',
};

String kindLabel(MaterialKind kind) => switch (kind) {
  MaterialKind.lessonNote => 'Lesson note',
  MaterialKind.lessonPlan => 'Lesson plan',
  MaterialKind.examQuestions => 'Examination questions',
};

class Announcement {
  Announcement({
    required this.title,
    required this.body,
    required this.date,
    this.audience = AnnouncementAudience.both,
    this.className = '',
  });

  final String title, body, date;

  /// Who may read it. Defaults to everyone so old notices keep behaving.
  final AnnouncementAudience audience;

  /// Empty means the whole school; otherwise only that class sees it.
  final String className;

  bool get isForParents =>
      audience == AnnouncementAudience.parents || audience == AnnouncementAudience.both;

  bool get isForTeachers =>
      audience == AnnouncementAudience.teachers || audience == AnnouncementAudience.both;

  /// A parent of [childClass] may read this notice.
  bool visibleToParentOf(String childClass) =>
      isForParents && (className.isEmpty || className == childClass);
}

/// Rich media attached to teaching materials (images, diagrams, charts, LaTeX)
class MaterialMedia {
  const MaterialMedia({
    required this.id,
    required this.type,
    required this.url,
    this.altText,
    this.caption,
    this.metadata,
  });

  final String id;
  final MediaType type;
  final String url; // Server URL, base64 data URI, or local path
  final String? altText;
  final String? caption;
  final Map<String, dynamic>? metadata; // e.g., { "latex": "E=mc^2", "mermaid": "graph TD..." }
}

class TeachingMaterial {
  TeachingMaterial({
    required this.title,
    required this.subject,
    required this.className,
    required this.topic,
    required this.kind,
    required this.content,
    this.media = const [],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String title, subject, className, topic, content;
  final MaterialKind kind;
  final List<MaterialMedia> media;
  final DateTime createdAt;
}

/// One examination paper on the timetable. [classes] lists every class sitting
/// that paper, so a single entry can cover JSS 1A and JSS 1B.
class TimetableEntry {
  TimetableEntry({
    required this.subject,
    required this.classes,
    required this.date,
    required this.startTime,
    required this.endTime,
    this.venue = '',
    this.notes = '',
  });

  final String subject;
  final List<String> classes;
  final DateTime date;

  /// 'HH:MM' on a 24-hour clock.
  final String startTime, endTime;
  final String venue, notes;

  String get dateLabel => '${date.day}/${date.month}/${date.year}';

  /// True when this paper is for [className] and [start; end) overlaps [other].
  bool clashesWith(TimetableEntry other) {
    if (date != other.date) return false;
    if (!classes.any(other.classes.contains)) return false;
    return startTime.compareTo(other.endTime) < 0 && other.startTime.compareTo(endTime) < 0;
  }
}

class ExamTimetable {
  ExamTimetable({
    required this.id,
    required this.title,
    required this.session,
    required this.term,
    required this.entries,
    this.instructions = '',
    this.published = false,
    this.version = 1,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String title;
  final String session;
  final String term;
  final List<TimetableEntry> entries;
  final String instructions;
  final bool published;
  final int version;
  final DateTime createdAt;

  /// The server copy of this timetable, once it has been published. Null while
  /// it is a local draft. Kept so a revision updates the same server record
  /// instead of creating a duplicate.
  String? serverId;

  ExamTimetable copyWith({
    String? title,
    String? session,
    String? term,
    List<TimetableEntry>? entries,
    String? instructions,
    bool? published,
    int? version,
  }) =>
      ExamTimetable(
        id: id,
        title: title ?? this.title,
        session: session ?? this.session,
        term: term ?? this.term,
        entries: entries ?? this.entries,
        instructions: instructions ?? this.instructions,
        published: published ?? this.published,
        version: version ?? this.version,
        createdAt: createdAt,
      );

  /// Papers that a teacher of [className] should see.
  List<TimetableEntry> entriesForClass(String className) =>
      entries.where((e) => e.classes.isEmpty || e.classes.contains(className)).toList();
}

class SubjectResult {
  SubjectResult({
    required this.admissionNo, required this.studentName, required this.subject,
    required this.className, required this.session, required this.term,
    required this.scores, required this.total, required this.grade,
    this.isDraft = true, this.recordedByUsername = '', DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();
  final String admissionNo, studentName, subject, className, session, term, grade;
  final Map<String, int> scores;
  final int total;
  final bool isDraft;
  final String recordedByUsername;
  final DateTime updatedAt;
  double get percentage => total.toDouble();
}

class TermResult {
  TermResult({
    required this.admissionNo, required this.studentName, required this.className,
    required this.session, required this.term, required this.subjectResults,
    required this.average, required this.position, DateTime? finalizedAt,
  }) : finalizedAt = finalizedAt ?? DateTime.now();
  final String admissionNo, studentName, className, session, term;
  final List<SubjectResult> subjectResults;
  final double average;
  final int position;
  final DateTime finalizedAt;
}
