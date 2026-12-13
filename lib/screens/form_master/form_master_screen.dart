import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers/app_state.dart';
import 'roster_screen.dart';
import 'attendance_screen.dart';
import 'result_compiler_screen.dart';
import 'student_dossier_screen.dart';
import 'parent_logins_screen.dart';

class FormMasterScreen extends StatelessWidget {
  final bool isTabView;
  const FormMasterScreen({super.key, required this.isTabView});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final className = appState.formMasterClass;
        if (className == null) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('You are not a Form Master of any class.\nClaim it from the Home tab under My Responsibilities.', textAlign: TextAlign.center, style: TextStyle(color: muted)),
            ),
          );
        }
        final students = appState.formMasterRoster;
        final today = appState.attendanceSummary(students);
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Form Master Hub', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: ink)),
                      Text('Manage your assigned class.', style: TextStyle(color: muted)),
                    ],
                  ),
                ),
                if (isTabView)
                  IconButton(
                    onPressed: () => appState.toggleFormMasterMode(),
                    icon: const Icon(Icons.close, color: Colors.red),
                    tooltip: 'Exit Form Master Mode',
                  )
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(24)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(className, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                  Text('Form Master • ${appState.currentTerm} • ${appState.currentSession}', style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      WhiteStat(value: '${students.length}', label: 'Total Students'),
                      WhiteStat(value: '${today.present}', label: 'Present Today'),
                      WhiteStat(value: '${today.absent}', label: 'Absent'),
                      WhiteStat(value: '${today.unmarked}', label: 'Not marked'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('Quick Actions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink)),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.4,
              children: [
                ActionCard(icon: Icons.people_alt_rounded, title: 'Class Roster', color: primary, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RosterScreen()))),
                ActionCard(icon: Icons.fact_check_rounded, title: 'Attendance', color: teal, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceScreen()))),
                ActionCard(icon: Icons.calculate_rounded, title: 'Result Compiler', color: Colors.orange, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ResultCompilerListScreen()))),
                ActionCard(icon: Icons.badge_rounded, title: 'Student Dossiers', color: Colors.purple, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StudentDossierListScreen()))),
                ActionCard(icon: Icons.lock_open_rounded, title: 'Parent Logins', color: teal, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ParentLoginsScreen()))),
              ],
            ),
          ],
        );
      },
    );
  }
}
