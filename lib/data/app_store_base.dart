/// Where the app keeps its working copy.
///
/// The interface is deliberately small so the file store can be replaced by the
/// drift database (normalised tables, sync outbox) without touching AppState.
library;

abstract class AppStore {
  /// Null when nothing has been saved yet, or the saved file is unreadable.
  Future<Map<String, dynamic>?> read();

  Future<void> write(Map<String, dynamic> data);

  /// Creates a store for a specific named file (e.g., per-teacher data).
  /// Default implementation returns a store with the same directory but different filename.
  AppStore named(String name);
}

/// In-memory store for tests, for a first run with no disk, and for platforms
/// that have no file system (web preview).
class MemoryAppStore implements AppStore {
  MemoryAppStore([this.data]);
  Map<String, dynamic>? data;
  int writes = 0;

  @override
  Future<Map<String, dynamic>?> read() async => data;

  @override
  Future<void> write(Map<String, dynamic> value) async {
    data = value;
    writes++;
  }

  @override
  AppStore named(String name) => MemoryAppStore();
}
