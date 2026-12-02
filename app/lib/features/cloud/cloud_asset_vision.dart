import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Rect, Size;

import 'package:flutter/painting.dart' show HSLColor;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart' show timecode;
import '../../data/cloud/cloud_api_vision.dart';
import 'cloud_account.dart';
import 'cloud_capabilities.dart';

export '../../data/cloud/cloud_api_vision.dart';

/// What the asset page reads about a file's picture and sound, and the pure helpers behind its
/// transcript, OCR and face views: the web's lib/speech/format.ts, lib/vision/geometry.ts,
/// lib/vision/view.ts and lib/face/boxes.ts, with the queries of lib/speech, lib/ocr and
/// lib/face as providers.

// ---- providers -------------------------------------------------------------------------------

/// The transcript of an asset (empty when it has none yet). Errors carry the status: 403 the
/// license has no speech to text, 404 the asset has no media file.
final transcriptProvider = FutureProvider.autoDispose.family<List<TranscriptSegment>, int>((ref, assetId) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  return ref.read(cloudApiProvider).transcript(assetId);
});

/// OCR for this project: the module is on and `Ocr/capabilities` answers, asked once per project.
final ocrAvailableProvider = FutureProvider<bool>((ref) async {
  final caps = await ref.watch(cloudCapabilitiesProvider.future);
  final project = ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  if (caps == null || project == null || !caps.ocrModule) return false;
  return ref.read(cloudApiProvider).ocrAvailable();
});

/// Speech to text for this project (the module flag; the server still answers 403 without a license).
final speechAvailableProvider = Provider<bool>(
  (ref) => ref.watch(cloudCapabilitiesProvider).value?.speechModule ?? true,
);

/// Every piece of text found in a file.
final ocrSegmentsProvider = FutureProvider.autoDispose.family<List<OcrSegment>, int>((ref, fileId) async {
  return ref.read(cloudApiProvider).ocrSegments(fileId);
});

/// Every face in a media file, in playing order.
final fileFacesProvider = FutureProvider.autoDispose.family<List<AssetFace>, int>((ref, fileId) async {
  return ref.read(cloudApiProvider).facesOfFile(fileId);
});

/// How picture analysis is shown (per device, the web's `useVisionView`): boxes around the text
/// read on the picture (on), and around the faces (off until turned on in the player).
class VisionView {
  const VisionView({this.showText = true, this.showFaces = false});
  final bool showText;
  final bool showFaces;
}

final visionViewProvider = NotifierProvider<VisionViewController, VisionView>(VisionViewController.new);

class VisionViewController extends Notifier<VisionView> {
  static VisionView _kept = const VisionView();

  @override
  VisionView build() => _kept;

  void set({bool? showText, bool? showFaces}) =>
      state = _kept = VisionView(showText: showText ?? state.showText, showFaces: showFaces ?? state.showFaces);
}

/// How the transcript is shown (the web's `useTranscriptView`): keep the spoken segment in view
/// while playing, and show the transcript as captions on the picture.
class TranscriptView {
  const TranscriptView({this.follow = true, this.onVideo = false});
  final bool follow;
  final bool onVideo;
}

final transcriptViewProvider = NotifierProvider<TranscriptViewController, TranscriptView>(TranscriptViewController.new);

class TranscriptViewController extends Notifier<TranscriptView> {
  static TranscriptView _kept = const TranscriptView();

  @override
  TranscriptView build() => _kept;

  void set({bool? follow, bool? onVideo}) =>
      state = _kept = TranscriptView(follow: follow ?? state.follow, onVideo: onVideo ?? state.onVideo);
}

/// The asset's media file id (`id_file`), which OCR and faces are keyed by.
int? fileIdOf(Map<String, dynamic> raw) {
  final v = raw['id_file'];
  return v is num && v > 0 ? v.toInt() : null;
}

// ---- transcript (lib/speech/format.ts) ----------------------------------------------------------

String _fold(String s) => _stripMarks(s).toLowerCase();

/// Accents off (é → e), as `normalize("NFD").replace(/\p{M}/gu, "")`.
String _stripMarks(String s) {
  const from =
      'àáâãäåāăąçćčďèéêëēėęěğìíîïīįıłñńňòóôõöøōőřśşšťùúûüūůűųýÿžźżÀÁÂÃÄÅĀĂĄÇĆČĎÈÉÊËĒĖĘĚĞÌÍÎÏĪĮİŁÑŃŇÒÓÔÕÖØŌŐŘŚŞŠŤÙÚÛÜŪŮŰŲÝŸŽŹŻ';
  const to =
      'aaaaaaaaacccdeeeeeeeegiiiiiiilnnnoooooooorsssstuuuuuuuuyyzzzAAAAAAAAACCCDEEEEEEEEGIIIIIIILNNNOOOOOOOORSSSTUUUUUUUUYYZZZ';
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x300 && r <= 0x36f) continue;
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}

