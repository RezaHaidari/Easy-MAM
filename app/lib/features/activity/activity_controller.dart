import 'dart:async';

import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/entities/activity.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../domain/services/activity_recorder.dart';
import '../models/models_controller.dart';
import '../settings/settings_controller.dart';

class ActivityState {
  const ActivityState({this.records = const [], this.engineLog = const [], this.revision = 0});

  /// Running and finished processes, newest first.
  final List<ActivityRecord> records;

  /// Every line the engine logged, oldest first.
  final List<ActivityEntry> engineLog;

  /// Bumped on every change (records are updated in place).
  final int revision;

  ActivityRecord? byId(String id) => records.where((r) => r.id == id).firstOrNull;

  /// The newest process about [path] (a video or model folder).
  ActivityRecord? latestFor(String path, {ActivityKind? kind}) =>
      records.where((r) => r.subjectPath == path && (kind == null || r.kind == kind)).firstOrNull;
}

final activityProvider = NotifierProvider<ActivityController, ActivityState>(ActivityController.new);

/// Keeps the process history for the Activity page and implements [ActivityRecorder].
class ActivityController extends Notifier<ActivityState> implements ActivityRecorder {
  /// Finished processes kept on disk and in memory.
  static const historyLimit = 150;

  /// Lines kept per process (the oldest are dropped past this).
  static const entryLimit = 4000;

  /// Lines kept in the engine log.
  static const engineLogLimit = 5000;

  final _records = <ActivityRecord>[];
  final _engineLog = <ActivityEntry>[];
  var _revision = 0;
  var _nextId = 0;
  Timer? _notify;
  Timer? _save;

  @override
  ActivityState build() {
    final sub = ref.read(engineBackendProvider).logs.listen((r) {
      _engineLog.add(ActivityEntry(time: DateTime.now(), level: LogLevel.of(r.level), message: r.message));
      if (_engineLog.length > engineLogLimit) _engineLog.removeRange(0, _engineLog.length - engineLogLimit);
      _changed();
    });
    ref.onDispose(() {
      unawaited(sub.cancel());
      _notify?.cancel();
      _save?.cancel();
    });
    unawaited(_loadHistory());
    return const ActivityState();
  }

  Future<void> _loadHistory() async {
    final saved = await ref.read(activityRepositoryProvider).load();
    if (!ref.mounted || saved.isEmpty) return;
    final known = _records.map((r) => r.id).toSet();
    _records.addAll(saved.where((r) => !known.contains(r.id)));
    _changed(now: true);
  }

  /// Coalesces updates: progress can arrive hundreds of times per second.
  void _changed({bool now = false}) {
    if (!ref.mounted) return;
    if (now) {
      _notify?.cancel();
      _notify = null;
      _publish();
    } else {
      _notify ??= Timer(const Duration(milliseconds: 150), _publish);
    }
  }

  void _publish() {
    _notify = null;
    if (!ref.mounted) return;
    state = ActivityState(records: List.of(_records), engineLog: List.of(_engineLog), revision: ++_revision);
  }

  void _scheduleSave() {
    _save?.cancel();
    _save = Timer(const Duration(seconds: 1), () {
      if (!ref.mounted) return;
      final finished = _records.where((r) => !r.isRunning).take(historyLimit).toList();
      unawaited(ref.read(activityRepositoryProvider).save(finished).catchError((Object _) {}));
    });
  }

