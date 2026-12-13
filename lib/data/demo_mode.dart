import 'package:flutter/services.dart';

import 'app_store.dart';

/// The offline training demo, kept completely apart from the real school.
///
/// How the separation works:
/// * Whether this launch is "demo" or "real" is remembered in its own tiny file
///   (mode.json), and is read once, before anything else loads.
/// * The demo has its own saved copy (demo_state_N.json), and every private
///   file it makes (a teacher's drafts, the resume note) gets a "demoN_" prefix,
///   so it can never read or overwrite the real school's files.
/// * In demo mode the sync settings are never loaded, so the phone holds no
///   server login and cannot reach the server. Signing in to the server is
///   also refused while the demo is on.
/// * Switching between demo and real closes the app once, so each mode starts
///   with a clean memory: nothing from one can leak into the other.
class DemoMode {
  DemoMode._();

  static bool active = false;
  static int generation = 0;

  static AppStore get _modeStore => createDefaultStore(fileName: 'mode.json');

  /// The demo's own saved copy. A new generation (after "reset") is a fresh,
  /// empty copy.
  static AppStore store() => createDefaultStore(fileName: 'demo_state_$generation.json');

  /// Name of a private file, kept apart from the real school's when in demo.
  static String scoped(String fileName) => active ? 'demo${generation}_$fileName' : fileName;

  static Future<void> load() async {
    try {
      final data = await _modeStore.read();
      active = data != null && data['demo'] == true;
      final gen = data?['gen'];
      generation = gen is num ? gen.toInt() : 0;
    } catch (_) {
      active = false; // when in doubt, stay on the real school
      generation = 0;
    }
  }

  static Future<void> _save() =>
      _modeStore.write(<String, dynamic>{'demo': active, 'gen': generation});

  static Future<void> enter() async {
    active = true;
    await _save();
  }

  /// [resetData] starts the next demo from a brand-new, empty copy.
  static Future<void> exit({bool resetData = false}) async {
    active = false;
    if (resetData) generation++;
    await _save();
  }

  /// Closes the app (Android). On other systems the person closes it by hand.
  static void closeApp() => SystemNavigator.pop();
}
