import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../domain/entities/library_source.dart';
import '../library/library_controller.dart';
import '../library/sources_controller.dart';
import 'cloud_account.dart';
import 'cloud_uploads.dart';

/// Keeps watched folders that upload automatically in step with the cloud: a few seconds
/// after the library changes (files added, a folder synced, the app started, signed in),
/// their files without a cloud copy are queued, each into the default upload folder › the
/// watched folder's name › the folders below it. Watched while the app runs.
final cloudAutoUploadProvider = Provider<void>((ref) {
  Timer? timer;

  void run() {
    if (!ref.read(cloudAccountProvider).signedIn) return;
    final sources = ref
        .read(sourcesProvider)
        .sources
        .where((s) => s.autoUpload && s.kind == SourceKind.folder && s.path != null);
    if (sources.isEmpty) return;
    final store = ref.read(libraryProvider).store;
    final uploads = ref.read(cloudUploadsProvider.notifier);
    for (final source in sources) {
      final ids = store.idsWhere('source = ? AND id NOT IN (SELECT item_id FROM cloud_links)', [source.id], 500);
      uploads.uploadToFolders([
        for (final id in ids)
          if (store.get(id) case final v?) (v, folderPathFor(source, v.path)),
      ]);
    }
  }

  void schedule() {
    timer?.cancel();
    timer = Timer(const Duration(seconds: 3), run);
  }

  ref.listen(libraryProvider.select((s) => s.layout), (_, _) => schedule());
  ref.listen(sourcesProvider.select((s) => s.sources), (_, _) => schedule(), fireImmediately: true);
  ref.listen(cloudAccountProvider.select((s) => s.signedIn), (_, on) {
    if (on) schedule();
  });
  ref.onDispose(() => timer?.cancel());
});

/// Where a watched folder's file goes in the cloud: the folder's name, then the folders
/// between it and the file.
List<String> folderPathFor(LibrarySource source, String file) {
  final relative = p.relative(p.dirname(file), from: source.path!);
  return [
    source.name.isEmpty ? p.basename(source.path!) : source.name,
    if (relative != '.' && !relative.startsWith('..')) ...p.split(relative),
  ];
}