/// Case and accents aside, the segments that contain the query's words as a phrase.
List<int> findHits(List<TranscriptSegment> segments, String query) {
  final words = _fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const [];
  final phrase = words.join(' ');
  return [
    for (var i = 0; i < segments.length; i++)
      if (_fold(segments[i].text).replaceAll(RegExp(r'\s+'), ' ').contains(phrase)) i,
  ];
}

/// The segment being said at [time] (binary search over starts); -1 between segments.
int segmentAt(List<({double start, double end})> segments, double time) {
  var lo = 0, hi = segments.length - 1, found = -1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (segments[mid].start <= time) {
      found = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  // Keep the last segment lit through a short pause, as a reader would.
  return found >= 0 && time <= segments[found].end + 0.5 ? found : -1;
}

List<({double start, double end})> spans(List<TranscriptSegment> s) => [
  for (final x in s) (start: x.start, end: x.end),
];

const _line = 42;

/// Breaks a cue into at most two balanced lines.
String _wrap(String text) {
  if (text.length <= _line) return text;
  final mid = text.length / 2;
  var best = -1;
  for (var i = 0; i < text.length; i++) {
    if (text[i] == ' ' && (best < 0 || (i - mid).abs() < (best - mid).abs())) best = i;
  }
  return best < 0 ? text : '${text.substring(0, best)}\n${text.substring(best + 1)}';
}

typedef Cue = ({double start, double end, String text});

/// Caption cues a viewer can read: a segment longer than two lines is split at word boundaries,
/// its time shared by length (the API times segments, not words).
List<Cue> toCues(List<TranscriptSegment> segments, {int maxChars = _line * 2}) {
  final out = <Cue>[];
  for (final s in segments) {
    final text = s.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) continue;
    final parts = <String>[];
    var line = '';
    for (final w in text.split(' ')) {
      if (line.isNotEmpty && line.length + 1 + w.length > maxChars) {
        parts.add(line);
        line = w;
      } else {
        line = line.isNotEmpty ? '$line $w' : w;
      }
    }
    if (line.isNotEmpty) parts.add(line);
    final total = parts.fold<int>(0, (n, p) => n + p.length);
    var at = s.start;
    for (final p in parts) {
      final end = parts.length == 1 ? s.end : at + (s.end - s.start) * p.length / total;
      out.add((start: at, end: end, text: _wrap(p)));
      at = end;
    }
  }
  // A cue stays at least 0.8 s on screen, without running into the next.
  return [
    for (var i = 0; i < out.length; i++)
      (
        start: out[i].start,
        end: math.min(
          math.max(out[i].end, out[i].start + 0.8),
          i + 1 < out.length ? out[i + 1].start : double.infinity,
        ),
        text: out[i].text,
      ),
  ];
}

String _clock(double s, String sep) {
  final ms = math.max(0, (s * 1000).round());
  String p(int n, [int w = 2]) => '$n'.padLeft(w, '0');
  return '${p(ms ~/ 3600000)}:${p((ms ~/ 60000) % 60)}:${p((ms ~/ 1000) % 60)}$sep${p(ms % 1000, 3)}';
}

String toSrt(List<TranscriptSegment> segments) {
  final cues = toCues(segments);
  return [
    for (var i = 0; i < cues.length; i++)
      '${i + 1}\n${_clock(cues[i].start, ',')} --> ${_clock(cues[i].end, ',')}\n${cues[i].text}\n',
  ].join('\n');
}

String toVtt(List<TranscriptSegment> segments) =>
    'WEBVTT\n\n${toCues(segments).map((c) => '${_clock(c.start, '.')} --> ${_clock(c.end, '.')}\n${c.text}').join('\n\n')}\n';

/// Readable transcript: one line per segment with its timecode, or plain prose.
String toText(List<TranscriptSegment> segments, double fps, {bool timecodes = true}) {
  final lines = segments.where((s) => s.text.trim().isNotEmpty);
  if (!timecodes) return lines.map((s) => s.text.trim()).join(' ');
  return lines.map((s) => '[${timecode(s.start, fps)}] ${s.text.trim()}').join('\n');
}

String toJsonText(List<TranscriptSegment> segments) =>
    const JsonEncoder.withIndent('  ').convert([for (final s in segments) s.toJson()]);

// ---- geometry (lib/vision/geometry.ts) ----------------------------------------------------------

/// Where the picture sits inside a box shown with `contain`: the bars are outside it.
Rect fittedRect(Size container, Size media) {
  if (container.width == 0 || container.height == 0 || media.width == 0 || media.height == 0) {
    return Offset.zero & container;
  }
  final scale = math.min(container.width / media.width, container.height / media.height);
  final w = media.width * scale, h = media.height * scale;
  return Rect.fromLTWH((container.width - w) / 2, (container.height - h) / 2, w, h);
}

