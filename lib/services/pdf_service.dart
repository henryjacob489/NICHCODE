import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class StudentScoreEntry {
  const StudentScoreEntry({
    required this.subject,
    required this.total,
    required this.grade,
    this.remark = '',
  });

  final String subject;
  final int total;
  final String grade;
  final String remark;
}

Future<Uint8List> generateStudentResultPdf({
  required String studentName,
  required String className,
  required List<StudentScoreEntry> scores,
  String schoolName = "Teacher's Aid School",
  String session = '',
  String term = '',
  double? average,
  int? position,
}) async {
  final pdf = pw.Document();
  final computedAverage = average ??
      (scores.isEmpty
          ? 0.0
          : scores.map((s) => s.total).reduce((a, b) => a + b) / scores.length);

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            schoolName,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          if (session.isNotEmpty || term.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(
                [term, session].where((e) => e.isNotEmpty).join(' - '),
                style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
              ),
            ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Student: $studentName', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.Text('Class: $className', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
            cellStyle: const pw.TextStyle(fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            headers: const ['Subject', 'Total (/100)', 'Grade', 'Remark'],
            data: [
              for (final s in scores) [s.subject, '${s.total}', s.grade, s.remark],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Average: ${computedAverage.toStringAsFixed(1)}%',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
              ),
              if (position != null && position > 0)
                pw.Text(
                  'Position: $position',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  return pdf.save();
}