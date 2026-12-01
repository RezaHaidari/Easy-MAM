import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import '../core/app_paths.dart';
import '../core/json.dart';
import '../data/db/item_store.dart';
import '../domain/entities/auto_models.dart';
import '../data/repositories/catalog_model_repository.dart';
import '../data/repositories/file_library_repository.dart';
import '../data/repositories/file_settings_repository.dart';
import 'providers.dart';

/// Bundled resources the native engine reads from disk (prompts, tag vocabulary).
const _resourceAssets = [
  'assets/config/prompts/background.en.json',
  'assets/config/prompts/verify.en.txt',
  'assets/config/prompts/describe.en.txt',
  'assets/config/prompts/describe_image.en.txt',
  'assets/config/prompts/locate_objects.en.txt',
  'assets/config/vocabulary/tags.en.json',
];

/// Loads everything the first frame needs, so the UI never shows empty states
/// while files are being read.
///
/// [documents] (phones and tablets) receives imported media; [mobile] adjusts defaults
/// (no proxies: phones play their own recordings directly and storage is precious).
Future<BootstrapData> bootstrap(Directory root, {Directory? documents, bool mobile = false}) async {
  final paths = AppPaths(root, documents: documents);
  await paths.ensure();

  // The database is brought up to date off the UI thread: a library from before it
  // (library.json) moved in once, new indexes and counts built (seconds for a large library).
  await Isolate.run(() {
    final store = ItemStore.open(paths.libraryDb.path, paths)..importJson(paths.libraryFile);
    store.text.available; // its search index
    store.close();
  });

  // Copy prompt files next to the engine cache; the user may edit them there.
  for (final asset in _resourceAssets) {
    final target = File(p.join(paths.resourcesDir.path, p.relative(asset, from: 'assets/config')));
    if (!await target.exists()) {
      await target.parent.create(recursive: true);
      await target.writeAsString(await rootBundle.loadString(asset));
    }
  }

  var pipelineDefaults = asJsonMap(jsonDecode(await rootBundle.loadString('assets/config/pipeline.defaults.json')));
  if (mobile) pipelineDefaults = withJsonPath(pipelineDefaults, 'indexing.proxy.enabled', false);
  final bundledCatalog = await rootBundle.loadString('assets/config/models.catalog.json');
  final models = CatalogModelRepository(paths: paths, loadBundledCatalog: () async => bundledCatalog);
  // (Fully in the cloud by default, for everyone: on-device AI and processing are turned
  // on in Settings.)
  final installed = await models.installed();
  final sources = await FileLibraryRepository(paths).loadSources();
  var settings = await FileSettingsRepository(paths).load();
  // Android has no on-device engine yet: always fully in the cloud.
  if (Platform.isAndroid) settings = settings.copyWith(localAi: false, localProcessing: false);
  return BootstrapData(
    paths: paths,
    settings: settings,
    pipelineDefaults: pipelineDefaults,
    catalog: await models.catalog(),
    installedModels: installed,
    sources: sources,
    autoTiers: parseAutoTiers(jsonDecode(bundledCatalog)),
  );
}
