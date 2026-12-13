import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/assessment.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import 'staff_management_screen.dart';
import 'documents_screen.dart';
import 'sync_screen.dart';
import 'exam_timetable_screen.dart';
import 'parent_accounts_screen.dart';

String _typeLabel(SchoolType t) => switch (t) {
      SchoolType.primary => 'Primary school',
      SchoolType.secondary => 'Secondary school',
      SchoolType.both => 'Primary & Secondary',
    };

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: appState, builder: (context, _) => _body(context));

  Widget _body(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Administration', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: ink)),
        Text(appState.schoolName, style: const TextStyle(color: primary, fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE8ECF4))),
          child: Row(
            children: [
              Container(
                height: 60, width: 60,
                decoration: BoxDecoration(color: const Color(0xFFEEF0FF), borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.school_rounded, color: primary, size: 30),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appState.schoolName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ink)),
                    Text('Session: ${appState.currentSession} • ${appState.currentTerm}', style: const TextStyle(fontSize: 12, color: muted)),
                    Text('Code: ${appState.schoolCode} • ${_typeLabel(appState.schoolType)}', style: const TextStyle(fontSize: 12, color: muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text('Management', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink)),
        const SizedBox(height: 10),
        AdminListTile(
          title: 'Subjects & Assessment',
          subtitle: 'Set each class\'s subjects and their CA/exam splits',
          icon: Icons.library_books_rounded,
          color: primary,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminCoursesScreen())),
        ),
        AdminListTile(
          title: 'Documents & Printing',
          subtitle: 'Generate broadsheets and reports',
          icon: Icons.print_rounded,
          color: teal,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminDocumentsScreen())),
        ),
        AdminListTile(
          title: 'Staff & TRCN Compliance',
          subtitle: 'Manage teacher accounts',
          icon: Icons.badge_rounded,
          color: Colors.orange,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminStaffManagementScreen())),
        ),
        AdminListTile(
          title: 'Parent Portal Accounts',
          subtitle: 'View parent logins and reset passwords',
          icon: Icons.family_restroom_rounded,
          color: teal,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ParentAccountsScreen())),
        ),
        // --- NEW: Academic History Tile ---
        AdminListTile(
          title: 'Academic History',
          subtitle: 'View past terms and sessions',
          icon: Icons.history,
          color: Colors.purple,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AcademicHistoryScreen())),
        ),
        AdminListTile(
          title: 'Examination Timetable',
          subtitle: 'Create, publish and revise exam timetables',
          icon: Icons.event_note_rounded,
          color: Colors.indigo,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AdminExamTimetableScreen()),
          ),
        ),
        AdminListTile(
          title: 'Sync & Backup',
          subtitle: 'Connect this device to the school server',
          icon: Icons.cloud_sync_rounded,
          color: Colors.blue,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SyncScreen())),
        ),
      ],
    );
  }
}

// --- NEW: Academic History Screen ---
class AcademicHistoryScreen extends StatelessWidget {
  const AcademicHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Academic History')),
      body: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: appState.academicHistory.length,
        itemBuilder: (context, index) {
          final record = appState.academicHistory[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: const Color(0xFFEEF0FF),
                child: const Icon(Icons.folder, color: primary),
              ),
              title: Text('${record['session']} • ${record['term']}', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Status: ${record['status']}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                // Navigate to archived results screen for this session/term
                final selectedSession = record['session'] ?? '';
                final selectedTerm = record['term'] ?? '';
                Navigator.push(context, MaterialPageRoute(builder: (_) => ArchivedResultsScreen(
                  session: selectedSession,
                  term: selectedTerm,
                )));
              },
            ),
          );
        },
      ),
    );
  }
}

// --- Archived Results Screen showing archived student results ---
class ArchivedResultsScreen extends StatelessWidget {
  final String session;
  final String term;

  const ArchivedResultsScreen({
    super.key,
    required this.session,
    required this.term,
  });

