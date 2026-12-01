// Builds lib/l10n/app_en.arb from the fragments in lib/l10n/src/ (core.arb first, then the
// others by name), so parallel work never edits the same strings file. Fails on a key that
// two fragments both define. Run before `flutter gen-l10n`:
//
//   dart run tool/merge_arb.dart && flutter gen-l10n
//
// `--check` only reports whether app_en.arb is up to date (for CI).
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final dir = Directory('lib/l10n/src');
  final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.arb')).toList()
    ..sort((a, b) {
      int rank(File f) => f.path.endsWith('/core.arb') ? 0 : 1;
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.path.compareTo(b.path);
    });
  final merged = <String, Object?>{'@@locale': 'en'};
  final owner = <String, String>{};
  var failed = false;
  for (final file in files) {
    final name = file.uri.pathSegments.last;
    final map = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    for (final MapEntry(:key, :value) in map.entries) {
      if (key == '@@locale') continue;
      if (merged.containsKey(key)) {
        stderr.writeln('$key is in both ${owner[key]} and $name');
        failed = true;
        continue;
      }
      merged[key] = value;
      owner[key] = name;
    }
  }
  if (failed) exit(1);
  final out = File('lib/l10n/app_en.arb');
  final text = '${const JsonEncoder.withIndent('  ').convert(merged)}\n';
  if (args.contains('--check')) {
    if (!out.existsSync() || out.readAsStringSync() != text) {
      stderr.writeln('lib/l10n/app_en.arb is out of date: run dart run tool/merge_arb.dart');
      exit(1);
    }
    return;
  }
  out.writeAsStringSync(text);
  stdout.writeln('${merged.length - 1} strings from ${files.length} fragments');
}
