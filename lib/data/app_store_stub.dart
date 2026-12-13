import 'app_store_base.dart';

/// Platforms without dart:io (web) run with an in-memory store for now.
AppStore createDefaultStore({String fileName = 'teachers_aid.json'}) => MemoryAppStore();
