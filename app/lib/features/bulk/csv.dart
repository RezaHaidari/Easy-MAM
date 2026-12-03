/// The web's `lib/csv.ts`. CSV for spreadsheets: UTF-8 with a byte-order mark (Excel then
/// reads Turkish and Arabic text correctly), CRLF line ends, quoted where needed. Text that a
/// spreadsheet would run as a formula (starting with = + - @) gets a leading apostrophe;
/// numbers are written as they are.
///
/// A value is a String, num, bool or null.
library;

final _formula = RegExp('^[=+\\-@\t\r]');
final _quote = RegExp('[",;\r\n]');

String csvCell(Object? v) {
  if (v == null) return '';
  if (v is num) {
    if (!v.isFinite) return '';
    // As JavaScript writes numbers: 12.0 is "12".
    return v is double && v == v.truncateToDouble() && v.abs() < 1e21 ? '${v.toInt()}' : '$v';
  }
  if (v is bool) return v ? 'true' : 'false';
  final s = '$v';
  final text = _formula.hasMatch(s) ? "'$s" : s;
  return _quote.hasMatch(text) ? '"${text.replaceAll('"', '""')}"' : text;
}

String csvText(List<String> header, List<List<Object?>> rows) =>
    '﻿${[header, ...rows].map((r) => r.map(csvCell).join(',')).join('\r\n')}';

/// "News rushes 2026-11-18.csv" from a title (characters file systems refuse are dropped).
String csvFileName(String title, [DateTime? now]) {
  final d = now ?? DateTime.now();
  String two(int n) => '$n'.padLeft(2, '0');
  final base = (title.isEmpty ? 'export' : title)
      .replaceAll(RegExp(r'[\\/:*?"<>|]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return '$base ${d.year}-${two(d.month)}-${two(d.day)}.csv';
}