  @override
  Widget build(BuildContext context) {
    // Get all students from roster
    final allStudents = appState.roster;
    // Filter students who have finalized results for this session/term
    final archivedStudents = <Map<String, dynamic>>[];

    for (final student in allStudents) {
      final admission = student['admission'].toString();
      // Check if any student has finalized results for this term
      final finalizedForStudent = appState.finalizedResults
          .where((r) => r.session == session && r.term == term &&
              r.admissionNo == admission)
          .toList();
      if (finalizedForStudent.isNotEmpty) {
        archivedStudents.add(student);
      }
    }

    // Sort students by name
    archivedStudents.sort((a, b) => a['name'].compareTo(b['name']));

    return Scaffold(
      appBar: AppBar(
        title: Text('Archived Results - $session $term'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Export data',
            onPressed: () {
              // Placeholder for export functionality
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Export functionality coming soon')));
            },
          ),
        ],
      ),
      body: archivedStudents.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.history_outlined, size: 64, color: muted),
                  const SizedBox(height: 16),
                  const Text('No archived results found for this term'),
                  const SizedBox(height: 8),
                  Text('Session: $session, Term: $term',
                      style: const TextStyle(color: muted, fontSize: 14)),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: archivedStudents.length,
              itemBuilder: (context, index) {
                final student = archivedStudents[index];
                final admission = student['admission'].toString();
                final finalizedForStudent = appState.finalizedResults
                    .where((r) => r.session == session && r.term == term &&
                        r.admissionNo == admission)
                    .toList();

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFEEF0FF),
                      child: Text(student['name'][0],
                          style: const TextStyle(color: primary, fontWeight: FontWeight.bold)),
                    ),
                    title: Text(student['name'],
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Adm: ${student['admission']} | House: ${student['house']}'),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('${finalizedForStudent.length} records',
                            style: const TextStyle(fontSize: 10, color: muted)),
                      ],
                    ),
                    onTap: () {
                      // Show detailed results for this student in this archived term
                      Navigator.push(context, MaterialPageRoute(builder: (_) => StudentSmartFileScreen(
                        student: student,
                        className: '',
                      )));
                    },
                  ),
                );
              },
            ),
    );
  }
}

// --- Admin Courses Screen ---
class AdminCoursesScreen extends StatefulWidget {
  const AdminCoursesScreen({super.key});
  @override
  State<AdminCoursesScreen> createState() => _AdminCoursesScreenState();
}

class _AdminCoursesScreenState extends State<AdminCoursesScreen> {
  late String _className = appState.availableClasses.first;

