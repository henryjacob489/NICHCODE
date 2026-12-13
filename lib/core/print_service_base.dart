/// The result of trying to print or save a generated PDF.
class PrintedFile {
  const PrintedFile({this.path, this.message, this.dialogOpened = false});

  /// Where the file was written, when it was saved instead of printed.
  final String? path;

  /// Text to show the user (null when the system dialog already took over).
  final String? message;

  /// True when the Android print dialog opened for this document.
  final bool dialogOpened;
}
