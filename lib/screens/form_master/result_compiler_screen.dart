import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/print_service.dart';
import '../../core/theme.dart';
import '../../data/sync_service.dart';
import '../../domain/assessment.dart';
import '../../domain/report_card.dart';
import '../../pdf/report_pdf.dart';
import '../../providers/app_state.dart';

/// Result compilation, laid out to match the school's printed cards:
///  * JSS: Class Assignment 10, Test 10, Test 20, Test 20, Exam 40
///  * SSS: Class Assignment 5, Test 5, Test 10, Test 10, Exam 70
/// Both print Class Average per subject, the grade (the SSS column is headed
/// "Position Or Grade" and carries the grade), remarks and a signature line.
const double _sheetWidth = 820;

String _d(DateTime d) => '${d.day}/${d.month}/${d.year}';

String _reportTitle(Level level) => switch (level) {
      Level.primary => 'PRIMARY SCHOOL TERMLY REPORT',
      Level.jss => 'JUNIOR SECONDARY SCHOOL TERMLY REPORT',
      Level.sss => 'SENIOR SECONDARY SCHOOL TERMLY REPORT',
    };

String _annualTitle(Level level) => switch (level) {
      Level.primary => 'PRIMARY SCHOOL ANNUAL REPORT',
      Level.jss => 'JUNIOR SECONDARY SCHOOL ANNUAL REPORT',
      Level.sss => 'SENIOR SECONDARY SCHOOL ANNUAL REPORT',
    };

/// Publishes a class's approved results to the parent portal and shows the
/// one-time parent logins the school must hand out.
Future<void> publishClassToPortal(BuildContext context, String className) async {
  final messenger = ScaffoldMessenger.of(context);
  final students = appState.publishPayloadFor(className);
  if (students.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(content: Text('There are no approved results in this class yet.')),
    );
    return;
  }

  final unfinalized = appState.getStudentsByClass(className).where((student) {
    final admission = student['admission'].toString();
    final hasResults = appState
        .resultsFor(admission, includeDrafts: false)
        .any((r) => r.className == className);
    return hasResults && appState.finalizedResultFor(admission) == null;
  }).length;
  final missingContact = students
      .where((s) => '${s['father_name']}'.trim().isEmpty || '${s['whatsapp']}'.trim().isEmpty)
      .length;

  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Publish results to parents?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${students.length} student(s) will become visible to their parents.'),
            if (unfinalized > 0) ...[
              const SizedBox(height: 6),
              Text('$unfinalized student(s) are not finalized yet.',
                  style: const TextStyle(color: Colors.deepOrange, fontSize: 12)),
            ],
            if (missingContact > 0) ...[
              const SizedBox(height: 6),
              Text(
                '$missingContact student(s) have no father name or WhatsApp number, so no parent login can be created for them.',
                style: const TextStyle(color: Colors.deepOrange, fontSize: 12),
              ),
            ],
            const SizedBox(height: 10),
            const Text(
              'Only approved (submitted) results are sent. Drafts, internal notes and staff details never leave this phone.',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish')),
      ],
    ),
  );
  if (go != true) return;

  final credentials = await syncService.publishResultsToPortal(
    session: appState.currentSession,
    term: appState.currentTerm,
    students: students,
  );
  if (credentials == null) {
    messenger.showSnackBar(const SnackBar(
      content: Text('Could not publish. Sign in to the school server under Sync & Backup, then try again.'),
    ));
    return;
  }
  if (!context.mounted) return;

  final names = {
    for (final student in students) '${student['admission_no']}': '${student['name']}',
  };
  final lines = [
    for (final row in credentials)
      '${row['parent_name']} | ${names[row['student_admission']] ?? row['student_admission']} | '
          'Login: ${row['login_id']} | Password: ${row['password']}',
  ].join('\n');

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(credentials.isEmpty ? 'Published' : 'Parent logins created'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${students.length} result(s) published for $className.'),
            const SizedBox(height: 8),
            if (credentials.isEmpty)
              const Text(
                'No new parent accounts were needed: these parents already had logins.',
                style: TextStyle(fontSize: 12, color: muted),
              )
            else ...[
              Text('${credentials.length} new parent account(s). Give these out:',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              for (final row in credentials)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${row['parent_name']}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      Text('Child: ${names[row['student_admission']] ?? row['student_admission']}',
                          style: const TextStyle(fontSize: 11, color: muted)),
                      SelectableText('${row['login_id']} • ${row['password']}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: lines));
                  messenger.showSnackBar(const SnackBar(content: Text('Login details copied.')));
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copy all logins'),
              ),
            ],
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
    ),
  );
}

Widget _notFormMaster() => Scaffold(
      appBar: AppBar(title: const Text('Result Compiler')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Only a Form Master can compile results. Claim Form Master for your class in your profile, or ask the administrator.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
        ),
      ),
    );

