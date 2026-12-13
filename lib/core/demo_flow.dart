import 'package:flutter/material.dart';

import '../data/demo_mode.dart';
import '../providers/app_state.dart';

/// Starts the offline training demo: explains it, remembers the choice, then
/// closes the app once so the demo opens with a clean memory.
Future<void> startDemoFlow(BuildContext context) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Training demo'),
      content: const Text(
        'The demo is a separate practice school that works completely offline. '
        'It never touches your real school or the server, and your real data stays safe.\n\n'
        'The app will close once. Open it again to start the demo.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start demo')),
      ],
    ),
  );
  if (go != true) return;
  await appState.saveNow(); // the real school is saved before the app closes
  await DemoMode.enter();
  if (!context.mounted) return;
  await _closeWithNote(
    context,
    'Demo is ready',
    'Open the app again to start the demo.',
  );
}

/// Leaves the demo and returns to the real school (the app closes once).
Future<void> exitDemoFlow(BuildContext context) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Exit the demo?'),
      content: const Text(
        'The app will close. Open it again to go back to your school. '
        'The demo never touched your real school data.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Stay in demo')),
        TextButton(onPressed: () => Navigator.pop(ctx, 'reset'), child: const Text('Exit and reset demo')),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'exit'), child: const Text('Exit demo')),
      ],
    ),
  );
  if (choice == null) return;
  await appState.saveNow(); // the demo's own copy
  await DemoMode.exit(resetData: choice == 'reset');
  if (!context.mounted) return;
  await _closeWithNote(
    context,
    'Back to your school',
    'Open the app again to return to your school.',
  );
}

Future<void> _closeWithNote(BuildContext context, String title, String message) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text('$message\n\nIf the app does not close by itself, close it from your recent apps.'),
    ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 1500));
  DemoMode.closeApp();
}
