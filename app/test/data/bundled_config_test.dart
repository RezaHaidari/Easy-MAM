import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// app/assets/config must mirror the repository's config/ (run scripts/sync_assets.sh).
void main() {
  test('bundled config matches the repository config', () {
    final source = Directory(repoPath('config'));
    for (final f in source.listSync(recursive: true).whereType<File>()) {
      final rel = f.path.substring(source.path.length + 1);
      if (rel.split(Platform.pathSeparator).last.startsWith('.')) continue; // .DS_Store and similar
      final bundled = File('${Directory.current.path}/assets/config/$rel');
      expect(bundled.existsSync(), isTrue, reason: '$rel missing; run scripts/sync_assets.sh');
      expect(bundled.readAsStringSync(), f.readAsStringSync(), reason: '$rel differs; run scripts/sync_assets.sh');
    }
  });
}
