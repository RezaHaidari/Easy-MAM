// Ask: search by describing what you want, in a conversation (the web's lib/ask/query.ts). A
// message is read into an [AskQuery] (who, what it looks like, what is said or written, and the
// picture and time filters); a follow-up refines the query before it instead of starting again.
//
// Everything here is pure and the same every time. The shape (`interpret(text, previous, context)
// → query`) is what a language model can take over later.

import 'package:intl/intl.dart';

import '../../../data/cloud/cloud_models.dart';
import '../../ai/logic/unicode.dart';
import '../../cloud/search/search_query.dart';
import 'json.dart';
import 'media.dart';

/// A person known to face recognition, as a query or command names them.
class PersonRef with JsonValue {
  const PersonRef({required this.id, required this.name});

  factory PersonRef.fromJson(AskJson j) => PersonRef(id: asInt(j['id']) ?? 0, name: asString(j['name']) ?? '');

  final int id;
  final String name;

  @override
  AskJson toJson() => {'id': id, 'name': name};
}

const _keep = Object();

/// What a message asks for.
class AskQuery with JsonValue {
  const AskQuery({
    this.media,
    this.type = MediaTab.all,
    this.scene = '',
    this.person,
    this.others,
    this.said,
    this.onScreen,
    this.res,
    this.fps,
    this.aspect,
    this.dur,
    this.size,
    this.created,
    this.updated,
    this.format,
    this.by,
    this.tag,
    this.ach,
  });

  factory AskQuery.fromJson(AskJson j) => AskQuery(
    media: j['media'] == null ? null : AskMedia.fromJson(asJson(j['media'])),
    type: MediaTab.byId(asString(j['type'])) ?? MediaTab.all,
    scene: asString(j['scene']) ?? '',
    person: j['person'] == null ? null : PersonRef.fromJson(asJson(j['person'])),
    others: j['others'] == null ? null : [for (final p in asList(j['others'])) PersonRef.fromJson(asJson(p))],
    said: asString(j['said']),
    onScreen: asString(j['onScreen']),
    res: asString(j['res']),
    fps: asString(j['fps']),
    aspect: asString(j['aspect']),
    dur: asString(j['dur']),
    size: asString(j['size']),
    created: asString(j['created']),
    updated: asString(j['updated']),
    format: asString(j['format']),
    by: asString(j['by']),
    tag: asString(j['tag']),
    ach: asInt(j['ach']),
  );

  /// A photo, video or audio file to search with ("clips like this").
  final AskMedia? media;
  final MediaTab type;

  /// What it shows, in the user's words: matched against the pictures and names.
  final String scene;

  /// A person known to face recognition.
  final PersonRef? person;

  /// More people who must be in it too ("Elif and Daniel together").
  final List<PersonRef>? others;

  /// Words spoken in it (transcript).
  final String? said;

  /// Words written in the picture (OCR).
  final String? onScreen;

  /// Picture class ("sd", "hd", "fhd", "uhd"): SD means below HD; the others mean "this or better".
  final String? res;
  final String? fps;
  final String? aspect;
  final String? dur;

  /// File size range in bytes, "min-max" (either side optional).
  final String? size;
  final String? created;
  final String? updated;
  final String? format;
  final String? by;
  final String? tag;

  /// Minimum audio channels.
  final int? ach;

  /// Every part by its web name (`keyof AskQuery`), with Dart values.
  Map<String, Object?> get fields => {
    'media': media,
    'type': type,
    'scene': scene,
    'person': person,
    'others': others,
    'said': said,
    'onScreen': onScreen,
    'res': res,
    'fps': fps,
    'aspect': aspect,
    'dur': dur,
    'size': size,
    'created': created,
    'updated': updated,
    'format': format,
    'by': by,
    'tag': tag,
    'ach': ach,
  };

  /// A query from [fields] (missing parts empty).
  factory AskQuery.fromFields(Map<String, Object?> f) => AskQuery(
    media: f['media'] as AskMedia?,
    type: f['type'] as MediaTab? ?? MediaTab.all,
    scene: f['scene'] as String? ?? '',
    person: f['person'] as PersonRef?,
    others: f['others'] as List<PersonRef>?,
    said: f['said'] as String?,
    onScreen: f['onScreen'] as String?,
    res: f['res'] as String?,
    fps: f['fps'] as String?,
    aspect: f['aspect'] as String?,
    dur: f['dur'] as String?,
    size: f['size'] as String?,
    created: f['created'] as String?,
    updated: f['updated'] as String?,
    format: f['format'] as String?,
    by: f['by'] as String?,
    tag: f['tag'] as String?,
    ach: f['ach'] as int?,
  );

  /// `{ ...q, ...patch }`: [patch] holds parts by their web name; a null value clears that part.
  AskQuery merge(Map<String, Object?> patch) => AskQuery.fromFields({...fields, ...patch});

  /// A copy; pass null to clear a nullable part.
  AskQuery copyWith({
    Object? media = _keep,
    MediaTab? type,
    String? scene,
    Object? person = _keep,
    Object? others = _keep,
    Object? said = _keep,
    Object? onScreen = _keep,
    Object? res = _keep,
    Object? fps = _keep,
    Object? aspect = _keep,
    Object? dur = _keep,
    Object? size = _keep,
    Object? created = _keep,
    Object? updated = _keep,
    Object? format = _keep,
    Object? by = _keep,
    Object? tag = _keep,
    Object? ach = _keep,
  }) => merge({
    if (!identical(media, _keep)) 'media': media,
    'type': ?type,
    'scene': ?scene,
    if (!identical(person, _keep)) 'person': person,
    if (!identical(others, _keep)) 'others': others,
    if (!identical(said, _keep)) 'said': said,
    if (!identical(onScreen, _keep)) 'onScreen': onScreen,
    if (!identical(res, _keep)) 'res': res,
    if (!identical(fps, _keep)) 'fps': fps,
    if (!identical(aspect, _keep)) 'aspect': aspect,
    if (!identical(dur, _keep)) 'dur': dur,
    if (!identical(size, _keep)) 'size': size,
    if (!identical(created, _keep)) 'created': created,
    if (!identical(updated, _keep)) 'updated': updated,
    if (!identical(format, _keep)) 'format': format,
    if (!identical(by, _keep)) 'by': by,
    if (!identical(tag, _keep)) 'tag': tag,
    if (!identical(ach, _keep)) 'ach': ach,
  });

