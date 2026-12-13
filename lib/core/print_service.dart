import 'dart:typed_data';

import 'print_service_base.dart';
import 'print_service_stub.dart' if (dart.library.io) 'print_service_io.dart' as platform;

export 'print_service_base.dart';

/// Sends a generated PDF to the system print dialog (Android) or saves it to the
/// app's documents folder everywhere else.
///
/// Deliberately implemented without a third-party printing plugin: this machine
/// cannot resolve the Android build dependencies those plugins pull in, and the
/// platform print service needs none.
Future<PrintedFile> printOrSavePdf(Uint8List bytes, String fileName) =>
    platform.printOrSavePdf(bytes, fileName);
