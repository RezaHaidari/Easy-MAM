import '../../../shared/ui/color_labels.dart';
import 'search_query.dart';

/// Filters by prompt in the Browse search box (the web's `lib/search/prompt-filters.ts`):
/// "Reza 1 hour files", "bigger than 10 GB", then "smaller than 1 TB", "remove the date". The
/// phrases are read by Find's reader (one engine, ported below from `lib/ask/query.ts` and
/// `lib/ask/language.ts`), in its strict mode: only what is plainly a filter becomes one, the
/// other words stay the text.
///
///  - Text without a filter phrase is searched exactly as typed ("Reza" is a keyword).
///  - Words in quotes are never filters.
///  - A phrase that is only filters keeps the text already searched, so each one narrows.
///  - One side of a range joins the other side ("bigger than 10 GB", then "smaller than 1 TB").
///  - The folder is kept unless the prompt says "remove the folder".
///  - "red label" is the colour label once labels are in use; before that the words are
///    searched.
///
/// API for the search box:
///
///     final r = applyPrompt(search, text, PromptContext(
///       people: vocabulary.people,           // named people (face recognition)
///       transcript: labs.speech, ocr: labs.ocr,
///       labels: labelsInUse(ref.read(labelStoreProvider)).isNotEmpty,
///     ));
///     r.next        // the search to run (typed tokens included)
///     r.understood  // the text held filters or removals (else: a plain keyword search)
///
/// Find's reader is public too ([readFilters], [partsNamed], [dropClause], [normalizeRequest],
/// [fold], [tokens], [describing], [isFiller], [findPerson], [askFormats]) for the Find page.

class PromptContext {
  const PromptContext({this.people = const [], this.now, this.transcript = false, this.ocr = false, this.labels = false});

  /// Named people of face recognition: "with Maya Torres" (the full name) searches that
  /// person.
  final List<AskPerson> people;
  final DateTime? now;

  /// The server searches what is said (speech to text) and what is written in the picture.
  final bool transcript;
  final bool ocr;

  /// Assets carry colour labels here: "red label" is a filter (otherwise the words are
  /// searched).
  final bool labels;
}

/// [next]: the search; [understood]: the text held filters or removals, otherwise it is a
/// plain keyword search.
typedef PromptResult = ({SearchState next, bool understood});

const _strict = AskContext(strict: true);

final _clearAll = RegExp(
  r'^(?:(?:clear|reset|remove|drop)\s+(?:all\s+)?(?:the\s+)?filters|clear all|no filters)[.!]?$',
  caseSensitive: false,
);
final _startOver = RegExp(r'^(?:start over|start again|new search)[.!]?$', caseSensitive: false);

const _colours = 'red|orange|yellow|green|blue|purple|grey|gray';

/// Parts only Browse has, by the name a removal gives them ("remove the folder").
final _browseParts = <(RegExp, Map<String, Object?>)>[
  (RegExp(r'\b(?:uploader|uploaded by|created by|owner|user)\b', caseSensitive: false), {'by': null}),
  (RegExp(r'\b(?:folder|bin)\b', caseSensitive: false), {'bin': null}),
  (RegExp(r'\bmarkers?\b', caseSensitive: false), {'marker': null}),
  (RegExp(r'\b(?:rating|stars?)\b', caseSensitive: false), {'rating': null}),
  (RegExp(r'\b(?:name|title)\b', caseSensitive: false), {'name': null}),
  (RegExp('\\b(?:(?:$_colours)\\s+)?(?:colou?r\\s+)?labels?\\b', caseSensitive: false), {'label': null}),
];

/// "red label", "with a blue label", "labelled green", "label: grey": an asset's colour label.
final _labelPhrase = RegExp(
  '\\b(?:(?:with|has|having)\\s+(?:an?\\s+|the\\s+)?)?(?:($_colours)[- ](?:colou?r\\s+)?label(?:s|led|ed)?|label(?:s|led|ed)?:?\\s+(?:as\\s+)?($_colours))\\b',
  caseSensitive: false,
);

/// What dropping a part of a Find query means for a Browse search; the others share their
/// name.
const _clears = <String, Map<String, Object?>>{
  'type': {'type': 'all'},
  'scene': {'q': ''},
  'person': {'face': null},
  'others': {'face': null},
  'said': {'transcript': null},
  'onScreen': {'ocr': null},
  'media': {},
};

/// Quoted words become one private-use character each, so no filter is read inside them.
final _quoted = RegExp('"[^"]*"|“[^”]*”');
final _held = RegExp('[-]');

/// A part of a search by its name (`q`, `by`, `face` …) set to a value (null clears it).
SearchState _apply(SearchState s, Map<String, Object?> patch) {
  var x = s;
  for (final MapEntry(:key, :value) in patch.entries) {
    x = switch (key) {
      'q' => x.copyWith(q: value as String? ?? ''),
      'type' => x.copyWith(type: value is MediaTab ? value : MediaTab.byId(value as String?) ?? MediaTab.all),
      'by' => x.copyWith(by: value),
      'bin' => x.copyWith(bin: value),
      'marker' => x.copyWith(marker: value),
      'rating' => x.copyWith(rating: value),
      'name' => x.copyWith(name: value),
      'label' => x.copyWith(label: value),
      'face' => x.copyWith(face: value),
      'transcript' => x.copyWith(transcript: value == true),
      'ocr' => x.copyWith(ocr: value == true),
      'created' => x.copyWith(created: value),
      'updated' => x.copyWith(updated: value),
      'dur' => x.copyWith(dur: value),
      'size' => x.copyWith(size: value),
      'res' => x.copyWith(res: value),
      'fps' => x.copyWith(fps: value),
      'aspect' => x.copyWith(aspect: value),
      'format' => x.copyWith(format: value),
      'tag' => x.copyWith(tag: value),
      'ach' => x.copyWith(ach: value),
      _ => x,
    };
  }
  return x;
}

String? _field(SearchState s, String key) => switch (key) {
  'by' => s.by,
  'tag' => s.tag,
  'format' => s.format,
  'name' => s.name,
  _ => null,
};

final _unquote = RegExp(r'^"|"$');

/// "remove the date", "any size", "without 4K", "remove Reza": what the clause takes out, or
/// null when it is not a removal.
Map<String, Object?>? _removal(String clause, SearchState state) {
  final patch = <String, Object?>{};
  var left = clause;
  for (final (re, clear) in _browseParts) {
    if (re.hasMatch(left)) {
      patch.addAll(clear);
      left = left.replaceAll(re, ' ');
    }
  }
  final named = partsNamed(left, _strict);
  for (final k in named.keys) {
    patch.addAll(_clears[k] ?? {k: null});
  }
  // Other words make it a search ("clear sky video"), unless they are words of the search.
  var others = describing(named.rest).where((w) => !RegExp(r'^filters?$', caseSensitive: false).hasMatch(w)).toList();
  // A filter named by its value: "remove sara" (the uploader), "without flood" (the tag).
  for (final k in const ['by', 'tag', 'format', 'name']) {
    final value = tokens(_field(state, k) ?? '');
    if (value.isEmpty || !value.every((w) => others.any((o) => fold(o) == w))) continue;
    patch[k] = null;
    others = others.where((o) => !value.contains(fold(o))).toList();
  }
  if (others.isNotEmpty) {
    final searched = state.q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    bool isNamed(String w) => others.any((o) => fold(o) == fold(w.replaceAll(_unquote, '')));
    if (!others.every((o) => searched.any((w) => fold(w.replaceAll(_unquote, '')) == fold(o)))) return null;
    patch['q'] = searched.where((w) => !isNamed(w)).join(' ');
  }
  return patch.isEmpty ? null : patch;
}

final _leadIn = RegExp(r'^(?:with|featuring|showing|starring|person)$', caseSensitive: false);
final _possessive = RegExp(r"'s$", caseSensitive: false);

