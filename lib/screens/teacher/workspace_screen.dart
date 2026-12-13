import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../providers/app_state.dart';
import 'exam_timetable_screen.dart';
import 'score_entry_screen.dart';

class TeacherWorkspaceScreen extends StatelessWidget {
  const TeacherWorkspaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final items = appState.myAssignments;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Teaching Workspace'),
            actions: [
              IconButton(
                tooltip: 'Examination timetable',
                icon: const Icon(Icons.event_note),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ExamTimetableScreen()),
                ),
              ),
            ],
          ),
          body: items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('You have no subjects yet. Finish your first-login setup to add subjects and classes.', textAlign: TextAlign.center, style: TextStyle(color: muted)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    for (final a in items) _SubjectCard(subject: a['name'] as String, className: a['class'] as String),
                  ],
                ),
        );
      },
    );
  }
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({required this.subject, required this.className});
  final String subject, className;

  @override
  Widget build(BuildContext context) {
    final selected = appState.getSelectedStudents(className, subject);
    final submitted = selected.where((adm) => appState.resultsFor(adm, includeDrafts: false).any((r) => r.subject == subject && r.className == className)).length;
    final allDone = selected.isNotEmpty && submitted == selected.length;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$subject - $className', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ink)),
            const SizedBox(height: 6),
            Row(children: [
              Icon(allDone ? Icons.check_circle : Icons.pending_actions, size: 16, color: allDone ? teal : Colors.orange),
              const SizedBox(width: 6),
              Text('${selected.length} students • $submitted submitted', style: const TextStyle(fontSize: 12, color: muted)),
            ]),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SelectStudentsScreen(className: className, subjectName: subject))),
                  child: const Text('Select Students'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ScoreEntryScreen(className: className, subjectName: subject))),
                  child: const Text('Enter Scores'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SelectStudentsScreen extends StatelessWidget {
  const SelectStudentsScreen({super.key, required this.className, required this.subjectName});
  final String className;
  final String subjectName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Select Students: $subjectName')),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final students = appState.getStudentsByClass(className);
          final selected = appState.getSelectedStudents(className, subjectName);
          return Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: const Color(0xFFE8EAF6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${selected.length} of ${students.length} selected • $className', style: const TextStyle(fontWeight: FontWeight.bold, color: primary)),
                    TextButton(onPressed: () => appState.selectAllStudents(className, subjectName), child: const Text('Select All')),
                  ],
                ),
              ),
              Expanded(
                child: students.isEmpty
                    ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('The Form Master has not added any students to this class yet.', textAlign: TextAlign.center, style: TextStyle(color: muted))))
                    : ListView.builder(
                        itemCount: students.length,
                        itemBuilder: (context, index) {
                          final student = students[index];
                          final adm = student['admission'].toString();
                          return CheckboxListTile(
                            title: Text(student['name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(adm),
                            value: selected.contains(adm),
                            activeColor: primary,
                            onChanged: (_) => appState.toggleStudentSelection(className, subjectName, adm),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))),
              ),
            ],
          );
        },
      ),
    );
  }
}
