import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../core/app_paths.dart';
import '../../data/db/item_store.dart';
import '../../domain/entities/video_item.dart';
import 'media_scan.dart';

/// What a folder sync is asked to do (sent to a background isolate).
class FolderSyncJob {
  const FolderSyncJob({
    required this.dbFile,
    required this.root,
    required this.documents,
    required this.sourceId,
    required this.folder,
    required this.rules,
    required this.excluded,
  });

  final String dbFile;
  final String root;
  final String? documents;
  final String sourceId;
  final String folder;
  final ScanRules rules;

  /// Paths the user took out of the library.
  final Set<String> excluded;
}

class FolderSyncResult {
  const FolderSyncResult({this.added = 0, this.removed = const [], this.changed = const [], this.found = 0});

  final int added;

  /// Items whose files are gone (their thumbnails and analysis are cleaned up).
  final List<VideoItem> removed;

  /// Items whose files changed (analysed again).
  final List<String> changed;
  final int found;
}

String newItemId(String path, int time, int i) => sha1.convert('$path|$time|$i'.codeUnits).toString().substring(0, 12);

/// Brings a watched folder's items in step with the folder: walks it (see [scanFolder]),
/// then compares in SQL (a temporary table of what is there against the library), so a
/// million files take seconds and little memory. Runs in its own isolate, on its own
/// connection to the library database.
FolderSyncResult syncFolder(FolderSyncJob job) {
  final files = scanFolder(job.folder, job.rules);
  final paths = AppPaths(Directory(job.root), documents: job.documents == null ? null : Directory(job.documents!));
  final store = ItemStore.open(job.dbFile, paths);
  try {
    final db = store.db;
    db.execute('CREATE TEMP TABLE IF NOT EXISTS scan(path TEXT PRIMARY KEY, size INTEGER, modified INTEGER)');
    db.execute('DELETE FROM scan');
    db.transaction(() {
      final insert = db.prepare('INSERT OR IGNORE INTO scan(path, size, modified) VALUES (?, ?, ?)');
      for (final f in files) {
        insert.run([paths.toStored(f.path), f.size, f.modified]);
      }
    });

    // New files.
    final now = DateTime.now();
    final fresh = <VideoItem>[];
    var added = 0;
    for (final r
        in db
            .prepare(
              'SELECT s.path, s.size, s.modified FROM scan s LEFT JOIN items i ON i.path = s.path WHERE i.id IS NULL',
            )
            .rows()) {
      final path = paths.resolve(r[0]! as String);
      if (job.excluded.contains(path)) continue;
      fresh.add(
        VideoItem(
          id: newItemId(path, now.microsecondsSinceEpoch, added++),
          path: path,
          name: p.basename(path),
          // Newest files first in the queue and the library.
          addedAt: DateTime.fromMillisecondsSinceEpoch(r[2]! as int),
          kind: isImagePath(path) ? MediaKind.image : MediaKind.video,
          pendingAnalysis: true,
          sourceId: job.sourceId,
          size: r[1]! as int,
          modified: DateTime.fromMillisecondsSinceEpoch(r[2]! as int),
        ),
      );
      if (fresh.length >= 5000) {
        store.putAll(fresh);
        fresh.clear();
      }
    }
    store.putAll(fresh);

    // Files added one by one before that this folder now covers.
    final adopt = store.idsWhere('source IS NULL AND path IN (SELECT path FROM scan)');
    store.putAll([
      for (final id in adopt)
        if (store.get(id) case final v?) v.copyWith(sourceId: () => job.sourceId),
    ]);

    // Gone.
    final removed = store.delete(store.idsWhere('source = ? AND path NOT IN (SELECT path FROM scan)', [job.sourceId]));

    // Changed (edited, replaced): analysed again.
    final changed = [
      for (final r
          in db
              .prepare(
                'SELECT i.id FROM items i JOIN scan s ON s.path = i.path WHERE i.source = ? AND '
                '(s.size != i.size OR i.modified IS NULL OR ABS(s.modified - i.modified) > 2000)',
              )
              .rows([job.sourceId]))
        r[0]! as String,
    ];
    store.putAll([
      for (final id in changed)
        if (store.get(id) case final v?)
          v.copyWith(
            analyzedDepth: () => null,
            indexedWith: () => null,
            pendingAnalysis: true,
            size: File(v.path).existsSync() ? File(v.path).lengthSync() : v.size,
            modified: File(v.path).existsSync() ? File(v.path).lastModifiedSync() : v.modified,
          ),
    ]);
    db.execute('DELETE FROM scan');
    return FolderSyncResult(added: added, removed: removed, changed: changed, found: files.length);
  } finally {
    store.close();
  }
}