/// "with Maya Torres": a lead-in and the whole name of a known person.
({int id, String rest})? _namedPerson(String rest, List<AskPerson> people) {
  final parts = rest.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  ({int id, int from, int to})? best;
  for (var i = 0; i < parts.length; i++) {
    if (!_leadIn.hasMatch(parts[i])) continue;
    for (final p in people) {
      final name = p.name == null ? const <String>[] : tokens(p.name!);
      var read = 0;
      var used = 0;
      while (read < name.length && i + 1 + used < parts.length) {
        final word = tokens(parts[i + 1 + used].replaceAll(_possessive, ''));
        var same = word.isNotEmpty;
        for (var j = 0; same && j < word.length; j++) {
          same = read + j < name.length && name[read + j] == word[j];
        }
        if (!same) break;
        read += word.length;
        used++;
      }
      if (name.isNotEmpty && read == name.length && (best == null || used > best.to - best.from - 1)) {
        best = (id: p.id, from: i, to: i + 1 + used);
      }
    }
    if (best != null) break;
  }
  if (best == null) return null;
  return (id: best.id, rest: [...parts.sublist(0, best.from), ...parts.sublist(best.to)].join(' '));
}

String _bare(String w) => w.replaceAll(RegExp(r'^[,.;:!?()]+|[,.;:!?()]+$'), '');

/// The words left once the filters are out. Where a filter was taken out, the joining words
/// around it go too ("show me videos of Reza bigger than 10 GB" → "Reza"); words that were
/// typed together stay together ("war and peace 4K" → "war and peace").
String _keywords(String original, String rest) {
  final from = original.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final groups = <List<String>>[[]];
  var at = 0;
  for (final w in rest.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    final i = at <= from.length ? from.indexOf(w, at) : -1;
    if (i > at) groups.add([]);
    groups.last.add(w);
    if (i >= 0) at = i + 1;
  }
  bool empty(String w) => _bare(w).isEmpty || isFiller(_bare(w));
  return groups
      .map((words) {
        var a = 0;
        var b = words.length;
        while (a < b && empty(words[a])) {
          a++;
        }
        while (b > a && empty(words[b - 1])) {
          b--;
        }
        return words.sublist(a, b).join(' ').replaceAll(RegExp(r'^[,.;:!?(]+|[,.;:!?)]+$'), '');
      })
      .where((g) => g.isNotEmpty)
      .join(' ');
}

/// Applies what is typed (or said) in the search box to a search: typed tokens, then filter
/// phrases.
PromptResult applyPrompt(SearchState base, String input, [PromptContext ctx = const PromptContext()]) {
  final typed = applyTokens(base, input);
  final plain = (next: typed, understood: false);
  if (typed.q.isEmpty) return plain;
  if (_clearAll.hasMatch(typed.q)) return (next: typed.clearFilters().copyWith(q: base.q, bin: base.bin), understood: true);
  if (_startOver.hasMatch(typed.q)) {
    return (next: typed.clearFilters().copyWith(q: '', type: MediaTab.all, bin: base.bin), understood: true);
  }

  final held = <String>[];
  final guarded = typed.q.replaceAllMapped(_quoted, (m) {
    held.add(m[0]!.substring(1, m[0]!.length - 1));
    return '"${String.fromCharCode(0xe000 + held.length - 1)}"';
  });
  String restore(String s) => s.replaceAllMapped(_held, (m) {
    final i = m[0]!.codeUnitAt(0) - 0xe000;
    return i < held.length ? held[i] : '';
  });
  var text = normalizeRequest(guarded).text;

  // The words already searched stay unless the prompt brings its own.
  var next = typed.copyWith(q: base.q);
  var removed = false;
  for (var m = dropClause.firstMatch(text); m != null; m = dropClause.firstMatch(text)) {
    final drop = _removal(m[0]!.toLowerCase().startsWith('any') ? m[0]! : m[1]!, next);
    if (drop == null) break;
    next = _apply(next, drop);
    removed = true;
    text = '${text.substring(0, m.start)} ${text.substring(m.end)}';
  }

  // A colour label is Browse's own filter: read it first and take it out of the words.
  ColorLabel? label;
  final named = ctx.labels ? _labelPhrase.firstMatch(text) : null;
  if (named != null) {
    label = ColorLabel.tryParse((named[1] ?? named[2])!.toLowerCase().replaceFirst('gray', 'grey'));
    text = '${text.substring(0, named.start)} ${text.substring(named.end)}';
  }

  final read = readFilters(text, AskContext(strict: true, now: ctx.now));
  final patch = read.patch;
  final who = ctx.people.isNotEmpty ? _namedPerson(read.rest, ctx.people) : null;
  if (patch.isEmpty && who == null && !removed && label == null) return plain;

  if (label != null) next = next.copyWith(label: label);

  if (patch.type case final type?) next = next.copyWith(type: type);
  String? r(String? v) => v == null ? null : restore(v);
  if (patch.res != null) next = next.copyWith(res: r(patch.res));
  if (patch.fps != null) next = next.copyWith(fps: r(patch.fps));
  if (patch.aspect != null) next = next.copyWith(aspect: r(patch.aspect));
  if (patch.format != null) next = next.copyWith(format: r(patch.format));
  if (patch.by != null) next = next.copyWith(by: r(patch.by));
  if (patch.tag != null) next = next.copyWith(tag: r(patch.tag));
  if (patch.ach != null) next = next.copyWith(ach: patch.ach);
  if (patch.created != null) next = next.copyWith(created: r(patch.created));
  if (patch.updated != null) next = next.copyWith(updated: r(patch.updated));
  if (patch.size case final size?) {
    final side = sizeRange(size);
    next = next.copyWith(
      size: side != null && (side.min == null || side.max == null) ? mergeSize(next.size, side) : size,
    );
  }
  if (patch.dur case final dur?) next = next.copyWith(dur: durationRange(dur) != null ? mergeDuration(next.dur, dur) : dur);
  // What is said or written is searched as text, with the transcript or the text in the
  // picture included.
  if (patch.said != null && ctx.transcript) next = next.copyWith(transcript: true);
  if (patch.onScreen != null && ctx.ocr) next = next.copyWith(ocr: true);
  if (who != null) next = next.copyWith(face: who.id);

  final words = restore(
    [
      _keywords(text, who != null ? who.rest : read.rest),
      ?patch.said,
      ?patch.onScreen,
    ].where((w) => w.isNotEmpty).join(' '),
  );
  if (words.isNotEmpty) next = next.copyWith(q: words);
  return (next: next, understood: true);
}

// =============================================================================================
// Find's reader (the web's `lib/ask/query.ts`): the parts the prompt filters use.

/// A person known to face recognition.
class AskPerson {
  const AskPerson({required this.id, this.name, this.thumbnailFaceId, this.media});
  final int id;
  final String? name;

  /// The face that is their picture.
  final int? thumbnailFaceId;

  /// Media files they are found in.
  final int? media;
}

class AskContext {
  const AskContext({this.people = const [], this.now, this.strict = false});
  final List<AskPerson> people;
  final DateTime? now;

  /// The Browse search box: only words that are plainly a filter are read as one. "Shots",
  /// "portrait" or "a sign …" stay words to search for, and speech needs its verb
  /// ("mentions …").
  final bool strict;
}

/// What a text asks for (part of the web's `AskQuery`): the filters read, null where unsaid.
class AskPatch {
  MediaTab? type;

  /// A person known to face recognition, and more who must be in it too.
  ({int id, String name})? person;
  List<({int id, String name})>? others;

  /// Words spoken in it (transcript) and written in the picture (OCR).
  String? said;
  String? onScreen;
  String? res;
  String? fps;
  String? aspect;
  String? dur;

  /// File size range in bytes, "min-max" (either side optional).
  String? size;
  String? created;
  String? updated;
  String? format;
  String? by;
  String? tag;

  /// Minimum audio channels.
  int? ach;