/// The three columns that only the cards need, in the order they print.
const List<String> _scoreKeys = ['a1', 'a2', 't1', 't2', 'exam'];

class ResultCompilerListScreen extends StatelessWidget {
  const ResultCompilerListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final cls = appState.formMasterClass;
        if (cls == null) return _notFormMaster();
        final students = appState.formMasterRoster;
        final pending = appState.pendingSubmissions(cls);
        final finalized = students.any(
          (s) => appState.finalizedResultFor(s['admission'].toString()) != null,
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Result Compiler'),
            actions: [
              IconButton(
                tooltip: 'Publish results to parents',
                icon: const Icon(Icons.cloud_upload_outlined),
                onPressed: students.isEmpty ? null : () => publishClassToPortal(context, cls),
              ),
              IconButton(
                tooltip: 'Annual summary',
                icon: const Icon(Icons.calendar_month),
                onPressed: students.isEmpty
                    ? null
                    : () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const AnnualSummaryScreen()),
                        ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$cls • ${appState.currentTerm}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: ink)),
                      const SizedBox(height: 6),
                      Text(
                        pending.isEmpty
                            ? 'All subject teachers have submitted.'
                            : '${pending.length} subject entries are still waiting for teachers.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: pending.isEmpty ? teal : Colors.orange,
                        ),
                      ),
                      if (finalized) ...[
                        const SizedBox(height: 10),
                        Row(children: [
                          const Icon(Icons.check_circle, color: teal, size: 18),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text('Class results are finalized.',
                                style: TextStyle(fontSize: 12, color: muted)),
                          ),
                          TextButton(
                            onPressed: () => appState.reopenClass(cls),
                            child: const Text('Reopen'),
                          ),
                        ]),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Select a student to compile their term result.',
                  style: TextStyle(color: muted)),
              const SizedBox(height: 10),
              if (students.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text('Add students to your class roster first.',
                        style: TextStyle(color: muted)),
                  ),
                ),
              for (var i = 0; i < students.length; i++) _studentTile(context, cls, students, i),
            ],
          ),
        );
      },
    );
  }

  Widget _studentTile(
      BuildContext context, String cls, List<Map<String, dynamic>> students, int i) {
    final s = students[i];
    final adm = s['admission'].toString();
    final expected = appState
        .subjectListFor(cls)
        .where((sub) => appState.getSelectedStudents(cls, sub).contains(adm))
        .length;
    final done = appState
        .resultsFor(adm, includeDrafts: false)
        .where((r) => r.className == cls)
        .length;
    final record = appState.finalizedResultFor(adm);
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person)),
        title: Text(s['name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('Adm No: $adm • $done/$expected subjects submitted'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => CompilationScreen(startIndex: i)),
              ),
              child: const Text('Compile'),
            ),
            if (record != null)
              Text('Pos ${record.position}',
                  style: const TextStyle(fontSize: 10, color: muted)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Termly card
// ---------------------------------------------------------------------------

class CompilationScreen extends StatefulWidget {
  const CompilationScreen({super.key, this.startIndex = 0});
  final int startIndex;

  @override
  State<CompilationScreen> createState() => _CompilationScreenState();
}

class _CompilationScreenState extends State<CompilationScreen> {
  late int _index = widget.startIndex;
  final _fm = TextEditingController();
  final _hm = TextEditingController();
  final _pr = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadRemarks();
    unawaited(appState.refreshSignatureVerification());
  }

  @override
  void dispose() {
    _persistRemarks();
    _fm.dispose();
    _hm.dispose();
    _pr.dispose();
    super.dispose();
  }

  String? get _admission {
    final students = appState.formMasterRoster;
    if (students.isEmpty) return null;
    return students[_index.clamp(0, students.length - 1)]['admission'].toString();
  }

  void _loadRemarks() {
    final adm = _admission;
    if (adm == null) return;
    _fm.text = appState.formMasterRemarkFor(adm);
    _hm.text = appState.houseMasterRemarkFor(adm);
    _pr.text = appState.principalRemarkFor(adm);
  }

  void _persistRemarks() {
    final adm = _admission;
    if (adm == null) return;
    appState.setFormMasterRemark(adm, _fm.text);
    appState.setHouseMasterRemark(adm, _hm.text);
    appState.setPrincipalRemark(adm, _pr.text);
  }

  void _goTo(int i) {
    _persistRemarks();
    setState(() => _index = i);
    _loadRemarks();
  }

  Future<void> _finalize(String cls) async {
    _persistRemarks();
    final pending = appState.pendingSubmissions(cls);
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finalize class results?'),
        content: Text(
          pending.isEmpty
              ? 'This calculates class averages and positions. Teachers will not be able to change scores until you reopen the class.'
              : '${pending.length} subject entries have not been submitted yet. Students are ranked on what has been submitted so far. Teachers cannot change scores until you reopen the class.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Finalize')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    appState.finalizeClass(cls);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Class finalized. Positions are now on record.')),
    );
  }

  Uint8List? _signatureBytes(String base64) {
    if (base64.trim().isEmpty) return null;
    try {
      return base64Decode(base64.trim());
    } catch (_) {
      // A damaged image must never stop the sheet from printing.
      return null;
    }
  }

  /// Signature of whoever teaches [subject] in [cls] (null when none saved).
  Uint8List? _subjectSignature(String cls, String subject) =>
      _signatureBytes(appState.subjectTeacherSignature(cls, subject));

  Map<String, Uint8List> _subjectSignatures(String cls, List<TermCardRow> rows) {
    final out = <String, Uint8List>{};
    for (final row in rows) {
      final bytes = _subjectSignature(cls, row.subject);
      if (bytes != null) out[row.subject] = bytes;
    }
    return out;
  }

  Map<String, String> _subjectSignatureNotes(String cls, List<TermCardRow> rows) {
    final out = <String, String>{};
    for (final row in rows) {
      // Find the teacher who teaches this subject in this class
      for (final e in appState.school.assignments.entries) {
        final teaches = e.value.any(
          (a) => a.subject == row.subject && a.className == cls,
        );
        if (teaches) {
          final note = appState.signatureCaptionFor(e.key);
          if (note != null) out[row.subject] = note;
          break;
        }
      }
    }
    return out;
  }

  Future<void> _printCard(
    String cls,
    Map<String, dynamic> student,
    List<TermCardRow> rows,
    AssessmentScheme header,
    GradeScale scale,
  ) async {
    _persistRemarks();
    final adm = student['admission'].toString();
    final name = student['name'].toString();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final subjectNotes = _subjectSignatureNotes(cls, rows);
      final formMasterNote = appState.signatureCaptionFor(appState.teacherUsername);
      final principalNote = appState.signatureCaptionFor('principal');
      final bytes = await buildTermlyCardPdf(
        schoolName: appState.schoolName,
        title: _reportTitle(levelOfClass(cls)),
        session: appState.currentSession,
        term: appState.currentTerm,
        termBegins: appState.termBegins,
        termEnds: appState.termEnds,
        className: cls,
        classSize: appState.classSize(cls),
        studentName: name,
        admissionNo: adm,
        gender: (student['gender'] ?? 'N/A').toString(),
        stateOfOrigin: _orNA(student['state']),
        lga: _orNA(student['lga']),
        rows: rows,
        headerScheme: header,
        scale: scale,
        ratings: appState.ratingsFor(adm),
        formMasterName: appState.name,
        formMasterSignatureBytes: _signatureBytes(appState.teacherSignatureBase64),
        formMasterRemark: appState.formMasterRemarkFor(adm),
        houseMasterRemark: appState.houseMasterRemarkFor(adm),
        principalRemark: appState.principalRemarkFor(adm),
        principalSignatureBytes: _signatureBytes(appState.principalSignatureBase64),
        schoolStampBytes: _signatureBytes(appState.schoolStampBase64),
        subjectSignatures: _subjectSignatures(cls, rows),
        subjectSignatureNotes: subjectNotes,
        formMasterSignatureNote: formMasterNote,
        principalSignatureNote: principalNote,
      );
      final printed = await printOrSavePdf(bytes, '$name - $cls ${appState.currentTerm}');
      if (printed.message != null) {
        messenger.showSnackBar(SnackBar(content: Text(printed.message!)));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not prepare the PDF: $e')));
    }
  }

  Future<void> _shareViaWhatsApp(
    String cls,
    Map<String, dynamic> student,
    List<TermCardRow> rows,
    AssessmentScheme header,
    GradeScale scale,
  ) async {
    _persistRemarks();
    final adm = student['admission'].toString();
    final name = student['name'].toString();
    final whatsapp = '${student['whatsapp'] ?? ''}'.trim();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final subjectNotes = _subjectSignatureNotes(cls, rows);
      final formMasterNote = appState.signatureCaptionFor(appState.teacherUsername);
      final principalNote = appState.signatureCaptionFor('principal');
      final bytes = await buildTermlyCardPdf(
        schoolName: appState.schoolName,
        title: _reportTitle(levelOfClass(cls)),
        session: appState.currentSession,
        term: appState.currentTerm,
        termBegins: appState.termBegins,
        termEnds: appState.termEnds,
        className: cls,
        classSize: appState.classSize(cls),
        studentName: name,
        admissionNo: adm,
        gender: (student['gender'] ?? 'N/A').toString(),
        stateOfOrigin: _orNA(student['state']),
        lga: _orNA(student['lga']),
        rows: rows,
        headerScheme: header,
        scale: scale,
        ratings: appState.ratingsFor(adm),
        formMasterName: appState.name,
        formMasterSignatureBytes: _signatureBytes(appState.teacherSignatureBase64),
        formMasterRemark: appState.formMasterRemarkFor(adm),
        houseMasterRemark: appState.houseMasterRemarkFor(adm),
        principalRemark: appState.principalRemarkFor(adm),
        principalSignatureBytes: _signatureBytes(appState.principalSignatureBase64),
        schoolStampBytes: _signatureBytes(appState.schoolStampBase64),
        subjectSignatures: _subjectSignatures(cls, rows),
        subjectSignatureNotes: subjectNotes,
        formMasterSignatureNote: formMasterNote,
        principalSignatureNote: principalNote,
      );
      final dir = await getTemporaryDirectory();
      final safeName = '${name}_${cls}_${appState.currentTerm}_${appState.currentSession}'
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final file = File('${dir.path}${Platform.pathSeparator}$safeName.pdf');
      await file.writeAsBytes(bytes, flush: true);

      final phoneHint = whatsapp.isEmpty ? '' : ' (Parent WhatsApp: $whatsapp)';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf', name: '$safeName.pdf')],
          subject: '$name - $cls ${appState.currentTerm} Report Card',
          text: 'Termly report card for $name ($cls) - ${appState.currentTerm} ${appState.currentSession}.$phoneHint',
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not share the PDF: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cls = appState.formMasterClass;
    if (cls == null) return _notFormMaster();
    final students = appState.formMasterRoster;
    if (students.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Compile Results')),
        body: const Center(child: Text('Add students to the roster first.')),
      );
    }

    final i = _index.clamp(0, students.length - 1);
    final student = students[i];
    final adm = student['admission'].toString();
    final level = levelOfClass(cls);
    final scale = appState.scaleFor(level);
    final scheme = appState.schemeFor(level);
    final finalized = appState.finalizedResultFor(adm) != null;

    // Overall class average: sum of each student's average / number of students.
    var classSum = 0.0;
    var classCount = 0;
    for (final st in students) {
      final a = st['admission'].toString();
      final rs = appState
          .resultsFor(a, includeDrafts: false)
          .where((r) => r.className == cls)
          .toList();
      if (rs.isEmpty) continue;
      classSum += rs.fold<int>(0, (s, r) => s + r.total) / rs.length;
      classCount++;
    }
    final classAverage = classCount == 0 ? 0.0 : classSum / classCount;

    final rows = buildTermCard(
      classSubjects: appState.subjectListFor(cls),
      results: appState.resultsFor(adm, includeDrafts: false).where((r) => r.className == cls),
      schemeFor: (subject) => appState.schemeForSubject(cls, subject),
      classAverages: classAveragesBySubject(
        appState.subjectResults,
        className: cls,
        session: appState.currentSession,
        term: appState.currentTerm,
      ),
    );
    final ratings = appState.ratingsFor(adm);

    return Scaffold(
      appBar: AppBar(
        title: Text('Compile (${i + 1}/${students.length})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Share via WhatsApp',
            onPressed: () => _shareViaWhatsApp(cls, student, rows, scheme, scale),
          ),
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'Print / export',
            onPressed: () => _printCard(cls, student, rows, scheme, scale),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (finalized)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                const Icon(Icons.check_circle, color: teal, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('This class is finalized. Reopen it on the previous screen to edit scores.',
                      style: TextStyle(fontSize: 12)),
                ),
                TextButton(
                  onPressed: () => appState.reopenClass(cls),
                  child: const Text('Reopen'),
                ),
              ]),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Card(
              child: Container(
                width: _sheetWidth,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CardHeader(
                      student: student,
                      className: cls,
                      level: level,
                      title: _reportTitle(level),
                    ),
                    const SizedBox(height: 10),
                    _termTable(rows, scheme, scale),
                    const SizedBox(height: 8),
                    _totalsRow(rows, classAverage),
                    const SizedBox(height: 14),
                    _ratingsTable(adm, ratings),
                    const SizedBox(height: 12),
                    _remarksBlock(),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: i > 0 ? () => _goTo(i - 1) : null,
                  child: const Text('Previous'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => i < students.length - 1 ? _goTo(i + 1) : _finalize(cls),
                  child: Text(i == students.length - 1 ? 'Finalize Class' : 'Next Student'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _shareViaWhatsApp(cls, student, rows, scheme, scale),
              icon: const Icon(Icons.share),
              label: const Text('Share via WhatsApp'),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _termTable(List<TermCardRow> rows, AssessmentScheme scheme, GradeScale scale) => Table(
        border: TableBorder.all(color: Colors.black, width: 0.8),
        columnWidths: const {
          0: FlexColumnWidth(3.2),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
          3: FlexColumnWidth(1),
          4: FlexColumnWidth(1),
          5: FlexColumnWidth(1),
          6: FlexColumnWidth(1.1),
          7: FlexColumnWidth(1.3),
          8: FlexColumnWidth(1.1),
          9: FlexColumnWidth(2.2),
          10: FlexColumnWidth(1.4),
        },
        children: [
          TableRow(
            decoration: BoxDecoration(color: Colors.grey.shade200),
            children: [
              _head('CORE SUBJECTS', null, align: TextAlign.left),
              _head('CLASS\nASSIGNMENT\n(${scheme.a1})', null),
              _head('TEST 1\n(${scheme.a2})', null),
              _head('TEST 2\n(${scheme.t1})', null),
              _head('TEST 3\n(${scheme.t2})', null),
              _head('EXAM\n(${scheme.exam})', null),
              _head('TOTAL\nSCORES', null),
              _head('CLASS\nAVERAGE', null),
              _head('POSITION\nOR GRADE', null),
              _head('REMARKS', null),
              _head('SIGNATURE', null),
            ],
          ),
          for (final row in rows) _subjectRow(row, scale, scheme),
        ],
      );

  TableRow _subjectRow(TermCardRow row, GradeScale scale, AssessmentScheme header) {
    final grade = row.gradeFor(scale);
    final fail = row.recorded && scale.isFail(grade);
    final subject = row.scheme == header
        ? row.subject
        : '${row.subject}\n(${row.scheme.a1}/${row.scheme.a2}/${row.scheme.t1}/${row.scheme.t2}/${row.scheme.exam})';
    return TableRow(children: [
      _cell(subject, size: 9, align: TextAlign.left),
      for (final key in _scoreKeys) _cell(row.component(key)?.toString() ?? '-'),
      _cell(row.total?.toString() ?? '-', bold: row.recorded),
      _cell(row.classAverage?.toStringAsFixed(1) ?? '-'),
      _cell(grade, bold: row.recorded, color: fail ? Colors.red : null),
      _cell(row.remarkFor(scale), size: 9, color: fail ? Colors.red : null),
      _signatureCell(appState.formMasterClass, row.subject),
    ]);
  }

  /// The subject teacher's signature picture (blank when none was saved).
  Widget _signatureCell(String? cls, String subject) {
    if (cls == null) return _cell('');
    final bytes = _subjectSignature(cls, subject);
    if (bytes == null) return _cell('');

    // Find the teacher who teaches this subject
    final signerId = appState.subjectTeacherUsername(cls, subject) ?? '';

    final caption = signerId.isNotEmpty ? appState.signatureCaptionFor(signerId) : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(3),
          child: Center(child: Image.memory(bytes, height: 22, fit: BoxFit.contain)),
        ),
        if (caption != null)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              caption,
              style: const TextStyle(fontSize: 6, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _totalsRow(List<TermCardRow> rows, double classAverage) {
    final total = cardTotal(rows);
    final average = cardAverage(rows);
    return Align(
      alignment: Alignment.centerRight,
      child: Text(
        'TOTAL = $total     AV = ${average?.toStringAsFixed(1) ?? '-'}     '
        'CLASS AVERAGE = ${classAverage.toStringAsFixed(2)}',
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }

  Widget _ratingsTable(String adm, Map<String, String> ratings) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('RATINGS',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Table(
                  border: TableBorder.all(color: Colors.grey.shade400, width: 0.7),
                  columnWidths: const {
                    0: FlexColumnWidth(4),
                    1: FlexColumnWidth(1),
                    2: FlexColumnWidth(1),
                    3: FlexColumnWidth(1),
                    4: FlexColumnWidth(1),
                    5: FlexColumnWidth(1),
                  },
                  children: [
                    TableRow(
                      decoration: BoxDecoration(color: Colors.grey.shade200),
                      children: [
                        _head('BEHAVIOUR AND ACTIVITIES', null, align: TextAlign.left),
                        for (final g in const ['A', 'B', 'C', 'D', 'E']) _head(g, null),
                      ],
                    ),
                    for (final trait in AppState.behaviourTraits)
                      TableRow(children: [
                        _cell(trait, size: 9, align: TextAlign.left),
                        for (final g in const ['A', 'B', 'C', 'D', 'E'])
                          InkWell(
                            onTap: () => setState(() {
                              final current = ratings[trait] ?? '-';
                              appState.setRating(adm, trait, current == g ? '-' : g);
                            }),
                            child: SizedBox(
                              height: 24,
                              child: Center(
                                child: Text(
                                  (ratings[trait] ?? '-') == g ? '✓' : '',
                                  style: const TextStyle(
                                      fontSize: 12, fontWeight: FontWeight.bold, color: teal),
                                ),
                              ),
                            ),
                          ),
                      ]),
                  ],
                ),
                const SizedBox(height: 4),
                const Text('Tap a box to rate the student; tap it again to clear.',
                    style: TextStyle(fontSize: 8, color: muted)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('KEY TO RATING',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text(AppState.ratingKey, style: TextStyle(fontSize: 9, height: 1.5)),
              ],
            ),
          ),
        ],
      );

  Widget _remarksBlock() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          _remarkAutocomplete(
            label: 'Form Master\'s Remark',
            controller: _fm,
            options: AppState.formMasterRemarkOptions,
            onChanged: (v) {
              final adm = _admission;
              if (adm != null) appState.setFormMasterRemark(adm, v);
            },
          ),
          _signatureLine('Form Master: ${appState.name}',
              image: _signatureBytes(appState.teacherSignatureBase64),
              caption: appState.signatureCaptionFor(appState.teacherUsername)),
          const SizedBox(height: 8),
          _remarkAutocomplete(
            label: 'House Master\'s Remark (optional)',
            controller: _hm,
            options: AppState.houseMasterRemarkOptions,
            onChanged: (v) {
              final adm = _admission;
              if (adm != null) appState.setHouseMasterRemark(adm, v);
            },
          ),
          _signatureLine('House Master'),
          const SizedBox(height: 8),
          _remarkAutocomplete(
            label: 'Principal\'s Remark',
            controller: _pr,
            options: AppState.principalRemarkOptions,
            onChanged: (v) {
              final adm = _admission;
              if (adm != null) appState.setPrincipalRemark(adm, v);
            },
          ),
          _signatureLine('Principal / Head Teacher',
              image: _signatureBytes(appState.principalSignatureBase64),
              stamp: _signatureBytes(appState.schoolStampBase64),
              caption: appState.signatureCaptionFor('principal')),
        ],
      );

  Widget _remarkAutocomplete({
    required String label,
    required TextEditingController controller,
    required List<String> options,
    required ValueChanged<String> onChanged,
  }) {
    return Autocomplete<String>(
      optionsBuilder: (TextEditingValue textEditingValue) {
        if (textEditingValue.text.isEmpty) {
          return options;
        }
        return options.where((String option) =>
            option.toLowerCase().contains(textEditingValue.text.toLowerCase()));
      },
      displayStringForOption: (String option) => option,
      fieldViewBuilder: (BuildContext context,
          TextEditingController fieldController,
          FocusNode focusNode,
          VoidCallback onFieldSubmitted) {
        // Sync the provided controller with our internal controller
        if (fieldController.text != controller.text) {
          fieldController.text = controller.text;
          fieldController.selection = TextSelection.collapsed(offset: controller.text.length);
        }
        return TextField(
          controller: fieldController,
          focusNode: focusNode,
          maxLines: 2,
          style: const TextStyle(fontSize: 11),
          decoration: InputDecoration(labelText: label, isDense: true),
          onChanged: (value) {
            controller.text = value;
            controller.selection = TextSelection.collapsed(offset: value.length);
            onChanged(value);
          },
          onSubmitted: (_) => onFieldSubmitted(),
        );
      },
      onSelected: (String selection) {
        controller.text = selection;
        controller.selection = TextSelection.collapsed(offset: selection.length);
        onChanged(selection);
      },
    );
  }

  Widget _signatureLine(String role, {Uint8List? image, Uint8List? stamp, String? caption}) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(role, style: const TextStyle(fontSize: 10))),
                if (stamp != null) ...[
                  Image.memory(stamp, height: 30, width: 30, fit: BoxFit.contain),
                  const SizedBox(width: 6),
                ],
                if (image != null) ...[
                  const Text('Signature: ', style: TextStyle(fontSize: 10)),
                  Image.memory(image, height: 22, fit: BoxFit.contain),
                  Text('   Date: ${_d(DateTime.now())}', style: const TextStyle(fontSize: 10)),
                ] else
                  Text('Signature: ____________   Date: ${_d(DateTime.now())}',
                      style: const TextStyle(fontSize: 10)),
              ],
            ),
            if (caption != null)
              Padding(
                padding: const EdgeInsets.only(top: 1, left: 4),
                child: Text(
                  caption,
                  style: const TextStyle(fontSize: 6, color: Colors.grey),
                ),
              ),
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
// Shared card pieces
// ---------------------------------------------------------------------------

