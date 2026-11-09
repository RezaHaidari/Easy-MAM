/// Formatting helpers shared by the UI and exporters.
library;

import 'dart:math' as math;

/// `m:ss` for short videos, `h:mm:ss` beyond an hour.
String formatClock(double seconds) {
  if (!seconds.isFinite || seconds < 0) seconds = 0;
  final total = seconds.floor();
  final h = total ~/ 3600;
  final m = (total ~/ 60) % 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// `hh:mm:ss.mmm` as used by WebVTT.
String formatVttTimestamp(double seconds) {
  if (!seconds.isFinite || seconds < 0) seconds = 0;
  final ms = (seconds * 1000).round();
  final h = ms ~/ 3600000;
  final m = (ms ~/ 60000) % 60;
  final s = (ms ~/ 1000) % 60;
  final r = ms % 1000;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${r.toString().padLeft(3, '0')}';
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 100 || unit == 0 ? 0 : 1)} ${units[unit]}';
}

String formatPercent(double fraction) => '${(fraction.clamp(0, 1) * 100).round()}%';

/// Short, readable duration: `0.4 s`, `42 s`, `1 min 49 s`, `2 h 5 min`.
String formatDuration(Duration d) {
  final ms = d.inMilliseconds;
  if (ms < 10000) return '${(ms / 1000).toStringAsFixed(1)} s';
  final s = d.inSeconds;
  if (s < 60) return '$s s';
  if (s < 3600) return s % 60 == 0 ? '${s ~/ 60} min' : '${s ~/ 60} min ${s % 60} s';
  return '${s ~/ 3600} h ${(s ~/ 60) % 60} min';
}

/// `14:05:09`, or `14:05:09.357` with [millis].
String formatTimeOfDay(DateTime t, {bool millis = false}) {
  String two(int v) => v.toString().padLeft(2, '0');
  final base = '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  return millis ? '$base.${t.millisecond.toString().padLeft(3, '0')}' : base;
}

/// Non-drop timecode (HH:MM:SS:FF) of [seconds] at [fps], as the web app shows it.
String timecode(double seconds, double fps) {
  final nominal = math.max(1, fps.round());
  final frames = math.max(0, (seconds * fps).round());
  final s = frames ~/ nominal;
  return [s ~/ 3600, s ~/ 60 % 60, s % 60, frames % nominal].map((p) => '$p'.padLeft(2, '0')).join(':');
}

/// Seconds of "HH:MM:SS:FF", "HH:MM:SS(.mmm)" or plain seconds; null when unreadable.
double? parseTimecode(String text, double fps) {
  final t = text.trim();
  final parts = t.split(':');
  if (parts.length == 4) {
    final n = parts.map(int.tryParse).toList();
    if (n.contains(null) || n[3]! >= math.max(1, fps.round())) return null;
    return ((n[0]! * 3600 + n[1]! * 60 + n[2]!) * fps.round() + n[3]!) / fps;
  }
  if (parts.length == 3) {
    final n = parts.map(double.tryParse).toList();
    if (n.contains(null)) return null;
    return n[0]! * 3600 + n[1]! * 60 + n[2]!;
  }
  return double.tryParse(t);
}

/// "2026-11-09 14:05:31" in local time, as the web's `formatDateTime`: without seconds when
/// [seconds] is false, only the time when [date] is false; "—" when unknown.
String formatDateTime(DateTime? value, {bool seconds = true, bool date = true}) {
  if (value == null) return '—';
  final d = value.toLocal();
  String p(int n) => n.toString().padLeft(2, '0');
  final time = '${p(d.hour)}:${p(d.minute)}${seconds ? ':${p(d.second)}' : ''}';
  if (!date) return time;
  return '${d.year}-${p(d.month)}-${p(d.day)} $time';
}

/// "12s ago", "5m ago", "3h ago", "2d ago" (the web's `relativeAge`).
String relativeAge(DateTime? value, {DateTime? now}) {
  if (value == null) return '—';
  final s = ((now ?? DateTime.now()).difference(value).inMilliseconds / 1000).round().clamp(0, 1 << 31);
  if (s < 60) return '${s}s ago';
  if (s < 3600) return '${s ~/ 60}m ago';
  if (s < 86400) return '${s ~/ 3600}h ago';
  return '${s ~/ 86400}d ago';
}

/// A date as "Nov 9, 2026" (the web's `toLocaleDateString(…, { month: "short" })`).
String formatShortDate(DateTime? value) {
  if (value == null) return '—';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final d = value.toLocal();
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}
