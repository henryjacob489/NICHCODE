/// Assessment structure and grading rules.
/// Pure Dart (no Flutter imports) so it is unit-testable and can be ported
/// to the Python backend with identical behaviour.
library;

enum Level { primary, jss, sss }

String levelLabel(Level level) => switch (level) {
      Level.primary => 'Primary',
      Level.jss => 'JSS',
      Level.sss => 'SSS',
    };

/// 'Primary 3A' -> primary, 'JSS 1A' -> jss, 'SS 2B' -> sss.
Level levelOfClass(String className) {
  final c = className.trim().toUpperCase();
  if (c.startsWith('PRIMARY')) return Level.primary;
  if (c.startsWith('JSS')) return Level.jss;
  if (c.startsWith('SS')) return Level.sss;
  throw ArgumentError('Unknown class "$className".');
}

/// How a subject's 100 marks are split. Keys used everywhere in the app:
/// a1, a2 (assignments), t1, t2 (tests), exam.
class AssessmentScheme {
  const AssessmentScheme({
    required this.a1,
    required this.a2,
    required this.t1,
    required this.t2,
    required this.exam,
  });

  final int a1, a2, t1, t2, exam;

  // Primary follows the same 60/40 split as JSS (see research notes: CA is
  // 60% at primary and JSS, 30% at SSS in the rules you gave). Admin-editable.
  static const primary = AssessmentScheme(a1: 10, a2: 10, t1: 20, t2: 20, exam: 40);
  static const jss = AssessmentScheme(a1: 10, a2: 10, t1: 20, t2: 20, exam: 40);
  static const sss = AssessmentScheme(a1: 5, a2: 5, t1: 10, t2: 10, exam: 70);

  static AssessmentScheme defaultFor(Level level) => switch (level) {
        Level.primary => primary,
        Level.jss => jss,
        Level.sss => sss,
      };

  int get caTotal => a1 + a2 + t1 + t2;
  int get total => caTotal + exam;

  Map<String, int> get limits => {'a1': a1, 'a2': a2, 't1': t1, 't2': t2, 'exam': exam};

  /// Null when valid, otherwise a message the admin screen can show.
  String? validate() {
    if ([a1, a2, t1, t2, exam].any((v) => v < 0)) return 'Marks cannot be negative.';
    if (total != 100) return 'Components must add up to 100 (currently $total).';
    return null;
  }

  AssessmentScheme copyWith({int? a1, int? a2, int? t1, int? t2, int? exam}) => AssessmentScheme(
        a1: a1 ?? this.a1,
        a2: a2 ?? this.a2,
        t1: t1 ?? this.t1,
        t2: t2 ?? this.t2,
        exam: exam ?? this.exam,
      );

  @override
  bool operator ==(Object other) =>
      other is AssessmentScheme &&
      other.a1 == a1 &&
      other.a2 == a2 &&
      other.t1 == t1 &&
      other.t2 == t2 &&
      other.exam == exam;

  @override
  int get hashCode => Object.hash(a1, a2, t1, t2, exam);
}

class GradeBand {
  const GradeBand(this.grade, this.min, this.max, [this.remark]);
  final String grade;
  final int min, max;
  final String? remark;
}

/// A grading scale such as WAEC A1-F9 or a Primary A-F scale.
/// Text form: 'A1(75-100), B2(70-74), ... F9(0-39)'.
class GradeScale {
  GradeScale(List<GradeBand> input)
      : bands = List.unmodifiable([...input]..sort((a, b) => b.min.compareTo(a.min)));

  /// Sorted from the highest band to the lowest.
  final List<GradeBand> bands;

  static final RegExp _bandPattern =
      RegExp(r'([A-Za-z][A-Za-z0-9]*)\s*\(\s*(\d{1,3})\s*-\s*(\d{1,3})\s*\)');

  static GradeScale? tryParse(String text, {Map<String, String> remarks = const {}}) {
    final bands = _bandPattern
        .allMatches(text)
        .map((m) => GradeBand(m[1]!, int.parse(m[2]!), int.parse(m[3]!), remarks[m[1]!]))
        .toList();
    if (bands.isEmpty) return null;
    return GradeScale(bands);
  }

  // WAEC scale and remarks as published for the WAEC/NECO grade scale.
  static const waecText =
      'A1(75-100), B2(70-74), B3(65-69), C4(60-64), C5(55-59), C6(50-54), D7(45-49), E8(40-44), F9(0-39)';
  static final GradeScale waec = tryParse(waecText, remarks: const {
    'A1': 'Excellent',
    'B2': 'Very Good',
    'B3': 'Good',
    'C4': 'Credit',
    'C5': 'Credit',
    'C6': 'Credit',
    'D7': 'Pass',
    'E8': 'Pass',
    'F9': 'Fail',
  })!;

  // Letter scale taken from a sample Nigerian Primary report card.
  // Only one sample was found, so the admin can override it.
  static const primaryLettersText = 'A(70-100), B(60-69), C(55-59), D(50-54), E(40-49), F(0-39)';
  static final GradeScale primaryLetters = tryParse(primaryLettersText)!;

  // JSS cards use plain letters with the remarks Good / Pass / Fail, unlike the
  // SSS cards' WAEC A1-F9. The bands are an editable default: the sample cards'
  // handwritten grades do not agree with each other, so the admin sets these.
  static const jssLettersText = 'A(75-100), C(60-74), P(50-59), F(0-49)';
  static final GradeScale jssLetters = tryParse(jssLettersText, remarks: const {
    'A': 'Excellent',
    'C': 'Good',
    'P': 'Pass',
    'F': 'Fail',
  })!;

  /// The scale a level uses unless the school overrides it.
  static GradeScale defaultFor(Level level) => switch (level) {
        Level.primary => primaryLetters,
        Level.jss => jssLetters,
        Level.sss => waec,
      };

  String get failGrade => bands.last.grade;
  bool isFail(String grade) => grade == failGrade;

  String gradeFor(int score) {
    final s = score < 0 ? 0 : (score > 100 ? 100 : score);
    for (final b in bands) {
      if (s >= b.min && s <= b.max) return b.grade;
    }
    return failGrade;
  }

  String remarkFor(String grade) {
    for (final b in bands) {
      if (b.grade == grade && b.remark != null) return b.remark!;
    }
    if (grade == bands.first.grade) return 'Excellent';
    if (isFail(grade)) return 'Fail';
    return 'Pass';
  }

  /// Null when the scale covers 0-100 exactly once with no gaps or overlaps.
  String? validate() {
    final asc = bands.reversed.toList();
    if (bands.map((b) => b.grade).toSet().length != bands.length) {
      return 'Grade names must be unique.';
    }
    for (final b in asc) {
      if (b.min > b.max) return '${b.grade} has its range reversed (${b.min}-${b.max}).';
    }
    if (asc.first.min != 0) return 'The lowest grade must start at 0.';
    if (asc.last.max != 100) return 'The highest grade must end at 100.';
    for (var i = 1; i < asc.length; i++) {
      if (asc[i].min != asc[i - 1].max + 1) {
        return '${asc[i - 1].grade} and ${asc[i].grade} must be consecutive, with no gap or overlap.';
      }
    }
    return null;
  }
}