  @override
  AskJson toJson() => compact({
    'media': media?.toJson(),
    'type': type.id,
    'scene': scene,
    'person': person?.toJson(),
    'others': others == null ? null : [for (final p in others!) p.toJson()],
    'said': said,
    'onScreen': onScreen,
    'res': res,
    'fps': fps,
    'aspect': aspect,
    'dur': dur,
    'size': size,
    'created': created,
    'updated': updated,
    'format': format,
    'by': by,
    'tag': tag,
    'ach': ach,
  });
}

const emptyAsk = AskQuery();

/// Someone face recognition knows.
class AskPerson with JsonValue {
  const AskPerson({required this.id, this.name, this.thumbnailFaceId, this.media});

  factory AskPerson.fromJson(AskJson j) => AskPerson(
    id: asInt(j['id']) ?? 0,
    name: asString(j['name']),
    thumbnailFaceId: asInt(j['thumbnailFaceId']),
    media: asInt(j['media']),
  );

  final int id;
  final String? name;

  /// The face that is their picture.
  final int? thumbnailFaceId;

  /// Media files they are found in.
  final int? media;

  @override
  AskJson toJson() => compact({'id': id, 'name': name, 'thumbnailFaceId': thumbnailFaceId, 'media': media});
}

/// What a message is read with.
class AskContext {
  const AskContext({this.people = const [], this.now, this.strict = false});

  final List<AskPerson> people;
  final DateTime? now;

  /// The Browse search box: only words that are plainly a filter are read as one. "Shots",
  /// "portrait" or "a sign …" stay words to search for, and speech needs its verb ("mentions …").
  final bool strict;
}

// ---------------------------------------------------------------- Words

RegExp _re(String source, {bool i = false, bool u = false}) => RegExp(source, caseSensitive: !i, unicode: u);

const _num = r'(\d+(?:[.,]\d+)?|an?|one|two|three|four|five|six|ten|fifteen|twenty|thirty|forty|fifty|sixty)';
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
double _number(String v) => _wordNumbers[jsLower(v)]?.toDouble() ?? jsNumber(v.replaceFirst(',', '.'));
const _timeUnit = r'(seconds?|secs?|s|minutes?|mins?|m|hours?|hrs?|h)';
final _hUnit = RegExp('^h', caseSensitive: false);
final _mUnit = RegExp('^m', caseSensitive: false);
double _seconds(String n, String unit) =>
    _number(n) * (_hUnit.hasMatch(unit) ? 3600 : (_mUnit.hasMatch(unit) ? 60 : 1));
const _sizeUnit = r'(bytes?|kb|kilobytes?|mb|megs?|megabytes?|gb|gigs?|gigabytes?|tb|terabytes?|pb|petabytes?)';
double _bytes(String n, String unit) => sizeBytes(_number(n), unit) ?? 0;

final _typeWords = <(RegExp, MediaTab)>[
  (_re(r'\b(videos?|clips?|footage|movies?|films?|shots?|scenes?|b-?roll)\b', i: true), MediaTab.video),
  (_re(r'\b(photos?|pictures?|images?|stills?|pics?|photographs?)\b', i: true), MediaTab.image),
  (_re(r'\b(audio|sounds?|music|songs?|tracks?|recordings?)\b', i: true), MediaTab.audio),
  (_re(r'\b(documents?|docs?|pdfs?|rundowns?|scripts?)\b', i: true), MediaTab.document),
  (_re(r'\b(graphics?|lower thirds?|cg)\b', i: true), MediaTab.graphics),
  (_re(r'\b(captions?|subtitles?)\b', i: true), MediaTab.caption),
];

/// The media words of a search box: "shots", "scenes", "music" or "scripts" are more often what
/// is searched for.
final _plainTypeWords = <(RegExp, MediaTab)>[
  (_re(r'\b(videos?|clips?|footage)\b', i: true), MediaTab.video),
  (_re(r'\b(photos?|pictures?|images?|photographs?)\b', i: true), MediaTab.image),
  (_re(r'\b(audio)\b', i: true), MediaTab.audio),
  (_re(r'\b(documents?|pdfs?)\b', i: true), MediaTab.document),
  (_re(r'\b(graphics?)\b', i: true), MediaTab.graphics),
  (_re(r'\b(captions?|subtitles?)\b', i: true), MediaTab.caption),
];

