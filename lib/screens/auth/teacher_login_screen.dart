import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/sync_service.dart';
import '../../providers/app_state.dart';
import '../shell/app_shell.dart';
import 'teacher_setup_screen.dart';

class TeacherLoginScreen extends StatefulWidget {
  const TeacherLoginScreen({super.key});
  @override
  State<TeacherLoginScreen> createState() => _TeacherLoginScreenState();
}

class _TeacherLoginScreenState extends State<TeacherLoginScreen> {
  final codeCtrl = TextEditingController();
  final userCtrl = TextEditingController();
  final pinCtrl = TextEditingController();
  String? error;

  @override
  void dispose() {
    codeCtrl.dispose();
    userCtrl.dispose();
    pinCtrl.dispose();
    super.dispose();
  }

  Future<void> login() async {
    final result = await appState.loginTeacher(
      schoolCode: codeCtrl.text,
      username: userCtrl.text,
      pin: pinCtrl.text.trim(),
    );
    if (!mounted) return;
    if (!result.ok) {
      setState(() => error = result.error);
      return;
    }
    // Best effort: a server token means "Sync now" works straight away.
    unawaited(syncService.signIn(
      schoolCode: codeCtrl.text,
      username: userCtrl.text,
      pin: pinCtrl.text.trim(),
      role: 'teacher',
    ));
    if (!mounted) return;
    if (appState.isFirstLogin) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const TeacherSetupScreen()));
    } else {
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const AppShell()), (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Teacher Login')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.person_pin_rounded, size: 60, color: primary),
              const SizedBox(height: 20),
              const Text('Teacher Login', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: ink)),
              const SizedBox(height: 6),
              const Text('Use the details your school administrator gave you.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 30),
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'School Code', prefixIcon: Icon(Icons.business)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: userCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.person)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                onSubmitted: (_) => login(),
                decoration: const InputDecoration(labelText: 'PIN', prefixIcon: Icon(Icons.password), counterText: ''),
              ),
              if (error != null) ...[
                const SizedBox(height: 14),
                Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 30),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: login, child: const Text('Login to Workspace'))),
            ],
          ),
        ),
      ),
    );
  }
}
