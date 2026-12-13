import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/sync_service.dart';
import '../../providers/app_state.dart';
import '../shell/app_shell.dart';

class SchoolLoginScreen extends StatefulWidget {
  const SchoolLoginScreen({super.key});
  @override
  State<SchoolLoginScreen> createState() => _SchoolLoginScreenState();
}

class _SchoolLoginScreenState extends State<SchoolLoginScreen> {
  final codeCtrl = TextEditingController();
  final userCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  String? error;

  @override
  void dispose() {
    codeCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  Future<void> login() async {
    final result = await appState.loginAdmin(
      schoolCode: codeCtrl.text,
      username: userCtrl.text,
      password: passCtrl.text,
    );
    if (!mounted) return;
    if (!result.ok) {
      setState(() => error = result.error);
      return;
    }
    // Best effort: get a server token so "Sync now" works without a second
    // sign-in. Offline, the app carries on with the local account.
    unawaited(syncService.signIn(
      schoolCode: codeCtrl.text,
      username: userCtrl.text,
      pin: passCtrl.text,
      role: 'admin',
    ));
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const AppShell()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('School Login')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.shield_rounded, size: 60, color: ink),
              const SizedBox(height: 20),
              const Text('Administrator Login', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: ink)),
              const SizedBox(height: 6),
              const Text('Use the school code and login details from your vendor.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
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
                controller: passCtrl,
                obscureText: true,
                onSubmitted: (_) => login(),
                decoration: const InputDecoration(labelText: 'Password', prefixIcon: Icon(Icons.lock)),
              ),
              if (error != null) ...[
                const SizedBox(height: 14),
                Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 30),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: login, child: const Text('Login to Dashboard'))),
            ],
          ),
        ),
      ),
    );
  }
}