/// File formats read as a filter when typed on their own ("mxf", "mov files").
const formats = [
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
final Set<String> _filler =
    ('show me find search look looking for get give display list all any every the a an of with in on at from that '
            'which who whose are is was were files file items item assets asset media please and only just also plus '
            'now but some results ones those these where there here i want need can could you would like to by having '
            'has have than more less over under about around within between describe describing showing shows '
            "featuring feature containing contains contain appear appears appearing see seen where's something "
            "someone's its it this together both")
        .split(' ')
        .toSet();

bool isFiller(String word) => _filler.contains(jsLower(word));

final _ws = RegExp(r'\s+');
final _edgePunct = RegExp('^[,.;:!?"\'()]+|[,.;:!?"\'()]+\$');

/// The words that describe something once the filters are out: no filler, no punctuation.
List<String> describing(String rest) => [
  for (final w in rest.split(_ws))
    if (w.replaceAll(_edgePunct, '') case final word when word.isNotEmpty && !isFiller(word)) word,
];

String _ymd(DateTime d) => ymd(d);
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
    '(today|yesterday|this week|last week|this month|last month|this year|last year|(?:last|past|previous) '
    '(?:$_num )?(?:days?|weeks?|months?|years?)|(?:in |from |during |since )(?:19|20)\\d\\d|(?:in |from |during )'
    '(?:${_months.join('|')})(?: \\d{4})?)';

final _spanPhrase = RegExp('^(?:last|past|previous) $_num? ?(days?|weeks?|months?|years?)\$', caseSensitive: false);
final _yearPhrase = RegExp(r'^(in|from|during|since) (19\d\d|20\d\d)$');
final _monthPhrase = RegExp('^(?:in |from |during )(${_months.join('|')})(?: (\\d{4}))?\$');

/// "last month", "past 3 days", "in 2024" → a date filter value ("YYYY-MM-DD..YYYY-MM-DD").
String? _dateFrom(String phrase, DateTime now) {
  final p = jsLower(phrase).replaceAll(_ws, ' ').trim();
  // `setDate` keeps the whole part of the day it is given.
  DateTime day(num offset) => DateTime(now.year, now.month, (now.day + offset).truncate());
  final weekday = now.weekday - 1; // Days since Monday.
  if (p == 'today') return '${_ymd(now)}..${_ymd(now)}';
  if (p == 'yesterday') return '${_ymd(day(-1))}..${_ymd(day(-1))}';
  if (p == 'this week') return '${_ymd(day(-weekday))}..${_ymd(now)}';
  if (p == 'last week') {
    final back = weekday + 7;
    return '${_ymd(day(-back))}..${_ymd(day(-back + 6))}';
  }
  if (p == 'this month') return '${_ymd(DateTime(now.year, now.month))}..${_ymd(now)}';
  if (p == 'last month') {
    return '${_ymd(DateTime(now.year, now.month - 1))}..${_ymd(DateTime(now.year, now.month, 0))}';
  }
  if (p == 'this year') return '${now.year}-01-01..${_ymd(now)}';
  if (p == 'last year') return '${now.year - 1}-01-01..${now.year - 1}-12-31';
  final span = _spanPhrase.firstMatch(p);
  if (span != null) {
    final n = span[1] != null ? _number(span[1]!) : 1.0;
    final unit = span[2]!;
    final days = n * (unit.startsWith('w') ? 7 : (unit.startsWith('m') ? 30 : (unit.startsWith('y') ? 365 : 1)));
    return '${_ymd(day(-days))}..${_ymd(now)}';
  }
  final year = _yearPhrase.firstMatch(p);
  if (year != null) {
    return year[1] == 'since' ? '${year[2]}-01-01..${_ymd(now)}' : '${year[2]}-01-01..${year[2]}-12-31';
  }
  final month = _monthPhrase.firstMatch(p);
  if (month != null) {
    final m = _months.indexOf(month[1]!);
    final y = month[2] != null ? int.parse(month[2]!) : (m > now.month - 1 ? now.year - 1 : now.year);
    return '${_ymd(DateTime(y, m + 1))}..${_ymd(DateTime(y, m + 2, 0))}';
  }
  return null;
}

final _oe = RegExp('[øœ]');

/// Lower case without accents, so "yilmaz" finds "Yılmaz" and "muller" finds "Müller".
String fold(String s) =>
    jsLower(stripNfd(s))
        .replaceAll('ı', 'i')
        .replaceAll('ß', 'ss')
        .replaceAll(_oe, 'o')
        .replaceAll('ł', 'l')
        .replaceAll('đ', 'd');

final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

List<String> tokens(String s) => [
  for (final t in fold(s).split(_nonWord))
    if (t.isNotEmpty) t,
];

final _possessive = RegExp(r"'s\b", caseSensitive: false);

/// The person a text names: a full name first, else a unique first or last name of at least
/// three letters ("trump" for "Donald Trump"). Returns the folded words of the name that were
/// used.
({PersonRef person, List<String> words})? findPerson(String text, List<AskPerson> people) {
  final words = tokens(text.replaceAll(_possessive, ''));
  final named = [
    for (final p in people)
      if (p.name?.trim().isNotEmpty ?? false) PersonRef(id: p.id, name: p.name!),
  ];
  int at(List<String> seq) {
    for (var i = 0; i < words.length; i++) {
      var all = true;
      for (var j = 0; j < seq.length; j++) {
        if (i + j >= words.length || words[i + j] != seq[j]) {
          all = false;
          break;
        }
      }
      if (all) return i;
    }
    return -1;
  }

  // The name typed first ("Elif and Daniel": Elif), a full name before a first or last name alone.
  ({PersonRef person, List<String> words, int index})? best;
  for (final p in named) {
    final name = tokens(p.name);
    final index = name.isNotEmpty ? at(name) : -1;
    if (index >= 0 && (best == null || index < best.index)) best = (person: p, words: name, index: index);
  }
  if (best != null) return (person: best.person, words: best.words);
  final byPart = <String, List<PersonRef>>{};
  for (final p in named) {
    for (final part in tokens(p.name)) {
      if (part.length >= 3) byPart[part] = [...?byPart[part], p];
    }
  }
  for (final MapEntry(key: part, value: owners) in byPart.entries) {
    final index = words.indexOf(part);
    if (owners.length == 1 && index >= 0 && (best == null || index < best.index)) {
      best = (person: owners[0], words: [part], index: index);
    }
  }
  return best == null ? null : (person: best.person, words: best.words);
}

final _typing = RegExp(r"(?:^|[\s,(])((?:[\p{L}\p{N}'-]+\s)?[\p{L}\p{N}'-]+)$", unicode: true);
final _space = RegExp(r'\s');

/// Names to offer for the word being typed (at [caret]): people whose full name starts with the
/// last one or two words, or one of whose names starts with the last word. A single word needs
/// three letters, so "in" or "at" never pops anything up. Returns where the words are, to replace
/// them.
({int from, int to, List<AskPerson> items})? personSuggestions(
  String text,
  int caret,
  List<AskPerson> people, [
  int limit = 5,
]) {
  final before = text.substring(0, caret);
  // Only while typing a word: right after it, not after a space.
  final m = _typing.firstMatch(before);
  if (m == null) return null;
  // Someone whose full name is already there is not offered again.
  final typed = fold(before);
  final named = [
    for (final p in people)
      if ((p.name?.trim().isNotEmpty ?? false) && !typed.endsWith(fold(p.name!))) p,
  ];
  final fragment1 = m[1]!;
  final tries = fragment1.contains(' ') ? [fragment1, fragment1.split(_space).last] : [fragment1];
  for (final fragment in tries) {
    final lone = !fragment.contains(' ');
    final frag = fold(fragment);
    // One word needs three letters ("in", "at" never suggest anyone); two words, any length.
    if (frag.length < (lone ? 3 : 2)) continue;
    final hits = stableSorted(
      [
        for (final p in named)
          if (fold(p.name!) case final full when full != frag)
            if (full.startsWith(frag))
              (p: p, rank: 0)
            else if (lone && tokens(p.name!).any((w) => w.startsWith(frag)))
              (p: p, rank: 1),
      ],
      (a, b) => a.rank != b.rank
          ? a.rank - b.rank
          : (b.p.media ?? 0) != (a.p.media ?? 0)
          ? (b.p.media ?? 0) - (a.p.media ?? 0)
          : localeCompare(a.p.name!, b.p.name!),
    ).take(limit).toList();
    if (hits.isNotEmpty) {
      return (
        from: caret - fragment.length,
        to: caret,
        items: [
          for (final (:p, rank: _) in hits)
            AskPerson(id: p.id, name: p.name, thumbnailFaceId: p.thumbnailFaceId, media: p.media),
        ],
      );
    }
  }
  return null;
}

// ---------------------------------------------------------------- Filters

bool _truthy(Object? v) => v != null && v != '' && v != 0 && v != false;

/// Reads the filters out of [text]; returns them (parts by their web name, see [AskQuery.fields])
/// and the words that are left.
({Map<String, Object?> patch, String rest}) readFilters(String text, AskContext ctx) {
  final now = ctx.now ?? DateTime.now();
  final strict = ctx.strict;
  final patch = <String, Object?>{};
  var rest = ' $text ';
  void take(RegExp re, void Function(RegExpMatch m) fn) {
    var from = 0;
    while (true) {
      final m = from <= rest.length ? re.allMatches(rest, from).firstOrNull : null;
      if (m == null) break;
      fn(m);
      rest = '${rest.substring(0, m.start)} ${rest.substring(m.end)}';
      from = m.start;
    }
  }

  // What is said and what is written. In a request their words are read first, so they are never
  // taken for filters; a search box reads them last, so a filter after them is still a filter.
  void speech() {
    // Unquoted: "photos with text breaking news", "a sign that says exit", "the caption reads final score".
    if (!strict) {
      take(
        _re(
          r'\b(?:(?:with|showing|that shows|that has|having)\s+)?(?:the\s+|a\s+)?(?:text|caption|sign|banner|headline|lower third|on[- ]screen text|ticker|written)\s+(?:that\s+)?(?:saying\s+|says\s+|reading\s+|reads\s+|of\s+)?(?!(?:in|on|at|from|with|and|by)\s)'
          r"([\p{L}\p{N}'&-]+(?: [\p{L}\p{N}'&-]+){0,3}?)(?=\s*$|[,.;!?]| and | with | in | from | on | at | by )",
          i: true,
          u: true,
        ),
        (m) => patch['onScreen'] = m[1]!.replaceAll(RegExp(r"^'+|'+$"), '').trim(),
      );
    }
    // Quoted speech and on-screen text first: their words are not filters.
    final verbs = strict
        ? 'says?|saying|mentions?|mentioning|talks? about|talking about|speaking about'
        : 'says?|said|saying|mentions?|mentioning|talks? about|talking about|speaking about|quote';
    take(
      _re(
        '\\b(?:$verbs)\\s+(?:"([^"]+)"|“([^”]+)”|\'([^\']+)\'|'
        r"([\p{L}\p{N}'-]+(?: [\p{L}\p{N}'-]+){0,3}?)(?=\s*$|[,.;!?]| and | with | in | from | on ))",
        i: true,
        u: true,
      ),
      (m) => patch['said'] = (m[1] ?? m[2] ?? m[3] ?? m[4])!.trim(),
    );
    take(
      _re(
        r'\b(?:text|written|writing|caption|lower third|title|on[- ]screen(?: text)?|reads?|reading|sign(?: that)? says)\s+(?:"([^"]+)"|“([^”]+)”|'
        "'([^']+)')",
        i: true,
        u: true,
      ),
      (m) => patch['onScreen'] = (m[1] ?? m[2] ?? m[3])!.trim(),
    );
    take(
      _re(r'(?:"([^"]+)"|“([^”]+)”)\s+(?:on[- ]screen|in the picture|written)\b', i: true, u: true),
      (m) => patch['onScreen'] = (m[1] ?? m[2])!.trim(),
    );
    // "interviews about the economy", "a speech about climate": what is said.
    if (!_truthy(patch['said']) && !strict) {
      take(
        _re(
          r'(?<=\b(?:interviews?|speech(?:es)?|talks?|discussions?|conversations?|debates?|statements?|podcasts?|briefings?|press conferences?)\s)(?:about|on|regarding)\s+'
          r"([\p{L}\p{N}'-]+(?: [\p{L}\p{N}'-]+){0,3}?)(?=\s*$|[,.;!?]| and | with | in | from | by )",
          i: true,
          u: true,
        ),
        (m) => patch['said'] = m[1]!.replaceFirst(RegExp(r'^the\s+', caseSensitive: false), '').trim(),
      );
    }
    if (!_truthy(patch['said']) && !strict) {
      take(
        _re(
          r'\b(?:discuss(?:es|ing|ed)?|talking of|the words?|uses? the words?|says the words?)\s+(?:"([^"]+)"|“([^”]+)”|'
          r"([\p{L}\p{N}'-]+(?: [\p{L}\p{N}'-]+){0,3}?)(?=\s*$|[,.;!?]| and | with | in | from ))",
          i: true,
          u: true,
        ),
        (m) => patch['said'] = (m[1] ?? m[2] ?? m[3])!.trim(),
      );
    }
  }

  if (!strict) speech();

  // Who: named people ("Elif and Daniel together"); the first is the person, the rest must be there too.
  final found = <PersonRef>[];
  final possessiveEnd = RegExp(r"'s$", caseSensitive: false);
  final edges = RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true);
  final withEnd = RegExp(r'\b(?:with|featuring|showing)\s*$', caseSensitive: false);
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
        .split(_ws)
        .where((w) => !name.contains(fold(w.replaceFirst(possessiveEnd, '').replaceAll(edges, ''))))
        .join(' ')
        .replaceFirst(withEnd, '');
  }
  if (found.isNotEmpty) {
    patch['person'] = found[0];
    if (found.length > 1) {
      patch['others'] = found.sublist(1);
      rest = rest.replaceAll(_re(r'\b(?:together|both|at the same time|in the same shot)\b', i: true), ' ');
    }
  }

  // Sizes first: their units ("MB") must not be read as minutes.
  take(_re('\\bbetween $_num ?$_sizeUnit? and $_num ?$_sizeUnit\\b', i: true), (m) {
    final a = _bytes(m[1]!, m[2] ?? m[4]!), b = _bytes(m[3]!, m[4]!);
    patch['size'] = '${jsNum(a < b ? a : b)}-${jsNum(a < b ? b : a)}';
  });
  take(
    _re('\\b(?:bigger|larger|heavier|greater|more|over|above|at least)(?: than)? $_num ?$_sizeUnit\\b', i: true),
    (m) => patch['size'] = mergeSize(patch['size'] as String?, min: _bytes(m[1]!, m[2]!)),
  );
  take(
    _re('\\b(?:smaller|lighter|less|under|below|at most|up to)(?: than)? $_num ?$_sizeUnit\\b', i: true),
    (m) => patch['size'] = mergeSize(patch['size'] as String?, max: _bytes(m[1]!, m[2]!)),
  );

  // Durations.
  take(_re('\\bbetween $_num ?$_timeUnit? and $_num ?$_timeUnit\\b', i: true), (m) {
    final lo = _seconds(m[1]!, m[2] ?? m[4]!);
    final hi = _seconds(m[3]!, m[4]!);
    patch['dur'] = '${jsNum(lo < hi ? lo : hi)}-${jsNum(lo < hi ? hi : lo)}';
  });
  take(
    _re('\\b(?:longer|more|over|above|at least|greater)(?: than)? $_num[ -]?$_timeUnit\\b', i: true),
    (m) => patch['dur'] = '${jsNum(_seconds(m[1]!, m[2]!))}-',
  );
  take(
    _re('\\b(?:shorter|less|under|below|at most|within)(?: than)? $_num[ -]?$_timeUnit\\b', i: true),
    (m) => patch['dur'] = '-${jsNum(_seconds(m[1]!, m[2]!))}',
  );
  take(_re('\\b(?:about|around|roughly|approximately|~) ?$_num[ -]?$_timeUnit(?: long)?\\b', i: true), (m) {
    final s = _seconds(m[1]!, m[2]!);
    patch['dur'] = '${jsRound(s * 0.8)}-${jsRound(s * 1.2)}';
  });
  take(_re('\\b$_num[ -](?:seconds?|secs?|minutes?|mins?|hours?|hrs?)(?: long)?\\b', i: true), (m) {
    final unit = _re(r'(hours?|hrs?|minutes?|mins?|seconds?|secs?)', i: true).firstMatch(m[0]!)![1]!;
    final s = _seconds(m[1]!, unit);
    patch['dur'] = '${jsRound(s * 0.8)}-${jsRound(s * 1.2)}';
  });
  take(_re(r'\b(short|quick)\b(?= (?:clips?|videos?|shots?))', i: true), (_) => patch['dur'] = '-60');

  // Dates: created unless the words say updated.
  take(
    _re(
      '\\b(?:(created|uploaded|added|shot|recorded|filmed|updated|modified|changed|edited)\\s+)?$_datePhrase\\b',
      i: true,
    ),
    (m) {
      final value = _dateFrom(m[2]!, now);
      if (value == null) return;
      if (_re(r'^(updated|modified|changed|edited)$', i: true).hasMatch(m[1] ?? '')) {
        patch['updated'] = value;
      } else {
        patch['created'] = value;
      }
    },
  );

  // Picture.
  take(_re(r'\b(?:in )?(8k|4k|uhd|2160p?|ultra ?hd)\b', i: true), (_) => patch['res'] = 'uhd');
  take(_re(r'\b(?:in )?(full ?hd|fhd|1080[pi]?)\b', i: true), (_) => patch['res'] = 'fhd');
  take(_re(r'\b(?:in )?(hd|720p|high definition)\b', i: true), (_) => patch['res'] = 'hd');
  take(_re(r'\b(?:in )?(sd|576[pi]?|480[pi]?|standard definition)\b', i: true), (_) => patch['res'] = 'sd');
  take(
    _re(
      '\\b(?:at |in )?(${frameRates.map((f) => f.replaceAll('.', r'\.')).join('|')}) ?(?:fps|p|frames(?: per second| a second)?)\\b',
      i: true,
    ),
    (m) => patch['fps'] = m[1],
  );
  if (!strict) take(_re(r'\b(slow[ -]?motion|slow-mo|slowmo|high frame ?rate)\b', i: true), (_) => patch['fps'] = '50');
  // "Portrait", "square" and "landscape" are a shape in a request; in a search box only when they say so ("portrait video").
  String shape(String word, String sure) => strict ? '(?:$sure|$word(?= (?:format|video|aspect)))' : '(?:$word|$sure)';
  take(
    _re('\\b(?:in )?${shape('portrait', 'vertical|9:16')}(?: format| video| aspect(?: ratio)?)?\\b', i: true),
    (_) => patch['aspect'] = '9:16',
  );
  take(
    _re('\\b(?:in )?${shape('square', '1:1')}(?: format| aspect(?: ratio)?)?\\b', i: true),
    (_) => patch['aspect'] = '1:1',
  );
  take(
    _re(
      '\\b(?:in |with |with an? )?${shape('landscape', 'widescreen|horizontal|16:9|16x9')}(?: format| aspect(?: ratio)?)?\\b',
      i: true,
    ),
    (_) => patch['aspect'] = '16:9',
  );
  take(
    _re(r'\b(?:in |with |with an? )?(4:3|21:9|16:10)(?: format| aspect(?: ratio)?)?\b', i: true),
    (m) => patch['aspect'] = m[1],
  );
  take(_re(r'\baspect ratio\b', i: true), (_) {});

  // Sound.
  take(_re(r'\b(stereo)\b', i: true), (_) => patch['ach'] = 2);
  take(_re(r'\b(5\.1|surround)\b', i: true), (_) => patch['ach'] = 6);
  take(_re(r'\b(\d{1,2})[ -]?(?:audio )?(?:channels?|ch)\b', i: true), (m) => patch['ach'] = int.parse(m[1]!));

  // Who made it, tags, file format.
  take(_re(r'\b(?:uploaded|created|added|made) by ([\p{L}\p{N}._@-]+)', i: true, u: true), (m) => patch['by'] = m[1]);
  take(
    _re(r'\btagged(?: with| as)? (?:"([^"]+)"|([\p{L}\p{N}._-]+))|#([\p{L}\p{N}_-]+)', i: true, u: true),
    (m) => patch['tag'] = m[1] ?? m[2] ?? m[3],
  );
  take(_re('\\b(${formats.join('|')})\\b(?: files?)?', i: true), (m) => patch['format'] = jsLower(m[1]!));

  if (strict) speech();

  // Media type last: "video" in "4K video" is still the type.
  for (final (re, id) in strict ? _plainTypeWords : _typeWords) {
    take(re, (_) {
      final type = patch['type'] as MediaTab?;
      patch['type'] = type != null && type != id ? MediaTab.all : id;
    });
  }

  return (patch: patch, rest: rest.replaceAll(_ws, ' ').trim());
}

