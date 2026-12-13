import 'package:flutter/material.dart';
import '../../core/announcement_ticker.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/responsibility.dart';
import '../../providers/app_state.dart';
import '../auth/login_selection_screen.dart';
import 'role_management_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;

  /// Roles that manage a group of students (house, hostel, club).
  static bool _managesMembers(ResponsibilityType t) =>
      t == ResponsibilityType.houseMaster ||
      t == ResponsibilityType.hostelMaster ||
      t == ResponsibilityType.socialClubMaster;

  /// Student/subject pairs this teacher has not submitted yet.
  int _pendingScores() {
    var n = 0;
    for (final a in appState.myAssignments) {
      final cls = a['class'] as String;
      final sub = a['name'] as String;
      for (final adm in appState.getSelectedStudents(cls, sub)) {
        final done = appState.subjectResults.any((r) =>
            r.admissionNo == adm &&
            r.className == cls &&
            r.subject == sub &&
            r.session == appState.currentSession &&
            r.term == appState.currentTerm &&
            !r.isDraft);
        if (!done) n++;
      }
    }
    return n;
  }

  int _studentCount() {
    final classes = appState.myAssignments.map((a) => a['class'] as String).toSet();
    return classes.fold<int>(0, (n, c) => n + appState.getStudentsByClass(c).length);
  }

  void _signOut(BuildContext context) {
    appState.logout();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginSelectionScreen()),
      (route) => false,
    );
  }

  void _editResponsibilities(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ResponsibilitySheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myRoles = appState.responsibilitiesOf(appState.teacherUsername);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Good day, ${appState.name.split(' ').first} 👋', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: ink)),
                  Text(
                    appState.isFormMaster ? 'Form Master • ${appState.formMasterClass}' : 'Teacher Workspace',
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (appState.isFormMaster)
              IconButton(
                onPressed: () {
                  appState.toggleFormMasterMode();
                  onNavigate(3);
                },
                icon: Icon(appState.isFormMasterMode ? Icons.swap_horiz : Icons.sync_alt, color: primary),
                tooltip: appState.isFormMasterMode ? 'Switch to Teacher View' : 'Switch to Form Master View',
                style: IconButton.styleFrom(backgroundColor: const Color(0xFFEEF0FF)),
              ),
            IconButton(
              onPressed: () => _signOut(context),
              icon: const Icon(Icons.logout, color: muted),
              tooltip: 'Sign out',
            ),
          ],
        ),
        const SizedBox(height: 22),

        // --- RESPONSIBILITIES ---
        Row(
          children: [
            const Expanded(child: SectionHeading(title: 'My Responsibilities', subtitle: 'Changes save immediately')),
            TextButton.icon(onPressed: () => _editResponsibilities(context), icon: const Icon(Icons.edit, size: 16), label: const Text('Edit')),
          ],
        ),
        const SizedBox(height: 10),
        if (myRoles.isEmpty)
          const Card(child: ListTile(leading: Icon(Icons.badge_rounded, color: muted), title: Text('None yet', style: TextStyle(color: muted))))
        else
          ...myRoles.map((role) {
            // Form Master is handled by the toggle at the top.
            if (role.type == ResponsibilityType.formMaster) return const SizedBox.shrink();
            final manages = _managesMembers(role.type) && role.scope != null;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              color: const Color(0xFFEEF0FF),
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings, color: primary),
                title: Text(role.label, style: const TextStyle(fontWeight: FontWeight.bold, color: ink)),
                subtitle: Text(manages
                    ? '${appState.getStudentsByRoleScope(role.type, role.scope!).length} members • tap to manage'
                    : 'No student group to manage'),
                trailing: manages ? const Icon(Icons.chevron_right, color: primary) : null,
                onTap: manages
                    ? () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => RoleManagementScreen(type: role.type, scope: role.scope!)),
                        )
                    : null,
              ),
            );
          }),
        const SizedBox(height: 22),

        // --- METRICS ---
        GridView.count(
          crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.4,
          children: [
            MetricCard(icon: Icons.menu_book_rounded, title: 'My Classes & Subjects', value: '${appState.myAssignments.length}', color: primary, onTap: () => onNavigate(3)),
            MetricCard(icon: Icons.people_alt_rounded, title: 'My Students', value: '${_studentCount()}', color: teal, onTap: () => onNavigate(3)),
            MetricCard(icon: Icons.assignment_rounded, title: 'Pending Scores', value: '${_pendingScores()}', color: Colors.orange, onTap: () => onNavigate(3)),
            MetricCard(icon: Icons.folder_copy_rounded, title: 'Saved Notes', value: '${appState.saved.length}', color: Colors.purple, onTap: () => onNavigate(2)),
          ],
        ),
        const SizedBox(height: 22),

        // --- ANNOUNCEMENTS ---
        if (appState.announcements.isNotEmpty) ...[
          const SectionHeading(title: 'School Announcements', subtitle: 'Updates from the Administrator'),
          const SizedBox(height: 10),
          // Slides in, rotates through the latest announcements, and scrolls long messages.
          AnnouncementTicker(
            items: [
              for (final a in appState.announcements.take(6))
                TickerItem(title: a.title, body: a.body),
            ],
          ),
          const SizedBox(height: 22),
        ],

        // --- AI BANNER ---
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF263B9B), Color(0xFF536BE6), Color(0xFF12A594)]), borderRadius: BorderRadius.circular(24)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('YOUR AI TEACHING PARTNER', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
              const SizedBox(height: 10),
              const Text('Plan less. Teach brilliantly.', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900)),
              const SizedBox(height: 15),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF263B9B)),
                onPressed: () => onNavigate(1),
                child: const Text('Create with AI'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Lets a teacher add or release their own responsibilities. No approval needed.
class _ResponsibilitySheet extends StatefulWidget {
  const _ResponsibilitySheet();
  @override
  State<_ResponsibilitySheet> createState() => _ResponsibilitySheetState();
}

class _ResponsibilitySheetState extends State<_ResponsibilitySheet> {
  ResponsibilityType type = ResponsibilityType.formMaster;
  String scope = '';
  String? message;
  bool ok = true;

  void _add() {
    final r = appState.claimResponsibility(type, scope: scope);
    setState(() {
      message = r.message;
      ok = r.ok;
    });
  }

  void _release(Responsibility r) {
    appState.releaseResponsibility(r.username, r.type, scope: r.scope);
    setState(() {
      message = 'Released ${r.label}.';
      ok = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final mine = appState.responsibilitiesOf(appState.teacherUsername);
    final options = appState.scopeOptions(type);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('My responsibilities', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink)),
            const SizedBox(height: 8),
            if (mine.isEmpty)
              const Text('You have none yet.', style: TextStyle(color: muted))
            else
              ...mine.map((r) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    trailing: IconButton(
                      icon: const Icon(Icons.close, color: Colors.red),
                      tooltip: 'Release',
                      onPressed: () => _release(r),
                    ),
                  )),
            const Divider(height: 28),
            const Text('Add a responsibility', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            DropdownButtonFormField<ResponsibilityType>(
              initialValue: type,
              isExpanded: true,
              decoration: const InputDecoration(isDense: true),
              items: [for (final t in ResponsibilityType.values) DropdownMenuItem(value: t, child: Text(t.label))],
              onChanged: (v) => setState(() {
                type = v ?? type;
                scope = '';
                message = null;
              }),
            ),
            if (type.needsScope) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: ValueKey(type),
                initialValue: scope.isEmpty ? null : scope,
                isExpanded: true,
                decoration: InputDecoration(labelText: 'Which ${type.scopeLabel}?', isDense: true),
                items: [
                  for (final o in options)
                    DropdownMenuItem(
                      value: o,
                      enabled: !type.exclusive ||
                          appState.responsibilityHolder(type, o) == null ||
                          appState.responsibilityHolder(type, o) == appState.teacherUsername,
                      child: Text(type.exclusive && appState.responsibilityHolder(type, o) != null
                          ? '$o (held by ${appState.responsibilityHolder(type, o)})'
                          : o),
                    ),
                ],
                onChanged: (v) => setState(() => scope = v ?? ''),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: _add, child: const Text('Add'))),
            if (message != null) ...[
              const SizedBox(height: 10),
              Text(message!, style: TextStyle(color: ok ? teal : Colors.red, fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ),
    );
  }
}