Widget _head(String label, int? max, {TextAlign align = TextAlign.center}) => Padding(
      padding: const EdgeInsets.all(3),
      child: Text(
        max == null ? label : '$label\n($max)',
        textAlign: align,
        style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w900, height: 1.15),
      ),
    );

Widget _cell(String text,
        {bool bold = false, double size = 10, Color? color, TextAlign align = TextAlign.center}) =>
    Padding(
      padding: const EdgeInsets.all(3),
      child: Text(
        text,
        textAlign: align,
        style: TextStyle(
          fontSize: size,
          fontWeight: bold ? FontWeight.bold : FontWeight.w500,
          color: color,
          height: 1.2,
        ),
      ),
    );

class _CardHeader extends StatelessWidget {
  const _CardHeader({
    required this.student,
    required this.className,
    required this.level,
    required this.title,
  });

  final Map<String, dynamic> student;
  final String className;
  final Level level;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(Icons.school, size: 30, color: ink),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                children: [
                  Text(appState.schoolName.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w900, color: ink)),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        const Text('PART: COGNITIVE DOMAIN',
            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.red)),
        const Divider(thickness: 1, color: Colors.black),
        _line([
          ('Name of Student', '${student['name']}'),
          ('Sex', '${student['gender'] ?? 'N/A'}'),
          ('Term', appState.currentTerm),
        ]),
        _line([
          ('Nationality', 'Nigerian'),
          ('State of Origin', _orNA(student['state'])),
          ('LGA', _orNA(student['lga'])),
        ]),
        _line([
          ('Class', className),
          ('No in Class', '${appState.classSize(className)}'),
          ('Year', appState.currentSession),
        ]),
        _line([
          ('Term Ending', _d(appState.termEnds)),
          ('Term Begins', _d(appState.termBegins)),
          ('', ''),
        ]),
      ],
    );
  }

  Widget _line(List<(String, String)> fields) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            for (final (label, value) in fields)
              Expanded(
                flex: label.isEmpty ? 1 : 5,
                child: label.isEmpty
                    ? const SizedBox.shrink()
                    : RichText(
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          style: const TextStyle(fontSize: 9, color: Colors.black),
                          children: [
                            TextSpan(
                                text: '$label: ',
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            TextSpan(text: value),
                          ],
                        ),
                      ),
              ),
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
// Annual summary
// ---------------------------------------------------------------------------