/// Parts of a query a follow-up can drop ("without the date", "any length").
final _droppable = <(RegExp, List<String>)>[
  (_re(r'\b(dates?|when|time ?frame|period|any time|anytime)\b', i: true), ['created', 'updated']),
  (_re(r'\b(duration|length|any length)\b', i: true), ['dur']),
  (_re(r'\b(file size|sizes?)\b', i: true), ['size']),
  (_re(r'\b(resolution|quality|any resolution|any quality)\b', i: true), ['res']),
  (_re(r'\b(types?|media type|any type|any media)\b', i: true), ['type']),
  (_re(r'\b(people|person|anyone|anybody|faces?)\b', i: true), ['person', 'others']),
  (_re(r'\b(frame ?rate|fps|any frame ?rate)\b', i: true), ['fps']),
  (_re(r'\b(aspect|ratio|orientation|any shape)\b', i: true), ['aspect']),
  (_re(r'\b(spoken|speech|said|words spoken)\b', i: true), ['said']),
  (_re(r'\b(text|on[- ]screen|written)\b', i: true), ['onScreen']),
  (_re(r'\b(format|formats?)\b', i: true), ['format']),
  (_re(r'\b(tags?)\b', i: true), ['tag']),
  (_re(r'\b(audio channels|channels|stereo|surround)\b', i: true), ['ach']),
  (_re(r'\b(description|scene|keywords?|words)\b', i: true), ['scene']),
];

