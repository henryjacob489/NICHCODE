import 'package:flutter/material.dart';
import '../../core/print_service.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../pdf/report_pdf.dart';
import '../../providers/app_state.dart';

class AdminDocumentsScreen extends StatefulWidget {
  const AdminDocumentsScreen({super.key});

  @override
  State<AdminDocumentsScreen> createState() => _AdminDocumentsScreenState();
}

class _AdminDocumentsScreenState extends State<AdminDocumentsScreen> {
  late String className;
  bool isBroadsheetGenerated = false;

  @override
  void initState() {
    super.initState();
    className = appState.availableClasses.first; // Dynamically set first available class
  }

  Future<void> _exportBroadsheet(String className) async {
    final messenger = ScaffoldMessenger.of(context);
    final subjects = appState.subjectListFor(className);
    final students = appState.getStudentsByClass(className);
    final sheets = <BroadsheetStudent>[];

    for (final s in students) {
      final adm = s['admission'].toString();
      final results = appState
          .resultsFor(adm, includeDrafts: false)
          .where((r) => r.className == className)
          .toList();
      int? totalFor(String subject) {
        for (final r in results) {
          if (r.subject == subject) return r.total;
        }
        return null;
      }

      final total = results.fold<int>(0, (a, r) => a + r.total);
      sheets.add(BroadsheetStudent(
        name: s['name'].toString(),
        admission: adm,
        totals: {for (final sub in subjects) sub: totalFor(sub)},
        total: total,
        average: results.isEmpty ? 0 : total / results.length,
        position: appState.finalizedResultFor(adm)?.position,
      ));
    }

    try {
      final bytes = await buildBroadsheetPdf(
        schoolName: appState.schoolName,
        className: className,
        session: appState.currentSession,
        term: appState.currentTerm,
        subjects: subjects,
        students: sheets,
      );
      final printed = await printOrSavePdf(bytes, '${className}_broadsheet');
      if (printed.message != null) {
        messenger.showSnackBar(SnackBar(content: Text(printed.message!)));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not prepare the broadsheet: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final classStudents = appState.getStudentsByClass(className);
    // Get sample results for the first student for the "Current Term Results" section
    final sampleStudent = classStudents.isNotEmpty ? classStudents.first : null;
    final results = sampleStudent != null
        ? appState.resultsFor(sampleStudent['admission'].toString(), includeDrafts: false)
        : <dynamic>[];
    // Get academic history from finalized results for the first student
    final history = sampleStudent != null
        ? appState.historyFor(sampleStudent['admission'].toString())
        : <TermResult>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Documents & Printing')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Class Directory', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  const Text('View student files or generate a master broadsheet.', style: TextStyle(fontSize: 12, color: muted)),
                  const SizedBox(height: 15),
                  DropdownButtonFormField<String>(
                    initialValue: className,
                    decoration: const InputDecoration(labelText: 'Select Class'),
                    items: appState.availableClasses.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                    onChanged: (v) {
                      setState(() {
                        className = v!;
                        isBroadsheetGenerated = false;
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => setState(() => isBroadsheetGenerated = true),
                  icon: const Icon(Icons.table_chart),
                  label: const Text('Broadsheet'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    // Navigate to student files list showing all students with their details
                    if (!mounted) return;
                    Navigator.push(context, MaterialPageRoute(builder: (_) => StudentFilesListScreen(className: className)));
                  },
                  icon: const Icon(Icons.folder_shared),
                  label: const Text('Student Files'),
                ),
              )
            ],
          ),
          const SizedBox(height: 20),

          if (isBroadsheetGenerated) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('$className Master Sheet', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                OutlinedButton.icon(
                  onPressed: () => _exportBroadsheet(className),
                  icon: const Icon(Icons.picture_as_pdf, size: 18),
                  label: const Text('Export'),
                )
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(const Color(0xFFE8EAF6)),
                border: TableBorder.all(color: Colors.grey.shade300),
                columns: const [
                  DataColumn(label: Text('S/N', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Student Name', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Adm No', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Total', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Avg', style: TextStyle(fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Pos', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
                rows: List.generate(classStudents.length, (index) {
                  final student = classStudents[index];
                  final adm = student['admission'].toString();

                  // IMPORTANT: Broadsheet should NOT include drafts, and should only look at finalized results
                  final results = appState.resultsFor(adm, includeDrafts: false);
                  final total = results.fold<int>(0, (sum, r) => sum + r.total);
                  final avg = results.isEmpty ? 0.0 : total / results.length;

                  // Only show position if the class has been finalized for this term
                  final finalized = appState.finalizedResultFor(adm);
                  String pos = finalized != null ? finalized.position.toString() : '-';

                  return DataRow(cells: [
                    DataCell(Text('${index + 1}')),
                    DataCell(Text(student['name'])),
                    DataCell(Text(student['admission'])),
                    DataCell(Text(total.toString())),
                    DataCell(Text(avg.toStringAsFixed(1))),
                    DataCell(Text(pos, style: const TextStyle(fontWeight: FontWeight.bold, color: primary))),
                  ]);
                }),
              ),
            ),
          ],
          if (!isBroadsheetGenerated) ...[
            const Text('Select a student to view their file', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            if (classStudents.isEmpty)
              const Text('No students found in this class.')
            else
              for (final student in classStudents)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFEEF0FF),
                      child: Text(student['name'][0], style: const TextStyle(color: primary, fontWeight: FontWeight.bold)),
                    ),
                    title: Text(student['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Adm: ${student['admission']} | House: ${student['house']}'),
                    trailing: const Icon(Icons.chevron_right, color: muted),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentSmartFileScreen(
                      student: student,
                      className: className,
                    ))),
                  ),
                ),
          ],
          const SizedBox(height: 30),

          const SectionHeading(title: 'Current Term Results', subtitle: 'Only submitted scores are shown'),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: results.isEmpty
                  ? const Text('No scores recorded for this term yet.')
                  : Column(
                      children: results.map((r) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(child: Text(r.subject, style: const TextStyle(fontWeight: FontWeight.bold))),
                            Text('${r.total}/100', style: const TextStyle(fontWeight: FontWeight.bold, color: primary)),
                            const SizedBox(width: 15),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: appState.isFailGrade(r.grade, className: className) ? Colors.red.shade100 : teal.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(r.grade, style: TextStyle(color: appState.isFailGrade(r.grade, className: className) ? Colors.red : teal, fontWeight: FontWeight.bold)),
                            )
                          ],
                        ),
                      )).toList(),
                    ),
            ),
          ),
          const SizedBox(height: 30),

          const SectionHeading(title: 'Academic History', subtitle: 'Past terms'),
          const SizedBox(height: 10),
          history.isEmpty
              ? const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No past results available.')))
              : Column(
                  children: history.map((h) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.history, color: primary),
                      title: Text('${h.session} • ${h.term}'),
                      subtitle: Text('Average: ${h.average.toStringAsFixed(1)} | Position: ${h.position}'),
                    ),
                  )).toList(),
                ),
        ],
      ),
    );
  }
}

