/// Report card arithmetic, taken from the school's own cards
/// (Science Day Private Secondary School, Jos) and kept pure so it can be
/// unit-tested and mirrored by the backend.
///
/// The rules the real cards follow:
///  * The class subject list is printed in full; a subject the student does not
///    offer is left blank rather than omitted.
///  * "Class Average" on a subject row is the class mean for that subject, not
///    the student's own average.
///  * The card's TOTAL / AV at the foot are the sum and mean of the subjects the
///    student actually recorded (983 / 18 = 54.6 on the JSS sample).
///  * The annual sheet's "Annual Ave" is the mean of the term scores, and its
///    "Weighted Score" is that average divided by ten (66 -> 6.6).
library;

import 'dart:typed_data';

import '../models/models.dart';
import 'assessment.dart';

/// One subject row on a termly card.
class TermCardRow {
  const TermCardRow({
    required this.subject,
    required this.scheme,
    this.result,
    this.classAverage,
    this.teacherSignatureBytes,
  });

  final String subject;

  /// The scheme in force for this subject; carried on the row so a change of
  /// scheme never silently re-reads old marks against new maxima.
  final AssessmentScheme scheme;

  /// Null when the student does not offer the subject, or has not been submitted.
  final SubjectResult? result;

  /// Class mean for this subject this term, when at least one result exists.
  final double? classAverage;

  /// Optional PNG bytes of the subject teacher's signature.
  final Uint8List? teacherSignatureBytes;

  bool get recorded => result != null;

  int? component(String key) => result?.scores[key];

  int? get total => result?.total;

  /// Recomputed from the raw total, so old results follow the current scale.
  String gradeFor(GradeScale scale) => total == null ? '-' : scale.gradeFor(total!);

  String remarkFor(GradeScale scale) => total == null ? '-' : scale.remarkFor(scale.gradeFor(total!));
}

/// Builds a student's termly card in the class's subject order, blanks included.
List<TermCardRow> buildTermCard({
  required List<String> classSubjects,
  required Iterable<SubjectResult> results,
  required AssessmentScheme Function(String subject) schemeFor,
  Map<String, double> classAverages = const {},
  Map<String, Uint8List> teacherSignaturesBySubject = const {},
}) {
  final bySubject = <String, SubjectResult>{for (final r in results) r.subject: r};
  return [
    for (final subject in classSubjects)
      TermCardRow(
        subject: subject,
        scheme: schemeFor(subject),
        result: bySubject[subject],
        classAverage: classAverages[subject],
        teacherSignatureBytes: teacherSignaturesBySubject[subject],
      ),
  ];
}

/// Class mean per subject for one class, session and term.
/// Drafts are excluded: a card never shows a mark the teacher has not submitted.
Map<String, double> classAveragesBySubject(
  Iterable<SubjectResult> all, {
  required String className,
  required String session,
  required String term,
}) {
  final sums = <String, int>{};
  final counts = <String, int>{};
  for (final r in all) {
    if (r.isDraft) continue;
    if (r.className != className || r.session != session || r.term != term) continue;
    sums[r.subject] = (sums[r.subject] ?? 0) + r.total;
    counts[r.subject] = (counts[r.subject] ?? 0) + 1;
  }
  return {for (final e in sums.entries) e.key: e.value / counts[e.key]!};
}

/// Sum of the recorded subjects' totals (the card's TOTAL).
int cardTotal(Iterable<TermCardRow> rows) =>
    rows.where((r) => r.recorded).fold(0, (sum, r) => sum + r.total!);

/// Mean of the recorded subjects (the card's AV). Null when nothing is recorded.
double? cardAverage(Iterable<TermCardRow> rows) {
  final recorded = rows.where((r) => r.recorded).toList();
  if (recorded.isEmpty) return null;
  return cardTotal(recorded) / recorded.length;
}

/// The annual sheet's "Weighted Score": the annual average on a ten-point scale.
double? weightedScore(double? annualAverage) =>
    annualAverage == null ? null : annualAverage / 10;

/// One subject row on the annual (end-of-session) summary sheet.
class AnnualRow {
  const AnnualRow({
    required this.subject,
    required this.termScores,
    required this.annualAverage,
    required this.weightedScore,
    required this.grade,
    required this.remark,
    this.classAverage,
  });

  final String subject;

  /// One entry per term, in term order; null where the subject was not recorded.
  final List<double?> termScores;

  final double? annualAverage;

  /// Annual average on a ten-point scale, as printed on the card.
  final double? weightedScore;

  final String grade;
  final String remark;
  final double? classAverage;

  bool get recorded => annualAverage != null;
}

/// Builds the annual summary. [scoresBySubject] maps a subject to its score in
/// each term (null where not recorded); shorter lists are padded with nulls.
List<AnnualRow> buildAnnualCard({
  required List<String> classSubjects,
  required Map<String, List<double?>> scoresBySubject,
  required GradeScale scale,
  Map<String, double> classAverages = const {},
}) {
  return [
    for (final subject in classSubjects)
      _annualRow(
        subject: subject,
        termScores: scoresBySubject[subject] ?? const [],
        classAverage: classAverages[subject],
        scale: scale,
      ),
  ];
}

AnnualRow _annualRow({
  required String subject,
  required List<double?> termScores,
  required double? classAverage,
  required GradeScale scale,
}) {
  final scores = List<double?>.generate(3, (i) => i < termScores.length ? termScores[i] : null);
  final present = scores.whereType<double>().toList();
  final average = present.isEmpty ? null : present.reduce((a, b) => a + b) / present.length;
  final grade = average == null ? '-' : scale.gradeFor(average.round());
  return AnnualRow(
    subject: subject,
    termScores: scores,
    annualAverage: average,
    weightedScore: weightedScore(average),
    grade: grade,
    remark: average == null ? '-' : scale.remarkFor(grade),
    classAverage: classAverage,
  );
}
