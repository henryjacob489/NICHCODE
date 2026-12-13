/// Print layouts for the school's own stationery: the termly report card, the
/// annual summary sheet and the class broadsheet.
///
/// Kept free of Flutter widgets so the documents can be produced (and tested)
/// without a device; the screens only hand the bytes to the print dialog.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/assessment.dart';
import '../domain/report_card.dart';

const PdfColor _ink = PdfColor.fromInt(0xFF17233D);
const PdfColor _line = PdfColor.fromInt(0xFF000000);
const PdfColor _head = PdfColor.fromInt(0xFFEDEDED);
const PdfColor _fail = PdfColor.fromInt(0xFFC62828);
const PdfColor _ok = PdfColor.fromInt(0xFF00796B);

String _d(DateTime v) => '${v.day}/${v.month}/${v.year}';

/// The built-in Helvetica has no Unicode support, so typographic characters a
/// school is likely to type (curly quotes, dashes, bullets) are folded to their
/// ASCII equivalents rather than printed as question marks.
String _ascii(String value) => value
    .replaceAll('\u2019', "'")
    .replaceAll('\u2018', "'")
    .replaceAll('\u201C', '"')
    .replaceAll('\u201D', '"')
    .replaceAll('\u2013', '-')
    .replaceAll('\u2014', '-')
    .replaceAll('\u2022', '-')
    .replaceAll('\u2026', '...');

pw.TextStyle _t(double size, {bool bold = false, PdfColor? color}) => pw.TextStyle(
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color ?? _line,
    );

pw.Widget _cell(String text,
        {double size = 7.5,
        bool bold = false,
        PdfColor? color,
        double vpad = 1.5,
        pw.TextAlign align = pw.TextAlign.center}) =>
    pw.Padding(
      padding: pw.EdgeInsets.symmetric(vertical: vpad, horizontal: 1),
      child: pw.Text(_ascii(text), style: _t(size, bold: bold, color: color), textAlign: align),
    );

pw.Widget _signatureCell(Uint8List? bytes) => bytes == null
    ? _cell('')
    : pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1, horizontal: 2),
        child: pw.Center(
          child: pw.Image(
            pw.MemoryImage(bytes),
            height: 12,
            fit: pw.BoxFit.contain,
          ),
        ),
      );

pw.Widget _kv(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.RichText(
        text: pw.TextSpan(
          style: _t(8),
          children: [
            pw.TextSpan(text: '$label: ', style: _t(8, bold: true)),
            pw.TextSpan(text: _ascii(value)),
          ],
        ),
      ),
    );

pw.Widget _titleBlock(String schoolName, String title, String part) => pw.Column(
      children: [
        pw.Text(_ascii(schoolName.toUpperCase()), style: _t(15, bold: true, color: _ink)),
        pw.SizedBox(height: 2),
        pw.Text(_ascii(title), style: _t(9, bold: true)),
        pw.SizedBox(height: 1),
        pw.Text(_ascii(part), style: _t(8, bold: true, color: _fail)),
        pw.Divider(thickness: 1, color: _line),
      ],
    );