class StudentFilesListScreen extends StatelessWidget {
  final String className;

  const StudentFilesListScreen({super.key, required this.className});

  @override
  Widget build(BuildContext context) {
    final students = appState.getStudentsByClass(className);
    // Pre-fetch results for all students as map of subject info
    final studentResults = <String, Map<String, dynamic>>{};

    for (final s in students) {
      final admission = s['admission'].toString();
      final all = appState.resultsFor(admission, includeDrafts: false);
      final r = all.firstOrNull;
      final totalScore = all.fold<int>(0, (sum, x) => sum + x.total);
      studentResults[admission] = {
        'subject': r != null ? r.subject : '',
        'total': totalScore,
        'average': all.isEmpty ? 0.0 : totalScore / all.length,
        'grade': r != null ? r.grade : '',
      };
    }

    return Scaffold(
      appBar: AppBar(title: Text('Student Files - $className')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Class: $className', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text('Total students: ${students.length}', style: TextStyle(color: muted)),
          const SizedBox(height: 20),
          ...students.map((student) => _StudentFileCard(
            student: student,
            studentResults: studentResults[student['admission'].toString()] ?? {},
            className: className,
          )),
        ],
      ),
    );
  }
}

class _StudentFileCard extends StatelessWidget {
  final Map<String, dynamic> student;
  final Map<String, dynamic> studentResults;
  final String className;

