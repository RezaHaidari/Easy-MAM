import '../entities/activity.dart';

/// Finished processes kept between sessions (newest first).
abstract interface class ActivityRepository {
  Future<List<ActivityRecord>> load();
  Future<void> save(List<ActivityRecord> records);

  /// Folder holding the log files (for "Open log folder").
  String get location;
}
