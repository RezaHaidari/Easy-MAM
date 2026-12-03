// Carrying out a Find command (the web's lib/ask/act.ts, pure parts): which results it is for,
// where the moments are in each clip, and what each clip gets. Making the changes (`runCommand`)
// and reading a clip's transcript, text or faces (`momentsIn`) are the app's, against its API.

import '../../../data/cloud/cloud_models.dart';
import 'command.dart';
import 'query.dart';
import 'run.dart';

/// What a command may act on, as the page sees it when the command is sent.
class AskScope {
  const AskScope({this.selected = const [], this.open, this.results = const [], this.pickedBefore});

  /// Tiles picked with their checkboxes.
  final List<AskHit> selected;

  /// The result open in the details panel, and where its player is.
  final ({AskHit hit, double time})? open;

  /// The answer the command follows (or its own search).
  final List<AskHit> results;

  /// How many were picked when the command was sent (picks no longer loaded never widen to all).
  final int? pickedBefore;
}

enum TargetChoice { selected, open, results, some }

class Resolved {
  const Resolved(this.hits, this.choice);

  final List<AskHit> hits;
  final TargetChoice choice;
}

/// The results a target means; "auto" is the selection, else the open result, else all results.
Resolved resolveTarget(CommandTarget target, AskScope scope, [TargetChoice? override]) {
  Resolved? pick(TargetChoice choice) => switch (choice) {
    TargetChoice.selected => scope.selected.isNotEmpty ? Resolved(scope.selected, choice) : null,
    TargetChoice.open => scope.open != null ? Resolved([scope.open!.hit], choice) : null,
    TargetChoice.results => Resolved(scope.results, choice),
    TargetChoice.some => null,
  };
  if (override != null && override != TargetChoice.some) return pick(override) ?? Resolved(const [], override);
  switch (target) {
    case SelectedTarget():
      return pick(TargetChoice.selected) ?? const Resolved([], TargetChoice.selected);
    case ResultsTarget():
      return Resolved(scope.results, TargetChoice.results);
    case NthTarget(:final index):
      final i = index < 0 ? scope.results.length + index : index;
      return Resolved(i >= 0 && i < scope.results.length ? [scope.results[i]] : const [], TargetChoice.some);
    case FirstTarget(:final count):
      return Resolved(scope.results.take(count).toList(), TargetChoice.some);
    case ThisTarget():
      // "this", "it": what the Work bar says it is working on — the picks, else the open result,
      // else a single answer (picks first, as the bar shows; the card can still switch to the open one).
      return pick(TargetChoice.selected) ??
          pick(TargetChoice.open) ??
          (scope.results.length == 1
              ? Resolved(scope.results, TargetChoice.results)
              : const Resolved([], TargetChoice.open));
    case AutoTarget():
      // Picked results that are no longer loaded never widen to all results.
      if ((scope.pickedBefore ?? 0) > 0 && scope.selected.isEmpty) return const Resolved([], TargetChoice.selected);
      return pick(TargetChoice.selected) ?? pick(TargetChoice.open) ?? Resolved(scope.results, TargetChoice.results);
  }
}

// ---------------------------------------------------------------- Moments

/// A stretch of a clip (seconds) and what happens there: the words said, the text, the person.
class Moment {
  const Moment({required this.start, required this.end, this.label});

  final double start;
  final double end;
  final String? label;

  Moment copyWith({double? start, double? end, String? label}) =>
      Moment(start: start ?? this.start, end: end ?? this.end, label: label ?? this.label);

  @override
  bool operator ==(Object other) => other is Moment && other.start == start && other.end == end && other.label == label;

  @override
  int get hashCode => Object.hash(start, end, label);

  @override
  String toString() => 'Moment($start–$end, $label)';
}

const _mergeGap = 2.0;
const _maxMoments = 50;

/// Close moments become one (a person seen in two shots a second apart is one appearance).
List<Moment> mergeMoments(List<Moment> list, [double gap = _mergeGap]) {
  final sorted = [...list]..sort((a, b) => a.start.compareTo(b.start));
  final out = <Moment>[];
  for (final m in sorted) {
    if (out.isNotEmpty && m.start - out.last.end <= gap) {
      final last = out.last;
      out[out.length - 1] = Moment(
        start: last.start,
        end: last.end > m.end ? last.end : m.end,
        label: (last.label?.isNotEmpty ?? false) ? last.label : (m.label?.isNotEmpty ?? false ? m.label : last.label),
      );
    } else {
      out.add(m);
    }
  }
  return out.take(_maxMoments).toList();
}

final _ws = RegExp(r'\s+');

/// Every word of [needle] in [text], without case or accents.
bool mentions(String text, String needle) {
  final hay = fold(text);
  final whole = fold(needle).trim();
  return whole.isNotEmpty && (hay.contains(whole) || whole.split(_ws).every(hay.contains));
}

