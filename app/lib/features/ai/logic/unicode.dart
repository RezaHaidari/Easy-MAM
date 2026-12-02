// What the web's string handling does and Dart's does not: Unicode normalization with the marks
// taken out (`normalize("NFD" | "NFKD").replace(/\p{M}/gu, "")`), JavaScript's and Turkish lower
// case, `Math.round`, `String(number)` and an approximate `localeCompare`. The ported logic uses
// these so it reads text exactly as the web does.

import 'unicode_data.dart';

Map<int, String> _parse(String data) {
  final out = <int, String>{};
  var i = 0;
  while (i < data.length) {
    final key = data.codeUnitAt(i);
    final length = data.codeUnitAt(i + 1) - 0x61;
    out[key] = data.substring(i + 2, i + 2 + length);
    i += 2 + length;
  }
  return out;
}

final Map<int, String> _nfd = _parse(nfdData);
final Map<int, String> _nfkd = {..._nfd, ..._parse(nfkdData)};
final _marks = RegExp(r'\p{M}', unicode: true);
final _ascii = RegExp(r'^[\x00-\x7f]*$');

String _decompose(String s, Map<int, String> table) {
  if (_ascii.hasMatch(s)) return s;
  final out = StringBuffer();
  for (final unit in s.codeUnits) {
    if (unit >= 0xAC00 && unit <= 0xD7A3) {
      // Hangul syllables decompose by rule into their letters (jamo).
      final index = unit - 0xAC00;
      out.writeCharCode(0x1100 + index ~/ 588);
      out.writeCharCode(0x1161 + (index % 588) ~/ 28);
      if (index % 28 > 0) out.writeCharCode(0x11A7 + index % 28);
    } else {
      final value = table[unit];
      if (value == null) {
        out.writeCharCode(unit);
      } else {
        out.write(value);
      }
    }
  }
  return out.toString().replaceAll(_marks, '');
}

/// `s.normalize("NFD").replace(/\p{M}/gu, "")`: accents and other marks taken off.
String stripNfd(String s) => _decompose(s, _nfd);

/// `s.normalize("NFKD").replace(/\p{M}/gu, "")`: also ligatures, full-width and superscript forms.
String stripNfkd(String s) => _decompose(s, _nfkd);

/// JavaScript's `toLowerCase()` ("İ" becomes "i" and a combining dot, as in JavaScript).
String jsLower(String s) => s.replaceAll('İ', 'i̇').toLowerCase();

/// JavaScript's `toUpperCase()` ("ß" becomes "SS").
String jsUpper(String s) => s.toUpperCase().replaceAll('ß', 'SS');

/// `toLocaleLowerCase("tr")`: "I" is "ı" and "İ" is "i".
String lowerTr(String s) =>
    s.replaceAll('İ', 'i').replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

/// `Math.round`: halves go up (towards +∞), also for negative numbers.
int jsRound(num x) => (x + 0.5).floor();

/// `String(n)` of a JavaScript number: whole numbers without ".0".
String jsNum(num n) {
  if (n is int) return '$n';
  if (n.isNaN) return 'NaN';
  if (n.isInfinite) return n > 0 ? 'Infinity' : '-Infinity';
  if (n == n.truncateToDouble() && n.abs() < 1e21) return '${n.toInt()}';
  return '$n';
}

/// `Number(text)`: a number, NaN for anything else ("" is 0).
double jsNumber(String text) {
  final t = text.trim();
  if (t.isEmpty) return 0;
  return double.tryParse(t) ?? double.nan;
}

/// An approximation of `a.localeCompare(b)`: letters before accents before case, as a collator
/// orders them (Dart has no collation of its own).
int localeCompare(String a, String b) {
  final primary = jsLower(stripNfd(a)).compareTo(jsLower(stripNfd(b)));
  if (primary != 0) return primary;
  final accents = jsLower(a).compareTo(jsLower(b));
  if (accents != 0) return accents;
  // Lower case first, as ICU does.
  return b.compareTo(a);
}

/// Escapes what JavaScript's usual `/[.*+?^${}()|[\]\\]/g` replacement escapes.
String escapeRegExp(String s) => s.replaceAllMapped(RegExp(r'[.*+?^${}()|[\]\\]'), (m) => '\\${m[0]}');

/// A stable sort, as JavaScript's `Array.prototype.sort` (Dart's `List.sort` is not stable).
List<T> stableSorted<T>(Iterable<T> items, int Function(T a, T b) compare) {
  final indexed = [for (final (i, x) in items.indexed) (i, x)];
  indexed.sort((a, b) {
    final c = compare(a.$2, b.$2);
    return c != 0 ? c : a.$1 - b.$1;
  });
  return [for (final (_, x) in indexed) x];
}

/// The sign of a JavaScript comparator's number (`b.score - a.score`) as Dart wants it.
int cmpNum(num d) => d > 0 ? 1 : (d < 0 ? -1 : 0);