Future<Uint8List> buildTermlyCardPdf({
  required String schoolName,
  required String title,
  required String session,
  required String term,
  required DateTime termBegins,
  required DateTime termEnds,
  required String className,
  required int classSize,
  required String studentName,
  required String admissionNo,
  required String gender,
  String stateOfOrigin = 'N/A',
  String lga = 'N/A',
  required List<TermCardRow> rows,
  required AssessmentScheme headerScheme,
  required GradeScale scale,
  required Map<String, String> ratings,
  required String formMasterName,
  required String formMasterRemark,
  required String houseMasterRemark,
  required String principalRemark,
  Uint8List? formMasterSignatureBytes,
  Uint8List? principalSignatureBytes,
  Uint8List? schoolStampBytes,
  // Subject teachers' signatures, keyed by subject name, for the SIGNATURE column.
  Map<String, Uint8List> subjectSignatures = const {},
  // Optional digital signature captions (shown under signatures when verified).
  Map<String, String> subjectSignatureNotes = const {},
  String? formMasterSignatureNote,
  String? principalSignatureNote,
}) async {
  final doc = pw.Document(title: 'Termly report - $studentName');

  final total = cardTotal(rows);
  final average = cardAverage(rows);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(22, 20, 22, 20),
      build: (context) => [
        _titleBlock(schoolName, title, 'PART: COGNITIVE DOMAIN'),
        pw.SizedBox(height: 4),
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(2),
            2: pw.FlexColumnWidth(3),
          },
          children: [
            pw.TableRow(children: [
              _kv('Name of Student', studentName),
              _kv('Sex', gender),
              _kv('Term', term),
            ]),
            pw.TableRow(children: [
              _kv('Admission No', admissionNo),
              _kv('Class', className),
              _kv('No in Class', '$classSize'),
            ]),
            pw.TableRow(children: [
              _kv('Nationality', 'Nigerian'),
              _kv('State of Origin', stateOfOrigin),
              _kv('LGA', lga),
            ]),
            pw.TableRow(children: [
              _kv('Term Begins', _d(termBegins)),
              _kv('Term Ending', _d(termEnds)),
              _kv('Year', session),
            ]),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(width: 0.5, color: _line),
          columnWidths: const {
            0: pw.FlexColumnWidth(3.2),
            1: pw.FlexColumnWidth(1),
            2: pw.FlexColumnWidth(1),
            3: pw.FlexColumnWidth(1),
            4: pw.FlexColumnWidth(1),
            5: pw.FlexColumnWidth(1),
            6: pw.FlexColumnWidth(1.1),
            7: pw.FlexColumnWidth(1.3),
            8: pw.FlexColumnWidth(1.1),
            9: pw.FlexColumnWidth(2.2),
            10: pw.FlexColumnWidth(1.4),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _head),
              children: [
                _cell('CORE SUBJECTS', bold: true, size: 7, align: pw.TextAlign.left),
                _cell('CLASS\nASSIGN.\n(${headerScheme.a1})', bold: true, size: 6.5),
                _cell('TEST 1\n(${headerScheme.a2})', bold: true, size: 6.5),
                _cell('TEST 2\n(${headerScheme.t1})', bold: true, size: 6.5),
                _cell('TEST 3\n(${headerScheme.t2})', bold: true, size: 6.5),
                _cell('EXAM\n(${headerScheme.exam})', bold: true, size: 6.5),
                _cell('TOTAL\nSCORES', bold: true, size: 6.5),
                _cell('CLASS\nAVERAGE', bold: true, size: 6.5),
                _cell('POSITION\nOR GRADE', bold: true, size: 6.5),
                _cell('REMARKS', bold: true, size: 6.5),
                _cell('SIGNATURE', bold: true, size: 6.5),
              ],
            ),
            for (final row in rows)
              pw.TableRow(children: [
                _cell(
                  row.scheme == headerScheme
                      ? row.subject
                      : '${row.subject}\n(${row.scheme.a1}/${row.scheme.a2}/${row.scheme.t1}/${row.scheme.t2}/${row.scheme.exam})',
                  size: 7,
                  align: pw.TextAlign.left,
                ),
                for (final key in const ['a1', 'a2', 't1', 't2', 'exam'])
                  _cell(row.component(key)?.toString() ?? '-'),
                _cell(row.total?.toString() ?? '-', bold: row.recorded),
                _cell(row.classAverage?.toStringAsFixed(1) ?? '-'),
                _cell(
                  row.gradeFor(scale),
                  bold: row.recorded,
                  color: row.recorded && scale.isFail(row.gradeFor(scale)) ? _fail : null,
                ),
                _cell(row.remarkFor(scale), size: 7),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    _signatureCell(row.teacherSignatureBytes ?? subjectSignatures[row.subject]),
                    if (subjectSignatureNotes[row.subject] != null &&
                        subjectSignatureNotes[row.subject]!.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 1),
                        child: pw.Text(
                          subjectSignatureNotes[row.subject]!,
                          style: _t(4.5, color: PdfColor.fromInt(0xFF888888)),
                        ),
                      ),
                  ],
                ),
              ]),
          ],
        ),
        pw.SizedBox(height: 3),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'TOTAL = $total     AV = ${average?.toStringAsFixed(1) ?? '-'}',
            style: _t(8, bold: true),
          ),
        ),
        pw.SizedBox(height: 8),
        _ratingsTable(ratings),
        pw.SizedBox(height: 10),
        _remarksBlock(
          formMasterName: formMasterName,
          formMasterRemark: formMasterRemark,
          houseMasterRemark: houseMasterRemark,
          principalRemark: principalRemark,
          formMasterSignatureBytes: formMasterSignatureBytes,
          principalSignatureBytes: principalSignatureBytes,
          schoolStampBytes: schoolStampBytes,
          formMasterSignatureNote: formMasterSignatureNote,
          principalSignatureNote: principalSignatureNote,
        ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _ratingsTable(Map<String, String> ratings, {bool compact = false}) =>
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('RATINGS', style: _t(8, bold: true)),
        pw.SizedBox(height: 2),
        pw.Table(
          border: pw.TableBorder.all(width: 0.4, color: _line),
          columnWidths: const {
            0: pw.FlexColumnWidth(5),
            1: pw.FlexColumnWidth(1),
            2: pw.FlexColumnWidth(1),
            3: pw.FlexColumnWidth(1),
            4: pw.FlexColumnWidth(1),
            5: pw.FlexColumnWidth(1),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _head),
              children: [
                _cell('BEHAVIOUR AND ACTIVITIES',
                    bold: true, size: 6.5, align: pw.TextAlign.left, vpad: compact ? 0.6 : 1.5),
                for (final g in const ['A', 'B', 'C', 'D', 'E'])
                  _cell(g, bold: true, size: 6.5, vpad: compact ? 0.6 : 1.5),
              ],
            ),
            for (final trait in _traits)
              pw.TableRow(children: [
                _cell(trait, size: 6.5, align: pw.TextAlign.left, vpad: compact ? 0.6 : 1.5),
                for (final g in const ['A', 'B', 'C', 'D', 'E'])
                  _cell((ratings[trait] ?? '-') == g ? 'x' : '',
                      size: 7, bold: true, vpad: compact ? 0.6 : 1.5),
              ]),
          ],
        ),
        pw.SizedBox(height: 2),
        pw.Text('KEY TO RATING:  A = Excellent   B = Good   C = Fair   D = Poor   E = Very Poor',
            style: _t(6.5)),
      ],
    );