/// "without the date", "remove 4K", "any length": the clause after the verb says what to drop.
final dropClause = _re(
  r'\b(?:without|remove|drop|forget|clear|ignore|exclude|no longer|any)\s+(?:the\s+)?(.+?)(?=$|[,.;]| and | but | then | only )',
  i: true,
);

/// What a removal clause names: parts of a query by their name ("the date", "resolution"), else
/// whatever the clause would have added ("4K", "photos"). `rest` is what names nothing.
({List<String> keys, String rest}) partsNamed(String clause, [AskContext ctx = const AskContext()]) {
  final keys = <String>{};
  var left = clause;
  for (final (re, parts) in _droppable) {
    if (re.hasMatch(clause)) {
      keys.addAll(parts);
      left = left.replaceAll(RegExp(re.pattern, caseSensitive: false), ' ');
    }
  }
  final (:patch, :rest) = readFilters(left, ctx);
  if (keys.isEmpty) keys.addAll(patch.keys);
  return (keys: keys.toList(), rest: rest);
}

final _startOver = _re(
  r'^(?:new search|start over|start again|reset|forget (?:that|it|everything)|something else)\b[,.:]?\s*',
  i: true,
);

/// Openers of a request of its own: with describing words it starts a new search.
final _newRequest = _re(
  r'^(?:show me|find(?: me)?|search(?: for)?|look(?:ing)? for|i want|i need|get me|give me|are there|do we have|any)\b',
  i: true,
);

