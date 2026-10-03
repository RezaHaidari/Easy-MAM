import 'dart:isolate';

import '../../core/app_paths.dart';
import '../../core/json.dart';
import '../../core/json_store.dart';
import '../../domain/entities/activity.dart';
import '../../domain/repositories/activity_repository.dart';

/// The activity history (logs/activity.json). It is large (every finished process with its
/// log lines), so it is read, encoded and written on another isolate: saving it after each
/// process would otherwise hold up the UI while files are being analysed.
class FileActivityRepository implements ActivityRepository {
  FileActivityRepository(this.paths);
  final AppPaths paths;

  @override
  Future<List<ActivityRecord>> load() async {
    final file = paths.activityFile;
    try {
      return await Isolate.run(() async {
        final doc = asJsonMap(await JsonStore(file).read());
        return asJsonList(doc['records']).map((r) => ActivityRecord.fromJson(asJsonMap(r))).toList();
      });
    } catch (_) {
      return []; // a history that cannot be read is not worth failing the app for
    }
  }

  @override
  Future<void> save(List<ActivityRecord> records) {
    final file = paths.activityFile;
    return Isolate.run(
      () => JsonStore(file).write({
        'version': 1,
        'records': [for (final r in records) r.toJson()],
      }),
    );
  }

  @override
  String get location => paths.logsDir.path;
}
