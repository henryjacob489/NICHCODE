import 'dart:typed_data';

import 'print_service_base.dart';

/// Web preview: no file system and no print channel.
Future<PrintedFile> printOrSavePdf(Uint8List bytes, String fileName) async =>
    const PrintedFile(message: 'Printing is only available in the phone app.');
