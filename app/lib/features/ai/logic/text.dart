// Pure text helpers for the on-device models (the web's lib/ai/text.ts): hashing for caches,
// splitting long text to fit a model's input, keeping names and quoted words out of a
// translation, and checking what a model returned against the text it was given (a small model
// invents; only what is grounded is kept).

import 'dart:convert';

import 'unicode.dart';

export 'unicode.dart' show jsLower, jsUpper, lowerTr, stripNfd, stripNfkd;

/// FNV-1a, 32 bit, as base 36: a short cache key for a text.
String hashText(String text) {
  var h = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    h = (h ^ unit) & 0xffffffff;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(36) + text.length.toRadixString(36);
}

/// Groups parts (segments, paragraphs) into chunks of at most [max] characters, in order.
List<String> chunkParts(List<String> parts, int max, [String joiner = '\n']) {
  final chunks = <String>[];
  var current = '';
  for (final raw in parts) {
    final part = raw.trim();
    if (part.isEmpty) continue;
    if (part.length > max) {
      if (current.isNotEmpty) chunks.add(current);
      current = '';
      for (var i = 0; i < part.length; i += max) {
        chunks.add(part.substring(i, i + max > part.length ? part.length : i + max));
      }
      continue;
    }
    if (current.isNotEmpty && current.length + joiner.length + part.length > max) {
      chunks.add(current);
      current = part;
    } else {
      current = current.isNotEmpty ? current + joiner + part : part;
    }
  }
  if (current.isNotEmpty) chunks.add(current);
  return chunks;
}

/// Base language of a BCP 47 tag ("tr-TR" → "tr").
String baseLanguage(String? tag) => jsLower(tag ?? '').split(RegExp('[-_]')).first;

bool sameLanguage(String? a, String? b) =>
    a != null && a.isNotEmpty && b != null && b.isNotEmpty && baseLanguage(a) == baseLanguage(b);

/// A part of a request: to translate, or kept as written ([keep]: a quoted phrase or a known name).
class Piece {
  const Piece(this.text, {required this.keep});

  final String text;
  final bool keep;

  @override
  bool operator ==(Object other) => other is Piece && other.text == text && other.keep == keep;

  @override
  int get hashCode => Object.hash(text, keep);

  @override
  String toString() => 'Piece(${jsonEncode(text)}, keep: $keep)';
}

final _quoted = RegExp('["“„«][^"”“«»]+["”»]|(?<![\\p{L}])[\'‘][^\'‘’]+[\'’](?![\\p{L}])', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);