  /// The parts set, by their `AskQuery` name.
  List<String> get keys => [
    if (person != null) 'person',
    if (others != null) 'others',
    if (said != null) 'said',
    if (onScreen != null) 'onScreen',
    if (size != null) 'size',
    if (dur != null) 'dur',
    if (created != null) 'created',
    if (updated != null) 'updated',
    if (res != null) 'res',
    if (fps != null) 'fps',
    if (aspect != null) 'aspect',
    if (ach != null) 'ach',
    if (by != null) 'by',
    if (tag != null) 'tag',
    if (format != null) 'format',
    if (type != null) 'type',
  ];

  bool get isEmpty => keys.isEmpty;
}

const _numPattern = r'(\d+(?:[.,]\d+)?|an?|one|two|three|four|five|six|ten|fifteen|twenty|thirty|forty|fifty|sixty)';
const _wordNumbers = {
  'a': 1,
  'an': 1,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'ten': 10,
  'fifteen': 15,
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
};
double _number(String v) => _wordNumbers[v.toLowerCase()]?.toDouble() ?? double.tryParse(v.replaceFirst(',', '.')) ?? double.nan;
const _timeUnit = r'(seconds?|secs?|s|minutes?|mins?|m|hours?|hrs?|h)';
double _seconds(String n, String unit) {
  final u = unit.toLowerCase();
  return _number(n) * (u.startsWith('h') ? 3600 : u.startsWith('m') ? 60 : 1);
}

const _sizeUnit = r'(bytes?|kb|kilobytes?|mb|megs?|megabytes?|gb|gigs?|gigabytes?|tb|terabytes?|pb|petabytes?)';
int _bytes(String n, String unit) => sizeBytes(_number(n), unit) ?? 0;

/// A number as the web writes it: 600, 0.5.
String _n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

RegExp _i(String source, {bool unicode = false}) => RegExp(source, caseSensitive: false, unicode: unicode);

final _typeWords = <(RegExp, MediaTab)>[
  (_i(r'\b(videos?|clips?|footage|movies?|films?|shots?|scenes?|b-?roll)\b'), MediaTab.video),
  (_i(r'\b(photos?|pictures?|images?|stills?|pics?|photographs?)\b'), MediaTab.image),
  (_i(r'\b(audio|sounds?|music|songs?|tracks?|recordings?)\b'), MediaTab.audio),
  (_i(r'\b(documents?|docs?|pdfs?|rundowns?|scripts?)\b'), MediaTab.document),
  (_i(r'\b(graphics?|lower thirds?|cg)\b'), MediaTab.graphics),
  (_i(r'\b(captions?|subtitles?)\b'), MediaTab.caption),
];

/// The media words of a search box: "shots", "scenes", "music" or "scripts" are more often
/// what is searched for.
final _plainTypeWords = <(RegExp, MediaTab)>[
  (_i(r'\b(videos?|clips?|footage)\b'), MediaTab.video),
  (_i(r'\b(photos?|pictures?|images?|photographs?)\b'), MediaTab.image),
  (_i(r'\b(audio)\b'), MediaTab.audio),
  (_i(r'\b(documents?|pdfs?)\b'), MediaTab.document),
  (_i(r'\b(graphics?)\b'), MediaTab.graphics),
  (_i(r'\b(captions?|subtitles?)\b'), MediaTab.caption),
];

/// File formats read as a filter when typed on their own ("mxf", "mov files").
const askFormats = [
  'mxf',
  'mov',
  'mp4',
  'mkv',
  'avi',
  'wav',
  'mp3',
  'aac',
  'jpg',
  'jpeg',
  'png',
  'tif',
  'tiff',
  'psd',
  'pdf',
  'docx',
  'srt',
  'vtt',
];

/// Words that carry no meaning once the filters are taken out ("show me a video of …").
final _filler = (
  'show me find search look looking for get give display list all any every the a an of with in on at from that which who whose are is was were '
  'files file items item assets asset media please and only just also plus now but some results ones those these where there here i want need '
  'can could you would like to by having has have than more less over under about around within between describe describing showing shows '
  "featuring feature containing contains contain appear appears appearing see seen where's something someone's its it this together both"
).split(' ').toSet();

bool isFiller(String word) => _filler.contains(word.toLowerCase());

/// The words that describe something once the filters are out: no filler, no punctuation.
List<String> describing(String rest) => [
  for (final w in rest.split(RegExp(r'\s+')))
    if (w.replaceAll(RegExp(r'''^[,.;:!?"'()]+|[,.;:!?"'()]+$'''), '') case final x when x.isNotEmpty && !isFiller(x)) x,
];

const _months = [
  'january',
  'february',
  'march',
  'april',
  'may',
  'june',
  'july',
  'august',
  'september',
  'october',
  'november',
  'december',
];
final _datePhrase =
    '(today|yesterday|this week|last week|this month|last month|this year|last year|(?:last|past|previous) (?:$_numPattern )?(?:days?|weeks?|months?|years?)|(?:in |from |during |since )(?:19|20)\\d\\d|(?:in |from |during )(?:${_months.join('|')})(?: \\d{4})?)';

/// "last month", "past 3 days", "in 2024" → a date filter value ("YYYY-MM-DD..YYYY-MM-DD").
String? _dateFrom(String phrase, DateTime now) {
  final p = phrase.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  DateTime day(int offset) => DateTime(now.year, now.month, now.day + offset);
  final weekday = now.weekday - 1; // days since Monday
  if (p == 'today') return '${ymd(now)}..${ymd(now)}';
  if (p == 'yesterday') return '${ymd(day(-1))}..${ymd(day(-1))}';
  if (p == 'this week') return '${ymd(day(-weekday))}..${ymd(now)}';
  if (p == 'last week') {
    final back = weekday + 7;
    return '${ymd(day(-back))}..${ymd(day(-back + 6))}';
  }
  if (p == 'this month') return '${ymd(DateTime(now.year, now.month, 1))}..${ymd(now)}';
  if (p == 'last month') return '${ymd(DateTime(now.year, now.month - 1, 1))}..${ymd(DateTime(now.year, now.month, 0))}';
  if (p == 'this year') return '${now.year}-01-01..${ymd(now)}';
  if (p == 'last year') return '${now.year - 1}-01-01..${now.year - 1}-12-31';
  final span = _i('^(?:last|past|previous) $_numPattern? ?(days?|weeks?|months?|years?)\$').firstMatch(p);
  if (span != null) {
    final n = span[1] != null ? _number(span[1]!) : 1.0;
    final unit = span[2]!;
    final days = n * (unit.startsWith('w') ? 7 : unit.startsWith('m') ? 30 : unit.startsWith('y') ? 365 : 1);
    return '${ymd(day(-days.truncate()))}..${ymd(now)}';
  }
  final year = RegExp(r'^(in|from|during|since) (19\d\d|20\d\d)$').firstMatch(p);
  if (year != null) {
    return year[1] == 'since' ? '${year[2]}-01-01..${ymd(now)}' : '${year[2]}-01-01..${year[2]}-12-31';
  }
  final month = RegExp('^(?:in |from |during )(${_months.join('|')})(?: (\\d{4}))?\$').firstMatch(p);
  if (month != null) {
    final m = _months.indexOf(month[1]!);
    final y = month[2] != null ? int.parse(month[2]!) : (m > now.month - 1 ? now.year - 1 : now.year);
    return '${ymd(DateTime(y, m + 1, 1))}..${ymd(DateTime(y, m + 2, 0))}';
  }
  return null;
}

const _accented =
    'ÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäåçèéêëìíîïñòóôõöùúûüýÿĀāĂăĄąĆćĈĉĊċČčĎďĒēĔĕĖėĘęĚěĜĝĞğĠġĢģĤĥĨĩĪīĬĭĮįİĴĵĶķĹĺĻļĽľŃńŅņŇňŌōŎŏŐőŔŕŖŗŘřŚśŜŝŞşŠšŢţŤťŨũŪūŬŭŮůŰűŲųŴŵŶŷŸŹźŻżŽžƠơƯưǍǎǏǐǑǒǓǔǕǖǗǘǙǚǛǜǞǟǠǡǢǣǦǧǨǩǪǫǬǭǮǯǰǴǵǸǹǺǻǼǽǾǿȀȁȂȃȄȅȆȇȈȉȊȋȌȍȎȏȐȑȒȓȔȕȖȗȘșȚțȞȟȦȧȨȩȪȫȬȭȮȯȰȱȲȳ';
