import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/sync_service.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';

/// Connects this device to the school's server: sign in, point the app at the
/// server's address, and push or pull the working copy.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late final TextEditingController _url =
      TextEditingController(text: syncService.baseUrl);
  late final TextEditingController _schoolCode =
      TextEditingController(text: appState.schoolCode);
  final _username = TextEditingController();
  final _pin = TextEditingController();
  bool _asAdmin = true;
  String? _message;
  // The server address is hidden. Tapping the cloud icon 7 times reveals it,
  // but only for the admin (or before anyone has signed in).
  int _taps = 0;
  bool _showServer = false;

  @override
  void dispose() {
    _url.dispose();
    _schoolCode.dispose();
    _username.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _saveUrl() async {
    await syncService.setBaseUrl(_url.text);
    if (!mounted) return;
    setState(() => _message = 'Server address saved.');
  }

  Future<void> _signIn() async {
    final ok = await syncService.signIn(
      schoolCode: _schoolCode.text,
      username: _username.text,
      pin: _pin.text,
      role: _asAdmin ? 'admin' : 'teacher',
    );
    if (!mounted) return;
    setState(() => _message = ok ? 'Signed in to the server.' : syncService.lastError);
    if (ok) _pin.clear();
  }

  Future<void> _sync() async {
    setState(() => _message = 'Syncing...');
    final outcome = await syncService.syncNow();
    if (!mounted) return;
    setState(() {
      _message = switch (outcome) {
        SyncOutcome.success => 'Synced with the server.',
        SyncOutcome.notSignedIn => 'Sign in first.',
        SyncOutcome.busy => 'A sync is already running.',
        SyncOutcome.offline =>
          'Server unreachable. Your data is safe on this device and will sync when it is back.',
        SyncOutcome.conflictResolved =>
          'Another device had newer data. Pulled it, then pushed this device on top.',
        SyncOutcome.licenceExpired =>
          'The licence has expired, so the server refused new data. Reading still works.',
        SyncOutcome.refused => syncService.lastError ?? 'The server refused the sync.',
      };
    });
  }

  String _when(DateTime? at) {
    if (at == null) return 'never';
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inDays < 1) return '${diff.inHours} h ago';
    return '${diff.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sync & Backup')),
      body: ListenableBuilder(
        listenable: syncService,
        builder: (context, _) {
          final signedIn = syncService.signedIn;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        GestureDetector(
                          onTap: () {
                            if (appState.signedIn && appState.role != UserRole.admin) return;
                            _taps++;
                            if (_taps >= 7 && !_showServer) {
                              setState(() => _showServer = true);
                            }
                          },
                          child: Icon(signedIn ? Icons.cloud_done : Icons.cloud_off,
                              color: signedIn ? teal : Colors.orange),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            signedIn
                                ? 'Signed in${syncService.accountName.isEmpty ? '' : ' as ${syncService.accountName}'}'
                                : 'Not signed in to the server',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: ink),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      _row('Server version', '${syncService.version}'),
                      _row('Last sync', _when(syncService.lastSyncedAt)),
                      _row('This device', syncService.deviceId),
                      if (signedIn)
                        _row('Pending changes', syncService.hasPendingChanges ? 'yes' : 'no'),
                      if (syncService.lastError != null) ...[
                        const SizedBox(height: 8),
                        Text(syncService.lastError!,
                            style: const TextStyle(color: Colors.red, fontSize: 12)),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_showServer || syncService.baseUrl.trim().isEmpty) ...[
              const Text('Server address',
                  style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 4),
              const Text(
                'An Android emulator reaches your computer on 10.0.2.2. A phone needs the computer\'s '
                'address on the same Wi-Fi, for example http://192.168.1.20:8000.',
                style: TextStyle(fontSize: 11, color: muted),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'API base URL',
                  hintText: 'http://192.168.1.20:8000',
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(onPressed: _saveUrl, child: const Text('Save address')),
              ),
              const SizedBox(height: 16),
              ],
              if (!signedIn) ...[
                const Text('Sign in to the school account',
                    style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('School admin')),
                    ButtonSegment(value: false, label: Text('Teacher')),
                  ],
                  selected: {_asAdmin},
                  onSelectionChanged: (v) => setState(() => _asAdmin = v.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _schoolCode,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'School code'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _username,
                  decoration: const InputDecoration(labelText: 'Username'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _pin,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password / PIN'),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: syncService.busy ? null : _signIn,
                  icon: const Icon(Icons.login),
                  label: const Text('Sign in'),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: syncService.busy ? null : _sync,
                  icon: syncService.busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.sync),
                  label: Text(syncService.busy ? 'Working...' : 'Sync now'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: syncService.busy ? null : syncService.signOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out of the server'),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: canvas,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(_message!, style: const TextStyle(fontSize: 12, color: ink)),
                ),
              ],
              const SizedBox(height: 24),
              const Text(
                'How this works: this phone keeps the working copy. "Sync now" sends your changes to the '
                'school server, which numbers every save so two phones can never silently overwrite each '
                'other. If another device saved first, this device takes that version and puts its own '
                'changes on top.',
                style: TextStyle(fontSize: 11, color: muted, height: 1.5),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            SizedBox(
              width: 120,
              child: Text(label, style: const TextStyle(fontSize: 12, color: muted)),
            ),
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
}
