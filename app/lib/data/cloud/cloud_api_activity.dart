import '../../core/json.dart';
import 'cloud_api.dart';

/// Processing jobs of the project's process servers, as the web reads them
/// (`lib/api/endpoints.ts`, `lib/ops/format.ts`): all nine job types, the processing window,
/// priorities and the server's result text.
extension CloudActivityApi on CloudApi {
  /// Waiting and running jobs, or [finished] ones, created between [from] and [to]. Up to 1000.
  Future<List<ProcessJob>> processJobs({bool finished = false, DateTime? from, DateTime? to}) async {
    final out = <ProcessJob>[];
    for (var page = 0; page < 5; page++) {
      final data = asJsonMap(
        await client.post(
          'ProcessServerJob/getTaskList',
          body: {
            'pageSize': 200,
            'pageIndex': page,
            'completed': finished,
            if (from != null) 'minCreateTime': from.toUtc().toIso8601String(),
            if (to != null) 'maxCreateTime': to.toUtc().toIso8601String(),
          },
        ),
      );
      final items = asJsonList(data['items']);
      out.addAll(items.map((j) => ProcessJob.fromJson(asJsonMap(j))));
      if (items.length < 200 || out.length >= ((data['totalItem'] as num?)?.toInt() ?? 0)) break;
    }
    return out;
  }

  /// Limits jobs to a daily window (seconds from midnight); null for both clears it.
  Future<void> setJobSchedule(List<int> ids, {int? start, int? end}) => client.post(
    'ProcessServerJob/changeSchedule',
    body: {
      'id_archiveJob_list': ids,
      'schedule': {'schedule_start': timeOfDay(start), 'schedule_end': timeOfDay(end)},
    },
  );
}

/// A process-server job type, as the backend's `JobTypes` enum (names spelled as it does).
class JobType {
  const JobType(this.value, this.name, this.label, this.description);
  final int value;
  final String name;

  /// In English; translated where shown.
  final String label;
  final String description;
}

const jobTypes = [
  JobType(1, 'Thumbnail_Generation', 'Thumbnail', 'Poster frame and storyboard images'),
  JobType(2, 'Proxy_Genaration', 'Proxy', 'Low-resolution browse copy for preview'),
  JobType(3, 'Transcoding', 'Transcode', 'Convert to another format with a preset'),
  JobType(4, 'Quality_Check', 'Quality check', 'Automated audio and video QC'),
  JobType(5, 'Vector_Generation', 'Visual search index', 'Picture embeddings for visual search'),
  JobType(6, 'Speech_To_Text_Generation', 'Speech to text', 'Transcript and subtitles from the audio'),
  JobType(7, 'Fingerprint_Generation', 'Fingerprint', 'Audio/video fingerprint for match search'),
  JobType(8, 'Face_Vector_Generation', 'Face recognition', 'Find the faces in the media so people can be named and searched'),
  JobType(9, 'Ocr_Generation', 'Text in picture (OCR)', 'Read the text shown in the picture so it can be searched'),
];

/// "Proxy_Genaration", "Proxy_Generation", "proxy generation" and 2 are all the same type.
String _typeKey(Object? v) => '${v ?? ''}'.toLowerCase().replaceAll('genaration', 'generation').replaceAll(
  RegExp(r'[\s_-]+'),
  '',
);

JobType? jobType(Object? value) {
  final n = value is num ? value.toInt() : (RegExp(r'^\d+$').hasMatch('${value ?? ''}') ? int.parse('$value') : null);
  if (n != null) return jobTypes.where((j) => j.value == n).firstOrNull;
  final key = _typeKey(value);
  return jobTypes.where((j) => _typeKey(j.name) == key).firstOrNull;
}

/// The job priorities (English labels, translated where shown).
const jobPriorities = [(1, 'High'), (2, 'Normal'), (3, 'Low'), (4, 'Manual')];

/// "Proxy_Genaration" → "Proxy Generation".
String formatJobToken(String? value) => (value == null || value.isEmpty ? 'Unknown' : value)
    .replaceAll('Genaration', 'Generation')
    .split('_')
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(' ');

/// Seconds from midnight of a .NET TimeSpan (ticks, totalSeconds or "22:00:00"), or null.
int? timeSpanSeconds(Object? value) {
  if (value == null) return null;
  if (value is String) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(value);
    return m == null ? null : int.parse(m[1]!) * 3600 + int.parse(m[2]!) * 60 + int.parse(m[3] ?? '0');
  }
  if (value is Map) {
    final total = value['totalSeconds'];
    if (total is num) return total.round();
    final ticks = value['ticks'];
    if (ticks is num) return (ticks / 10000000).round();
  }
  return null;
}

/// A time of day as the .NET TimeSpan string the server binds ("22:00:00"); null for none.
String? timeOfDay(int? seconds) {
  if (seconds == null) return null;
  final s = seconds % 86400;
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${pad(s ~/ 3600)}:${pad((s % 3600) ~/ 60)}:${pad(s % 60)}';
}

/// "HH:MM" of seconds from midnight.
String toClock(int seconds) =>
    '${(seconds ~/ 3600).toString().padLeft(2, '0')}:${((seconds % 3600) ~/ 60).toString().padLeft(2, '0')}';

/// Seconds from midnight of "HH:MM", or null.
int? fromClock(String value) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
  return m == null ? null : int.parse(m[1]!) * 3600 + int.parse(m[2]!) * 60;
}

/// "22:00–06:00", or '' without a window.
String formatWindow(({int start, int end})? w) => w == null ? '' : '${toClock(w.start)}–${toClock(w.end)}';

enum JobState { active, pending, completed, failed }