const _unaccented =
    'AAAAAACEEEEIIIINOOOOOUUUUYaaaaaaceeeeiiiinooooouuuuyyAaAaAaCcCcCcCcDdEeEeEeEeEeGgGgGgGgHhIiIiIiIiIJjKkLlLlLlNnNnNnOoOoOoRrRrRrSsSsSsSsTtTtUuUuUuUuUuUuWwYyYZzZzZzOoUuAaIiOoUuUuUuUuUuAaAaÆæGgKkOoOoƷʒjGgNnAaÆæØøAaAaEeEeIiIiOoOoRrRrUuUuSsTtHhAaEeOoOoOoOoYy';
final _baseLetter = {for (var i = 0; i < _accented.length; i++) _accented[i]: _unaccented[i]};
final _marks = RegExp(r'\p{M}', unicode: true);

/// Lower case without accents, so "yilmaz" finds "Yılmaz" and "muller" finds "Müller".
String fold(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    b.write(_baseLetter[c] ?? c);
  }
  return b
      .toString()
      .replaceAll(_marks, '')
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('ß', 'ss')
      .replaceAll(RegExp('[øœ]'), 'o')
      .replaceAll('ł', 'l')
      .replaceAll('đ', 'd');
}

final _notWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// The folded words of [s].
List<String> tokens(String s) => fold(s).split(_notWord).where((w) => w.isNotEmpty).toList();

/// The person a text names: a full name first, else a unique first or last name of at least
/// three letters ("trump" for "Donald Trump"). Returns the folded words of the name used.
({({int id, String name}) person, List<String> words})? findPerson(String text, List<AskPerson> people) {
  final words = tokens(text.replaceAll(_i(r"'s\b"), ''));
  final named = [
    for (final p in people)
      if (p.name != null && p.name!.trim().isNotEmpty) (id: p.id, name: p.name!),
  ];
  int at(List<String> seq) {
    for (var i = 0; i < words.length; i++) {
      var all = true;
      for (var j = 0; all && j < seq.length; j++) {
        all = i + j < words.length && words[i + j] == seq[j];
      }
      if (all) return i;
    }
    return -1;
  }

  // The name typed first ("Elif and Daniel": Elif), a full name before a first or last name.
  ({({int id, String name}) person, List<String> words, int index})? best;
  for (final p in named) {
    final name = tokens(p.name);
    final index = name.isNotEmpty ? at(name) : -1;
    if (index >= 0 && (best == null || index < best.index)) best = (person: p, words: name, index: index);
  }
  if (best != null) return (person: best.person, words: best.words);
  final byPart = <String, List<({int id, String name})>>{};
  for (final p in named) {
    for (final part in tokens(p.name)) {
      if (part.length >= 3) byPart.putIfAbsent(part, () => []).add(p);
    }
  }
  for (final MapEntry(key: part, value: owners) in byPart.entries) {
    final index = words.indexOf(part);
    if (owners.length == 1 && index >= 0 && (best == null || index < best.index)) {
      best = (person: owners.first, words: [part], index: index);
    }
  }
  return best == null ? null : (person: best.person, words: best.words);
}

final _speechTail = r'(?=\s*$|[,.;!?]| and | with | in | from | on )';

