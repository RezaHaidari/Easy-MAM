import 'dart:convert';
import 'dart:io';

/// Reads and writes JSON documents atomically (write to a temp file, then rename),
/// so a crash never leaves a half-written settings or library file behind.
class JsonStore {
  const JsonStore(this.file);

  final File file;

  Future<Object?> read() async {
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString());
    } on FormatException {
      // Keep the broken file for inspection and start fresh.
      await file.rename('${file.path}.corrupt');
      return null;
    }
  }

  Future<void> write(Object? value) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(value), flush: true);
    await tmp.rename(file.path);
  }
}
