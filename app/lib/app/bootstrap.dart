import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import '../core/app_paths.dart';
import '../core/json.dart';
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
  return BootstrapData(
    paths: paths,
    settings: await FileSettingsRepository(paths).load(),
    pipelineDefaults: pipelineDefaults,
    catalog: await models.catalog(),
    installedModels: await models.installed(),
    videos: await FileLibraryRepository(paths).loadVideos(),
    sources: await FileLibraryRepository(paths).loadSources(),
    autoTiers: parseAutoTiers(jsonDecode(bundledCatalog)),
  );
}
