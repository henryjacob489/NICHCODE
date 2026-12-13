import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme.dart';
import '../../domain/assessment.dart';
import '../../providers/app_state.dart';
import '../../core/print_service.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class ScoreEntryScreen extends StatefulWidget {
  const ScoreEntryScreen({super.key, required this.className, required this.subjectName});
  final String className;
  final String subjectName;
  @override
  State<ScoreEntryScreen> createState() => _ScoreEntryScreenState();
}

class _ScoreEntryScreenState extends State<ScoreEntryScreen> {
  static const _keys = ['a1', 'a2', 't1', 't2', 'exam'];
  final Map<String, TextEditingController> _ctrls = {};

  AssessmentScheme get scheme =>
      appState.schemeForSubject(widget.className, widget.subjectName);

  TextEditingController _ctrl(String adm, String key) => _ctrls.putIfAbsent('$adm|$key', () {
        final stored = appState.scoresFor(adm, widget.subjectName, widget.className);
        return TextEditingController(text: stored.containsKey(key) ? '${stored[key]}' : '');
      });

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? _value(String adm, String key) => int.tryParse(_ctrl(adm, key).text.trim());
  int _total(String adm) => _keys.fold<int>(0, (sum, k) => sum + (_value(adm, k) ?? 0));
  bool _hasBlank(String adm) => _keys.any((k) => _value(adm, k) == null);

  /// Live subject class average: sum of each student's total divided by
  /// the number of students taking this subject.
  double _subjectClassAverage() {
    final students = _students();
    if (students.isEmpty) return 0;
    var sum = 0;
    for (final s in students) {
      sum += _total(s['admission'].toString());
    }
    return sum / students.length;
  }

  List<Map<String, dynamic>> _students() {
    final selected = appState.getSelectedStudents(widget.className, widget.subjectName);
    return appState
        .getStudentsByClass(widget.className)
        .where((s) => selected.contains(s['admission'].toString()))
        .toList();
  }

