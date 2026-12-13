import 'dart:async';

import 'package:flutter/material.dart';
import 'core/demo_flow.dart';
import 'core/theme.dart';
import 'data/app_store.dart';
import 'data/demo_mode.dart';
import 'data/sync_service.dart';
import 'providers/app_state.dart';
import 'screens/auth/activation_screen.dart';
import 'screens/auth/teacher_lock_screen.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/shell/app_shell.dart';

export 'providers/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Is this launch the offline training demo? It is remembered in its own file.
  await DemoMode.load();
  if (DemoMode.active) {
    // The demo has its own saved copy and holds no server login at all, so it
    // can never read, change or send the real school's data.
    await appState.restore(DemoMode.store());
    if (!appState.isActivated) {
      appState.loadDemo(); // first time (or after a reset): fill the practice school
    }
  } else {
    // Load the saved working copy before the first frame, so a restart comes
    // back to the school's real data instead of the demo seeds.
    await appState.restore(createDefaultStore());
    // Sync settings live in their own file: the token must never be part of the
    // payload that is pushed to the server.
    await syncService.restore(createDefaultStore(fileName: 'sync.json'));
  }

  // Keep the server's staff register in step with accounts made on the phone.
  appState.onTeacherCreated = (name, username, pin, trcn) =>
      syncService.registerTeacher(name: name, username: username, pin: pin, trcn: trcn);
  appState.onTeacherPinReset = (username, pin) =>
      syncService.resetTeacherPin(username: username, pin: pin);
  // Parent-facing content goes straight to the portal when this device is
  // signed in; the school's own copies still travel in the sync snapshot.
  appState.onAnnouncementPublished = syncService.publishAnnouncementToPortal;
  appState.onTimetablePublished = syncService.publishTimetableToPortal;

  runApp(const TeachersAidApp());
}

class TeachersAidApp extends StatefulWidget {
  const TeachersAidApp({super.key});

  @override
  State<TeachersAidApp> createState() => _TeachersAidAppState();
}

class _TeachersAidAppState extends State<TeachersAidApp> with WidgetsBindingObserver {
  bool _lockScreenShowing = false;

  // The lock screen is pushed from here, which sits ABOVE the MaterialApp, so
  // this widget's own context has no Navigator. The key reaches the real one.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Listen for lock state changes
    appState.addListener(_onAppStateChanged);
    // A session restored from the last run starts locked: show the lock
    // screen as soon as the first frame is on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (appState.isLocked) {
        _showLockScreen();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appState.removeListener(_onAppStateChanged);
    super.dispose();
  }

  void _onAppStateChanged() {
    // Check if we should show/hide lock screen
    if (appState.isLocked && !_lockScreenShowing) {
      _showLockScreen();
    } else if (!appState.isLocked && _lockScreenShowing) {
      _lockScreenShowing = false;
      // Lock screen will pop itself on successful unlock
    }
  }

  void _showLockScreen() {
    if (_lockScreenShowing || !mounted) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _lockScreenShowing = true;
    navigator
        .push(
      MaterialPageRoute(
        builder: (_) => const TeacherLockScreen(),
        fullscreenDialog: true,
      ),
    )
        .then((_) {
      _lockScreenShowing = false;
    });
  }

  Future<void> _exitDemo() async {
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    await exitDemoFlow(ctx);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Minimised, switched away from, or being closed: lock FIRST, then save,
    // so the saved copy says "locked" and a reopened app comes back locked.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (appState.signedIn) {
        appState.lockApp();
      }
      unawaited(appState.saveNow());
    }
    // On resume, lock if the inactivity timeout ran out while away.
    if (state == AppLifecycleState.resumed) {
      if (appState.signedIn && appState.shouldAutoLock) {
        appState.lockApp();
      }
      // Don't count the unlock itself as activity while still locked.
      if (!appState.isLocked) {
        appState.recordActivity();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // A device that is not activated has no school yet; an activated device
    // with no session goes to the login choice.
    final Widget home;
    if (!appState.isActivated) {
      home = const ActivationScreen();
    } else if (appState.signedIn) {
      home = const AppShell();
    } else {
      home = const WelcomeScreen();
    }

    // Wrap the home widget with a Listener to record user activity
    return Listener(
      onPointerDown: (_) => appState.recordActivity(),
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: 'Teacher\'s Aid',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        // In demo mode a slim bar on every screen says so, with a way out.
        builder: (context, child) {
          final page = child ?? const SizedBox.shrink();
          if (!DemoMode.active) return page;
          return Column(
            children: [
              Material(
                color: const Color(0xFFB45309),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    child: Row(
                      children: [
                        const Icon(Icons.school_outlined, size: 16, color: Colors.white),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'DEMO MODE - offline practice. Your real school is not touched.',
                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton(
                          onPressed: _exitDemo,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Exit demo'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: MediaQuery.removePadding(context: context, removeTop: true, child: page),
              ),
            ],
          );
        },
        home: home,
      ),
    );
  }
}