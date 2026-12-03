// Names to offer for a marker, trim or clip (the web's lib/ask/names.ts), from what happens at
// that moment: who is on screen, what is said, what is written in the picture, and what was
// searched for. Best first; the first one is filled in, the rest are one click away.

import '../../ai/logic/extract.dart' show TimedLine;
import '../../ai/logic/unicode.dart';
import 'query.dart';

export '../../ai/logic/extract.dart' show TimedLine;

/// A face on screen with the person it is (seconds).
class MomentFace {
  const MomentFace({required this.start, required this.end, this.personName});

  final double start;
  final double end;
  final String? personName;
}

/// What is known about a clip's moments.
class MomentSources {
  const MomentSources({this.transcript, this.ocr, this.faces, this.query});

  /// Transcript segments (seconds).
  final List<TimedLine>? transcript;

  /// Text in the picture (seconds).
  final List<TimedLine>? ocr;

  /// Faces with the person they are (seconds).
  final List<MomentFace>? faces;
  final AskQuery? query;

  MomentSources copyWith({AskQuery? query}) =>
      MomentSources(transcript: transcript, ocr: ocr, faces: faces, query: query ?? this.query);
}

/// Around a marker: what is on screen or said a moment either side counts.
const _around = 1.5;
const _max = 6;

final _ws = RegExp(r'\s+');
final _closing = RegExp(r'[.!?…,;:]+$');

/// A quote as a short name: the first words, without the closing full stop.
String shortQuote(String text, [int words = 6, int size = 42]) {
  final clean = text.replaceAll(_ws, ' ').trim().replaceFirst(_closing, '');
  final cut = clean.split(' ').take(words).join(' ');
  final short = cut.length > size ? '${cut.substring(0, size - 1).trimRight()}…' : cut;
  return short.length < clean.length && !short.endsWith('…') ? '$short…' : short;
}

final _notLetter = RegExp(r'[^\p{L}]', unicode: true);

/// A name from on-screen text: as shown, but shouting capitals made readable ("BREAKING NEWS" →
/// "Breaking news").
String readableText(String text) {
  final t = text.replaceAll(_ws, ' ').trim();
  final letters = t.replaceAll(_notLetter, '');
  return letters.length > 3 && letters == jsUpper(letters) ? t[0] + jsLower(t.substring(1)) : t;
}

List<T> _near<T>(List<T> list, double Function(T) startOf, double start) =>
    stableSorted(list, (a, b) => cmpNum((startOf(a) - start).abs() - (startOf(b) - start).abs()));

List<String> _uniqueKeepOrder(Iterable<String> list) => {...list}.toList();

/// Names for a marker at [start] (or a range to [end]), best first.
List<String> suggestNames(MomentSources src, double start, [double? end]) {
  final to0 = end ?? start;
  final from = to0 > start ? start : start - _around;
  final to = to0 > start ? to0 : start + _around;
  bool overlaps(double s, double e) => s <= to && (e > s ? e : s) >= from;

  final faces = src.faces ?? const [];
  final known = _uniqueKeepOrder([
    for (final f in faces)
      if (f.personName?.trim() case final name? when name.isNotEmpty) name,
  ]);
  final people = _uniqueKeepOrder([
    for (final f in _near(
      [
        for (final f in faces)
          if ((f.personName?.isNotEmpty ?? false) && overlaps(f.start, f.end)) f,
      ],
      (f) => f.start,
      start,
    ))
      f.personName!.trim(),
  ]);
  final said = [
    for (final s in _near(
      [
        for (final s in src.transcript ?? const <TimedLine>[])
          if (s.text.trim().isNotEmpty && overlaps(s.start, s.end)) s,
      ],
      (s) => s.start,
      start,
    ))
      shortQuote(s.text),
  ];
  final written = [
    for (final s in _near(
      [
        for (final s in src.ocr ?? const <TimedLine>[])
          if (s.text.trim().isNotEmpty && overlaps(s.start, s.end)) s,
      ],
      (s) => s.start,
      start,
    ))
      // A name super ("ELIF YILMAZ · REPORTER") names a person the faces already know.
      if (readableText(s.text) case final x when !known.any((p) => fold(x).contains(fold(p)))) x,
  ];
  final q = src.query;
  final asked = [
    for (final x in [q?.said, q?.onScreen, q?.scene, q?.person?.name])
      if (x != null && x.trim().isNotEmpty) x.trim(),
  ];

  final out = [
    // "Elif Yılmaz: We begin tonight at city hall" reads like a logger's note.
    if (people.isNotEmpty && said.isNotEmpty) '${people[0]}: ${said[0]}',
    ...said.take(2),
    ...people,
    for (final x in written.take(2)) x.length > 42 ? '${x.substring(0, 41)}…' : x,
    ...asked,
  ];
  final seen = <String>{};
  return out.where((x) => x.isNotEmpty && seen.add(jsLower(x))).take(_max).toList();
}

// ---------------------------------------------------------------- Clips

const _small = {
  'a',
  'an',
  'and',
  'as',
  'at',
  'but',
  'by',
  'for',
  'from',
  'in',
  'into',
  'of',
  'on',
  'or',
  'the',
  'to',
  'with',
  'vs',
  'via',
  've',
  'ile',
};

