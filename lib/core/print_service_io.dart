import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'print_service_base.dart';

const MethodChannel _channel = MethodChannel('teachers_aid/print');

String _safeName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'), '_').trim();
  return cleaned.isEmpty ? 'document' : cleaned;
}

Future<PrintedFile> printOrSavePdf(Uint8List bytes, String fileName) async {
  final name = _safeName(fileName);

  if (Platform.isAndroid) {
    try {
      final opened = await _channel.invokeMethod<bool>('printPdf', {
        'bytes': bytes,
        'name': name,
      });
      if (opened == true) return const PrintedFile(dialogOpened: true);
    } catch (_) {
      // Fall through: saving the file still gives the user the document.
    }
  }

  final directory = await getApplicationDocumentsDirectory();
  final file = File('${directory.path}${Platform.pathSeparator}$name.pdf');
  await file.writeAsBytes(bytes, flush: true);
  return PrintedFile(path: file.path, message: 'Saved: ${file.path}');
}