/// Reads the filters out of [text]; returns them and the words that are left.
({AskPatch patch, String rest}) readFilters(String text, AskContext ctx) {
  final now = ctx.now ?? DateTime.now();
  final strict = ctx.strict;
  final patch = AskPatch();
  var rest = ' $text ';
  void take(RegExp re, void Function(RegExpMatch m) fn) {
    var from = 0;
    while (from <= rest.length) {
      final m = re.allMatches(rest, from).firstOrNull;
      if (m == null) break;
      fn(m);
      rest = '${rest.substring(0, m.start)} ${rest.substring(m.end)}';
      from = m.end == m.start ? m.start + 1 : m.start;
    }
  }

  // What is said and what is written. In a request their words are read first, so they are
  // never taken for filters; a search box reads them last, so a filter after them is still one.
  void speech() {
    // Unquoted: "photos with text breaking news", "a sign that says exit".
    if (!strict) {
      take(
        _i(
          r"\b(?:(?:with|showing|that shows|that has|having)\s+)?(?:the\s+|a\s+)?(?:text|caption|sign|banner|headline|lower third|on[- ]screen text|ticker|written)\s+(?:that\s+)?(?:saying\s+|says\s+|reading\s+|reads\s+|of\s+)?(?!(?:in|on|at|from|with|and|by)\s)([\p{L}\p{N}'&-]+(?: [\p{L}\p{N}'&-]+){0,3}?)(?=\s*$|[,.;!?]| and | with | in | from | on | at | by )",
          unicode: true,
        ),
        (m) => patch.onScreen = m[1]!.replaceAll(RegExp(r"^'+|'+$"), '').trim(),
      );
    }
    // Quoted speech and on-screen text first: their words are not filters.
    final verbs = strict
        ? 'says?|saying|mentions?|mentioning|talks? about|talking about|speaking about'
        : 'says?|said|saying|mentions?|mentioning|talks? about|talking about|speaking about|quote';
    take(
      _i(
        '\\b(?:$verbs)\\s+(?:"([^"]+)"|“([^”]+)”|\'([^\']+)\'|([\\p{L}\\p{N}\'-]+(?: [\\p{L}\\p{N}\'-]+){0,3}?)$_speechTail)',
        unicode: true,
      ),
      (m) => patch.said = (m[1] ?? m[2] ?? m[3] ?? m[4])!.trim(),
    );
    take(
      _i(
        r'''\b(?:text|written|writing|caption|lower third|title|on[- ]screen(?: text)?|reads?|reading|sign(?: that)? says)\s+(?:"([^"]+)"|“([^”]+)”|'([^']+)')''',
        unicode: true,
      ),
      (m) => patch.onScreen = (m[1] ?? m[2] ?? m[3])!.trim(),
    );
    take(
      _i(r'(?:"([^"]+)"|“([^”]+)”)\s+(?:on[- ]screen|in the picture|written)\b', unicode: true),
      (m) => patch.onScreen = (m[1] ?? m[2])!.trim(),
    );
    // "interviews about the economy", "a speech about climate": what is said.
    if (patch.said == null && !strict) {
      take(
        _i(
          r"(?<=\b(?:interviews?|speech(?:es)?|talks?|discussions?|conversations?|debates?|statements?|podcasts?|briefings?|press conferences?)\s)(?:about|on|regarding)\s+([\p{L}\p{N}'-]+(?: [\p{L}\p{N}'-]+){0,3}?)(?=\s*$|[,.;!?]| and | with | in | from | by )",
          unicode: true,
        ),
        (m) => patch.said = m[1]!.replaceFirst(_i(r'^the\s+'), '').trim(),
      );
    }
    if (patch.said == null && !strict) {
      take(
        _i(
          r'''\b(?:discuss(?:es|ing|ed)?|talking of|the words?|uses? the words?|says the words?)\s+(?:"([^"]+)"|“([^”]+)”|([\p{L}\p{N}'-]+(?: [\p{L}\p{N}'-]+){0,3}?)(?=\s*$|[,.;!?]| and | with | in | from ))''',
          unicode: true,
        ),
        (m) => patch.said = (m[1] ?? m[2] ?? m[3])!.trim(),
      );
    }
  }

  if (!strict) speech();

  // Who: named people ("Elif and Daniel together"); the first is the person, the rest must be
  // there too.
  final found = <({int id, String name})>[];
  final edge = RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true);
  for (
    var who = findPerson(rest, ctx.people);
    who != null && found.length < 4;
    who = findPerson(rest, [
      for (final p in ctx.people)
        if (!found.any((f) => f.id == p.id)) p,
    ])
  ) {
    found.add(who.person);
    final name = who.words.toSet();
    rest = rest
        .split(RegExp(r'\s+'))
        .where((w) => !name.contains(fold(w.replaceAll(_possessive, '').replaceAll(edge, ''))))
        .join(' ')
        .replaceFirst(_i(r'\b(?:with|featuring|showing)\s*$'), '');
  }
  if (found.isNotEmpty) {
    patch.person = found.first;
    if (found.length > 1) {
      patch.others = found.sublist(1);
      rest = rest.replaceAll(_i(r'\b(?:together|both|at the same time|in the same shot)\b'), ' ');
    }
  }

  // Sizes first: their units ("MB") must not be read as minutes.
  take(_i('\\bbetween $_numPattern ?$_sizeUnit? and $_numPattern ?$_sizeUnit\\b'), (m) {
    final a = _bytes(m[1]!, m[2] ?? m[4]!);
    final b = _bytes(m[3]!, m[4]!);
    patch.size = '${a < b ? a : b}-${a < b ? b : a}';
  });
  take(
    _i('\\b(?:bigger|larger|heavier|greater|more|over|above|at least)(?: than)? $_numPattern ?$_sizeUnit\\b'),
    (m) => patch.size = mergeSize(patch.size, (min: _bytes(m[1]!, m[2]!), max: null)),
  );
  take(
    _i('\\b(?:smaller|lighter|less|under|below|at most|up to)(?: than)? $_numPattern ?$_sizeUnit\\b'),
    (m) => patch.size = mergeSize(patch.size, (min: null, max: _bytes(m[1]!, m[2]!))),
  );

  // Durations.
  take(_i('\\bbetween $_numPattern ?$_timeUnit? and $_numPattern ?$_timeUnit\\b'), (m) {
    final lo = _seconds(m[1]!, m[2] ?? m[4]!);
    final hi = _seconds(m[3]!, m[4]!);
    patch.dur = '${_n(lo < hi ? lo : hi)}-${_n(lo < hi ? hi : lo)}';
  });
  take(
    _i('\\b(?:longer|more|over|above|at least|greater)(?: than)? $_numPattern[ -]?$_timeUnit\\b'),
    (m) => patch.dur = '${_n(_seconds(m[1]!, m[2]!))}-',
  );
  take(
    _i('\\b(?:shorter|less|under|below|at most|within)(?: than)? $_numPattern[ -]?$_timeUnit\\b'),
    (m) => patch.dur = '-${_n(_seconds(m[1]!, m[2]!))}',
  );
  take(_i('\\b(?:about|around|roughly|approximately|~) ?$_numPattern[ -]?$_timeUnit(?: long)?\\b'), (m) {
    final s = _seconds(m[1]!, m[2]!);
    patch.dur = '${(s * 0.8).round()}-${(s * 1.2).round()}';
  });
  take(_i('\\b$_numPattern[ -](?:seconds?|secs?|minutes?|mins?|hours?|hrs?)(?: long)?\\b'), (m) {
    final unit = _i(r'(hours?|hrs?|minutes?|mins?|seconds?|secs?)').firstMatch(m[0]!)![1]!;
    final s = _seconds(m[1]!, unit);
    patch.dur = '${(s * 0.8).round()}-${(s * 1.2).round()}';
  });
  take(_i(r'\b(short|quick)\b(?= (?:clips?|videos?|shots?))'), (_) => patch.dur = '-60');

  // Dates: created unless the words say updated.
  take(
    _i('\\b(?:(created|uploaded|added|shot|recorded|filmed|updated|modified|changed|edited)\\s+)?$_datePhrase\\b'),
    (m) {
      final value = _dateFrom(m[2]!, now);
      if (value == null) return;
      if (_i(r'^(updated|modified|changed|edited)$').hasMatch(m[1] ?? '')) {
        patch.updated = value;
      } else {
        patch.created = value;
      }
    },
  );

  // Picture.
  take(_i(r'\b(?:in )?(8k|4k|uhd|2160p?|ultra ?hd)\b'), (_) => patch.res = 'uhd');
  take(_i(r'\b(?:in )?(full ?hd|fhd|1080[pi]?)\b'), (_) => patch.res = 'fhd');
  take(_i(r'\b(?:in )?(hd|720p|high definition)\b'), (_) => patch.res = 'hd');
  take(_i(r'\b(?:in )?(sd|576[pi]?|480[pi]?|standard definition)\b'), (_) => patch.res = 'sd');
  take(
    _i(
      '\\b(?:at |in )?(${frameRates.map((f) => f.replaceAll('.', r'\.')).join('|')}) ?(?:fps|p|frames(?: per second| a second)?)\\b',
    ),
    (m) => patch.fps = m[1],
  );
  if (!strict) take(_i(r'\b(slow[ -]?motion|slow-mo|slowmo|high frame ?rate)\b'), (_) => patch.fps = '50');
  // "Portrait", "square" and "landscape" are a shape in a request; in a search box only when
  // they say so ("portrait video").
  String shape(String word, String sure) => strict ? '(?:$sure|$word(?= (?:format|video|aspect)))' : '(?:$word|$sure)';
  take(
    _i('\\b(?:in )?${shape('portrait', 'vertical|9:16')}(?: format| video| aspect(?: ratio)?)?\\b'),
    (_) => patch.aspect = '9:16',
  );
  take(_i('\\b(?:in )?${shape('square', '1:1')}(?: format| aspect(?: ratio)?)?\\b'), (_) => patch.aspect = '1:1');
  take(
    _i(
      '\\b(?:in |with |with an? )?${shape('landscape', 'widescreen|horizontal|16:9|16x9')}(?: format| aspect(?: ratio)?)?\\b',
    ),
    (_) => patch.aspect = '16:9',
  );
  take(
    _i(r'\b(?:in |with |with an? )?(4:3|21:9|16:10)(?: format| aspect(?: ratio)?)?\b'),
    (m) => patch.aspect = m[1],
  );
  take(_i(r'\baspect ratio\b'), (_) {});

  // Sound.
  take(_i(r'\b(stereo)\b'), (_) => patch.ach = 2);
  take(_i(r'\b(5\.1|surround)\b'), (_) => patch.ach = 6);
  take(_i(r'\b(\d{1,2})[ -]?(?:audio )?(?:channels?|ch)\b'), (m) => patch.ach = int.parse(m[1]!));

  // Who made it, tags, file format.
  take(_i(r'\b(?:uploaded|created|added|made) by ([\p{L}\p{N}._@-]+)', unicode: true), (m) => patch.by = m[1]);
  take(
    _i(r'\btagged(?: with| as)? (?:"([^"]+)"|([\p{L}\p{N}._-]+))|#([\p{L}\p{N}_-]+)', unicode: true),
    (m) => patch.tag = m[1] ?? m[2] ?? m[3],
  );
  take(_i('\\b(${askFormats.join('|')})\\b(?: files?)?'), (m) => patch.format = m[1]!.toLowerCase());

  if (strict) speech();

  // Media type last: "video" in "4K video" is still the type.
  for (final (re, id) in strict ? _plainTypeWords : _typeWords) {
    take(re, (_) => patch.type = patch.type != null && patch.type != id ? MediaTab.all : id);
  }

  return (patch: patch, rest: rest.replaceAll(RegExp(r'\s+'), ' ').trim());
}

/// Parts of a query a follow-up can drop ("without the date", "any length").
final _droppable = <(RegExp, List<String>)>[
  (_i(r'\b(dates?|when|time ?frame|period|any time|anytime)\b'), ['created', 'updated']),
  (_i(r'\b(duration|length|any length)\b'), ['dur']),
  (_i(r'\b(file size|sizes?)\b'), ['size']),
  (_i(r'\b(resolution|quality|any resolution|any quality)\b'), ['res']),
  (_i(r'\b(types?|media type|any type|any media)\b'), ['type']),
  (_i(r'\b(people|person|anyone|anybody|faces?)\b'), ['person', 'others']),
  (_i(r'\b(frame ?rate|fps|any frame ?rate)\b'), ['fps']),
  (_i(r'\b(aspect|ratio|orientation|any shape)\b'), ['aspect']),
  (_i(r'\b(spoken|speech|said|words spoken)\b'), ['said']),
  (_i(r'\b(text|on[- ]screen|written)\b'), ['onScreen']),
  (_i(r'\b(format|formats?)\b'), ['format']),
  (_i(r'\b(tags?)\b'), ['tag']),
  (_i(r'\b(audio channels|channels|stereo|surround)\b'), ['ach']),
  (_i(r'\b(description|scene|keywords?|words)\b'), ['scene']),
];