/// The moments a search found in a result (said, written, a person, a marker, a picture match).
List<Moment> foundMoments(CloudAsset asset, [AskHit? hit]) {
  final a = hit?.asset ?? asset;
  final out = <Moment>[
    for (final s in a.matchedTranscriptSegments)
      Moment(start: (s.startMs ?? double.nan) / 1000, end: (s.endMs ?? double.nan) / 1000, label: s.text),
    for (final s in a.matchedOcrSegments)
      Moment(
        start: (s.startMs ?? double.nan) / 1000,
        end: ((s.startMs ?? double.nan) > (s.endMs ?? double.nan) ? s.startMs! : (s.endMs ?? double.nan)) / 1000,
        label: s.text,
      ),
    for (final f in a.faceMatches) Moment(start: f.start, end: f.end, label: f.personName),
    for (final m in a.matchedTrimPoints)
      Moment(start: m.markIn / 1000, end: (m.markIn > m.markOut ? m.markIn : m.markOut) / 1000, label: m.name),
    for (final v in a.visualMatches) Moment(start: v.start, end: v.end),
  ];
  if (out.isEmpty && hit != null) {
    for (final e in hit.evidence) {
      if (e.at != null) out.add(Moment(start: e.at!, end: e.at!, label: e.text));
    }
  }
  return out;
}

// ---------------------------------------------------------------- The plan

enum PlanProblem { notMedia, notImage, noMoments, needsTime, noFile }

/// One clip's part of a command: where the markers go, which ranges are cut, or why it is left out.
class PlanItem {
  const PlanItem({required this.hit, this.points = const [], this.ranges = const [], this.problem});

  final AskHit hit;

  /// Marker times (seconds).
  final List<Moment> points;

  /// Trim and cut ranges (seconds).
  final List<Moment> ranges;

  /// Why nothing is done to this one (not a video, no transcript, no time …).
  final PlanProblem? problem;
}

bool _isTimed(CloudAsset a) {
  final type = assetType(a);
  return type == 'Video' || type == 'Audio';
}

/// A little room before and after a spoken moment, so a cut does not start mid-word.
const _pad = 0.4;

/// Works out what each clip gets. Times may need the player ([here]), the clip's frame rate (a
/// timecode with frames) or its length (the last 10 seconds); moments come from [momentsIn] (the
/// app reads the clip's transcript, text or faces; a failure is no moments).
Future<List<PlanItem>> planCommand(
  AskCommand cmd,
  List<AskHit> hits, {
  required Future<List<Moment>> Function(CloudAsset asset, MomentSpec spec, AskHit hit) momentsIn,
  ({int id, double time})? here,
  MomentSpec? moments,
}) {
  final a = cmd.action;
  final spec =
      moments ??
      switch (a) {
        MarkerAction(:final moments) || TrimAction(:final moments) || CutAction(:final moments) => moments,
        _ => null,
      };
  return Future.wait([
    for (final hit in hits)
      () async {
        final asset = hit.asset;
        if (a is ImageAction) {
          return PlanItem(hit: hit, problem: assetType(asset) != 'Image' ? PlanProblem.notImage : null);
        }
        if (a is! MarkerAction && a is! TrimAction && a is! CutAction) return PlanItem(hit: hit);
        if (!_isTimed(asset)) return PlanItem(hit: hit, problem: PlanProblem.notMedia);
        final at0 = here?.id == asset.id ? here!.time : null;
        final duration = asset.durationSec;
        final fps = asset.fps > 0 ? asset.fps : 25.0;
        if (spec != null) {
          List<Moment> found;
          try {
            found = await momentsIn(asset, spec, hit);
          } catch (_) {
            found = const [];
          }
          if (found.isEmpty) return PlanItem(hit: hit, problem: PlanProblem.noMoments);
          if (a is MarkerAction) {
            return PlanItem(
              hit: hit,
              points: [for (final m in found) m.copyWith(end: m.start)],
            );
          }
          final limit = duration > 0 ? duration : double.infinity;
          return PlanItem(
            hit: hit,
            ranges: [
              for (final m in found)
                m.copyWith(
                  start: m.start - _pad < 0 ? 0 : m.start - _pad,
                  end: [limit, (m.end > m.start + 1 ? m.end : m.start + 1) + _pad].reduce((x, y) => x < y ? x : y),
                ),
            ],
          );
        }
        if (a is MarkerAction) {
          final at = a.at != null ? secondsOf(a.at!, fps, at0) : at0;
          if (at == null) return PlanItem(hit: hit, problem: PlanProblem.needsTime);
          return PlanItem(
            hit: hit,
            points: [Moment(start: at, end: at)],
          );
        }
        final span = a is TrimAction ? a.span : (a as CutAction).span;
        final r = span != null ? rangeOf(span, duration, fps, at0) : null;
        if (r == null || r.end - r.start < 0.04) return PlanItem(hit: hit, problem: PlanProblem.needsTime);
        return PlanItem(
          hit: hit,
          ranges: [Moment(start: r.start, end: r.end)],
        );
      }(),
  ]);
}

/// How many clips one "cut and share" may make (each needs its own link).
const maxSharedClips = 8;

/// A quote as a short name ("…welcome back to the show…" → "welcome back to the show").
String clipLabel(String text, [int size = 40]) {
  final t = text.replaceAll(_ws, ' ').trim();
  return t.length > size ? '${t.substring(0, size - 1).trimRight()}…' : t;
}
