import '../../core/app_paths.dart';
import '../../core/json.dart';
import '../../core/json_store.dart';
import '../../domain/entities/activity.dart';
import '../../domain/repositories/activity_repository.dart';

class FileActivityRepository implements ActivityRepository {
  FileActivityRepository(this.paths);
  final AppPaths paths;

  @override
  Future<List<ActivityRecord>> load() async {
    try {
      final doc = asJsonMap(await JsonStore(paths.activityFile).read());
      return asJsonList(doc['records']).map((r) => ActivityRecord.fromJson(asJsonMap(r))).toList();
    } catch (_) {
      return []; // a history that cannot be read is not worth failing the app for
    }
  }

  @override
  Future<void> save(List<ActivityRecord> records) => JsonStore(paths.activityFile).write({
    'version': 1,
    'records': [for (final r in records) r.toJson()],
  });

  @override
  String get location => paths.logsDir.path;
}