/// Text lines on screen at [t].
List<OcrSegment> linesAt(List<OcrSegment> lines, double t) => [
  for (final l in lines)
    if (t >= l.start && t <= math.max(l.end, l.start + 0.5)) l,
];

typedef Span = ({double start, double end});

/// Merges ranges that touch or overlap, for screen-time totals and appearance strips.
List<Span> mergeRanges(Iterable<Span> ranges, {double gap = 0.5}) {
  final sorted = [...ranges]..sort((a, b) => a.start.compareTo(b.start));
  final out = <Span>[];
  for (final r in sorted) {
    if (out.isNotEmpty && r.start <= out.last.end + gap) {
      out.last = (start: out.last.start, end: math.max(out.last.end, r.end));
    } else {
      out.add(r);
    }
  }
  return out;
}

double screenTime(Iterable<Span> ranges) => mergeRanges(ranges).fold(0, (n, r) => n + (r.end - r.start));

/// The next (or previous) range start after (before) [t], wrapping round.
double? stepTo(Iterable<double> starts, double t, int dir) {
  final sorted = [...starts]..sort();
  if (sorted.isEmpty) return null;
  if (dir > 0) return sorted.firstWhere((s) => s > t + 0.05, orElse: () => sorted.first);
  return sorted.reversed.firstWhere((s) => s < t - 0.05, orElse: () => sorted.last);
}

/// "1 min 12 s" style screen time.
String formatSpan(double seconds) {
  final s = seconds.round();
  if (s < 60) return '$s s';
  final m = s ~/ 60;
  if (m < 60) return s % 60 != 0 ? '$m min ${s % 60} s' : '$m min';
  return '${m ~/ 60} h ${m % 60} min';
}

/// One colour per person, the same in lanes, strips and avatars: `hsl(id·47 72% 62%)`.
Color personColor(int id) => HSLColor.fromAHSL(1, ((id * 47) % 360).toDouble(), 0.72, 0.62).toColor();

// ---- face boxes (lib/face/boxes.ts) --------------------------------------------------------------

/// The server samples faces about once a second and sends one box per appearance (a track), so a
/// track stays on screen from just before its first sample until the next sample would have come.
const holdBefore = 0.1;
const holdAfter = 0.9;

class FaceTrack {
  const FaceTrack({
    required this.id,
    required this.start,
    required this.end,
    required this.box,
    this.personId,
    this.name,
    this.suggested = false,
  });
  final int id;
  final double start;
  final double end;
  final VisionBox box;
  final int? personId;
  final String? name;

  /// A person suggested by the server but not confirmed by anyone yet.
  final bool suggested;
}

/// Tracks in start order, and the longest one, so the tracks at a time are found by binary search.
class FaceIndex {
  const FaceIndex(this.tracks, this.longest);
  final List<FaceTrack> tracks;
  final double longest;

  static const empty = FaceIndex([], 0);

  factory FaceIndex.of(List<AssetFace> faces) {
    final tracks = <FaceTrack>[];
    var longest = 0.0;
    double c(double n) => n.clamp(0.0, 1.0);
    for (final f in faces) {
      final b = f.box;
      if (b == null) continue;
      // Edges outside the picture are cut off (the far edges stay where they were).
      final x = c(b.x), y = c(b.y);
      final box = VisionBox(x, y, c(b.x + b.w) - x, c(b.y + b.h) - y);
      if (box.w <= 0 || box.h <= 0) continue;
      final person = f.status == 'rejected' ? null : f.personId;
      tracks.add(
        FaceTrack(
          id: f.id,
          start: f.start,
          end: math.max(f.start, f.end),
          box: box,
          personId: person,
          name: person == null ? null : f.personName,
          suggested: person != null && f.status != 'confirmed',
        ),
      );
      longest = math.max(longest, f.end - f.start);
    }
    tracks.sort((a, b) {
      final s = a.start.compareTo(b.start);
      return s != 0 ? s : a.id.compareTo(b.id);
    });
    return FaceIndex(tracks, longest);
  }

  /// The tracks on screen at [time] (seconds), in start order.
  List<FaceTrack> at(double time) {
    // The first track that starts too late to be on screen yet …
    var lo = 0, hi = tracks.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (tracks[mid].start - holdBefore <= time) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    // … and back from there, only as far as the longest track could still reach.
    final out = <FaceTrack>[];
    for (var i = lo - 1; i >= 0 && tracks[i].start >= time - holdAfter - longest; i--) {
      if (time <= tracks[i].end + holdAfter) out.add(tracks[i]);
    }
    return out.reversed.toList();
  }
}
