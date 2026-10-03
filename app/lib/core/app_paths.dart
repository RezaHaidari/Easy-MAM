import 'dart:io';

import 'package:path/path.dart' as p;

/// Every location the app writes to, derived from one root directory
/// (the platform's application-support folder by default).
///
/// Paths saved in the app's files go through [toStored] and [resolve]: on iOS the app's
/// container moves on every update, so paths inside it are kept relative.
class AppPaths {
  const AppPaths(this.root, {this.documents});

  final Directory root;

  /// The user-visible documents folder (iOS: shown in the Files app): files that only
  /// arrive as a copy (AirDrop, other apps) are kept in [receivedDir] inside it; earlier
  /// versions copied imports to [importedDir]. Null on desktops.
  final Directory? documents;

  Directory get importedDir => Directory(p.join((documents ?? root).path, 'Imported'));
  Directory get receivedDir => Directory(p.join((documents ?? root).path, 'Received'));

  File get settingsFile => File(p.join(root.path, 'settings.json'));
  File get libraryFile => File(p.join(root.path, 'library.json'));
  File get libraryDb => File(p.join(root.path, 'library.db'));
  File get sourcesFile => File(p.join(root.path, 'sources.json'));

  /// Photos items written out while they are analysed or viewed, and photos converted
  /// for the engine (HEIC, RAW): a cache, trimmed by size.
  Directory get originalsDir => Directory(p.join(root.path, 'originals'));
  Directory get labelsDir => Directory(p.join(root.path, 'labels'));
  Directory get postersDir => Directory(p.join(root.path, 'posters'));
  Directory get cacheDir => Directory(p.join(root.path, 'cache'));
  Directory get modelsDir => Directory(p.join(root.path, 'models'));
  File get userCatalogFile => File(p.join(root.path, 'models', 'catalog.user.json'));
  File get externalModelsFile => File(p.join(root.path, 'models', 'external.json'));
  Directory get resourcesDir => Directory(p.join(root.path, 'resources'));
  Directory get logsDir => Directory(p.join(root.path, 'logs'));
  File get activityFile => File(p.join(root.path, 'logs', 'activity.json'));

  static const _dataPrefix = '{data}';
  static const _documentsPrefix = '{documents}';

  /// An iOS app container (`…/Containers/Data/Application/<UUID>`); it changes on updates.
  static final _container = RegExp(r'^/.*?/Containers/Data/Application/[0-9A-Fa-f-]{36}(?=/)');

  /// The form a path is saved in: relative to [root] or [documents] when inside them.
  String toStored(String path) {
    final docs = documents;
    if (docs != null && p.isWithin(docs.path, path)) return '$_documentsPrefix/${p.relative(path, from: docs.path)}';
    if (p.isWithin(root.path, path)) return '$_dataPrefix/${p.relative(path, from: root.path)}';
    return path;
  }

  /// The path a saved value refers to now. Absolute paths into an older app container
  /// (saved before paths were relative) are moved to the current one.
  String resolve(String stored) {
    if (stored.startsWith('$_dataPrefix/')) return p.join(root.path, stored.substring(_dataPrefix.length + 1));
    if (stored.startsWith('$_documentsPrefix/')) {
      return p.join((documents ?? root).path, stored.substring(_documentsPrefix.length + 1));
    }
    final current = _container.firstMatch(root.path)?.group(0);
    if (current != null && !stored.startsWith(current)) {
      final old = _container.firstMatch(stored)?.group(0);
      if (old != null) return current + stored.substring(old.length);
    }
    return stored;
  }

  Future<void> ensure() async {
    for (final d in [root, labelsDir, postersDir, cacheDir, modelsDir, resourcesDir]) {
      await d.create(recursive: true);
    }
  }
}
