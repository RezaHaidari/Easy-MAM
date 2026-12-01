import 'dart:convert';

import 'json.dart';
import 'models.dart';

/// Event emitted by a running job. Every job ends with exactly one
/// [TerminalEvent]: [DoneEvent], [ErrorEvent] or [CancelledEvent].
sealed class EngineEvent {
  const EngineEvent();

  static EngineEvent parse(String text) => fromJson(asMap(jsonDecode(text)));

  static EngineEvent fromJson(JsonMap j) {
    switch (j['type']) {
      case 'progress':
        return ProgressEvent(
          stage: asString(j['stage']),
          fraction: asDouble(j['fraction']),
          done: j['done'] is num ? asInt(j['done']) : null,
          total: j['total'] is num ? asInt(j['total']) : null,
          frames: j['frames'] is num ? asInt(j['frames']) : null,
        );
      case 'scores':
        return ScoresEvent(asDoubles(j['times']), asDoubles(j['probs']), asDoubles(j['smoothed']));
      case 'segments':
        return SegmentsEvent(
          asString(j['phase']),
          asList(j['segments']).map((s) => SegmentResult.fromJson(asMap(s))).toList(growable: false),
        );
      case 'segment':
        return SegmentUpdatedEvent(SegmentResult.fromJson(asMap(j['segment'])));
      case 'annotation':
        return AnnotationEvent(Annotation.fromJson(asMap(j['annotation'])));
      case 'warning':
        return WarningEvent(asString(j['message']));
      case 'text':
        return TextEvent(asString(j['text']));
      case 'log':
        return LogEvent(LogEvent.levelOf(asString(j['level'], 'info')), asString(j['message']));
      case 'done':
        return DoneEvent(asMap(j['result']));
      case 'error':
        return ErrorEvent(asString(j['code'], 'internal'), asString(j['message']));
      case 'cancelled':
        return const CancelledEvent();
      default:
        return UnknownEvent(j);
    }
  }
}

/// Progress of a stage: `preparing`, `indexing`, `saving`, `scoring`,
/// `loading_verifier`, `verifying`, `tags`, `loading_transcriber`, `audio`,
/// `speech`, `loading_describer`, `scenes`, `searching`, `proxy`.
class ProgressEvent extends EngineEvent {
  const ProgressEvent({required this.stage, required this.fraction, this.done, this.total, this.frames});
  final String stage;
  final double fraction;
  final int? done;
  final int? total;
  final int? frames;
}

/// Per-frame probabilities (downsampled) for drawing a confidence curve.
class ScoresEvent extends EngineEvent {
  const ScoresEvent(this.times, this.probs, this.smoothed);
  final List<double> times;
  final List<double> probs;
  final List<double> smoothed;
}

/// All candidate segments of the embedding stage (before verification).
class SegmentsEvent extends EngineEvent {
  const SegmentsEvent(this.phase, this.segments);
  final String phase;
  final List<SegmentResult> segments;
}

/// One segment after verification (verified, rejected or refined).
class SegmentUpdatedEvent extends EngineEvent {
  const SegmentUpdatedEvent(this.segment);
  final SegmentResult segment;
}

/// A piece of the video script extracted by an analysis job.
class AnnotationEvent extends EngineEvent {
  const AnnotationEvent(this.annotation);
  final Annotation annotation;
}

class WarningEvent extends EngineEvent {
  const WarningEvent(this.message);
  final String message;
}

/// The next piece of a generated answer (`emai_generate`), in order; complete UTF-8.
class TextEvent extends EngineEvent {
  const TextEvent(this.text);
  final String text;
}

/// A core log line written while this job ran (it also reaches [EmaiEngine.logs]).
class LogEvent extends EngineEvent {
  const LogEvent(this.level, this.message);

  /// 0 debug, 1 info, 2 warn, 3 error (as in [LogRecord]).
  final int level;
  final String message;

  static int levelOf(String name) => switch (name) {
    'debug' => 0,
    'warn' || 'warning' => 2,
    'error' => 3,
    _ => 1,
  };
}

sealed class TerminalEvent extends EngineEvent {
  const TerminalEvent();
}

class DoneEvent extends TerminalEvent {
  const DoneEvent(this.result);
  final JsonMap result;
}

class ErrorEvent extends TerminalEvent {
  const ErrorEvent(this.code, this.message);
  final String code;
  final String message;
}

class CancelledEvent extends TerminalEvent {
  const CancelledEvent();
}

/// Forward compatibility: event types added by newer cores.
class UnknownEvent extends EngineEvent {
  const UnknownEvent(this.json);
  final JsonMap json;
}