/// Shouting capitals ("TRUMP WARNS IRAN") or all lower case ("scott bessent") as a title: "Trump
/// Warns Iran".
String _titleCase(String text) {
  final letters = text.replaceAll(_notLetter, '');
  final shouting = letters.length > 3 && letters == jsUpper(letters);
  final quiet = letters.isNotEmpty && letters == jsLower(letters);
  if (!shouting && !quiet) return text;
  return [
    for (final (i, w) in jsLower(text).split(' ').indexed)
      i > 0 && _small.contains(w) ? w : (w.isEmpty ? w : jsUpper(w[0]) + w.substring(1)),
  ].join(' ');
}

final _cutEdge = RegExp(r'[\s,;:–—|-]+$');

/// Cut at a word under [size] characters, with an ellipsis when something was left out.
String _shorten(String text, int size) {
  if (text.length <= size) return text;
  final cut = text.substring(0, size - 1);
  final at = cut.lastIndexOf(' ');
  return '${(at > size / 2 ? cut.substring(0, at) : cut).replaceFirst(_cutEdge, '')}…';
}

final _extension = RegExp(r'\.[a-z0-9]{2,5}$', caseSensitive: false);
final _underscores = RegExp('[_]+');
final _bracketed = RegExp(r'\s*[[(【{][^\])】}]{0,40}[\])】}]\s*');
final _headSplit = RegExp(r'\s*[|•]\s*|\s+[–—-]\s+|\s*[：:]\s+');
final _notWord = RegExp(r'[^\p{L}\p{N}]', unicode: true);
final _edgeQuotes = RegExp('^["“\'‘]+|["”\'’]+\$');

/// A source's file name as the start of a clip name: no extension, no bracketed ids or tags
/// ("[tY9DfOKJngo]", "(1080p)"), the headline before a separator ("TRUMP WARNS IRAN: “…” | …"),
/// readable capitals, short.
String sourceTitle(String fileName, [int size = 40]) {
  var t = fileName.replaceFirst(_extension, '').replaceAll(_underscores, ' ');
  t = t.replaceAll(_bracketed, ' ').replaceAll(_ws, ' ').trim();
  final head = t.split(_headSplit).first.trim();
  if (head.replaceAll(_notWord, '').length >= 6) t = head;
  t = t.replaceAll(_edgeQuotes, '').trim();
  final title = _shorten(_titleCase(t), size);
  return title.isNotEmpty ? title : fileName;
}

/// "0:10–0:20", "1:02:03–1:02:30".
String rangeLabel(double start, double end) {
  String one(double s) {
    final w = s < 0 ? 0 : s.floor();
    final h = w ~/ 3600;
    final m = (w % 3600) ~/ 60;
    final sec = '${w % 60}'.padLeft(2, '0');
    return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:$sec' : '$m:$sec';
  }

  return '${one(start)}–${one(end)}';
}

/// A clip name when nothing better is known: the source's title and the range.
String plainClipName(String fileName, double start, double end) => '${sourceTitle(fileName)} ${rangeLabel(start, end)}';

/// Names for a new clip cut from a source: what a library item is called ("Trump Warns Iran –
/// Scott Bessent"), not a logger's note. Who is on screen comes first, then what was searched for
/// and what is written in the picture; the title with the range is always offered. Best first.
List<String> clipNames(MomentSources src, String fileName, double start, double end) {
  final title = sourceTitle(fileName);
  bool inside(double s, double e) => s <= end && (e > s ? e : s) >= start;
  bool known(String x) => fold(title).contains(fold(x));
  final people = _uniqueKeepOrder([
    for (final f in src.faces ?? const <MomentFace>[])
      if ((f.personName?.trim().isNotEmpty ?? false) && inside(f.start, f.end)) _titleCase(f.personName!.trim()),
  ]);
  final q = src.query;
  final asked = [
    for (final x in [q?.person?.name, q?.said, q?.onScreen, q?.scene])
      if (x != null && x.trim().isNotEmpty) _titleCase(x.trim()),
  ];
  // On-screen text names a clip only when short (a headline, a place), not a crawl.
  final written = [
    for (final s in src.ocr ?? const <TimedLine>[])
      if (inside(s.start, s.end) && s.text.trim().split(_ws).length <= 4)
        if (_titleCase(s.text.replaceAll(_ws, ' ').trim()) case final x
            when !people.any((p) => fold(x).contains(fold(p))))
          x,
  ];
  final said = [
    for (final s in src.transcript ?? const <TimedLine>[])
      if (s.text.trim().isNotEmpty && inside(s.start, s.end)) shortQuote(s.text, 5, 32),
  ];
  final subjects = [...people, ...asked, ...written].where((x) => x.length > 1 && !known(x)).toList();
  final out = [
    for (final s in subjects.take(3)) '$title – ${_shorten(s, 28)}',
    if (people.isNotEmpty && said.isNotEmpty) '${people[0]}: ${said[0]}',
    plainClipName(fileName, start, end),
  ];
  final seen = <String>{};
  return out.where((x) => seen.add(fold(x))).take(5).toList();
}