class AnnualSummaryScreen extends StatefulWidget {
  const AnnualSummaryScreen({super.key});

  @override
  State<AnnualSummaryScreen> createState() => _AnnualSummaryScreenState();
}

class _AnnualSummaryScreenState extends State<AnnualSummaryScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final cls = appState.formMasterClass;
    if (cls == null) return _notFormMaster();
    final students = appState.formMasterRoster;
    if (students.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Annual Summary')),
        body: const Center(child: Text('Add students to the roster first.')),
      );
    }

    final i = _index.clamp(0, students.length - 1);
    final student = students[i];
    final adm = student['admission'].toString();
    final level = levelOfClass(cls);
    final scale = appState.scaleFor(level);
    final rows = buildAnnualCard(
      classSubjects: appState.subjectListFor(cls),
      scoresBySubject: appState.annualScoresFor(adm),
      scale: scale,
      classAverages: appState.annualClassAverages(cls),
    );
    final recorded = rows.where((r) => r.recorded).toList();
    final average = recorded.isEmpty
        ? null
        : recorded.fold<double>(0, (a, r) => a + r.annualAverage!) / recorded.length;
    final promoted = average != null && average >= 40;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Annual Summary'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'Print / export',
            onPressed: () => _printAnnual(student, rows, scale, promoted),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: DropdownButton<int>(
              value: i,
              underline: const SizedBox.shrink(),
              items: [
                for (var s = 0; s < students.length; s++)
                  DropdownMenuItem(
                    value: s,
                    child: Text(students[s]['name'].toString(),
                        style: const TextStyle(fontSize: 12, color: Colors.white)),
                  ),
              ],
              onChanged: (v) => setState(() => _index = v ?? 0),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Card(
              child: Container(
                width: _sheetWidth + 60,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CardHeader(
                      student: student,
                      className: cls,
                      level: level,
                      title: _annualTitle(level),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(promoted ? 'PROMOTED' : 'NOT PROMOTED',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: promoted ? teal : Colors.red)),
                    ),
                    const SizedBox(height: 6),
                    _annualTable(rows, scale),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'TOTAL = ${recorded.isEmpty ? '-' : recorded.fold<double>(0, (a, r) => a + r.annualAverage!).toStringAsFixed(1)}     '
                        'AV = ${average?.toStringAsFixed(1) ?? '-'}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _ratingsReadOnly(appState.ratingsFor(adm)),
                    const SizedBox(height: 12),
                    const Divider(),
                    _remarkLine('Form Master\'s Remark', appState.formMasterRemarkFor(adm)),
                    _remarkLine('House Master\'s Remark', appState.houseMasterRemarkFor(adm)),
                    _remarkLine('Principal\'s Remark', appState.principalRemarkFor(adm)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _printAnnual(
      Map<String, dynamic> student, List<AnnualRow> rows, GradeScale scale, bool promoted) async {
    final cls = appState.formMasterClass;
    if (cls == null) return;
    final adm = student['admission'].toString();
    final name = student['name'].toString();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await buildAnnualCardPdf(
        schoolName: appState.schoolName,
        title: _annualTitle(levelOfClass(cls)),
        session: appState.currentSession,
        term: appState.currentTerm,
        className: cls,
        classSize: appState.classSize(cls),
        studentName: name,
        admissionNo: adm,
        gender: (student['gender'] ?? 'N/A').toString(),
        rows: rows,
        scale: scale,
        ratings: appState.ratingsFor(adm),
        formMasterName: appState.name,
        formMasterRemark: appState.formMasterRemarkFor(adm),
        houseMasterRemark: appState.houseMasterRemarkFor(adm),
        principalRemark: appState.principalRemarkFor(adm),
        promoted: promoted,
      );
      final printed = await printOrSavePdf(bytes, 'Annual - $name ${appState.currentSession}');
      if (printed.message != null) {
        messenger.showSnackBar(SnackBar(content: Text(printed.message!)));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not prepare the PDF: $e')));
    }
  }

  Widget _annualTable(List<AnnualRow> rows, GradeScale scale) => Table(
        border: TableBorder.all(color: Colors.black, width: 0.8),
        columnWidths: const {
          0: FlexColumnWidth(2.6),
          1: FlexColumnWidth(1), 2: FlexColumnWidth(0.8),
          3: FlexColumnWidth(1), 4: FlexColumnWidth(0.8),
          5: FlexColumnWidth(1), 6: FlexColumnWidth(0.8),
          7: FlexColumnWidth(1.1), 8: FlexColumnWidth(1.1),
          9: FlexColumnWidth(1.1), 10: FlexColumnWidth(1), 11: FlexColumnWidth(1.8),
        },
        children: [
          TableRow(
            decoration: BoxDecoration(color: Colors.grey.shade200),
            children: [
              _head('CORE SUBJECTS', null, align: TextAlign.left),
              _head('1ST TERM\nSCORE', null),
              _head('GRADE', null),
              _head('2ND TERM\nSCORE', null),
              _head('GRADE', null),
              _head('3RD TERM\nSCORE', null),
              _head('GRADE', null),
              _head('ANNUAL\nAVE.', null),
              _head('CLASS\nAV.', null),
              _head('WEIGHTED\nSCORE', null),
              _head('GRADE', null),
              _head('REMARK', null),
            ],
          ),
          for (final row in rows)
            TableRow(children: [
              _cell(row.subject, size: 8, align: TextAlign.left),
              for (var t = 0; t < 3; t++) ...[
                _cell(row.termScores[t]?.toStringAsFixed(0) ?? '-', size: 8),
                _cell(
                  row.termScores[t] == null ? '-' : scale.gradeFor(row.termScores[t]!.round()),
                  size: 8,
                ),
              ],
              _cell(row.annualAverage?.toStringAsFixed(0) ?? '-', size: 8, bold: row.recorded),
              _cell(row.classAverage?.toStringAsFixed(1) ?? '-', size: 8),
              _cell(row.weightedScore?.toStringAsFixed(1) ?? '-', size: 8),
              _cell(row.grade, size: 8, bold: row.recorded,
                  color: row.recorded && row.grade == 'F9' ? Colors.red : null),
              _cell(row.remark, size: 8),
            ]),
        ],
      );

  Widget _ratingsReadOnly(Map<String, String> ratings) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('RATINGS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Table(
            border: TableBorder.all(color: Colors.grey.shade400, width: 0.7),
            columnWidths: const {
              0: FlexColumnWidth(4),
              1: FlexColumnWidth(1), 2: FlexColumnWidth(1), 3: FlexColumnWidth(1),
              4: FlexColumnWidth(1), 5: FlexColumnWidth(1),
            },
            children: [
              TableRow(
                decoration: BoxDecoration(color: Colors.grey.shade200),
                children: [
                  _head('BEHAVIOUR AND ACTIVITIES', null, align: TextAlign.left),
                  for (final g in const ['A', 'B', 'C', 'D', 'E']) _head(g, null),
                ],
              ),
              for (final trait in AppState.behaviourTraits)
                TableRow(children: [
                  _cell(trait, size: 8, align: TextAlign.left),
                  for (final g in const ['A', 'B', 'C', 'D', 'E'])
                    _cell((ratings[trait] ?? '-') == g ? '✓' : '', size: 9),
                ]),
            ],
          ),
          const SizedBox(height: 4),
          const Text(AppState.ratingKey, style: TextStyle(fontSize: 8, height: 1.4)),
        ],
      );

  Widget _remarkLine(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 10, color: Colors.black),
            children: [
              TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
              TextSpan(text: value.isEmpty ? '—' : value),
            ],
          ),
        ),
      );
}

/// Shows "N/A" when a student detail was never filled in.
String _orNA(dynamic value) {
  final text = (value ?? '').toString().trim();
  return text.isEmpty ? 'N/A' : text;
}
