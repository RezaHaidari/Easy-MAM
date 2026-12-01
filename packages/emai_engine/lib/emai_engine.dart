/// Dart API for the Easy MAM AI core.
///
/// ```dart
/// final engine = EmaiEngine.create(EngineConfig(cacheDir: '/tmp/cache', models: ModelSelection(frameEncoder: modelDir)));
/// final job = engine.index(IndexRequest(video: '/videos/trip.mp4'));
/// job.events.listen(print);
/// final result = await job.result;
/// ```
library;

export 'src/assist.dart';
export 'src/config.dart';
export 'src/engine.dart' show EmaiEngine, EmaiJob, LogRecord;
export 'src/errors.dart';
export 'src/events.dart';
export 'src/library_loader.dart' show EmaiLibrary;
export 'src/models.dart';