/// Mirrors [AppState.behaviourTraits] but stays dependency-free for printing.
const List<String> _traits = [
  'Punctuality',
  'Attendance in Class',
  'Attentiveness in Class',
  'Carrying out Assignments',
  'Participation in school',
  'Neatness',
  'Honesty',
  'Self Control',
  'Relationship with others',
  'Helping others',
  'Games - Sports',
  'Handling of Tools, Lab & Workshop',
];

pw.Widget _remarksBlock({
  required String formMasterName,
  required String formMasterRemark,
  required String houseMasterRemark,
  required String principalRemark,
  Uint8List? formMasterSignatureBytes,
  Uint8List? principalSignatureBytes,
  Uint8List? schoolStampBytes,
  String? formMasterSignatureNote,
  String? principalSignatureNote,
}) {
  final today = _d(DateTime.now());
  pw.Widget line(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.RichText(
          text: pw.TextSpan(
            style: _t(8),
            children: [
              pw.TextSpan(text: '$label: ', style: _t(8, bold: true)),
              pw.TextSpan(
                  text: value.isEmpty
                      ? '...............................................................'
                      : _ascii(value)),
            ],
          ),
        ),
      );

  pw.Widget sigSlot(Uint8List? sigBytes) => sigBytes != null
      ? pw.Container(
          width: 75,
          height: 18,
          alignment: pw.Alignment.center,
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(width: 0.6, color: _line)),
          ),
          child: pw.Image(pw.MemoryImage(sigBytes), height: 16, fit: pw.BoxFit.contain),
        )
      : pw.Text('______________', style: _t(7.5));

  pw.Widget signature(String role, {Uint8List? sigBytes, Uint8List? stampBytes, String? note}) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(_ascii(role), style: _t(7.5)),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              if (stampBytes != null) ...[
                pw.Image(pw.MemoryImage(stampBytes), width: 34, height: 34, fit: pw.BoxFit.contain),
                pw.SizedBox(width: 10),
              ],
              pw.Text('Signature: ', style: _t(7.5)),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  sigSlot(sigBytes),
                  pw.Text('     Date: $today', style: _t(7.5)),
                  if (note != null && note.isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 1),
                      child: pw.Text(
                        note,
                        style: _t(4.5, color: PdfColor.fromInt(0xFF888888)),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      );

  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Divider(thickness: 0.5, color: _line),
      line('Form Master\'s Remark', formMasterRemark),
      signature(
        'Form Master: $formMasterName',
        sigBytes: formMasterSignatureBytes,
        note: formMasterSignatureNote,
      ),
      pw.SizedBox(height: 4),
      line('House Master\'s Remark', houseMasterRemark),
      signature('House Master'),
      pw.SizedBox(height: 4),
      line('Principal\'s Remark', principalRemark),
      signature(
        'Principal / Head Teacher',
        sigBytes: principalSignatureBytes,
        stampBytes: schoolStampBytes,
        note: principalSignatureNote,
      ),
    ],
  );
}

