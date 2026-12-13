import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';

/// Read-only examination timetables for a teacher, filtered to the classes they
/// actually teach. Only published timetables appear here.
class ExamTimetableScreen extends StatelessWidget {
  const ExamTimetableScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Examination Timetable')),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final classes = appState.myAssignments.map((a) => a['class'] as String).toSet();
          final timetables = appState.timetablesFor(classes);
          if (timetables.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No examination timetable has been published for your classes yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted),
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final timetable in timetables) _card(timetable, classes),
              const SizedBox(height: 20),
            ],
          );
        },
      ),
    );
  }

  Widget _card(ExamTimetable timetable, Set<String> myClasses) {
    final entries = timetable.entries
        .where((e) => e.classes.isEmpty || e.classes.any(myClasses.contains))
        .toList()
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.startTime.compareTo(b.startTime);
      });

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    timetable.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: ink),
                  ),
                ),
                if (timetable.version > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text('Updated',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: teal)),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${timetable.session} • ${timetable.term}',
              style: const TextStyle(fontSize: 11, color: muted),
            ),
            if (timetable.instructions.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                timetable.instructions,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic),
              ),
            ],
            const Divider(height: 18),
            for (final entry in entries) _entryRow(entry),
          ],
        ),
      ),
    );
  }

  Widget _entryRow(TimetableEntry entry) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 62,
              child: Text(
                entry.dateLabel,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: primary),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.subject,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  Text(
                    '${entry.startTime} - ${entry.endTime}'
                    '${entry.venue.isEmpty ? '' : ' • ${entry.venue}'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: muted),
                  ),
                  if (entry.notes.isNotEmpty)
                    Text(
                      entry.notes,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic),
                    ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final c in entry.classes)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF0FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(c, style: const TextStyle(fontSize: 10, color: primary)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
