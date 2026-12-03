/// SMPTE-style timecode helpers (non-drop-frame), as the web's `lib/media/timecode.ts`. Times
/// are seconds unless a name says `ms`; the API stores durations and marks in milliseconds.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

const _commonRates = [23.976, 24, 25, 29.97, 30, 50, 59.94, 60];

/// A usable frame rate: the asset's own, or PAL 25 when it is missing or nonsense. Some
/// servers report the rate ×1000 (25000, 29970, 50000).
double normalizeFps(num? fps) {
  if (fps == null || !fps.isFinite || fps <= 0) return 25;
  if (fps > 240) return fps / 1000 >= 10 && fps / 1000 <= 240 ? fps / 1000 : 25;
  return fps.toDouble();
}

/// Whole frames per second used for the frame field of a timecode (29.97 → 30).
int timebase(num? fps) => normalizeFps(fps).round();

double frameDuration(num? fps) => 1 / normalizeFps(fps);

/// [seconds] on the nearest whole frame.
double snapToFrame(double seconds, [num? fps]) {
  final rate = normalizeFps(fps);
  return (seconds * rate).round() / rate;
}

double clampTime(double seconds, double duration) {
  if (!seconds.isFinite) return 0;
  return math.min(math.max(0, seconds), math.max(0, duration)).toDouble();
}

String _pad(int n) => '$n'.padLeft(2, '0');

/// Seconds → "HH:MM:SS:FF" ("--:--:--:--" when unknown).
String toTimecode(double? seconds, [num? fps]) {
  if (seconds == null || !seconds.isFinite) return '--:--:--:--';
  final base = timebase(fps);
  final negative = seconds < 0;
  final totalFrames = (seconds.abs() * normalizeFps(fps)).round();
  final frames = totalFrames % base;
  final totalSeconds = totalFrames ~/ base;
  final s = totalSeconds % 60;
  final m = (totalSeconds ~/ 60) % 60;
  final h = totalSeconds ~/ 3600;
  return '${negative ? '-' : ''}${_pad(h)}:${_pad(m)}:${_pad(s)}:${_pad(frames)}';
}

String msToTimecode(num? ms, [num? fps]) => toTimecode(ms == null ? null : ms / 1000, fps);

/// Compact duration for thumbnails: "0:42", "12:05", "1:02:33".
String shortDuration(num? ms) {
  if (ms == null || !ms.isFinite || ms <= 0) return '';
  final total = (ms / 1000).round();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  return h > 0 ? '$h:${_pad(m)}:${_pad(s)}' : '$m:${_pad(s)}';
}

/// Reads "HH:MM:SS:FF", "HH:MM:SS.mmm", "MM:SS", "SS" or "90s" as seconds; null when invalid.
/// Frames above the timebase are rejected rather than silently wrapped (the web's
/// `parseTimecode`).
double? readTimecode(String value, [num? fps]) {
  final text = value.trim();
  if (text.isEmpty) return null;
  final seconds = RegExp(r'^(\d+(?:\.\d+)?)s$', caseSensitive: false).firstMatch(text);
  if (seconds != null) return double.parse(seconds[1]!);
  final parts = text.split(RegExp('[:;]'));
  final number = RegExp(r'^\d+(\.\d+)?$');
  if (parts.length > 4 || parts.any((p) => !number.hasMatch(p))) return null;
  final n = parts.map(double.parse).toList();
  final base = timebase(fps);
  switch (n.length) {
    case 4:
      final [h, m, s, f] = n;
      if (m > 59 || s > 59 || f >= base || f != f.roundToDouble()) return null;
      return h * 3600 + m * 60 + s + f / normalizeFps(fps);
    case 3:
      final [h, m, s] = n;
      if (m > 59 || s >= 60) return null;
      return h * 3600 + m * 60 + s;
    case 2:
      final [m, s] = n;
      if (s >= 60) return null;
      return m * 60 + s;
  }
  return n.first;
}

/// Display label for a frame rate: 25 → "25", 29.97 → "29.97".
String fpsLabel(num? fps) {
  if (fps == null || !fps.isFinite || fps == 0) return '';
  final rate = fps > 240 ? normalizeFps(fps) : fps.toDouble();
  final near = _commonRates.where((r) => (r - rate).abs() < 0.01).firstOrNull;
  final value = (near ?? rate).toDouble();
  if (value == value.roundToDouble()) return '${value.round()}';
  final digits = value * 100 == (value * 100).roundToDouble() ? 2 : 3;
  return value.toStringAsFixed(digits).replaceFirst(RegExp(r'0+$'), '');
}

/// A trim's in and out from two playhead times: on whole frames, earlier first (an out set
/// before the in swaps into place), never before 0. Null when both land on the same frame.
({double inS, double outS})? trimRange(double a, double b, [num? fps]) {
  final x = snapToFrame(math.max(0, a), fps), y = snapToFrame(math.max(0, b), fps);
  if ((x - y).abs() < frameDuration(fps) / 2) return null;
  return x < y ? (inS: x, outS: y) : (inS: y, outS: x);
}

/// Where a picture of [natural] size sits when contained in [area] (letterbox excluded), as the
/// web's `fittedRect` (`object-contain`); the whole area while the picture's size is unknown.
Rect fittedRect(Size area, Size natural) {
  if (natural.isEmpty || area.isEmpty) return Offset.zero & area;
  final scale = math.min(area.width / natural.width, area.height / natural.height);
  final w = natural.width * scale, h = natural.height * scale;
  return Rect.fromLTWH((area.width - w) / 2, (area.height - h) / 2, w, h);
}