  @override
  ActivityTracker start(
    ActivityKind kind,
    String subject, {
    String? subjectPath,
    Map<String, String> context = const {},
  }) {
    final record = ActivityRecord(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_nextId++}',
      kind: kind,
      subject: subject,
      subjectPath: subjectPath,
      startedAt: DateTime.now(),
      context: context,
    );
    _records.insert(0, record);
    final finished = _records.where((r) => !r.isRunning).length;
    if (finished > historyLimit) {
      final drop = _records.lastWhere((r) => !r.isRunning);
      _records.remove(drop);
    }
    _changed(now: true);
    return _Tracker(this, record);
  }

  /// Settings in effect for a process, shown on its page and in copied reports.
  Map<String, String> contextFor(ActivityKind kind, {AnalysisDepth? depth, String? language, bool? verify}) {
    String? model(ModelRole role) {
      final m = ref.read(activeModelProvider(role));
      return m?.name;
    }

    final settings = ref.read(settingsProvider);
    final device = settings.onnxProvider == 'auto' ? 'Automatic' : settings.onnxProvider.toUpperCase();
    final encoder = model(ModelRole.frameEncoder);
    return {
      if (depth != null) 'Depth': depth.name,
      'Speech language': ?language,
      if (kind != ActivityKind.validate && kind != ActivityKind.download && encoder != null) 'Frame encoder': encoder,
      if (kind == ActivityKind.analyze || kind == ActivityKind.image || (kind == ActivityKind.query && verify == true))
        'Vision-language model': model(ModelRole.verifier) ?? 'none',
      if (kind == ActivityKind.analyze) 'Speech model': model(ModelRole.transcriber) ?? 'none',
      if (kind == ActivityKind.image) 'Mask model': model(ModelRole.segmenter) ?? 'none',
      if (kind == ActivityKind.query) 'Mode': verify == true ? 'Accurate' : 'Fast',
      if (kind != ActivityKind.download) 'Compute device': device,
      if (kind != ActivityKind.download) 'Log detail': settings.logLevel,
    };
  }

  /// Removes finished processes (running ones stay).
  void clearHistory() {
    _records.removeWhere((r) => !r.isRunning);
    _changed(now: true);
    _scheduleSave();
  }

  void clearEngineLog() {
    _engineLog.clear();
    _changed(now: true);
  }
}

class _Tracker implements ActivityTracker {
  _Tracker(this._owner, this._record);

  final ActivityController _owner;
  final ActivityRecord _record;

  bool get _open => _record.isRunning;

  void _add(LogLevel level, String message) {
    final entries = _record.entries;
    entries.add(ActivityEntry(time: DateTime.now(), level: level, message: message, stage: _record.currentStep?.stage));
    if (entries.length > ActivityController.entryLimit) {
      entries.removeRange(0, entries.length - ActivityController.entryLimit);
    }
  }

  @override
  void progress(String stage, double fraction, {String? detail}) {
    if (!_open) return;
    final now = DateTime.now();
    final current = _record.currentStep;
    if (current == null || current.stage != stage) {
      if (current != null) {
        current
          ..status = StepStatus.done
          ..endedAt = now;
      }
      _record.steps.add(ActivityStep(stage: stage, startedAt: now, fraction: fraction)..detail = detail);
      _owner._changed(now: true);
      return;
    }
    if ((fraction - current.fraction).abs() > 1e-6 || detail != current.detail) {
      current
        ..fraction = fraction
        ..detail = detail
        ..lastChangeAt = now;
      _owner._changed();
    }
  }

  @override
  void log(LogLevel level, String message) {
    if (!_open || message.isEmpty) return;
    _add(level, message);
    _owner._changed(now: level.index >= LogLevel.warn.index);
  }

  @override
  void warning(String message) {
    if (!_open) return;
    // The engine logs a warning and also reports it as an event: keep one line.
    final recent = _record.entries.reversed.take(8);
    if (recent.any((e) => e.level == LogLevel.warn && e.message.endsWith(message))) return;
    _add(LogLevel.warn, message);
    _owner._changed(now: true);
  }

  void _finish(ActivityStatus status, StepStatus stepStatus) {
    final now = DateTime.now();
    _record
      ..status = status
      ..endedAt = now;
    final step = _record.currentStep;
    if (step != null && step.endedAt == null) {
      step
        ..status = stepStatus
        ..endedAt = now;
      if (stepStatus == StepStatus.done) step.fraction = 1;
    }
    _owner
      .._changed(now: true)
      .._scheduleSave();
  }

  @override
  void succeed({String? summary}) {
    if (!_open) return;
    _record.summary = summary;
    _finish(ActivityStatus.succeeded, StepStatus.done);
  }

  @override
  void fail(String code, String message) {
    if (!_open) return;
    _record
      ..errorCode = code
      ..errorMessage = message;
    // The engine usually logged "job N failed: <message>" already.
    final recent = _record.entries.reversed.take(8);
    if (!recent.any((e) => e.level == LogLevel.error && e.message.endsWith(message))) _add(LogLevel.error, message);
    _finish(ActivityStatus.failed, StepStatus.failed);
  }

  @override
  void cancelled() {
    if (!_open) return;
    _add(LogLevel.info, 'Cancelled');
    _finish(ActivityStatus.cancelled, StepStatus.cancelled);
  }
}
