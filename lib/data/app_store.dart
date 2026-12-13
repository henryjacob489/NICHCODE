import 'app_store_base.dart';
import 'app_store_stub.dart' if (dart.library.io) 'app_store_io.dart' as platform;

export 'app_store_base.dart';

/// The store this platform should use: a JSON file on mobile and desktop,
/// in-memory on web (no persistence yet).
AppStore createDefaultStore({String fileName = 'teachers_aid.json'}) =>
    platform.createDefaultStore(fileName: fileName);