  void _toast(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Widget _subjectTile(String cls, String subject, int index, int total) {
    final scheme = appState.schemeForSubject(cls, subject);
    final custom = appState.hasCustomScheme(cls, subject);
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        leading: CircleAvatar(
          radius: 14,
          backgroundColor: const Color(0xFFEEF0FF),
          child: Text('${index + 1}', style: const TextStyle(fontSize: 11, color: primary)),
        ),
        title: Text(subject, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Text(
          'CA ${scheme.a1}+${scheme.a2}+${scheme.t1}+${scheme.t2} • exam ${scheme.exam}'
          '${custom ? ' • custom' : ''}',
          style: TextStyle(
            fontSize: 11,
            color: custom ? teal : muted,
            fontWeight: custom ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        onTap: () => _editScheme(cls, subject),
        trailing: PopupMenuButton<String>(
          tooltip: 'Subject options',
          onSelected: (value) {
            switch (value) {
              case 'up':
                appState.moveClassSubject(cls, subject, -1);
              case 'down':
                appState.moveClassSubject(cls, subject, 1);
              case 'scheme':
                _editScheme(cls, subject);
              case 'remove':
                final err = appState.removeClassSubject(cls, subject);
                if (err != null) _toast(err);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'up', enabled: index > 0, child: const Text('Move up')),
            PopupMenuItem(
                value: 'down', enabled: index < total - 1, child: const Text('Move down')),
            const PopupMenuItem(value: 'scheme', child: Text('Assessment split')),
            const PopupMenuItem(
                value: 'remove',
                child: Text('Remove from class', style: TextStyle(color: Colors.red))),
          ],
        ),
      ),
    );
  }

  Future<void> _addSubject(String cls) async {
    final existing = appState.subjectListFor(cls);
    final suggestions = appState
        .subjectsForLevel(levelOfClass(cls))
        .where((s) => !existing.contains(s))
        .toList();

    // The dialog owns its text box, so the box is only thrown away once the
    // dialog has fully left the screen.
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => _AddSubjectDialog(suggestions: suggestions),
    );
    if (added == null || !mounted) return;
    final err = appState.addClassSubject(cls, added);
    _toast(err ?? '${added.trim()} added to $cls.');
  }

  Future<void> _editScheme(String cls, String subject) async {
    final current = appState.schemeForSubject(cls, subject);
    final controllers = [
      current.a1,
      current.a2,
      current.t1,
      current.t2,
      current.exam,
    ].map((v) => TextEditingController(text: '$v')).toList();
    const labels = ['CA 1', 'CA 2', 'Test 1', 'Test 2', 'Exam'];

    AssessmentScheme read() => AssessmentScheme(
      a1: int.tryParse(controllers[0].text.trim()) ?? 0,
      a2: int.tryParse(controllers[1].text.trim()) ?? 0,
      t1: int.tryParse(controllers[2].text.trim()) ?? 0,
      t2: int.tryParse(controllers[3].text.trim()) ?? 0,
      exam: int.tryParse(controllers[4].text.trim()) ?? 0,
    );

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final scheme = read();
          final err = scheme.validate();
          return AlertDialog(
            title: Text(subject),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 5; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        SizedBox(
                          width: 80,
                          child: TextField(
                            controller: controllers[i],
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            decoration: const InputDecoration(isDense: true),
                            onChanged: (_) => setLocal(() {}),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(labels[i]),
                      ]),
                    ),
                  Text(
                    err ?? 'Total ${scheme.total} (CA ${scheme.caTotal} + exam ${scheme.exam})',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: err == null ? teal : Colors.red,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, 'reset'), child: const Text('Reset')),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: err == null ? () => Navigator.pop(ctx, 'save') : null,
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    final scheme = read();
    for (final c in controllers) {
      c.dispose();
    }
    if (action == null || !mounted) return;
    if (action == 'reset') {
      appState.clearSubjectScheme(cls, subject);
      _toast('$subject is back on the default split.');
      return;
    }
    final err = appState.saveSubjectScheme(cls, subject, scheme);
    _toast(err ?? '$subject saved: CA ${scheme.caTotal} + exam ${scheme.exam}.');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final classes = appState.availableClasses;
        final cls = classes.contains(_className) ? _className : classes.first;
        final subjects = appState.subjectListFor(cls);
        final levelScheme = appState.schemeFor(levelOfClass(cls));

        return Scaffold(
          appBar: AppBar(title: const Text('Subjects & Assessment')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DropdownButtonFormField<String>(
                key: ValueKey('class-$cls'),
                initialValue: cls,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Class'),
                items: classes.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) => setState(() => _className = v ?? cls),
              ),
              const SizedBox(height: 12),
              Text(
                '${subjects.length} subjects • this order is what the report card prints',
                style: const TextStyle(fontSize: 12, color: muted),
              ),
              Text(
                'Default split for ${levelLabel(levelOfClass(cls))}: '
                'CA ${levelScheme.caTotal} + exam ${levelScheme.exam}',
                style: const TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < subjects.length; i++)
                _subjectTile(cls, subjects[i], i, subjects.length),
              const SizedBox(height: 80),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _addSubject(cls),
            backgroundColor: primary,
            icon: const Icon(Icons.add),
            label: const Text('Add subject'),
          ),
        );
      },
    );
  }
}

/// "Add subject" dialog. Its own State creates and disposes the text controller,
/// which avoids the red-screen crash caused by disposing a controller while the
/// dialog is still animating away.
class _AddSubjectDialog extends StatefulWidget {
  const _AddSubjectDialog({required this.suggestions});
  final List<String> suggestions;

  @override
  State<_AddSubjectDialog> createState() => _AddSubjectDialogState();
}

class _AddSubjectDialogState extends State<_AddSubjectDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add subject'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Subject name', hintText: 'e.g. Hausa'),
            ),
            if (widget.suggestions.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('From the NERDC list',
                  style: TextStyle(fontSize: 11, color: muted)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final s in widget.suggestions)
                    ActionChip(
                      label: Text(s, style: const TextStyle(fontSize: 11)),
                      onPressed: () => setState(() => _controller.text = s),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Add'),
        ),
      ],
    );
  }
}
