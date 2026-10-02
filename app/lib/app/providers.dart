// Dependency injection: every service the UI uses is a provider here, so tests
// (and alternative platforms) swap implementations with ProviderScope overrides.

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_paths.dart';
import '../core/json.dart';
import '../data/download/background_model_downloader.dart';
import '../data/engine/recording_analysis_engine.dart';
import '../data/player/media_kit_player.dart';
import '../data/repositories/catalog_model_repository.dart';
import '../data/repositories/file_activity_repository.dart';
import '../data/repositories/file_library_repository.dart';
import '../data/repositories/file_settings_repository.dart';
import '../domain/entities/app_settings.dart';
import '../domain/entities/auto_models.dart';
import '../domain/entities/library_source.dart';
import '../domain/entities/model_descriptor.dart';
import '../domain/entities/video_item.dart';
import '../domain/repositories/activity_repository.dart';
import '../domain/repositories/library_repository.dart';
import '../domain/repositories/model_repository.dart';
import '../domain/repositories/settings_repository.dart';
import '../domain/services/analysis_engine.dart';
import '../domain/services/media_player.dart';
import '../features/activity/activity_controller.dart';
import '../features/library/media_files.dart';
import '../features/settings/settings_controller.dart';
import '../platform/platform_services.dart';

/// Values resolved once at startup (see bootstrap.dart) and injected as overrides.
class BootstrapData {
  const BootstrapData({
    required this.paths,
    required this.settings,
    required this.pipelineDefaults,
    required this.catalog,
    required this.installedModels,
    required this.videos,
    this.autoTiers = const [],
    this.sources = const [],
  });

  final AppPaths paths;
  final AppSettings settings;
  final JsonMap pipelineDefaults;
  final List<ModelDescriptor> catalog;
  final Map<String, String> installedModels;
  final List<VideoItem> videos;

  /// The catalog's "auto" table: which models each class of device gets.
  final List<AutoTier> autoTiers;

  /// Watched folders and libraries.
  final List<LibrarySource> sources;
}

final bootstrapProvider = Provider<BootstrapData>((ref) => throw UnimplementedError('override in main()'));

final appPathsProvider = Provider<AppPaths>((ref) => ref.watch(bootstrapProvider).paths);

/// Memory the system lets this app use (phones and tablets, from the engine at startup);
/// null on desktops. Decides which models are offered and recommended.
final deviceMemoryLimitProvider = Provider<int?>((ref) => null);

/// The device the models are chosen for (main() sets it); null turns automatic setup
/// off (tests, and when the engine is unavailable).
final deviceProfileProvider = Provider<DeviceProfile?>((ref) => null);

/// The engine implementation (native or fake); main() and tests override this.
final engineBackendProvider = Provider<AnalysisEngine>((ref) => throw UnimplementedError('override in main()'));

/// The engine the features use: [engineBackendProvider] with every job recorded for the Activity page.
final analysisEngineProvider = Provider<AnalysisEngine>((ref) {
  final activity = ref.read(activityProvider.notifier);
  return RecordingAnalysisEngine(
    ref.watch(engineBackendProvider),
    recorder: activity,
    context: activity.contextFor,
    subjectOf: (path) => switch (ref.read(mediaFilesProvider).itemFor(path)) {
      final item? => (item.name, item.path),
      null => null,
    },
  );
});

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => FileActivityRepository(ref.watch(appPathsProvider)),
);

final libraryRepositoryProvider = Provider<LibraryRepository>(
  (ref) => FileLibraryRepository(ref.watch(appPathsProvider)),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => FileSettingsRepository(ref.watch(appPathsProvider)),
);

final modelRepositoryProvider = Provider<ModelRepository>(
  (ref) => CatalogModelRepository(
    paths: ref.watch(appPathsProvider),
    // Phones and tablets: system background transfers, so large models finish while the app sleeps.
    downloader: ref.watch(platformServicesProvider).isMobile
        ? BackgroundModelDownloader(allowCellular: () => ref.read(settingsProvider).cellularDownloads)
        : null,
    loadBundledCatalog: () => rootBundle.loadString('assets/config/models.catalog.json'),
  ),
);

/// Creates a video player for the workspace (fake in widget tests).
final mediaPlayerFactoryProvider = Provider<MediaPlayer Function()>((ref) => MediaKitPlayer.new);

/// Importing, sharing, storage, device facts and background work of the host platform.
final platformServicesProvider = Provider<PlatformServices>((ref) => NativePlatformServices());
