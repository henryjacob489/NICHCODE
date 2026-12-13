import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import 'welcome_screen.dart';

/// Lock screen shown when app is locked due to inactivity or backgrounding.
/// Requires teacher's PIN (or admin password) to unlock.
class TeacherLockScreen extends StatefulWidget {
  const TeacherLockScreen({super.key});

  @override
  State<TeacherLockScreen> createState() => _TeacherLockScreenState();
}

class _TeacherLockScreenState extends State<TeacherLockScreen> {
  final pinCtrl = TextEditingController();
  String? error;
  bool _busy = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    // Close this screen the moment the app is unlocked.
    appState.addListener(_closeWhenUnlocked);
  }

  @override
  void dispose() {
    appState.removeListener(_closeWhenUnlocked);
    pinCtrl.dispose();
    super.dispose();
  }

  void _closeWhenUnlocked() {
    if (_closed || !mounted || appState.isLocked) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  Future<void> _unlock() async {
    final pin = pinCtrl.text.trim();
    if (pin.isEmpty) return;
    setState(() {
      _busy = true;
      error = null;
    });
    final result = await appState.unlock(pinOrPassword: pin);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.ok) {
      setState(() => error = result.error);
      pinCtrl.clear();
      return;
    }
    // Unlock successful: _closeWhenUnlocked pops this screen.
  }

  Future<void> _logout() async {
    _closed = true;
    final navigator = Navigator.of(context);
    appState.logout();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = appState.role == UserRole.admin;

    return PopScope(
      canPop: false, // Prevent back button from dismissing lock
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(
                  isAdmin ? Icons.admin_panel_settings_rounded : Icons.lock_rounded,
                  size: 64,
                  color: primary,
                ),
                const SizedBox(height: 20),
                Text(
                  'Welcome back, ${appState.name}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: ink),
                ),
                const SizedBox(height: 6),
                Text(
                  isAdmin ? 'Admin locked' : 'App locked',
                  style: const TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Text(
                  isAdmin
                      ? 'Enter your admin password to continue.'
                      : 'Enter your 4-digit PIN to continue.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted, fontSize: 14),
                ),
                const SizedBox(height: 30),
                TextField(
                  controller: pinCtrl,
                  obscureText: true,
                  keyboardType: isAdmin ? TextInputType.visiblePassword : TextInputType.number,
                  maxLength: isAdmin ? null : 4,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _unlock(),
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: isAdmin ? 'Password' : 'PIN',
                    prefixIcon: Icon(isAdmin ? Icons.lock_outline : Icons.password),
                    counterText: '',
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _unlock,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Unlock'),
                  ),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _logout,
                  child: const Text('Switch User / Logout'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}