enum JobOutcome { succeeded, failed, canceled }

/// A job's result as the server writes it: an outcome between markers, then any detail —
/// "L*SuccessedL*", "L*FailedL* The media could not be decoded." Plain text passes through.
/// [label] is English (the outcome's own label is translated where shown).
({JobOutcome? outcome, String label, String detail}) jobResult(String? raw) {
  final text = (raw ?? '').trim();
  final m =
      RegExp(r'^L[*\d]?\s*([A-Za-z_ ]+?)\s*L[*\d]?\s*[:\-–]?\s*([\s\S]*)$').firstMatch(text) ??
      RegExp(
        r'^(success(?:ed|ful)?|succeeded|completed?|finished|fail(?:ed|ure)?|error|cancell?ed)\b\s*[:\-–.]?\s*([\s\S]*)$',
        caseSensitive: false,
      ).firstMatch(text);
  final word = (m != null ? m[1]! : text).trim();
  final detail = (m != null ? m[2]! : '')
      .replaceAllMapped(RegExp(r'L[*\d]([^*]+?)L[*\d]'), (x) => x[1]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final w = word.toLowerCase();
  final outcome = RegExp(r'^(success(ed|ful)?|succeeded|completed?|finished|done|ok)$').hasMatch(w)
      ? JobOutcome.succeeded
      : RegExp(r'^(fail(ed|ure)?|error)$').hasMatch(w)
      ? JobOutcome.failed
      : RegExp(r'^cancel(l?ed)?$').hasMatch(w)
      ? JobOutcome.canceled
      : null;
  if (outcome != null) {
    return (
      outcome: outcome,
      label: switch (outcome) {
        JobOutcome.succeeded => 'Succeeded',
        JobOutcome.failed => 'Failed',
        JobOutcome.canceled => 'Canceled',
      },
      detail: detail,
    );
  }
  if (m != null) return (outcome: null, label: formatJobToken(word.replaceAll(RegExp(r'\s+'), '_')), detail: detail);
  return (
    outcome: null,
    label: text.replaceAllMapped(RegExp(r'L[*\d]([^*]+?)L[*\d]'), (x) => x[1]!),
    detail: '',
  );
}

/// The result as one line of plain text ("Failed: The media could not be decoded.").
String jobResultText(String? raw) {
  final r = jobResult(raw);
  return [r.label, r.detail].where((s) => s.isNotEmpty).join(': ');
}

/// The API reports "no date" as year 1 or the Unix epoch.
DateTime? _real(DateTime? t) => t != null && t.millisecondsSinceEpoch > 86400000 ? t : null;

/// One job of the project's process servers.
class ProcessJob {
  const ProcessJob({
    required this.id,
    required this.file,
    required this.typeToken,
    required this.progress,
    required this.result,
    required this.active,
    this.created,
    this.finished,
    this.started,
    this.priority,
    this.server = '',
    this.window,
  });

  factory ProcessJob.fromJson(JsonMap j) {
    final start = timeSpanSeconds(j['schedule_start']);
    final end = timeSpanSeconds(j['schedule_end']);
    final type = j['job_type'];
    return ProcessJob(
      id: (j['id_archive_job'] as num?)?.toInt() ?? 0,
      file: '${j['filename'] ?? ''}',
      typeToken:
          jobType(type)?.name ??
          (type is num || RegExp(r'^\d+$').hasMatch('${type ?? ''}') ? 'Job_$type' : '${type ?? ''}'),
      progress: ((j['progress'] as num?) ?? 0).toDouble(),
      result: '${j['result'] ?? ''}',
      active: j['active'] != false,
      created: DateTime.tryParse('${j['createTime'] ?? ''}'),
      finished: DateTime.tryParse('${j['complateTime'] ?? ''}'),
      started: DateTime.tryParse('${j['startTime'] ?? ''}'),
      priority: (j['priority'] as num?)?.toInt(),
      server: '${j['archive_server'] ?? ''}',
      // 00:00–00:00 means "whenever a server is free".
      window: start != null && end != null && (start != 0 || end != 0) ? (start: start, end: end) : null,
    );
  }

  final int id;
  final String file;

  /// The type's name as the server spells it ("Job_10" for an unknown number).
  final String typeToken;

  /// 0–100.
  final double progress;
  final String result;
  final bool active;
  final DateTime? created;
  final DateTime? finished;
  final DateTime? started;
  final int? priority;
  final String server;
  final ({int start, int end})? window;

  JobType? get type => jobType(typeToken);

  /// Where it stands (the web's `jobState`).
  JobState get state {
    final r = result.toLowerCase();
    if (r.contains('fail') || r.contains('cancel') || r.contains('error')) return JobState.failed;
    if (r.contains('success') || r.contains('finish') || r.contains('complete')) return JobState.completed;
    if (active && _real(finished) == null) return progress > 0 ? JobState.active : JobState.pending;
    if (_real(finished) != null) return JobState.completed;
    return JobState.pending;
  }

  /// Inactive without having finished.
  bool get paused => !active && _real(finished) == null && result.isEmpty;

  /// 0–100, rounded (100 once done).
  int get percent => state == JobState.completed ? 100 : progress.clamp(0, 100).round();

  /// hh:mm:ss from start to completion (or [now] while running).
  String elapsed(DateTime now) {
    final start = _real(started);
    if (start == null) return '—';
    final s = ((_real(finished) ?? now).difference(start).inSeconds).clamp(0, 1 << 31);
    return [s ~/ 3600, (s % 3600) ~/ 60, s % 60].map((n) => n.toString().padLeft(2, '0')).join(':');
  }
}