Future<Uint8List> buildAnnualCardPdf({
  required String schoolName,
  required String title,
  required String session,
  required String term,
  required String className,
  required int classSize,
  required String studentName,
  required String admissionNo,
  required String gender,
  required List<AnnualRow> rows,
  required GradeScale scale,
  required Map<String, String> ratings,
  required String formMasterName,
  required String formMasterRemark,
  required String houseMasterRemark,
  required String principalRemark,
  required bool promoted,
  Uint8List? formMasterSignatureBytes,
  Uint8List? principalSignatureBytes,
  Uint8List? schoolStampBytes,
}) async {
  final doc = pw.Document(title: 'Annual report - $studentName');
  final recorded = rows.where((r) => r.recorded).toList();
  final total = recorded.fold<double>(0, (a, r) => a + r.annualAverage!);
  final average = recorded.isEmpty ? null : total / recorded.length;

  // The annual sheet carries every subject, so its rows are tighter than the
  // termly card's to keep the whole sheet on one page.
  pw.Widget c(String text,
          {double size = 6.5,
          bool bold = false,
          PdfColor? color,
          pw.TextAlign align = pw.TextAlign.center}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 0.6, horizontal: 1),
        child: pw.Text(_ascii(text), style: _t(size, bold: bold, color: color), textAlign: align),
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.fromLTRB(20, 16, 20, 16),
      build: (context) => [
        _titleBlock(schoolName, title, 'PART: COGNITIVE DOMAIN'),
        pw.SizedBox(height: 3),
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(2),
            2: pw.FlexColumnWidth(2),
            3: pw.FlexColumnWidth(2.4),
          },
          children: [
            pw.TableRow(children: [
              _kv('Name of Student', studentName),
              _kv('Class', className),
              _kv('Sex', gender),
              _kv('Year', session),
            ]),
            pw.TableRow(children: [
              _kv('Admission No', admissionNo),
              _kv('No in Class', '$classSize'),
              _kv('Term', term),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 1),
                child: pw.Text(
                  promoted ? 'PROMOTED' : 'NOT PROMOTED',
                  style: _t(9, bold: true, color: promoted ? _ok : _fail),
                ),
              ),
            ]),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(width: 0.5, color: _line),
          columnWidths: const {
            0: pw.FlexColumnWidth(2.6),
            1: pw.FlexColumnWidth(1),
            2: pw.FlexColumnWidth(0.8),
            3: pw.FlexColumnWidth(1),
            4: pw.FlexColumnWidth(0.8),
            5: pw.FlexColumnWidth(1),
            6: pw.FlexColumnWidth(0.8),
            7: pw.FlexColumnWidth(1.1),
            8: pw.FlexColumnWidth(1.1),
            9: pw.FlexColumnWidth(1.1),
            10: pw.FlexColumnWidth(1),
            11: pw.FlexColumnWidth(1.8),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _head),
              children: [
                c('CORE SUBJECTS', bold: true, size: 6.5, align: pw.TextAlign.left),
                c('1ST TERM\nSCORE', bold: true),
                c('GRADE', bold: true),
                c('2ND TERM\nSCORE', bold: true),
                c('GRADE', bold: true),
                c('3RD TERM\nSCORE', bold: true),
                c('GRADE', bold: true),
                c('ANNUAL\nAVE.', bold: true),
                c('CLASS\nAV.', bold: true),
                c('WEIGHTED\nSCORE', bold: true),
                c('GRADE', bold: true),
                c('REMARK', bold: true),
              ],
            ),
            for (final row in rows)
              pw.TableRow(children: [
                c(row.subject, align: pw.TextAlign.left),
                for (var t = 0; t < 3; t++) ...[
                  c(row.termScores[t]?.toStringAsFixed(0) ?? '-'),
                  c(row.termScores[t] == null
                      ? '-'
                      : scale.gradeFor(row.termScores[t]!.round())),
                ],
                c(row.annualAverage?.toStringAsFixed(0) ?? '-', bold: row.recorded),
                c(row.classAverage?.toStringAsFixed(1) ?? '-'),
                c(row.weightedScore?.toStringAsFixed(1) ?? '-'),
                c(row.grade, bold: row.recorded,
                    color: row.recorded && row.grade == 'F9' ? _fail : null),
                c(row.remark),
              ]),
          ],
        ),
        pw.SizedBox(height: 3),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'TOTAL = ${recorded.isEmpty ? '-' : total.toStringAsFixed(1)}     '
            'AV = ${average?.toStringAsFixed(1) ?? '-'}',
            style: _t(8, bold: true),
          ),
        ),
        pw.SizedBox(height: 8),
        _ratingsTable(ratings, compact: true),
        pw.SizedBox(height: 8),
        _remarksBlock(
          formMasterName: formMasterName,
          formMasterRemark: formMasterRemark,
          houseMasterRemark: houseMasterRemark,
          principalRemark: principalRemark,
          formMasterSignatureBytes: formMasterSignatureBytes,
          principalSignatureBytes: principalSignatureBytes,
          schoolStampBytes: schoolStampBytes,
        ),
      ],
    ),
  );

  return doc.save();
}