/// "without the date", "remove 4K", "any length": the clause after the verb says what to drop.
final dropClause = _i(
  r'\b(?:without|remove|drop|forget|clear|ignore|exclude|no longer|any)\s+(?:the\s+)?(.+?)(?=$|[,.;]| and | but | then | only )',
);

/// What a removal clause names: parts of a query by their name ("the date", "resolution"),
/// else whatever the clause would have added ("4K", "photos"). [rest] is what names nothing.
({List<String> keys, String rest}) partsNamed(String clause, [AskContext ctx = const AskContext()]) {
  final keys = <String>{};
  var left = clause;
  for (final (re, parts) in _droppable) {
    if (re.hasMatch(clause)) {
      keys.addAll(parts);
      left = left.replaceAll(re, ' ');
    }
  }
  final read = readFilters(left, ctx);
  if (keys.isEmpty) keys.addAll(read.patch.keys);
  return (keys: keys.toList(), rest: read.rest);
}

// =============================================================================================
// Before a request is read (the web's `lib/ask/language.ts`): Turkish phrasing and obvious
// typos, handled only where the meaning is certain.
//
//  - Turkish: technical phrases (media types, orientation, durations, dates, frame rate, slow
//    motion, "… diyen" said, "… yazan" written, "… göster" at the end) become the English
//    phrases the reader knows. Describing words are left exactly as typed.
//  - Typos: only in a closed list of technical words and in the names of known people, one
//    letter off, in words long enough, with exactly one candidate. Time units only right after
//    a number. Each fix is reported.

typedef Correction = ({String from, String to});

const _l = r'\p{L}\p{N}';

/// A whole word (Unicode-aware; \b does not know ç, ğ, ı, ö, ş, ü).
RegExp _word(String body) => _i('(?<![$_l])(?:$body)(?![$_l])', unicode: true);

/// Turkish plural and case endings on a noun ("videolar", "videoları", "videolarda").
const _suffix = '(?:lar|ler)?(?:[ıiuü]n)?(?:ı|i|u|ü|ın|in|un|ün|da|de|ta|te|daki|deki|dan|den|tan|ten|a|e|ya|ye)?';
const _trNum = r'(\d+(?:[.,]\d+)?|bir|iki|üç|uc|dört|dort|beş|bes|on|yirmi|otuz)';
const _trNumbers = {
  'bir': '1',
  'iki': '2',
  'üç': '3',
  'uc': '3',
  'dört': '4',
  'dort': '4',
  'beş': '5',
  'bes': '5',
  'on': '10',
  'yirmi': '20',
  'otuz': '30',
};
String _trN(String v) => _trNumbers[v.toLowerCase()] ?? v.replaceFirst(',', '.');
const _trUnits = {'saniye': 'seconds', 'sn': 'seconds', 'dakika': 'minutes', 'dk': 'minutes', 'saat': 'hours'};
String _trUnit(String u) =>
    _trUnits[fold(u).replaceFirst(RegExp(r'(dan|den|tan|ten|lik|lık|luk|lük)$'), '')] ?? 'minutes';
const _trSpans = {
  'gün': 'days',
  'gun': 'days',
  'hafta': 'weeks',
  'ay': 'months',
  'yıl': 'years',
  'yil': 'years',
  'sene': 'years',
};
const _trMonths = {
  'ocak': 'january',
  'şubat': 'february',
  'subat': 'february',
  'mart': 'march',
  'nisan': 'april',
  'mayıs': 'may',
  'mayis': 'may',
  'haziran': 'june',
  'temmuz': 'july',
  'ağustos': 'august',
  'agustos': 'august',
  'eylül': 'september',
  'eylul': 'september',
  'ekim': 'october',
  'kasım': 'november',
  'kasim': 'november',
  'aralık': 'december',
  'aralik': 'december',
};
String _trMonth(String m) => _trMonths[m.toLowerCase()] ?? _trMonths[fold(m)] ?? '';

