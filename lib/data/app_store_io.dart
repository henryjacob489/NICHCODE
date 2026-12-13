import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'app_store_base.dart';

AppStore createDefaultStore({String fileName = 'teachers_aid.json'}) =>
    FileAppStore(fileName: fileName);

/// One JSON document in the application support directory.
///
/// Writes go to a temporary file and are then renamed, so a crash mid-write
/// leaves the previous good file in place rather than a half-written one.
class FileAppStore implements AppStore {
  FileAppStore({
    Future<Directory> Function()? directory,
    this.fileName = 'teachers_aid.json',
  }) : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;
  final String fileName;

  Future<File> _file() async {
    final dir = await _directory();
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  @override
  Future<Map<String, dynamic>?> read() async {
    final file = await _file();
    if (!await file.exists()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } on FormatException {
      // A corrupt file must not stop the app from opening; it starts fresh and
      // the next save replaces the bad file.
      return null;
    }
  }

  @override
  Future<void> write(Map<String, dynamic> data) async {
    final file = await _file();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(file.path);
  }

  @override
  AppStore named(String name) {
    // Keep same directory, different filename
    return FileAppStore(directory: _directory, fileName: name);
  }
}
