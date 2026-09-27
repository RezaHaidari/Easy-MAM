/// Formatting helpers shared by the UI and exporters.
library;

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