/// Turkish phrase → the English phrase the reader understands. Order matters (longest first).
/// The bool: replace every match (else the first).
final _turkish = <(RegExp, bool, String Function(Match m))>[
  // Requests: the verb comes last in Turkish ("drone çekimlerini göster").
  (
    _i(r'^(.*?)\s*(?:bana\s+)?(?:göster|goster|bul|getir|ara)(?:\s*(?:bana|lütfen|lutfen))?[.!]?\s*$', unicode: true),
    false,
    (m) => 'show me ${m[1]}',
  ),
  (_word('yeni arama'), true, (_) => 'new search'),
  // What was said and what is written (quoted words, or the one word before).
  (
    _i(r'["“]([^"”]+)["”]\s*(?:diyen|diyor|söyleyen|soyleyen|söylüyor|soyluyor|denilen)', unicode: true),
    true,
    (m) => 'says "${m[1]}"',
  ),
  (_i('(?<![$_l])([$_l]{3,})\\s+(?:diyen|söyleyen|soyleyen)(?![$_l])', unicode: true), true, (m) => 'says "${m[1]}"'),
  (
    _i('(?<![$_l])([$_l]{3,}?)(?:dan|den|tan|ten)\\s+(?:bahseden|söz eden|soz eden)(?![$_l])', unicode: true),
    true,
    (m) => 'says "${m[1]}"',
  ),
  (
    _i(r'["“]([^"”]+)["”]\s*(?:yazan|yazısı olan|yazisi olan|yazılı|yazili)', unicode: true),
    true,
    (m) => 'text "${m[1]}"',
  ),
  // "seçim hakkında konuşan", "'seçim' kelimesi geçen", "konuşmasında ekonomi geçen".
  (
    _i(
      '["“\'‘]([^"”\'’]+)["”\'’]\\s*(?:hakkında|hakkinda|üzerine|uzerine)\\s+(?:konuşan|konusan|konuşulan|konusulan|konuştuğu|konustugu|röportaj\\p{L}*|haber\\p{L}*)',
      unicode: true,
    ),
    true,
    (m) => 'says "${m[1]}"',
  ),
  (
    _i(
      '(?<![$_l])([$_l]{3,}(?:\\s+[$_l]{3,})?)\\s+(?:hakkında|hakkinda|üzerine|uzerine)\\s+(?:konuşan|konusan|konuşulan|konusulan|konuştuğu|konustugu)(?![$_l])',
      unicode: true,
    ),
    true,
    (m) => 'says "${m[1]}"',
  ),
  (
    _i('["“\'‘]([^"”\'’]+)["”\'’]\\s*(?:kelimesi|sözü|sozu|ifadesi)?\\s*(?:geçen|gecen)(?![$_l])', unicode: true),
    true,
    (m) => 'says "${m[1]}"',
  ),
  (
    _i('(?<![$_l])([$_l]{3,})\\s+(?:kelimesi|sözü|sozu|ifadesi)\\s+(?:geçen|gecen)(?![$_l])', unicode: true),
    true,
    (m) => 'says "${m[1]}"',
  ),
  (
    _i(
      '(?<![$_l])(?:konuşmasında|konusmasinda|konuşmada|konusmada|seslendirmede)\\s+([$_l]{3,}(?:\\s+[$_l]{3,})?)\\s+(?:geçen|gecen)(?![$_l])',
      unicode: true,
    ),
    true,
    (m) => 'says "${m[1]}"',
  ),
  // "ekranda SON DAKİKA yazan", "üzerinde EXIT yazan", "SALE yazan tabelalar".
  (
    _i(
      '(?<![$_l])(?:ekranda|üzerinde|uzerinde|görüntüde|goruntude|tabelada)\\s+([$_l\\d]+(?:\\s+[$_l\\d]+){0,2})\\s+(?:yazan|yazısı olan|yazisi olan|yazılı|yazili|geçen|gecen)(?![$_l])',
      unicode: true,
    ),
    true,
    (m) => 'text "${m[1]}"',
  ),
  (
    _i('(?<![$_l])([$_l\\d]{3,})\\s+(?:yazan|yazısı olan|yazisi olan)(?![$_l])', unicode: true),
    true,
    (m) => 'text "${m[1]}"',
  ),
  // Sizes: "10 GB'den büyük", "500 MB'tan küçük", "1 GB üzeri".
  (
    _i(
      '(?<![$_l])$_trNum\\s*(kb|mb|gb|tb)(?:[\'’]?(?:dan|den|tan|ten))?\\s+(?:daha\\s+)?(?:büyük|buyuk|fazla|üzeri|uzeri|üstü|ustu)(?![$_l])',
      unicode: true,
    ),
    true,
    (m) => 'bigger than ${_trN(m[1]!)} ${m[2]!.toUpperCase()}',
  ),
  (
    _i(
      '(?<![$_l])$_trNum\\s*(kb|mb|gb|tb)(?:[\'’]?(?:dan|den|tan|ten))?\\s+(?:daha\\s+)?(?:küçük|kucuk|az|altı|alti)(?![$_l])',
      unicode: true,
    ),
    true,
    (m) => 'smaller than ${_trN(m[1]!)} ${m[2]!.toUpperCase()}',
  ),
  // Durations.
  (
    _i(
      '(?<![$_l])$_trNum\\s*(saniye|sn|dakika|dk|saat)(?:dan|den|tan|ten)?\\s+(?:daha\\s+)?(?:kısa|kisa|az)(?![$_l])',
      unicode: true,
    ),
    true,
    (m) => 'shorter than ${_trN(m[1]!)} ${_trUnit(m[2]!)}',
  ),
  (
    _i(
      '(?<![$_l])$_trNum\\s*(saniye|sn|dakika|dk|saat)(?:dan|den|tan|ten)?\\s+(?:daha\\s+)?(?:uzun|fazla)(?![$_l])',
      unicode: true,
    ),
    true,
    (m) => 'longer than ${_trN(m[1]!)} ${_trUnit(m[2]!)}',
  ),
  (
    _i(
      '(?<![$_l])(?:yaklaşık|yaklasik|aşağı yukarı)\\s+$_trNum\\s*(saniye|sn|dakika|dk|saat)(?:lık|lik|luk|lük)?(?![$_l])',
      unicode: true,
    ),
    true,
    (m) => 'about ${_trN(m[1]!)} ${_trUnit(m[2]!)}',
  ),
  (
    _i('(?<![$_l])$_trNum\\s*(saniye|sn|dakika|dk|saat)(?:lık|lik|luk|lük)(?![$_l])', unicode: true),
    true,
    (m) => 'about ${_trN(m[1]!)} ${_trUnit(m[2]!)}',
  ),
  (
    _word('kısa\\s+(?:video|klip)$_suffix|kisa\\s+(?:video|klip)$_suffix'),
    true,
    (_) => 'short videos',
  ),
  // Dates.
  (
    _i('(?<![$_l])son\\s+$_trNum\\s+(gün|gun|hafta|ay|yıl|yil|sene)(?![$_l])', unicode: true),
    true,
    (m) => 'last ${_trN(m[1]!)} ${_trSpans[fold(m[2]!)] ?? _trSpans[m[2]!] ?? 'days'}',
  ),
  (_word('bugün|bugun'), true, (_) => 'today'),
  (_word('dün|dun'), true, (_) => 'yesterday'),
  (_word('bu hafta'), true, (_) => 'this week'),
  (_word('geçen hafta|gecen hafta'), true, (_) => 'last week'),
  (_word('bu ay'), true, (_) => 'this month'),
  (_word('geçen ay|gecen ay'), true, (_) => 'last month'),
  (_word('bu yıl|bu yil|bu sene'), true, (_) => 'this year'),
  (_word('geçen yıl|gecen yil|geçen sene|gecen sene'), true, (_) => 'last year'),
  (
    _i('(?<![$_l])((?:19|20)\\d\\d)\\s*(?:yılında|yilinda|\'?(?:de|da|te|ta))(?![$_l])', unicode: true),
    true,
    (m) => 'in ${m[1]}',
  ),
  // A month only with its year, or "… ayında" ("ekim" and "kasım" are also ordinary words).
  (
    _i('(?<![$_l])(${_trMonths.keys.join('|')})\\s+((?:19|20)\\d\\d)(?![$_l])', unicode: true),
    true,
    (m) => 'in ${_trMonth(m[1]!)} ${m[2]}',
  ),
  (
    _i('(?<![$_l])(${_trMonths.keys.join('|')})\\s+ay(?:ında|inda|ı|i)(?![$_l])', unicode: true),
    true,
    (m) => 'in ${_trMonth(m[1]!)}',
  ),
  // Picture.
  (
    _i('(?<![$_l])(\\d{2,3})\\s*kare\\s*(?:/\\s*sn|/\\s*saniye|saniye(?:de)?)(?![$_l])', unicode: true),
    true,
    (m) => '${m[1]} fps',
  ),
  (_word('ağır çekim|agir cekim|yavaş çekim|yavas cekim'), true, (_) => 'slow motion'),
  (
    _word('dikey(?:\\s+(?:format|video$_suffix|klip$_suffix))?'),
    true,
    (m) => _i('video|klip').hasMatch(m[0]!) ? 'vertical videos' : 'vertical',
  ),
  (
    _word('yatay(?:\\s+(?:format|video$_suffix|klip$_suffix))?'),
    true,
    (m) => _i('video|klip').hasMatch(m[0]!) ? 'landscape videos' : 'landscape',
  ),
  (_word('kare format'), true, (_) => 'square'),
  (_word('yüksek çözünürlük|yuksek cozunurluk'), true, (_) => 'HD'),
  // Sound.
  (_word('stereo|stereofonik'), true, (_) => 'stereo'),
  // Media types (with their endings).
  (_word('video$_suffix'), true, (_) => 'videos'),
  (_word('klip$_suffix|klib(?:i|e|in|ini|leri|lerini)'), true, (_) => 'clips'),
  (_word('fotoğraf$_suffix|fotograf$_suffix|resim$_suffix|resimler$_suffix'), true, (_) => 'photos'),
  (_word('ses kayd(?:ı|i|ları|lari)|müzik$_suffix|muzik$_suffix'), true, (_) => 'audio'),
  (_word('belge$_suffix|doküman$_suffix|dokuman$_suffix'), true, (_) => 'documents'),
  (_word('altyazı$_suffix|altyazi$_suffix'), true, (_) => 'captions'),
  (_word('grafik$_suffix'), true, (_) => 'graphics'),
  // Refining.
  (_i(r'^(?:sadece|yalnızca|yalnizca)\s+', unicode: true), false, (_) => 'only '),
  (_i(r'^(?:ayrıca|ayrica|bir de)\s+', unicode: true), false, (_) => 'also '),
  (_word('tarihi kaldır|tarihi kaldir|tarih olmadan'), true, (_) => 'without the date'),
  (_word('süreyi kaldır|sureyi kaldir'), true, (_) => 'without the duration'),
  (_word('çözünürlüğü kaldır|cozunurlugu kaldir'), true, (_) => 'without the resolution'),
];

/// Turkish words that only join the sentence; dropped once the text is clearly Turkish.
final _turkishFiller = (
  'bana tüm tum bütün butun hepsi bir ve ile olan olanlar içinde icinde içeren iceren lütfen lutfen için icin gibi mi mı var en çok cok tane şu su bu '
  'çekilen cekilen çekilmiş cekilmis yüklenen yuklenen eklenen'
).split(' ').toSet();

