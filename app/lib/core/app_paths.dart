import 'dart:io';

import 'package:path/path.dart' as p;

/// Every location the app writes to, derived from one root directory
/// (the platform's application-support folder by default).
class AppPaths {
  const AppPaths(this.root);

  final Directory root;

  File get settingsFile => File(p.join(root.path, 'settings.json'));
  File get libraryFile => File(p.join(root.path, 'library.json'));
  Directory get labelsDir => Directory(p.join(root.path, 'labels'));
  Directory get postersDir => Directory(p.join(root.path, 'posters'));
  Directory get cacheDir => Directory(p.join(root.path, 'cache'));
  Directory get modelsDir => Directory(p.join(root.path, 'models'));
  File get userCatalogFile => File(p.join(root.path, 'models', 'catalog.user.json'));
  File get externalModelsFile => File(p.join(root.path, 'models', 'external.json'));
  Directory get resourcesDir => Directory(p.join(root.path, 'resources'));
  Directory get logsDir => Directory(p.join(root.path, 'logs'));
  File get activityFile => File(p.join(root.path, 'logs', 'activity.json'));

  Future<void> ensure() async {
    for (final d in [root, labelsDir, postersDir, cacheDir, modelsDir, resourcesDir]) {
      await d.create(recursive: true);
    }
  }
}
