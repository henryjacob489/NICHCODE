import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/parent_service.dart';
import '../../data/sync_service.dart';
import 'parent_home_screen.dart';

/// Parent sign-in. Online only: the parent portal is served by the school's
/// server, and this device never holds the school's data.
class ParentLoginScreen extends StatefulWidget {
  const ParentLoginScreen({super.key});
  @override
  State<ParentLoginScreen> createState() => _ParentLoginScreenState();
}

class _ParentLoginScreenState extends State<ParentLoginScreen> {
  late final TextEditingController _server =
      TextEditingController(text: syncService.baseUrl);
  final _code = TextEditingController();
  final _loginId = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  // The server address is hidden. Tapping the icon 7 times reveals it, for
  // support only, or it shows by itself when no address is saved yet.
  int _taps = 0;
  bool _showServer = false;

  @override
  void dispose() {
    _server.dispose();
    _code.dispose();
    _loginId.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() => _busy = true);
    final ok = await parentService.login(
      server: _server.text,
      schoolCode: _code.text,
      loginId: _loginId.text,
      password: _password.text,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const ParentHomeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Parent Login')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  onTap: () {
                    _taps++;
                    if (_taps >= 7 && !_showServer) {
                      setState(() => _showServer = true);
                    }
                  },
                  child: const Icon(Icons.family_restroom_rounded, size: 54, color: teal),
                ),
                const SizedBox(height: 16),
                const Text('Parent login',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: ink)),
                const SizedBox(height: 6),
                const Text(
                  'Use the login ID and password your school gave you.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'School code',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _loginId,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Parent login ID',
                    hintText: 'SEC-0001-P-001',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  onSubmitted: (_) => _busy ? null : _signIn(),
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
                const SizedBox(height: 8),
                if (_showServer || syncService.baseUrl.trim().isEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Server address',
                        style: TextStyle(fontSize: 12, color: muted)),
                    children: [
                      TextField(
                        controller: _server,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'API base URL',
                          hintText: 'http://192.168.1.20:8000',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                if (parentService.error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    parentService.error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _busy ? null : _signIn,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Sign in'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
