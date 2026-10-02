import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'app/engine_config_builder.dart';
import 'app/providers.dart';
import 'data/engine/fake_analysis_engine.dart';
import 'data/engine/native_analysis_engine.dart';
import 'domain/entities/auto_models.dart';
import 'domain/services/analysis_engine.dart';
import 'features/library/sources_controller.dart';
import 'platform/background_work.dart';
import 'platform/platform_services.dart';

/// EMAI_FAKE_ENGINE=true (environment or --dart-define) runs the UI with a
/// simulated engine, so the interface can be developed without models.
bool get _useFakeEngine =>
    const bool.fromEnvironment('EMAI_FAKE_ENGINE') || Platform.environment['EMAI_FAKE_ENGINE'] == 'true';

/// EMAI_DATA_DIR=/path keeps all app data in another folder (portable installs, demos).
String get _dataDir => Platform.environment['EMAI_DATA_DIR'] ?? const String.fromEnvironment('EMAI_DATA_DIR');

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // Posters and thumbnails are decoded at display size; 64 MB holds hundreds of them.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 << 20;

  final platform = NativePlatformServices();
  final root = _dataDir.isNotEmpty ? Directory(_dataDir) : await getApplicationSupportDirectory();
  // Phones and tablets: imports are copied into Documents (shown in the Files app).
  final documents = platform.isMobile ? await getApplicationDocumentsDirectory() : null;
  final boot = await bootstrap(root, documents: documents, mobile: platform.isMobile);
  if (platform.isMobile) {
    // Models, caches and posters can be downloaded or rebuilt: keep them out of iCloud backups.
    for (final d in [boot.paths.modelsDir, boot.paths.cacheDir, boot.paths.postersDir, boot.paths.originalsDir]) {
      await platform.excludeFromBackup(d.path);
    }
  }

  final config = EngineConfigBuilder(
    paths: boot.paths,
    pipelineDefaults: boot.pipelineDefaults,
    catalog: boot.catalog,
    installed: boot.installedModels,
  ).build(boot.settings);
  final AnalysisEngine engine = _useFakeEngine ? FakeAnalysisEngine() : NativeAnalysisEngine.create(config);
  // What the system lets this app use (iOS limits each app well below the installed memory).
  // EMAI_MEMORY_LIMIT_MB (--dart-define) pretends another limit: the simulator has none.
  const limitOverride = int.fromEnvironment('EMAI_MEMORY_LIMIT_MB');
  final memoryLimit = limitOverride > 0
      ? limitOverride << 20
      : platform.isMobile && engine.isAvailable
      ? (await engine.memoryInfo()).physicalBytes
      : null;

  // Which models this device gets (memory class). EMAI_DEVICE_MEMORY_GB (--dart-define)
  // pretends another device, e.g. a 4 GB phone in the simulator.
  const deviceOverride = int.fromEnvironment('EMAI_DEVICE_MEMORY_GB');
  DeviceProfile? profile;
  if (engine.isAvailable && !_useFakeEngine) {
    final info = await engine.memoryInfo();
    final device = deviceOverride > 0
        ? deviceOverride << 30
        : info.deviceBytes > 0
        ? info.deviceBytes
        : info.physicalBytes;
    if (device > 0) profile = DeviceProfile(deviceBytes: device, limitBytes: memoryLimit, mobile: platform.isMobile);
  }

  // The container is made here, not by a widget: when the system wakes the app for a
  // background task there is no screen (and no frames), yet the library must keep up.
  final container = ProviderContainer(
    overrides: [
      deviceProfileProvider.overrideWithValue(profile),
      bootstrapProvider.overrideWithValue(boot),
      engineBackendProvider.overrideWithValue(engine),
      platformServicesProvider.overrideWithValue(platform),
      deviceMemoryLimitProvider.overrideWithValue(memoryLimit != null && memoryLimit > 0 ? memoryLimit : null),
    ],
  );
  container
    ..read(backgroundWorkProvider)
    ..read(sourcesProvider);
  await platform.backgroundReady();

  runApp(
    UncontrolledProviderScope(
      container: container,
      // Video paths on the command line ("Open with Easy MAM AI") are imported at startup.
      child: EasyMamApp(openFiles: args.where((a) => !a.startsWith('-')).toList()),
    ),
  );
}
