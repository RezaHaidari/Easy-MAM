import '../entities/activity.dart';

/// Records what a running process does, for the Activity page.
abstract interface class ActivityRecorder {
  /// Starts a record. [context] lists the settings in effect (models, depth ...).
  ActivityTracker start(
    ActivityKind kind,
    String subject, {
    String? subjectPath,
    Map<String, String> context = const {},
  });
}

/// Live handle on one record. Every method is safe to call after the process ended (it is ignored).
abstract interface class ActivityTracker {
  /// Progress of [stage]; a new stage closes the previous step.
  void progress(String stage, double fraction, {String? detail});

  void log(LogLevel level, String message);

  /// A warning the process reported (merged with an identical log line).
  void warning(String message);

  void succeed({String? summary});
  void fail(String code, String message);
  void cancelled();
}
