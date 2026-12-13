import 'package:flutter/material.dart';
import '../../core/theme.dart';
import 'activation_screen.dart';
import '../parent/parent_login_screen.dart';
import 'school_login_screen.dart';
import 'teacher_login_screen.dart';

class LoginSelectionScreen extends StatelessWidget {
  const LoginSelectionScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: primary, shape: BoxShape.circle, boxShadow: [BoxShadow(color: primary.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 10))]),
                  child: const Icon(Icons.school_rounded, size: 50, color: Colors.white),
                ),
                const SizedBox(height: 24),
                const Text('Teacher\'s Aid', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: ink)),
                const SizedBox(height: 40),
                InkWell(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SchoolLoginScreen())),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE8ECF4)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))]),
                    child: Row(
                      children: [
                        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: ink.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.admin_panel_settings_rounded, color: ink, size: 28)),
                        const SizedBox(width: 16),
                        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('School Login', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink)), Text('Administrator access', style: TextStyle(fontSize: 12, color: muted))])),
                        const Icon(Icons.chevron_right, color: muted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeacherLoginScreen())),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE8ECF4)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))]),
                    child: Row(
                      children: [
                        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.cast_for_education_rounded, color: primary, size: 28)),
                        const SizedBox(width: 16),
                        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Teacher Login', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink)), Text('Access your workspace', style: TextStyle(fontSize: 12, color: muted))])),
                        const Icon(Icons.chevron_right, color: muted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ParentLoginScreen()),
                  ),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE8ECF4)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))]),
                    child: Row(
                      children: [
                        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: teal.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.family_restroom_rounded, color: teal, size: 28)),
                        const SizedBox(width: 16),
                        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Parent Login', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink)), Text('See your child\'s results and school news', style: TextStyle(fontSize: 12, color: muted))])),
                        const Icon(Icons.chevron_right, color: muted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ActivationScreen()),
                  ),
                  icon: const Icon(Icons.swap_horiz, size: 18, color: muted),
                  label: const Text(
                    'Connect this device to a different school',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}