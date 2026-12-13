import 'package:flutter/material.dart';
import '../../core/demo_flow.dart';
import '../../core/theme.dart';
import '../../data/sync_service.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import '../shell/app_shell.dart';
import '../parent/parent_login_screen.dart';

/// First run: this device belongs to one school. The vendor issues the school
/// code and the admin login; signing in here fetches the school's identity and
/// whatever data it already has, then the app works offline from that point.
class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  late final TextEditingController _server =
      TextEditingController(text: syncService.baseUrl);
  final _code = TextEditingController();
  final _username = TextEditingController();
  final _pin = TextEditingController();
  bool _asAdmin = true;
  bool _busy = false;
  // The server address is hidden from teachers. Tapping the logo 7 times
  // reveals it (for the person setting the school up).
  int _logoTaps = 0;
  bool _showServer = false;
  String? _error;

  @override
  void dispose() {
    _server.dispose();
    _code.dispose();
    _username.dispose();
    _pin.dispose();
    super.dispose();
  }

  SchoolType _typeFrom(String value) => switch (value) {
        'primary' => SchoolType.primary,
        'both' => SchoolType.both,
        _ => SchoolType.secondary,
      };

  Future<void> _activate() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    await syncService.setBaseUrl(_server.text);
    final signedIn = await syncService.signIn(
      schoolCode: _code.text,
      username: _username.text,
      pin: _pin.text,
      role: _asAdmin ? 'admin' : 'teacher',
    );

    if (!signedIn) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = syncService.lastError ??
            'Could not reach the school server. Check the address and the connection.';
      });
      return;
    }

    final session = syncService.session;
    if (session == null) {
      setState(() {
        _busy = false;
        _error = 'The server did not return the school details.';
      });
      return;
    }

    appState.activate(
      code: session.schoolCode,
      name: session.schoolName,
      type: _typeFrom(session.schoolType),
      expiresAt: session.licenseExpiresAt ?? DateTime.now().add(const Duration(days: 365)),
      adminUsername: _asAdmin ? _username.text : 'admin',
      adminPin: _asAdmin ? _pin.text : '',
    );
    appState.signInAs(
      username: session.username,
      displayName: session.displayName,
      role: session.role == 'admin' ? UserRole.admin : UserRole.teacher,
    );

    // Bring down whatever the school already has on the server.
    await syncService.pullNow();

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const AppShell()),
      (route) => false,
    );
  }

  // The demo is a separate offline practice school (see core/demo_flow.dart).
  void _useDemo() => startDemoFlow(context);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () {
                      _logoTaps++;
                      if (_logoTaps >= 7 && !_showServer) {
                        setState(() => _showServer = true);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: primary, shape: BoxShape.circle),
                      child: const Icon(Icons.school_rounded, size: 42, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Activate this device',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: ink),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Enter the school code that was given to you and activate your school. '
                  'This connects the phone to your school once; afterwards it works offline.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 13, height: 1.5),
                ),
                const SizedBox(height: 24),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('School admin')),
                    ButtonSegment(value: false, label: Text('Teacher')),
                  ],
                  selected: {_asAdmin},
                  onSelectionChanged: (v) => setState(() => _asAdmin = v.first),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'School code',
                    hintText: 'e.g. SEC-0001',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _username,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pin,
                  obscureText: true,
                  onSubmitted: (_) => _busy ? null : _activate(),
                  decoration: const InputDecoration(
                    labelText: 'Password / PIN',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
                const SizedBox(height: 12),
                // Shown only after 7 taps on the logo, or if no address is saved yet.
                if (_showServer || syncService.baseUrl.trim().isEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Server address', style: TextStyle(fontSize: 12, color: muted)),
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
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _busy ? null : _activate,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Activate school'),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _busy ? null : _useDemo,
                  child: const Text('Try the demo school instead'),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ParentLoginScreen()),
                  ),
                  icon: const Icon(Icons.family_restroom, size: 18),
                  label: const Text('Parent login'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