/// Openers that keep the context and add to it ("also at night", "with a crowd", "in 4K").
final _keepOpener = _re(
  r'^(?:also|and|plus|with|but|without|in|at|on|from|during|for|shot|filmed|longer|shorter|under|over)\b',
  i: true,
);

/// Openers that only refine ("only 4K", "now under a minute").
final _refine = _re(
  r'^(?:(?:and|but|now|then|ok|okay)\b[,]?\s*)?(?:only|just|same(?: but)?|make it|change (?:it )?to|what about|how about|narrow (?:it )?(?:down )?to|filter (?:to|by)|limit (?:it )?to)\b[,:]?\s*',
  i: true,
);

class Interpretation {
  const Interpretation(this.query, {required this.refined});

  final AskQuery query;

  /// Whether the message refined the previous query (or started a new one).
  final bool refined;

  @override
  String toString() => 'Interpretation($query, refined: $refined)';
}

/// Turns a message into a query. With a [previous] query the message refines it: new filters are
/// added or replace the same kind, "without …" drops parts, and describing words are added to the
/// scene. A message that asks for something of its own ("show me drone shots at sunset") or says
/// "new search" starts again.
Interpretation interpret(String input, [AskQuery? previous, AskContext ctx = const AskContext()]) {
  var text = input.trim();
  var base = previous ?? emptyAsk;
  var refined = previous != null;
  if (_startOver.hasMatch(text)) {
    text = text.replaceFirst(_startOver, '');
    base = emptyAsk;
    refined = false;
  }
  text = text.replaceFirst(_refine, '');

  // "without the date", "remove 4K", "any length", "no people".
  var dropped = false;
  RegExpMatch? m;
  while (refined && (m = dropClause.firstMatch(text)) != null) {
    final match = m!;
    final (:keys, rest: _) = partsNamed(jsLower(match[0]!).startsWith('any') ? match[0]! : match[1]!, ctx);
    if (keys.isEmpty) break;
    base = base.merge({for (final k in keys) k: k == 'type' ? MediaTab.all : (k == 'scene' ? '' : null)});
    dropped = true;
    text = '${text.substring(0, match.start)} ${text.substring(match.end)}';
  }

  final (:patch, :rest) = readFilters(text, ctx);
  final words = describing(rest);
  // A follow-up refines only when it reads as a change to the answer before it: filters alone
  // ("only 4K", "images"), removals ("without the date"), or an opener that says so ("also …",
  // "with …", "only …"). New words of its own ("trump", "oreo"), another person, or a request
  // ("find …", "show me …") start a new search.
  final opener = _newRequest.hasMatch(text.trim());
  final person = patch['person'] as PersonRef?;
  final newPerson = person != null && person.id != base.person?.id;
  final keeps = dropped || _refine.hasMatch(input.trim()) || _keepOpener.hasMatch(input.trim());
  if (refined && (opener || (!keeps && (newPerson || words.isNotEmpty)))) {
    base = emptyAsk;
    refined = false;
  }
  // Refining adds describing words to the scene ("smiling" after "Maya in HD").
  final known = jsLower(base.scene).split(_ws).toSet();
  final scene = [base.scene, ...words.where((w) => !known.contains(jsLower(w)))].where((s) => s.isNotEmpty).join(' ');
  // One side of a size joins the other side given before ("bigger than 10 GB", then "smaller than 1 TB").
  final side = sizeRange(patch['size'] as String?);
  final size = side != null && base.size != null && (side.min == null || side.max == null)
      ? mergeSize(base.size, min: side.min, max: side.max)
      : patch['size'] as String?;
  return Interpretation(base.merge({...patch, 'size': ?size, 'scene': scene}), refined: refined);
}

// ---------------------------------------------------------------- Chips

enum AskChipKey {
  media,
  type,
  person,
  others,
  scene,
  said,
  onScreen,
  res,
  fps,
  aspect,
  dur,
  size,
  created,
  updated,
  format,
  by,
  tag,
  ach,
}

/// A part of the query, as a removable chip.
class AskChip {
  const AskChip(this.key, this.label);

  final AskChipKey key;
  final String label;

  @override
  bool operator ==(Object other) => other is AskChip && other.key == key && other.label == label;

  @override
  int get hashCode => Object.hash(key, label);