  void _toast(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _save({required bool draft}) async {
    final students = _students();
    final limits = scheme.limits;
    final parsed = <String, Map<String, int>>{};
    var blanks = 0;

    // Whole-class checks up front: these cannot change between students, and
    // catching them here means a stop mid-save can never leave half the class
    // written while the rest is refused.
    if (!appState.isSessionActive || !appState.isTermActive) {
      _toast('This session or term has ended, so scores can no longer be changed.');
      return;
    }
    if (students.any((s) => appState.finalizedResultFor(s['admission'].toString()) != null)) {
      _toast('Results for ${widget.className} are finalized. Ask the Form Master to reopen the class.');
      return;
    }

    // Validate everyone first so a mistake never leaves half the class saved.
    for (final s in students) {
      final adm = s['admission'].toString();
      final map = <String, int>{};
      for (final e in limits.entries) {
        final v = _value(adm, e.key);
        if (v != null && v > e.value) {
          _toast('${s['name']}: ${e.key.toUpperCase()} must be between 0 and ${e.value}.');
          return;
        }
        map[e.key] = v ?? 0;
      }
      if (_hasBlank(adm)) blanks++;
      parsed[adm] = map;
    }

    if (!draft && blanks > 0) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Submit with empty boxes?'),
          content: Text('$blanks student${blanks == 1 ? ' has' : 's have'} empty boxes. They will be recorded as 0. Enter 0 yourself if that is correct, or go back and fill them in.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Go back')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit anyway')),
          ],
        ),
      );
      if (go != true) return;
    }
    if (!mounted) return;

    var saved = 0;
    for (final e in parsed.entries) {
      final err = appState.saveScores(
        admission: e.key,
        subject: widget.subjectName,
        className: widget.className,
        scores: e.value,
        draft: draft,
      );
      if (err != null) {
        _toast(saved == 0 ? err : '$err ($saved of ${parsed.length} saved)');
        return;
      }
      saved++;
    }
    _toast(draft ? 'Draft saved on this device.' : 'Scores submitted to the Form Master.');
    if (!draft) Navigator.pop(context);
  }

  Future<void> _printScoreRecord(BuildContext context) async {
    final students = _students();
    final scheme = appState.schemeForSubject(widget.className, widget.subjectName);
    final limits = scheme.limits;

    if (!appState.isSessionActive || !appState.isTermActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This session or term has ended, so scores can no longer be changed.')),
      );
      return;
    }

    // Validate and parse scores (same logic as _save)
    final parsed = <String, Map<String, int>>{};
    for (final s in students) {
      final adm = s['admission'].toString();
      final map = <String, int>{};
      for (final e in limits.entries) {
        final v = int.tryParse(_ctrl(adm, e.key).text.trim());
        if (v != null && v > e.value) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${s['name']}: ${e.key.toUpperCase()} must be between 0 and ${e.value}.')),
          );
          return;
        }
        map[e.key] = v ?? 0;
      }
      parsed[adm] = map;
    }

    final totalPerStudent = <String, int>{};
    for (final e in parsed.entries) {
      totalPerStudent[e.key] = e.value.values.fold<int>(0, (a, b) => a + b);
    }

    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context ctx) {
          final headerStyle = pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF17233D));
          final cellStyle = pw.TextStyle(fontSize: 10);
          final headerCellStyle = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF17233D));

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(height: 20),
              pw.Text('Score Entry Record', style: headerStyle),
              pw.SizedBox(height: 10),
              pw.Text('Class: ${widget.className} • Subject: ${widget.subjectName}', style: pw.TextStyle(fontSize: 12)),
              pw.Text('Session: ${appState.currentSession} • Term: ${appState.currentTerm}', style: pw.TextStyle(fontSize: 12)),
              pw.SizedBox(height: 20),
              pw.Table(
                columnWidths: {
                  0: pw.FlexColumnWidth(1.5),
                  1: pw.FlexColumnWidth(3),
                  2: pw.FlexColumnWidth(1.5),
                  3: pw.FlexColumnWidth(1.5),
                  4: pw.FlexColumnWidth(1.5),
                  5: pw.FlexColumnWidth(1.5),
                  6: pw.FlexColumnWidth(1.5),
                  7: pw.FlexColumnWidth(1.5),
                },
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFE8ECF4)),
                    children: [
                      pw.Text('No', style: headerCellStyle),
                      pw.Text('Student Name', style: headerCellStyle),
                      pw.Text('A1', style: headerCellStyle),
                      pw.Text('A2', style: headerCellStyle),
                      pw.Text('T1/T2', style: headerCellStyle),
                      pw.Text('Exam', style: headerCellStyle),
                      pw.Text('Total', style: headerCellStyle),
                      pw.Text('Grade', style: headerCellStyle),
                    ],
                  ),
                  ...List.generate(students.length, (i) {
                    final s = students[i];
                    final adm = s['admission'].toString();
                    final total = totalPerStudent[adm] ?? 0;
                    final grade = appState.gradeFor(total, className: widget.className);
                    return pw.TableRow(
                      children: [
                        pw.Text('${i + 1}', style: cellStyle),
                        pw.Text(s['name'] ?? '', style: cellStyle),
                        pw.Text(_value(adm, 'a1')?.toString() ?? '-', style: cellStyle),
                        pw.Text(_value(adm, 'a2')?.toString() ?? '-', style: cellStyle),
                        pw.Text('${_value(adm, 't1') ?? ''}/${_value(adm, 't2') ?? ''}', style: cellStyle),
                        pw.Text(_value(adm, 'exam')?.toString() ?? '-', style: cellStyle),
                        pw.Text(total.toString(), style: cellStyle),
                        pw.Text(grade, style: cellStyle),
                      ],
                    );
                  }),
                ],
              ),
              pw.SizedBox(height: 20),
              pw.Text(
                'Record generated ${DateTime.now().toString().split(" ").first} ${students.length} students',
                style: pw.TextStyle(fontSize: 10, color: PdfColors.grey),
              ),
            ],
          );
        },
      ),
    );

    final bytes = await pdf.save();

    // Use the print service to print or save the PDF
    final printed = await printOrSavePdf(bytes, 'score_record_${widget.className}_${widget.subjectName}_${DateTime.now().millisecondsSinceEpoch}.pdf');

    if (context.mounted) {
      if (printed.message != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(printed.message!)),
        );
      } else if (printed.path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF saved to: ${printed.path}')),
        );
      } else if (printed.dialogOpened) {
        // Android print dialog was opened
      }
    }
  }

  Widget _headerCell(String label, int max) => Expanded(
        child: Text('$label\n($max)', textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
      );

  Widget _field(String adm, String key, int max, bool locked) {
    final v = _value(adm, key);
    final bad = v != null && v > max;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: TextField(
          controller: _ctrl(adm, key),
          enabled: !locked,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
          style: TextStyle(fontSize: 12, color: bad ? Colors.red : null, fontWeight: bad ? FontWeight.bold : null),
          decoration: const InputDecoration(isDense: true, hintText: '-', contentPadding: EdgeInsets.symmetric(vertical: 8)),
          onChanged: (_) => setState(() {}),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = scheme;
    final students = _students();
    final finalized = students.any(
      (st) => appState.finalizedResultFor(st['admission'].toString())?.className == widget.className,
    );
    final locked = !appState.isSessionActive || !appState.isTermActive || finalized;

    return Scaffold(
      appBar: AppBar(title: Text('${widget.subjectName} - ${widget.className}')),
      body: Column(children: [
        if (locked)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFF3E0),
            padding: const EdgeInsets.all(12),
            child: Text(
              finalized
                  ? 'Results for this class are finalized. Ask the Form Master to reopen the class to make corrections.'
                  : 'This session or term has ended, so scores can no longer be changed.',
              style: const TextStyle(fontSize: 12, color: Colors.deepOrange, fontWeight: FontWeight.w600),
            ),
          ),
        Container(
          width: double.infinity,
          color: const Color(0xFFE8F5E9),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            'Subject Class Average: ${_subjectClassAverage().toStringAsFixed(1)}  '
            '(${_students().length} student${_students().length == 1 ? '' : 's'})',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: teal),
          ),
        ),
        Container(
          color: const Color(0xFFE8EAF6),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            const Expanded(flex: 3, child: Padding(padding: EdgeInsets.only(left: 12), child: Text('Student', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)))),
            _headerCell('A1', s.a1),
            _headerCell('A2', s.a2),
            _headerCell('T1', s.t1),
            _headerCell('T2', s.t2),
            _headerCell('Exam', s.exam),
            _headerCell('Tot', s.total),
            const Expanded(child: Text('Grd', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
          ]),
        ),
        Expanded(
          child: students.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No students selected for this subject. Use "Select Students" first.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF74809A)))))
              : ListView.builder(
                  itemCount: students.length,
                  itemBuilder: (context, index) {
                    final student = students[index];
                    final adm = student['admission'].toString();
                    final total = _total(adm);
                    final grade = appState.gradeFor(total, className: widget.className);
                    final fail = appState.isFailGrade(grade, className: widget.className);
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(children: [
                          Expanded(flex: 3, child: Text(student['name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                          _field(adm, 'a1', s.a1, locked),
                          _field(adm, 'a2', s.a2, locked),
                          _field(adm, 't1', s.t1, locked),
                          _field(adm, 't2', s.t2, locked),
                          _field(adm, 'exam', s.exam, locked),
                          Expanded(child: Text('$total', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: primary))),
                          Expanded(child: Text(grade, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, color: fail ? Colors.red : teal))),
                        ]),
                      ),
                    );
                  },
                ),
        ),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: locked || students.isEmpty ? null : () => _save(draft: true), child: const Text('Save Draft'))),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: locked || students.isEmpty ? null : () => _save(draft: false),
                child: const Text('Submit'),
              ),
            ),
            const Spacer(),
            Expanded(
              child: OutlinedButton(
                onPressed: locked || students.isEmpty ? null : () => _printScoreRecord(context),
                child: const Text('Print'),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}