final _distinctive = _i(
  r'[çğıöşüİ]|(?<![\p{L}])(?:göster|goster|videolar|videoları|fotoğraf|fotograf|geçen|gecen|dakika|saniye|bugün|bugun|olan|ile|için|icin|içinde|bana|sadece|yalnızca)(?![\p{L}])',
  unicode: true,
);
bool looksTurkish(String text) => _distinctive.hasMatch(text);

/// Lower case as Turkish has it (I → ı, İ → i).
String _trLower(String s) => s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

/// How [a] is one letter off [b]: a letter replaced, two neighbours swapped, or one missing /
/// extra (Damerau distance 1); null when it is not.
String? slip(String a, String b) {
  if (a == b || (a.length - b.length).abs() > 1) return null;
  if (a.length == b.length) {
    final diff = [
      for (var i = 0; i < a.length; i++)
        if (a[i] != b[i]) i,
    ];
    if (diff.length == 1) return 'replaced';
    return diff.length == 2 && diff[1] == diff[0] + 1 && a[diff[0]] == b[diff[1]] && a[diff[1]] == b[diff[0]]
        ? 'swapped'
        : null;
  }
  final (short, long) = a.length < b.length ? (a, b) : (b, a);
  for (var i = 0; i < long.length; i++) {
    if (long.substring(0, i) + long.substring(i + 1) == short) return 'missing';
  }
  return null;
}

bool oneOff(String a, String b) => slip(a, b) != null;

/// A Turkish plural or case ending, folded (ı → i, ü → u).
final _turkishEnding = RegExp(r'^(?:lar|ler)?(?:i|u|in|un|da|de|ta|te|daki|deki|dan|den|tan|ten|a|e|ya|ye)?$');

/// Technical words that may be fixed anywhere: none of them is also an everyday word.
const _terms = [
  'videos',
  'video',
  'clips',
  'footage',
  'photos',
  'pictures',
  'images',
  'documents',
  'captions',
  'subtitles',
  'graphics',
  'vertical',
  'horizontal',
  'widescreen',
  'stereo',
  'surround',
  'yesterday',
  'videolar',
  'fotoğraf',
  'fotoğraflar',
  'dikey',
  'altyazı',
  'belgeler',
];

/// Time units: fixed only right after a number ("5 minuets" is 5 minutes).
const _units = ['seconds', 'second', 'minutes', 'minute', 'hours', 'dakika', 'saniye'];

String? _fixWord(String w, List<String> list) {
  final f = fold(w);
  if (f.length < 5 || list.any((t) => fold(t) == f)) return null;
  // A plural or singular of a term is a word of its own ("stereos"), not a typo; nor is a term
  // with a Turkish ending ("videoları", "videolarda").
  if (list.any((t) => f == '${fold(t)}s' || '${f}s' == fold(t))) return null;
  if (list.any((t) => f.startsWith(fold(t)) && _turkishEnding.hasMatch(f.substring(fold(t).length)))) return null;
  final stem = f.replaceFirst(RegExp(r'(lar|ler)?(i|u|in|un|da|de|ta|te|daki|deki|dan|den|tan|ten|a|e|ya|ye)?$'), '');
  final plural = RegExp(r'(lar|ler)$');
  if (stem != f && list.any((t) => fold(t).replaceFirst(plural, '') == stem.replaceFirst(plural, ''))) return null;
  final hits = list.where((t) => fold(t).length >= 5 && oneOff(f, fold(t))).toList();
  return hits.length == 1 ? hits.first : null;
}

/// How far typed words are from a name's parts: 0 exact, 1 one typing slip (a swapped,
/// missing or extra letter, in a part of five letters or more), more otherwise.
int _distance(List<String> typed, List<String> parts) {
  if (typed.length != parts.length) return 9;
  var sum = 0;
  for (var k = 0; k < typed.length; k++) {
    if (fold(typed[k]) == fold(parts[k])) continue;
    final kind = slip(fold(typed[k]), fold(parts[k]));
    sum += kind != null && kind != 'replaced' && parts[k].length >= 5 ? 1 : 2;
  }
  return sum;
}

/// [text] split into words and the spaces between them (words at even indexes).
List<String> _splitKeep(String text) {
  final out = <String>[];
  var at = 0;
  for (final m in RegExp(r'\s+').allMatches(text)) {
    out
      ..add(text.substring(at, m.start))
      ..add(m[0]!);
    at = m.end;
  }
  return out..add(text.substring(at));
}

/// A known person's name typed one letter off ("Maya Toress"): every name part four letters
/// or more, the whole name eight or more, one letter off in total, and nobody else as close.
String _fixNames(String text, List<AskPerson> people, List<Correction> corrections) {
  final named = [
    for (final p in people)
      if (p.name != null && p.name!.trim().isNotEmpty) p,
  ];
  if (named.isEmpty) return text;
  final exact = {for (final p in named) fold(p.name!)};
  final words = _splitKeep(text);
  final edge = RegExp(r'^[^\p{L}]+|[^\p{L}]+$', unicode: true);
  for (var i = 0; i < words.length; i += 2) {
    for (final p in named) {
      final parts = p.name!.trim().split(RegExp(r'\s+'));
      if (parts.any((x) => x.length < 4) || p.name!.replaceAll(RegExp(r'\s+'), '').length < 8) continue;
      final span = parts.length * 2 - 1;
      if (i + span > words.length) continue;
      final chunk = words.sublist(i, i + span);
      final typed = [
        for (var k = 0; k < chunk.length; k += 2) chunk[k],
      ];
      final clean = [for (final w in typed) w.replaceAll(edge, '')];
      if (exact.contains(fold(clean.join(' ')))) continue;
      if (_distance(clean, parts) != 1) continue;
      // Nobody else is as close.
      if (named.any((q) => q != p && _distance(clean, q.name!.trim().split(RegExp(r'\s+'))) <= 1)) continue;
      corrections.add((from: clean.join(' '), to: p.name!));
      for (var k = 0; k < parts.length; k++) {
        words[i + k * 2] = typed[k].replaceFirst(clean[k], parts[k]);
      }
    }
  }
  return words.join();
}

/// Turkish phrasing and certain typos, before a request is read. [exact] keeps what was typed
/// (no typo fixes; Turkish phrases are still understood).
({String text, List<Correction> corrections}) normalizeRequest(
  String input, {
  List<AskPerson> people = const [],
  bool exact = false,
}) {
  final corrections = <Correction>[];
  var text = input.trim();
  // Suffixes after an apostrophe belong to the name before them ("Trump'ın", "4K'da").
  text = text.replaceAllMapped(
    RegExp(r"([\p{L}\p{N}])['’](?:[\p{L}]{1,4})(?![\p{L}])", unicode: true),
    (m) => m[1]!,
  );

  if (!exact) {
    // Time units right after a number.
    text = text.replaceAllMapped(RegExp(r'(\d+\s*)([\p{L}]{5,})', unicode: true), (m) {
      final fix = _fixWord(m[2]!, _units);
      if (fix == null) return m[0]!;
      corrections.add((from: m[2]!, to: fix));
      return m[1]! + fix;
    });
    // Technical words anywhere.
    text = text.replaceAllMapped(RegExp(r'(?<![\p{L}\p{N}])([\p{L}]{5,})(?![\p{L}\p{N}])', unicode: true), (m) {
      final fix = _fixWord(m[1]!, _terms);
      if (fix == null) return m[0]!;
      corrections.add((from: m[1]!, to: fix));
      return fix;
    });
    text = _fixNames(text, people, corrections);
  }

  if (looksTurkish(text)) {
    for (final (re, all, to) in _turkish) {
      text = all ? text.replaceAllMapped(re, to) : text.replaceFirstMapped(re, to);
    }
    text = text
        .split(RegExp(r'\s+'))
        .where((w) => !_turkishFiller.contains(_trLower(w)))
        .join(' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
  return (text: text, corrections: corrections);
}