  @override
  String toString() => 'AskChip(${key.name}, $label)';
}

const _typeLabel = {
  MediaTab.all: 'All media',
  MediaTab.video: 'Video',
  MediaTab.image: 'Photos',
  MediaTab.audio: 'Audio',
  MediaTab.document: 'Documents',
  MediaTab.graphics: 'Graphics',
  MediaTab.caption: 'Captions',
};
const _resLabel = {'sd': 'SD', 'hd': 'HD or better', 'fhd': 'Full HD or better', 'uhd': '4K'};

String _clock(double s) => s >= 3600 && s % 3600 == 0
    ? '${jsNum(s / 3600)} h'
    : s >= 60 && s % 60 == 0
    ? '${jsNum(s / 60)} min'
    : s >= 60
    ? '${jsNum(jsRound(s / 6) / 10)} min'
    : '${jsNum(s)} s';

String _durationText(String dur) {
  final r = durationRange(dur);
  if (r == null) return dur;
  if (r.min != null && r.max != null) return '${_clock(r.min!)} – ${_clock(r.max!)}';
  if (r.min != null) return 'over ${_clock(r.min!)}';
  return 'under ${_clock(r.max ?? 0)}';
}

String _dateText(String value, String? locale) {
  final parts = value.split('..');
  final from = parts[0], to = parts.length > 1 ? parts[1] : '';
  String f(String s) {
    final d = DateTime.tryParse('${s}T00:00');
    if (d == null) return 'Invalid Date';
    try {
      return DateFormat.yMMMd(locale).format(d);
    } catch (_) {
      return DateFormat.yMMMd('en_US').format(d);
    }
  }

  if (from.isNotEmpty && to.isNotEmpty) return from == to ? f(from) : '${f(from)} – ${f(to)}';
  return from.isNotEmpty ? 'since ${f(from)}' : 'until ${f(to)}';
}

/// What the query searches for, as removable chips, in reading order (labels in English, as the
/// web; dates in [locale], else the default locale).
List<AskChip> askChips(AskQuery q, {String? locale}) => [
  if (q.media != null) AskChip(AskChipKey.media, q.media!.name),
  if (q.person != null) AskChip(AskChipKey.person, q.person!.name),
  if (q.others?.isNotEmpty ?? false) AskChip(AskChipKey.others, '+ ${q.others!.map((p) => p.name).join(', ')}'),
  if (q.scene.isNotEmpty) AskChip(AskChipKey.scene, '“${q.scene}”'),
  if (q.said?.isNotEmpty ?? false) AskChip(AskChipKey.said, 'says “${q.said}”'),
  if (q.onScreen?.isNotEmpty ?? false) AskChip(AskChipKey.onScreen, 'text “${q.onScreen}”'),
  if (q.type != MediaTab.all) AskChip(AskChipKey.type, _typeLabel[q.type]!),
  if (q.res?.isNotEmpty ?? false) AskChip(AskChipKey.res, _resLabel[q.res] ?? q.res!),
  if (q.aspect?.isNotEmpty ?? false)
    AskChip(AskChipKey.aspect, q.aspect == '9:16' ? 'Vertical 9:16' : (q.aspect == '1:1' ? 'Square' : q.aspect!)),
  if (q.fps?.isNotEmpty ?? false) AskChip(AskChipKey.fps, '${q.fps} fps'),
  if (q.dur?.isNotEmpty ?? false) AskChip(AskChipKey.dur, _durationText(q.dur!)),
  if (q.size?.isNotEmpty ?? false) AskChip(AskChipKey.size, _sizeLabel(q.size!)),
  if (q.created?.isNotEmpty ?? false) AskChip(AskChipKey.created, _dateText(q.created!, locale)),
  if (q.updated?.isNotEmpty ?? false) AskChip(AskChipKey.updated, 'changed ${_dateText(q.updated!, locale)}'),
  if (q.ach != null && q.ach != 0)
    AskChip(AskChipKey.ach, q.ach == 2 ? 'Stereo' : (q.ach == 6 ? '5.1' : '${q.ach}+ channels')),
  if (q.format?.isNotEmpty ?? false) AskChip(AskChipKey.format, jsUpper(q.format!)),
  if (q.tag?.isNotEmpty ?? false) AskChip(AskChipKey.tag, '#${q.tag}'),
  if (q.by?.isNotEmpty ?? false) AskChip(AskChipKey.by, 'by ${q.by}'),
];

/// The query without one chip's part.
AskQuery withoutChip(AskQuery q, AskChipKey key) {
  if (key == AskChipKey.type) return q.copyWith(type: MediaTab.all);
  // Without the person, the next one named takes their place.
  if (key == AskChipKey.person && (q.others?.isNotEmpty ?? false)) {
    final rest = q.others!.sublist(1);
    return q.copyWith(person: q.others!.first, others: rest.isNotEmpty ? rest : null);
  }
  if (key == AskChipKey.scene) return q.copyWith(scene: '');
  return q.merge({key.name: null});
}

/// Nothing to search for yet.
bool isEmptyAsk(AskQuery q) => askChips(q).isEmpty;

// ---------------------------------------------------------------- Sizes (the web's lib/search/state.ts)

/// A size filter ("min-max" in bytes) as numbers.
({double? min, double? max})? sizeRange(String? size) {
  if (size == null || size.isEmpty) return null;
  final m = RegExp(r'^(\d+)?-(\d+)?$').firstMatch(size);
  if (m == null || (m[1] == null && m[2] == null)) return null;
  return (min: m[1] != null ? double.parse(m[1]!) : null, max: m[2] != null ? double.parse(m[2]!) : null);
}

/// "10", "gb" → bytes (decimal units, as storage is sold); null for an unknown unit.
double? sizeBytes(double amount, String unit) {
  final first = jsLower(unit.trim());
  final power = first.isEmpty ? -1 : const ['b', 'k', 'm', 'g', 't', 'p'].indexOf(first[0]);
  if (power < 0 || !amount.isFinite || amount < 0) return null;
  var scale = 1.0;
  for (var i = 0; i < power; i++) {
    scale *= 1000;
  }
  return jsRound(amount * scale).toDouble();
}

/// Joins a new bound into a size range: "bigger than 10 GB" then "smaller than 1 TB" is one range.
String mergeSize(String? current, {double? min, double? max}) {
  final now = sizeRange(current);
  var lo = min ?? now?.min;
  var hi = max ?? now?.max;
  // A bound that contradicts the other side replaces it ("under 1 GB" after "over 10 GB").
  if (lo != null && hi != null && lo > hi) {
    if (min != null && max == null) {
      hi = null;
    } else if (max != null && min == null) {
      lo = null;
    } else {
      (lo, hi) = (hi, lo);
    }
  }
  return '${lo == null ? '' : jsNum(lo)}-${hi == null ? '' : jsNum(hi)}';
}