/// A single published result as the parent portal holds it: the school's own
/// card, built from the data the parent is allowed to see.
Future<Uint8List> buildPortalResultPdf({
  required String schoolName,
  required String studentName,
  required String admissionNo,
  required String className,
  required String session,
  required String term,
  required double average,
  required int position,
  required List<(String, Map<String, int>, int, String, String)> subjects,
  required Map<String, String> remarks,
  Uint8List? principalSignatureBytes,
  Uint8List? schoolStampBytes,
}) async {
  final doc = pw.Document(title: 'Result - $studentName');
  const scoreKeys = ['a1', 'a2', 't1', 't2', 'exam'];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(22, 20, 22, 20),
      build: (context) => [
        _titleBlock(schoolName, 'TERMLY REPORT OF RESULTS', 'PUBLISHED TO PARENT'),
        pw.SizedBox(height: 4),
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(2),
            2: pw.FlexColumnWidth(3),
          },
          children: [
            pw.TableRow(children: [
              _kv('Name of Student', studentName),
              _kv('Admission No', admissionNo),
              _kv('Class', className),
            ]),
            pw.TableRow(children: [
              _kv('Session', session),
              _kv('Term', term),
              _kv('Position', position > 0 ? '$position' : '-'),
            ]),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(width: 0.5, color: _line),
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(1),
            2: pw.FlexColumnWidth(1),
            3: pw.FlexColumnWidth(1),
            4: pw.FlexColumnWidth(1),
            5: pw.FlexColumnWidth(1),
            6: pw.FlexColumnWidth(1.1),
            7: pw.FlexColumnWidth(1),
            8: pw.FlexColumnWidth(2.2),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _head),
              children: [
                _cell('SUBJECT', bold: true, size: 7, align: pw.TextAlign.left),
                _cell('CA 1', bold: true, size: 6.5),
                _cell('CA 2', bold: true, size: 6.5),
                _cell('TEST 1', bold: true, size: 6.5),
                _cell('TEST 2', bold: true, size: 6.5),
                _cell('EXAM', bold: true, size: 6.5),
                _cell('TOTAL', bold: true, size: 6.5),
                _cell('GRADE', bold: true, size: 6.5),
                _cell('REMARK', bold: true, size: 6.5),
              ],
            ),
            for (final row in subjects)
              pw.TableRow(children: [
                _cell(row.$1, size: 7.5, align: pw.TextAlign.left),
                for (final key in scoreKeys) _cell(row.$2[key]?.toString() ?? '-', size: 7),
                _cell(row.$3.toString(), size: 7, bold: true),
                _cell(row.$4, size: 7, bold: true),
                _cell(row.$5, size: 7),
              ]),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('AVERAGE = ${average.toStringAsFixed(1)}', style: _t(8, bold: true)),
        ),
        pw.SizedBox(height: 12),
        pw.Divider(thickness: 0.5, color: _line),
        for (final entry in remarks.entries)
          if (entry.value.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.RichText(
                text: pw.TextSpan(
                  style: _t(8),
                  children: [
                    pw.TextSpan(text: '${_remarkLabel(entry.key)}: ', style: _t(8, bold: true)),
                    pw.TextSpan(text: _ascii(entry.value)),
                  ],
                ),
              ),
            ),
        pw.SizedBox(height: 10),
        if (principalSignatureBytes != null || schoolStampBytes != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                if (schoolStampBytes != null) ...[
                  pw.Image(pw.MemoryImage(schoolStampBytes), width: 36, height: 36, fit: pw.BoxFit.contain),
                  pw.SizedBox(width: 12),
                ],
                if (principalSignatureBytes != null)
                  pw.Column(
                    children: [
                      pw.Image(pw.MemoryImage(principalSignatureBytes), height: 18, fit: pw.BoxFit.contain),
                      pw.Container(width: 90, height: 0.6, color: _line),
                      pw.SizedBox(height: 2),
                      pw.Text('Principal / Head Teacher', style: _t(7)),
                    ],
                  ),
              ],
            ),
          ),
        pw.Text('Published by ${_ascii(schoolName)} through Teacher\'s Aid.', style: _t(7)),
      ],
    ),
  );

  return doc.save();
}

