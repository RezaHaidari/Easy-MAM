import '../../core/json.dart';

/// What a recorded process was doing.
enum ActivityKind {
  indexing('index'),
  analyze('analyze'),
  search('search'),
  query('query'),
  validate('validate'),
  download('download'),
  image('image');

  const ActivityKind(this.id);
  final String id;

  static ActivityKind parse(String? id) => values.where((k) => k.id == id).firstOrNull ?? ActivityKind.indexing;
}

enum ActivityStatus {
  running,
  succeeded,
  failed,
  cancelled;

  static ActivityStatus parse(String? name) => values.asNameMap()[name] ?? ActivityStatus.failed;
}

/// Severity of a log line: the engine's 0 debug, 1 info, 2 warn, 3 error.
enum LogLevel {
  debug,
  info,
  warn,
  error;

  static LogLevel of(int level) => values[level.clamp(0, 3)];
  static LogLevel parse(String? name) => values.asNameMap()[name] ?? LogLevel.info;
}

/// One line in a process log or the engine log.
class ActivityEntry {
  const ActivityEntry({required this.time, required this.level, required this.message, this.stage});

  factory ActivityEntry.fromJson(JsonMap j) => ActivityEntry(
    time: DateTime.fromMillisecondsSinceEpoch(asIntOr(j['t'], 0)),
    level: LogLevel.parse(j['level'] as String?),
    message: j['message'] as String? ?? '',
    stage: asStringOrNull(j['stage']),
  );

  final DateTime time;
  final LogLevel level;
  final String message;

  /// The step that was running when the line was written.
  final String? stage;

  JsonMap toJson() => {
    't': time.millisecondsSinceEpoch,
    'level': level.name,
    'message': message,
    if (stage != null) 'stage': stage,
  };
}

enum StepStatus { running, done, failed, cancelled }

/// One stage of a process (for example "tags" of script writing).
class ActivityStep {
  ActivityStep({required this.stage, required this.startedAt, this.fraction = 0});

  factory ActivityStep.fromJson(JsonMap j) =>
      ActivityStep(
          stage: j['stage'] as String? ?? '',
          startedAt: DateTime.fromMillisecondsSinceEpoch(asIntOr(j['start'], 0)),
          fraction: asDoubleOr(j['fraction'], 0),
        )
        ..endedAt = j['end'] is num ? DateTime.fromMillisecondsSinceEpoch(asIntOr(j['end'], 0)) : null
        ..status = StepStatus.values.asNameMap()[j['status']] ?? StepStatus.done
        ..detail = asStringOrNull(j['detail']);

  final String stage;
  final DateTime startedAt;
  DateTime? endedAt;
  double fraction;
  StepStatus status = StepStatus.running;

  /// Counters reported with the progress, e.g. "12 / 29".
  String? detail;

  /// When the fraction or detail last changed (to spot a step that stopped moving).
  late DateTime lastChangeAt = startedAt;

  Duration elapsed(DateTime now) => (endedAt ?? now).difference(startedAt);

  JsonMap toJson() => {
    'stage': stage,
    'start': startedAt.millisecondsSinceEpoch,
    if (endedAt != null) 'end': endedAt!.millisecondsSinceEpoch,
    'fraction': fraction,
    'status': status.name,
    if (detail != null) 'detail': detail,
  };
}

/// A process the app ran (indexing, script writing, a search ...), step by
/// step, with every message it produced. Mutated in place while it runs.
class ActivityRecord {
  ActivityRecord({
    required this.id,
    required this.kind,
    required this.subject,
    required this.startedAt,
    this.subjectPath,
    this.context = const {},
  });

  factory ActivityRecord.fromJson(JsonMap j) =>
      ActivityRecord(
          id: j['id'] as String? ?? '',
          kind: ActivityKind.parse(j['kind'] as String?),
          subject: j['subject'] as String? ?? '',
          subjectPath: asStringOrNull(j['subject_path']),
          startedAt: DateTime.fromMillisecondsSinceEpoch(asIntOr(j['start'], 0)),
          context: {for (final e in asJsonMap(j['context']).entries) e.key: '${e.value}'},
        )
        ..endedAt = j['end'] is num ? DateTime.fromMillisecondsSinceEpoch(asIntOr(j['end'], 0)) : null
        // A process still "running" in a saved log was interrupted when the app closed.
        ..status = j['status'] == 'running' ? ActivityStatus.cancelled : ActivityStatus.parse(j['status'] as String?)
        ..errorCode = asStringOrNull(j['error_code'])
        ..errorMessage = asStringOrNull(j['error'])
        ..summary = asStringOrNull(j['summary'])
        ..steps.addAll(asJsonList(j['steps']).map((s) => ActivityStep.fromJson(asJsonMap(s))))
        ..entries.addAll(asJsonList(j['entries']).map((e) => ActivityEntry.fromJson(asJsonMap(e))));

  final String id;
  final ActivityKind kind;

  /// What it worked on: a file name, a search text or a model name.
  final String subject;

  /// Full path of the video or model folder, when there is one.
  final String? subjectPath;
  final DateTime startedAt;

  /// Settings in effect, e.g. {"Frame encoder": "siglip2-base-p16-224", "Depth": "standard"}.
  final Map<String, String> context;

  DateTime? endedAt;
  ActivityStatus status = ActivityStatus.running;
  String? errorCode;
  String? errorMessage;

  /// One-line outcome, e.g. "29 frames, 3 shots".
  String? summary;
  final List<ActivityStep> steps = [];
  final List<ActivityEntry> entries = [];

  bool get isRunning => status == ActivityStatus.running;
  ActivityStep? get currentStep => steps.isEmpty ? null : steps.last;
  Duration elapsed(DateTime now) => (endedAt ?? now).difference(startedAt);
  int get warningCount => entries.where((e) => e.level == LogLevel.warn).length;
  int get errorCount => entries.where((e) => e.level == LogLevel.error).length;

  JsonMap toJson() => {
    'id': id,
    'kind': kind.id,
    'subject': subject,
    if (subjectPath != null) 'subject_path': subjectPath,
    'start': startedAt.millisecondsSinceEpoch,
    if (endedAt != null) 'end': endedAt!.millisecondsSinceEpoch,
    'status': status.name,
    if (context.isNotEmpty) 'context': context,
    if (errorCode != null) 'error_code': errorCode,
    if (errorMessage != null) 'error': errorMessage,
    if (summary != null) 'summary': summary,
    'steps': [for (final s in steps) s.toJson()],
    'entries': [for (final e in entries) e.toJson()],
  };
}
