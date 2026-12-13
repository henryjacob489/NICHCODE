import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import '../teacher/dashboard_screen.dart';
import '../teacher/ai_studio_screen.dart';
import '../teacher/library_screen.dart';
import '../teacher/workspace_screen.dart';
import '../teacher/profile_screen.dart';
import '../form_master/form_master_screen.dart';
import '../admin/admin_dashboard_screen.dart';
import '../admin/announcements_screen.dart';
import '../admin/fees_screen.dart';
import '../admin/school_setup_screen.dart';
import 'connectivity_indicator.dart';

/// The bottom navigation for the two real roles. "Form Master" is a
/// responsibility a teacher holds, not a role: it swaps the Workspace tab for
/// the Form Master Hub instead of starting a second shell.
class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  // The blue header and bottom bar. The header fades from the app blue to a
  // deeper blue; the bottom bar uses the deeper blue.
  static final Color _deepBlue = Color.lerp(primary, const Color(0xFF0B1B6B), 0.45)!;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final (pages, destinations) = appState.role == UserRole.admin
            ? _adminPages
            : _teacherPages;

        // The role can change while the shell is mounted (sign out, or a
        // responsibility released), so clamp instead of assigning in build.
        final index = _index >= pages.length ? 0 : _index;

        return Scaffold(
          appBar: AppBar(
            title: Text(appState.role == UserRole.admin ? 'Admin Dashboard' : 'Teacher\'s Aid'),
            centerTitle: false,
            backgroundColor: primary,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            systemOverlayStyle: SystemUiOverlayStyle.light,
            titleTextStyle: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
            flexibleSpace: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [primary, _deepBlue]),
              ),
            ),
            actions: [
              // Manual lock button
              IconButton(
                icon: const Icon(Icons.lock_outline),
                tooltip: 'Lock App',
                onPressed: () => appState.lockApp(),
              ),
              // A white ring so the green/orange/red dot stands out on the blue.
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: const ConnectivityDot(),
              ),
              const SizedBox(width: 12),
            ],
          ),
          body: SafeArea(child: IndexedStack(index: index, children: pages)),
          bottomNavigationBar: NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: _deepBlue,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              indicatorColor: Colors.white.withValues(alpha: 0.22),
              iconTheme: WidgetStateProperty.resolveWith(
                (states) => IconThemeData(
                  color: states.contains(WidgetState.selected) ? Colors.white : Colors.white70,
                ),
              ),
              labelTextStyle: WidgetStateProperty.resolveWith(
                (states) => TextStyle(
                  fontSize: 12,
                  fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
                  color: states.contains(WidgetState.selected) ? Colors.white : Colors.white70,
                ),
              ),
            ),
            child: NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (v) => setState(() => _index = v),
              destinations: destinations,
            ),
          ),
        );
      },
    );
  }

  (List<Widget>, List<NavigationDestination>) get _teacherPages => (
        [
          DashboardScreen(onNavigate: (i) => setState(() => _index = i)),
          const AIStudioScreen(),
          const LibraryScreen(),
          appState.isFormMasterMode
              ? const FormMasterScreen(isTabView: true)
              : const TeacherWorkspaceScreen(),
          const TeacherProfileScreen(),
        ],
        const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.auto_awesome_rounded), label: 'AI Studio'),
          NavigationDestination(icon: Icon(Icons.folder_copy_rounded), label: 'Library'),
          NavigationDestination(icon: Icon(Icons.menu_book_rounded), label: 'Workspace'),
          NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Profile'),
        ],
      );

  (List<Widget>, List<NavigationDestination>) get _adminPages => (
        [
          const AdminDashboardScreen(),
          const AdminAnnouncementsScreen(),
          const AdminFeesTrackerScreen(),
          const AdminSchoolSetupScreen(),
          const TeacherProfileScreen(),
        ],
        const [
          NavigationDestination(icon: Icon(Icons.dashboard_rounded), label: 'Admin'),
          NavigationDestination(icon: Icon(Icons.campaign_rounded), label: 'Announce'),
          NavigationDestination(icon: Icon(Icons.money_rounded), label: 'Fees'),
          NavigationDestination(icon: Icon(Icons.settings_rounded), label: 'Setup'),
          NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Profile'),
        ],
      );
}