String _remarkLabel(String key) => switch (key) {
      'form_master' => "Form Master's Remark",
      'principal' => "Principal's Remark",
      _ => key,
    };

class BroadsheetStudent {
  const BroadsheetStudent({
    required this.name,
    required this.admission,
    required this.totals,
    required this.total,
    required this.average,
    this.position,
  });

  final String name;
  final String admission;

  /// Subject name to the student's total, or null where the subject is not taken.
  final Map<String, int?> totals;
  final int total;
  final double average;
  final int? position;
}

Future<Uint8List> buildBroadsheetPdf({
  required String schoolName,
  required String className,
  required String session,
  required String term,
  required List<String> subjects,
  required List<BroadsheetStudent> students,
}) async {
  final doc = pw.Document(title: 'Broadsheet - $className');
  final widths = <int, pw.TableColumnWidth>{
    0: const pw.FlexColumnWidth(0.5),
    1: const pw.FlexColumnWidth(2.6),
    2: const pw.FlexColumnWidth(1.3),
    for (var i = 0; i < subjects.length; i++) i + 3: const pw.FlexColumnWidth(1),
    subjects.length + 3: const pw.FlexColumnWidth(0.9),
    subjects.length + 4: const pw.FlexColumnWidth(0.9),
    subjects.length + 5: const pw.FlexColumnWidth(0.7),
  };

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: const pw.EdgeInsets.all(18),
      build: (context) => [
        pw.Text(_ascii(schoolName.toUpperCase()), style: _t(14, bold: true, color: _ink)),
        pw.Text('${_ascii(className)} MASTER SHEET   -   ${_ascii(term.toUpperCase())}   -   ${_ascii(session)}',
            style: _t(9, bold: true)),
        pw.Divider(thickness: 0.8, color: _line),
        pw.Table(
          border: pw.TableBorder.all(width: 0.4, color: _line),
          columnWidths: widths,
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _head),
              children: [
                _cell('S/N', bold: true, size: 6),
                _cell('NAME OF STUDENT', bold: true, size: 6, align: pw.TextAlign.left),
                _cell('ADM NO', bold: true, size: 6),
                for (final s in subjects)
                  _cell(s, bold: true, size: 5, align: pw.TextAlign.left),
                _cell('TOTAL', bold: true, size: 6),
                _cell('AVG', bold: true, size: 6),
                _cell('POS', bold: true, size: 6),
              ],
            ),
            for (var i = 0; i < students.length; i++)
              pw.TableRow(children: [
                _cell('${i + 1}', size: 6),
                _cell(students[i].name, size: 6, align: pw.TextAlign.left),
                _cell(students[i].admission, size: 6),
                for (final s in subjects) _cell(students[i].totals[s]?.toString() ?? '-', size: 6),
                _cell('${students[i].total}', size: 6, bold: true),
                _cell(students[i].average.toStringAsFixed(1), size: 6),
                _cell(students[i].position?.toString() ?? '-', size: 6, bold: true),
              ]),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Text('Printed ${_d(DateTime.now())}', style: _t(6.5)),
      ],
    ),
  );

  return doc.save();
}