  const _StudentFileCard({
    required this.student,
    required this.studentResults,
    required this.className,
  });

  @override
  Widget build(BuildContext context) {
    final num total = studentResults['total'] ?? 0;
    final num avg = studentResults['average'] ?? 0.0;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFEEF0FF),
          child: Text(student['name'][0], style: const TextStyle(color: primary, fontWeight: FontWeight.bold)),
        ),
        title: Text(student['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('Adm: ${student['admission']} | House: ${student['house']}'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$total', style: const TextStyle(fontWeight: FontWeight.bold, color: primary)),
            const SizedBox(height: 2),
            Text('Avg: ${avg.toStringAsFixed(1)}', style: const TextStyle(fontSize: 10, color: muted)),
          ],
        ),
        onTap: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => StudentSmartFileScreen(
            student: student,
            className: className,
          )));
        },
      ),
    );
  }
}

class StudentSmartFileScreen extends StatelessWidget {
  final Map<String, dynamic> student;
  final String className;

  const StudentSmartFileScreen({super.key, required this.student, required this.className});

  @override
  Widget build(BuildContext context) {
    final results = appState.resultsFor(student['admission'].toString(), includeDrafts: false);
    final history = appState.historyFor(student['admission'].toString());
    return Scaffold(
      appBar: AppBar(title: Text('${student['name']}\'s File')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 40, backgroundColor: const Color(0xFFEEF0FF),
                  child: Text(student['name'][0], style: const TextStyle(fontSize: 32, color: primary, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 10),
                Text(student['name'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: ink)),
                Text('Adm: ${student['admission']} | House: ${student['house']}', style: const TextStyle(color: muted)),
              ],
            ),
          ),
          const SizedBox(height: 30),

          const SectionHeading(title: 'Student Overview', subtitle: 'House, Clubs, and Bio Data'),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  InfoRow(label: 'House / Hostel', value: student['house'] ?? 'Unassigned'),
                  const Divider(),
                  InfoRow(label: 'Social Club', value: student['socialClub'] ?? 'Unassigned'),
                  const Divider(),
                  InfoRow(label: 'Gender', value: student['gender'] ?? 'N/A'),
                  const Divider(),
                  InfoRow(label: 'Parent/Guardian', value: student['parent'] ?? 'N/A'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 30),

          const SectionHeading(title: 'Current Term Results', subtitle: 'Only submitted scores are shown'),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: results.isEmpty
                  ? const Text('No scores recorded for this term yet.')
                  : Column(
                      children: results.map((r) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(child: Text(r.subject, style: const TextStyle(fontWeight: FontWeight.bold))),
                            Text('${r.total}/100', style: const TextStyle(fontWeight: FontWeight.bold, color: primary)),
                            const SizedBox(width: 15),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: appState.isFailGrade(r.grade, className: className) ? Colors.red.shade100 : teal.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(r.grade, style: TextStyle(color: appState.isFailGrade(r.grade, className: className) ? Colors.red : teal, fontWeight: FontWeight.bold)),
                            )
                          ],
                        ),
                      )).toList(),
                    ),
            ),
          ),
          const SizedBox(height: 30),

          const SectionHeading(title: 'Academic History', subtitle: 'Past terms'),
          const SizedBox(height: 10),
          history.isEmpty
              ? const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No past results available.')))
              : Column(
                  children: history.map((h) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.history, color: primary),
                      title: Text('${h.session} • ${h.term}'),
                      subtitle: Text('Average: ${h.average.toStringAsFixed(1)} | Position: ${h.position}'),
                    ),
                  )).toList(),
                ),
        ],
      ),
    );
  }
}



