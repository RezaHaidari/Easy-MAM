import '../../domain/entities/activity.dart';

/// Plain steps of a file's history, in the order they usually happen. The engine's
/// stages (and the models behind them) are folded into these.
enum HistoryStage { open, preview, frames, topics, speech, scenes, image, outlines }

/// The plain step an engine stage belongs to; null for stages that are not about a
/// file (searching, model checks and downloads).
HistoryStage? historyStage(String stage) => switch (stage) {
  'starting' || 'preparing' || 'decoding' => HistoryStage.open,
  'proxy' => HistoryStage.preview,
  'indexing' || 'embedding' || 'saving' => HistoryStage.frames,
  'tags' => HistoryStage.topics,
  'loading_transcriber' || 'audio' || 'speech' => HistoryStage.speech,
  'scenes' => HistoryStage.scenes,
  'describing' => HistoryStage.image,
  'loading_segmenter' || 'masking' => HistoryStage.outlines,
  _ => null,
};

/// One plain step: consecutive engine stages of the same kind merged.
class HistoryStep {
  HistoryStep({required this.stage, required this.start, required this.end, required this.status, this.detail});

  final HistoryStage stage;
  final DateTime start;
  DateTime? end;
  StepStatus status;
  String? detail;
  double fraction = 0;

  Duration elapsed(DateTime now) => (end ?? now).difference(start);
}

/// Everything the app did to one file, oldest first.
class FileHistory {
  FileHistory({required this.path, required this.name, required this.records});

  final String path;
  final String name;

  /// Indexing, analysis and image processes about this file, oldest first.
  final List<ActivityRecord> records;

  ActivityRecord get latest => records.last;
  DateTime get startedAt => records.first.startedAt;
  bool get isRunning => records.any((r) => r.isRunning);

  /// The status of the most recent run (a run is the processes started together).
  ActivityStatus get status => isRunning ? ActivityStatus.running : latest.status;

  /// The plain steps of the latest run: processes that started within a minute of the
  /// previous one ending belong to it (indexing, then analysis).
  List<HistoryStep> steps() {
    final run = <ActivityRecord>[records.last];
    for (var i = records.length - 2; i >= 0; i--) {
      final next = run.first;
      final end = records[i].endedAt ?? records[i].startedAt;
      if (next.startedAt.difference(end) > const Duration(minutes: 1)) break;
      run.insert(0, records[i]);
    }
    final out = <HistoryStep>[];
    for (final r in run) {
      for (final s in r.steps) {
        // A model loading in front of a step counts toward that step.
        final stage = s.stage == 'loading_describer' || s.stage == 'loading_verifier'
            ? (r.kind == ActivityKind.image ? HistoryStage.image : HistoryStage.scenes)
            : historyStage(s.stage);
        if (stage == null) continue;
        final last = out.lastOrNull;
        if (last != null && last.stage == stage) {
          last
            ..end = s.endedAt
            ..status = s.status
            ..detail = s.detail ?? last.detail
            ..fraction = s.fraction;
        } else {
          out.add(
            HistoryStep(stage: stage, start: s.startedAt, end: s.endedAt, status: s.status, detail: s.detail)
              ..fraction = s.fraction,
          );
        }
      }
    }
    return out;
  }

  /// Wall time of the latest run.
  Duration elapsed(DateTime now) {
    final s = steps();
    if (s.isEmpty) return latest.elapsed(now);
    return (latest.endedAt ?? now).difference(s.first.start);
  }
}

const _fileKinds = {ActivityKind.indexing, ActivityKind.analyze, ActivityKind.image};

/// One history per file, the most recently active first.
List<FileHistory> fileHistories(List<ActivityRecord> records) {
  final byPath = <String, List<ActivityRecord>>{};
  for (final r in records) {
    final path = r.subjectPath;
    if (path == null || !_fileKinds.contains(r.kind)) continue;
    byPath.putIfAbsent(path, () => []).add(r);
  }
  final out = [
    for (final e in byPath.entries)
      FileHistory(
        path: e.key,
        name: e.value.first.subject,
        records: e.value..sort((a, b) => a.startedAt.compareTo(b.startedAt)),
      ),
  ];
  DateTime lastActive(FileHistory h) => h.latest.endedAt ?? DateTime.now();
  out.sort((a, b) {
    if (a.isRunning != b.isRunning) return a.isRunning ? -1 : 1;
    return lastActive(b).compareTo(lastActive(a));
  });
  return out;
}