/// 10 GB, 1.5 TB: decimal units, as storage is sold.
String _bytesLabel(double n) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  var v = n;
  var i = 0;
  while (v >= 1000 && i < units.length - 1) {
    v /= 1000;
    i++;
  }
  return '${jsNum(double.parse(v.toStringAsFixed(v < 10 && i > 0 ? 1 : 0)))} ${units[i]}';
}

String _sizeLabel(String size) {
  final r = sizeRange(size);
  if (r == null) return size;
  if (r.min != null && r.max != null) return '${_bytesLabel(r.min!)} – ${_bytesLabel(r.max!)}';
  if (r.min != null) return 'over ${_bytesLabel(r.min!)}';
  return 'under ${_bytesLabel(r.max!)}';
}

// ---------------------------------------------------------------- Filters on results

/// The structured filters of a query, for the server's filtered search (`Asset/getAssetList3`).
/// The app's [SearchState] has no file size: [askStructuredBody] adds it.
SearchState structuredState(AskQuery q) => SearchState(
  type: q.type,
  dur: q.dur,
  fps: q.fps,
  aspect: q.aspect,
  created: q.created,
  updated: q.updated,
  format: q.format,
  by: q.by,
  tag: q.tag,
  ach: q.ach,
);

String _bodyNumber(num n) {
  if (n == n.roundToDouble()) return '${n.toInt()}';
  return jsNum(n);
}

/// The body of the filtered search for a query with nothing to search but filters, as the web's
/// `runAsk` sends it: the structured filters, the file size, "HD" as HD or better, and a frame rate
/// with its NTSC twin (60 → 59.94).
Map<String, Object?> askStructuredBody(AskQuery q, {DateTime? now}) {
  final body = structuredBody(structuredState(q), now: now);
  final size = sizeRange(q.size);
  if (size?.min case final min?) body['file_size_min'] = _bodyNumber(min);
  if (size?.max case final max?) body['file_size_max'] = _bodyNumber(max);
  if (q.res != null) {
    if (q.res == 'sd') {
      body['height_max'] = '719';
    } else {
      body['height_min'] = '${const {'hd': 720, 'fhd': 1080, 'uhd': 2160}[q.res]}';
    }
  }
  if (q.fps != null) {
    final fps = jsNumber(q.fps!);
    body['fps_min'] = jsNum(fps - 0.1);
    body['fps_max'] = jsNum(fps + 0.1);
  }
  return body;
}

const _resMin = {'sd': 0, 'hd': 720, 'fhd': 1080, 'uhd': 2160};
const _graphics = {'CG_Item', 'VGX', 'VMY'};

double? _ratioOf(String aspect) {
  final parts = aspect.split(':');
  final w = jsNumber(parts[0]);
  final h = parts.length > 1 ? jsNumber(parts[1]) : double.nan;
  return w > 0 && h > 0 ? w / h : null;
}

/// The server's type of an asset ("Video", "Image", "CG_Item" …).
String assetType(CloudAsset a) {
  final raw = a.raw['type'];
  if (raw is String && raw.isNotEmpty) return raw;
  return switch (a.kind) {
    CloudMediaKind.video => 'Video',
    CloudMediaKind.image => 'Image',
    CloudMediaKind.audio => 'Audio',
    CloudMediaKind.other => '',
  };
}

/// Whether an asset satisfies the query's filters, checked here for results of searches that do
/// not filter on the server (text, visual and face search). Tags cannot be checked here.
bool passesFilters(CloudAsset a, AskQuery q, [DateTime? now]) {
  final type = assetType(a);
  final format = a.details.format.isNotEmpty ? a.details.format : null;
  if (q.type != MediaTab.all) {
    if (q.type == MediaTab.graphics
        ? !(_graphics.contains(type) || (format != null && jsLower(format) == 'vmy'))
        : type != q.type.apiType) {
      return false;
    }
  }
  if (q.res != null) {
    final small = a.width > 0 ? (a.height < a.width ? a.height : a.width) : a.height;
    final height = small > 0 ? small : a.height;
    if (height <= 0) return false;
    if (q.res == 'sd' ? height >= 720 : height < (_resMin[q.res] ?? 0) - 8) return false;
  }
  if (q.aspect?.isNotEmpty ?? false) {
    final target = _ratioOf(q.aspect!);
    final ratio = a.width > 0 && a.height > 0
        ? a.width / a.height
        : (a.details.aspect.isNotEmpty ? _ratioOf(a.details.aspect) : null);
    if (target == null || ratio == null || (ratio - target).abs() / target > 0.04) return false;
  }
  // 60 also finds 59.94, 30 finds 29.97 and 24 finds 23.976.
  if ((q.fps?.isNotEmpty ?? false) && !(a.fps > 0 && (a.fps - jsNumber(q.fps!)).abs() < 0.1)) return false;
  if (q.dur?.isNotEmpty ?? false) {
    final r = durationRange(q.dur);
    final s = a.durationSec;
    if (r?.min != null && s < r!.min!) return false;
    if (r?.max != null && s > r!.max!) return false;
  }
  if (q.size?.isNotEmpty ?? false) {
    final r = sizeRange(q.size);
    final bytes = a.size;
    if (r?.min != null && bytes < r!.min!) return false;
    if (r?.max != null && bytes > r!.max!) return false;
  }
  for (final (value, date) in [(q.created, a.created), (q.updated, a.details.updated)]) {
    if (value == null || value.isEmpty) continue;
    final r = dateRange(value, now ?? DateTime.now());
    final day = date != null ? _ymd(date.toLocal()) : '';
    if (day.isEmpty ||
        (r?.from != null && day.compareTo(r!.from!) < 0) ||
        (r?.to != null && day.compareTo(r!.to!) > 0)) {
      return false;
    }
  }
  if ((q.format?.isNotEmpty ?? false) &&
      ![format, a.extension].any((f) => f != null && jsLower(f).replaceFirst(RegExp(r'^\.'), '') == q.format)) {
    return false;
  }
  if ((q.by?.isNotEmpty ?? false) && !jsLower(a.details.createdBy).contains(jsLower(q.by!))) return false;
  if ((q.ach ?? 0) != 0 && !(a.details.audioChannels >= q.ach!)) return false;
  return true;
}