/// Splits a request into pieces to translate and pieces to keep: quoted phrases ("…", “…”, '…')
/// and the given [names] stay exactly as typed (what was said or written is searched in its own
/// language, and a name is not a word).
List<Piece> splitProtected(String text, [List<String> names = const []]) {
  final marks = <(int, int)>[for (final m in _quoted.allMatches(text)) (m.start, m.end)];
  final lower = jsLower(text);
  for (final name in names) {
    final n = jsLower(name.trim());
    if (n.length < 2) continue;
    var at = lower.indexOf(n);
    while (at >= 0) {
      final before = at == 0 ? '' : lower[at - 1];
      final after = at + n.length < lower.length ? lower[at + n.length] : '';
      if (!_letter.hasMatch(before) && !_letter.hasMatch(after)) marks.add((at, at + n.length));
      at = lower.indexOf(n, at + n.length);
    }
  }
  final sorted = stableSorted(marks, (a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : b.$2 - a.$2);
  final pieces = <Piece>[];
  var at = 0;
  for (final (start, end) in sorted) {
    if (start < at) continue;
    if (start > at) pieces.add(Piece(text.substring(at, start), keep: false));
    pieces.add(Piece(text.substring(start, end), keep: true));
    at = end;
  }
  if (at < text.length) pieces.add(Piece(text.substring(at), keep: false));
  return pieces;
}

final _lead = RegExp(r'^\s*');
final _tail = RegExp(r'\s*$');
final _spaces2 = RegExp(r'\s{2,}');

/// Translates the free pieces with [translate] and joins everything back, keeping spacing.
Future<String> translateProtected(List<Piece> pieces, Future<String> Function(String text) translate) async {
  final out = <String>[];
  for (final p in pieces) {
    if (p.keep || !_letter.hasMatch(p.text)) {
      out.add(p.text);
      continue;
    }
    final lead = _lead.firstMatch(p.text)![0]!;
    final tail = _tail.firstMatch(p.text)![0]!;
    final core = p.text.trim();
    out.add(lead + (await translate(core)).trim() + tail);
  }
  return out.join().replaceAll(_spaces2, ' ').trim();
}

final _notWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Lower case without accents or Turkish dotless/dotted i differences, for comparisons.
String foldText(String text) =>
    stripNfkd(lowerTr(text).replaceAll('ı', 'i')).replaceAll(_notWord, ' ').trim();

/// True when [value] is grounded in [source]: every word of three letters or more appears in it
/// (as a word or the start of one, so "election" matches "elections" and Turkish endings).
bool grounded(String value, String source) {
  final words = foldText(value).split(' ').where((w) => w.length >= 3).toList();
  if (words.isEmpty) return false;
  final hay = ' ${foldText(source)} ';
  return words.every((w) => hay.contains(' $w'));
}

final _fence = RegExp(r'```(?:json)?', caseSensitive: false);
final _open = RegExp(r'[[{]');

const _failed = Object();

Object? _decode(String text) {
  try {
    return jsonDecode(text);
  } catch (_) {
    return _failed;
  }
}

/// Reads a JSON value from a model reply (tolerates code fences and text around it); null when
/// there is none.
Object? parseJson(String reply) {
  final text = reply.replaceAll(_fence, '').trim();
  final first = text.indexOf(_open);
  // `text.slice(-1)` when there is no bracket: the last character.
  final fromBracket = first >= 0 ? text.substring(first) : (text.isEmpty ? '' : text.substring(text.length - 1));
  for (final candidate in [text, fromBracket]) {
    final value = _decode(candidate);
    if (!identical(value, _failed)) return value;
  }
  final close = text.lastIndexOf(']') > text.lastIndexOf('}') ? text.lastIndexOf(']') : text.lastIndexOf('}');
  if (first >= 0 && close > first) {
    final value = _decode(text.substring(first, close + 1));
    return identical(value, _failed) ? null : value;
  }
  return null;
}

final _hash = RegExp('^#');
final _ws = RegExp(r'\s+');

/// Tag suggestions from a model reply: short, grounded in the source, not already on the asset,
/// spelled like an existing project tag when one matches.
List<String> cleanTags(
  Object? raw, {
  required String source,
  List<String> existing = const [],
  List<String> vocabulary = const [],
  int max = 8,
}) {
  final List<Object?> list = raw is List
      ? raw
      : raw is Map && raw['tags'] is List
      ? raw['tags'] as List<Object?>
      : const [];
  final have = existing.map(foldText).toSet();
  final known = {for (final v in vocabulary) foldText(v): v};
  final out = <String>[];
  final seen = <String>{};
  for (final item in list) {
    if (item is! String) continue;
    final tag = item.replaceFirst(_hash, '').replaceAll(_ws, ' ').trim();
    final key = foldText(tag);
    if (key.isEmpty || tag.length > 40 || key.split(' ').length > 3 || have.contains(key) || seen.contains(key)) {
      continue;
    }
    if (!known.containsKey(key) && !grounded(tag, source)) continue;
    seen.add(key);
    out.add(known[key] ?? tag);
    if (out.length >= max) break;
  }
  return out;
}

final _bullet = RegExp(r'^\s*(?:[-*•]|\d+[.)])\s*');
final _edgeQuotes = RegExp('^["\'“]|["\'”]\$');
final _lines = RegExp(r'\n+');

/// Short title suggestions from a reply (a string, or a decoded value): lines or a JSON list,
/// de-duplicated, without quotes.
List<String> cleanTitles(Object? raw, [int max = 3]) {
  final list = raw is String ? (parseJson(raw) ?? raw.split(_lines)) : raw;
  final items = list is List ? list : const <Object?>[];
  final out = <String>[];
  for (final item in items) {
    if (item is! String) continue;
    final title = item.replaceFirst(_bullet, '').replaceAll(_edgeQuotes, '').replaceAll(_ws, ' ').trim();
    if (title.length < 3 || title.length > 120 || out.any((o) => foldText(o) == foldText(title))) continue;
    out.add(title);
    if (out.length >= max) break;
  }
  return out;
}

/// Key points as a list (the summarizer's markdown bullets, or plain lines).
List<String> bulletLines(String text) => [
  for (final l in text.split(_lines))
    if (l.replaceFirst(_bullet, '').replaceAll('**', '').trim() case final line when line.isNotEmpty) line,
];
