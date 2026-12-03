// Find can act as well as search (the web's lib/ask/command.ts): "tag these as election", "mark
// 1:20 as goal", "cut 0:10–0:25", "trim where she says 'welcome'", "rotate it left", "bunları
// 'seçim' olarak etiketle".
//
// [readCommand] reads a message into an [AskCommand] (what to do, to which results, when in the
// media), or returns null when the message is a search. It is pure and rule-based, like the
// search reader, and strict on purpose: a message is a command only when it starts (English) or
// ends (Turkish) with an action verb, so "black and white photos" or "clips of the cup final" stay
// searches. What it cannot be sure of (which results, the time, a name) is left open for the
// action card to ask.

import '../../ai/logic/unicode.dart';
import 'json.dart';
import 'language.dart';
import 'query.dart';

enum AskLang {
  en,
  tr;

  static AskLang? byId(String? id) => values.where((l) => l.name == id).firstOrNull;
}

// ---------------------------------------------------------------- Targets

/// Which results an action is for. [AutoTarget]: the selection, else the open result, else all
/// results.
sealed class CommandTarget with JsonValue {
  const CommandTarget();

  const factory CommandTarget.auto() = AutoTarget;
  const factory CommandTarget.this_() = ThisTarget;
  const factory CommandTarget.results() = ResultsTarget;
  const factory CommandTarget.selected() = SelectedTarget;
  const factory CommandTarget.nth(int index) = NthTarget;
  const factory CommandTarget.first(int count) = FirstTarget;

  factory CommandTarget.fromJson(AskJson j) => switch (asString(j['kind'])) {
    'this' => const ThisTarget(),
    'results' => const ResultsTarget(),
    'selected' => const SelectedTarget(),
    'nth' => NthTarget(asInt(j['index']) ?? 0),
    'first' => FirstTarget(asInt(j['count']) ?? 1),
    _ => const AutoTarget(),
  };

  /// "auto", "this", "results", "selected", "nth", "first".
  String get kind;

  @override
  AskJson toJson() => {'kind': kind};
}

class AutoTarget extends CommandTarget {
  const AutoTarget();
  @override
  String get kind => 'auto';
}

class ThisTarget extends CommandTarget {
  const ThisTarget();
  @override
  String get kind => 'this';
}

class ResultsTarget extends CommandTarget {
  const ResultsTarget();
  @override
  String get kind => 'results';
}

class SelectedTarget extends CommandTarget {
  const SelectedTarget();
  @override
  String get kind => 'selected';
}

/// One result by its place (0 is the first; −1 the last).
class NthTarget extends CommandTarget {
  const NthTarget(this.index);
  final int index;
  @override
  String get kind => 'nth';
  @override
  AskJson toJson() => {'kind': kind, 'index': index};
}

/// The first [count] results.
class FirstTarget extends CommandTarget {
  const FirstTarget(this.count);
  final int count;
  @override
  String get kind => 'first';
  @override
  AskJson toJson() => {'kind': kind, 'count': count};
}

// ---------------------------------------------------------------- Times

/// A moment: seconds, a timecode with frames (read with the clip's frame rate), or the player's
/// position.
sealed class CommandTime with JsonValue {
  const CommandTime();

  factory CommandTime.fromJson(AskJson j) => switch (asString(j['kind'])) {
    'tc' => TcTime(asString(j['value']) ?? ''),
    'here' => const HereTime(),
    _ => AtTime(asDouble(j['seconds']) ?? 0),
  };

  /// "at", "tc", "here".
  String get kind;
}

class AtTime extends CommandTime {
  const AtTime(this.seconds);
  final double seconds;
  @override
  String get kind => 'at';
  @override
  AskJson toJson() => {'kind': kind, 'seconds': seconds};
}

class TcTime extends CommandTime {
  const TcTime(this.value);
  final String value;
  @override
  String get kind => 'tc';
  @override
  AskJson toJson() => {'kind': kind, 'value': value};
}

class HereTime extends CommandTime {
  const HereTime();
  @override
  String get kind => 'here';
  @override
  AskJson toJson() => {'kind': kind};
}

sealed class CommandSpan with JsonValue {
  const CommandSpan();

  factory CommandSpan.fromJson(AskJson j) => switch (asString(j['kind'])) {
    'head' => HeadSpan(asDouble(j['seconds']) ?? 0),
    'tail' => TailSpan(asDouble(j['seconds']) ?? 0),
    'around' => AroundSpan(CommandTime.fromJson(asJson(j['at'])), asDouble(j['seconds']) ?? 0),
    _ => RangeSpan(CommandTime.fromJson(asJson(j['from'])), CommandTime.fromJson(asJson(j['to']))),
  };

  /// "range", "head", "tail", "around".
  String get kind;
}

class RangeSpan extends CommandSpan {
  const RangeSpan(this.from, this.to);
  final CommandTime from;
  final CommandTime to;
  @override
  String get kind => 'range';
  @override
  AskJson toJson() => {'kind': kind, 'from': from.toJson(), 'to': to.toJson()};
}

/// The first [seconds] of the clip.
class HeadSpan extends CommandSpan {
  const HeadSpan(this.seconds);
  final double seconds;
  @override
  String get kind => 'head';
  @override
  AskJson toJson() => {'kind': kind, 'seconds': seconds};
}

/// The last [seconds] of the clip (the absolute value).
class TailSpan extends CommandSpan {
  const TailSpan(this.seconds);
  final double seconds;
  @override
  String get kind => 'tail';
  @override
  AskJson toJson() => {'kind': kind, 'seconds': seconds};
}

/// [seconds] either side of [at].
class AroundSpan extends CommandSpan {
  const AroundSpan(this.at, this.seconds);
  final CommandTime at;
  final double seconds;
  @override
  String get kind => 'around';
  @override
  AskJson toJson() => {'kind': kind, 'at': at.toJson(), 'seconds': seconds};
}

/// Where something happens in each clip: words said, text in the picture, a person, or what the
/// search found.
class MomentSpec with JsonValue {
  const MomentSpec({this.said, this.text, this.person, this.found = false});

  factory MomentSpec.fromJson(AskJson j) => MomentSpec(
    said: asString(j['said']),
    text: asString(j['text']),
    person: j['person'] == null ? null : PersonRef.fromJson(asJson(j['person'])),
    found: asBool(j['found']) ?? false,
  );

  final String? said;
  final String? text;
  final PersonRef? person;
  final bool found;

  @override
  AskJson toJson() => compact({'said': said, 'text': text, 'person': person?.toJson(), 'found': found ? true : null});
}

const _keep = Object();

/// Changes to a picture.
class ImageEdit with JsonValue {
  const ImageEdit({
    this.turns,
    this.flipH,
    this.flipV,
    this.aspect,
    this.brightness,
    this.contrast,
    this.saturation,
    this.grayscale,
  });

  factory ImageEdit.fromJson(AskJson j) => ImageEdit(
    turns: asInt(j['turns']),
    flipH: asBool(j['flipH']),
    flipV: asBool(j['flipV']),
    aspect: asString(j['aspect']),
    brightness: asInt(j['brightness']),
    contrast: asInt(j['contrast']),
    saturation: asInt(j['saturation']),
    grayscale: asBool(j['grayscale']),
  );

  /// Quarter turns clockwise (1–3).
  final int? turns;
  final bool? flipH;
  final bool? flipV;

  /// A crop shape of the image editor ("1:1", "16:9", "9:16", "4:5", "3:2").
  final String? aspect;

  /// −100…100
  final int? brightness;
  final int? contrast;
  final int? saturation;
  final bool? grayscale;

  bool get isEmpty => toJson().isEmpty;

  ImageEdit copyWith({
    Object? turns = _keep,
    Object? flipH = _keep,
    Object? flipV = _keep,
    Object? aspect = _keep,
    Object? brightness = _keep,
    Object? contrast = _keep,
    Object? saturation = _keep,
    Object? grayscale = _keep,
  }) => ImageEdit(
    turns: identical(turns, _keep) ? this.turns : turns as int?,
    flipH: identical(flipH, _keep) ? this.flipH : flipH as bool?,
    flipV: identical(flipV, _keep) ? this.flipV : flipV as bool?,
    aspect: identical(aspect, _keep) ? this.aspect : aspect as String?,
    brightness: identical(brightness, _keep) ? this.brightness : brightness as int?,
    contrast: identical(contrast, _keep) ? this.contrast : contrast as int?,
    saturation: identical(saturation, _keep) ? this.saturation : saturation as int?,
    grayscale: identical(grayscale, _keep) ? this.grayscale : grayscale as bool?,
  );

  @override
  AskJson toJson() => compact({
    'turns': turns,
    'flipH': flipH,
    'flipV': flipV,
    'aspect': aspect,
    'brightness': brightness,
    'contrast': contrast,
    'saturation': saturation,
    'grayscale': grayscale,
  });
}

// ---------------------------------------------------------------- Actions

enum CommandKind {
  tag,
  untag,
  marker,
  trim,
  cut,
  image,
  rate,
  open,
  download,
  share,
  // Work: managing the media.
  move,
  delete,
  field,
  rename,
  label,
  bookmark,
  proxy,
  sheet,
  csv,
  transfer,
  // Work: reading and writing with the clip's words (on this device).
  summarize,
  translate,
  suggest,
  chapters;

  static CommandKind? byId(String? id) => values.where((k) => k.name == id).firstOrNull;
}

enum CutOutput { asset, file }

enum TranslateWhat { transcript, ocr, title, description }

enum SuggestWhat { tags, title, description }

/// Actions that read or write words (summaries, translations, suggestions): an answer, not a change.
const assistKinds = {CommandKind.summarize, CommandKind.translate, CommandKind.suggest, CommandKind.chapters};

/// What a command does.
sealed class CommandAction with JsonValue {
  const CommandAction();

  factory CommandAction.fromJson(AskJson j) {
    CommandTime? time(Object? v) => v == null ? null : CommandTime.fromJson(asJson(v));
    CommandSpan? span(Object? v) => v == null ? null : CommandSpan.fromJson(asJson(v));
    MomentSpec? moments(Object? v) => v == null ? null : MomentSpec.fromJson(asJson(v));
    return switch (CommandKind.byId(asString(j['kind']))) {
      CommandKind.untag => UntagAction(asStrings(j['tags'])),
      CommandKind.marker => MarkerAction(asString(j['name']) ?? '', at: time(j['at']), moments: moments(j['moments'])),
      CommandKind.trim => TrimAction(asString(j['name']) ?? '', span: span(j['span']), moments: moments(j['moments'])),
      CommandKind.cut => CutAction(
        asString(j['name']) ?? '',
        span: span(j['span']),
        moments: moments(j['moments']),
        output: asString(j['output']) == 'file' ? CutOutput.file : CutOutput.asset,
        share: asBool(j['share']) ?? false,
      ),
      CommandKind.image => ImageAction(ImageEdit.fromJson(asJson(j['edit']))),
      CommandKind.rate => RateAction(asInt(j['stars'])),
      CommandKind.open => OpenAction(at: time(j['at'])),
      CommandKind.download => const DownloadAction(),
      CommandKind.share => const ShareAction(),
      CommandKind.move => MoveAction(asString(j['folder']) ?? '', copy: asBool(j['copy']) ?? false),
      CommandKind.delete => const DeleteAction(),
      CommandKind.field => FieldAction(asString(j['field']) ?? '', asString(j['value'])),
      CommandKind.rename => RenameAction(asString(j['pattern']) ?? ''),
      CommandKind.label => LabelAction(asString(j['color'])),
      CommandKind.bookmark => BookmarkAction(on: asBool(j['on']) ?? true),
      CommandKind.proxy => const ProxyAction(),
      CommandKind.sheet => const SheetAction(),
      CommandKind.csv => const CsvAction(),
      CommandKind.transfer => const TransferAction(),
      CommandKind.summarize => const SummarizeAction(),
      CommandKind.translate => TranslateAction(
        TranslateWhat.values.where((w) => w.name == asString(j['what'])).firstOrNull ?? TranslateWhat.transcript,
        asString(j['to']),
      ),
      CommandKind.suggest => SuggestAction(
        SuggestWhat.values.where((w) => w.name == asString(j['what'])).firstOrNull ?? SuggestWhat.tags,
      ),
      CommandKind.chapters => ChaptersAction(key: asBool(j['key']) ?? false),
      CommandKind.tag || null => TagAction(asStrings(j['tags'])),
    };
  }

  CommandKind get kind;

  @override
  AskJson toJson() => {'kind': kind.name};
}

class TagAction extends CommandAction {
  const TagAction(this.tags);
  final List<String> tags;
  @override
  CommandKind get kind => CommandKind.tag;
  @override
  AskJson toJson() => {'kind': kind.name, 'tags': tags};
}

class UntagAction extends CommandAction {
  const UntagAction(this.tags);
  final List<String> tags;
  @override
  CommandKind get kind => CommandKind.untag;
  @override
  AskJson toJson() => {'kind': kind.name, 'tags': tags};
}

class MarkerAction extends CommandAction {
  const MarkerAction(this.name, {this.at, this.moments});
  final String name;
  final CommandTime? at;
  final MomentSpec? moments;
  @override
  CommandKind get kind => CommandKind.marker;
  MarkerAction copyWith({String? name}) => MarkerAction(name ?? this.name, at: at, moments: moments);
  @override
  AskJson toJson() => compact({'kind': kind.name, 'name': name, 'at': at?.toJson(), 'moments': moments?.toJson()});
}

class TrimAction extends CommandAction {
  const TrimAction(this.name, {this.span, this.moments});
  final String name;
  final CommandSpan? span;
  final MomentSpec? moments;
  @override
  CommandKind get kind => CommandKind.trim;
  TrimAction copyWith({String? name}) => TrimAction(name ?? this.name, span: span, moments: moments);
  @override
  AskJson toJson() => compact({'kind': kind.name, 'name': name, 'span': span?.toJson(), 'moments': moments?.toJson()});
}

class CutAction extends CommandAction {
  const CutAction(this.name, {this.span, this.moments, this.output = CutOutput.asset, this.share = false});
  final String name;
  final CommandSpan? span;
  final MomentSpec? moments;
  final CutOutput output;

  /// "… and share a link": the new clip gets a public link.
  final bool share;
  @override
  CommandKind get kind => CommandKind.cut;
  CutAction copyWith({String? name}) =>
      CutAction(name ?? this.name, span: span, moments: moments, output: output, share: share);
  @override
  AskJson toJson() => compact({
    'kind': kind.name,
    'name': name,
    'span': span?.toJson(),
    'moments': moments?.toJson(),
    'output': output.name,
    'share': share ? true : null,
  });
}

class ImageAction extends CommandAction {
  const ImageAction(this.edit);
  final ImageEdit edit;
  @override
  CommandKind get kind => CommandKind.image;
  @override
  AskJson toJson() => {'kind': kind.name, 'edit': edit.toJson()};
}

/// Stars (0–5); null clears the rating.
class RateAction extends CommandAction {
  const RateAction(this.stars);
  final int? stars;
  @override
  CommandKind get kind => CommandKind.rate;
  @override
  AskJson toJson() => {'kind': kind.name, 'stars': stars};
}

class OpenAction extends CommandAction {
  const OpenAction({this.at});
  final CommandTime? at;
  @override
  CommandKind get kind => CommandKind.open;
  @override
  AskJson toJson() => compact({'kind': kind.name, 'at': at?.toJson()});
}

class DownloadAction extends CommandAction {
  const DownloadAction();
  @override
  CommandKind get kind => CommandKind.download;
}

class ShareAction extends CommandAction {
  const ShareAction();
  @override
  CommandKind get kind => CommandKind.share;
}

class MoveAction extends CommandAction {
  const MoveAction(this.folder, {required this.copy});
  final String folder;
  final bool copy;
  @override
  CommandKind get kind => CommandKind.move;
  @override
  AskJson toJson() => {'kind': kind.name, 'folder': folder, 'copy': copy};
}

class DeleteAction extends CommandAction {
  const DeleteAction();
  @override
  CommandKind get kind => CommandKind.delete;
}

/// A field: "description", or a metadata field by its name; a null [value] clears it.
class FieldAction extends CommandAction {
  const FieldAction(this.field, this.value);
  final String field;
  final String? value;
  @override
  CommandKind get kind => CommandKind.field;
  @override
  AskJson toJson() => {'kind': kind.name, 'field': field, 'value': value};
}

/// A new name; `{n}` numbers them, `{name}` keeps the old one ("Election {n}").
class RenameAction extends CommandAction {
  const RenameAction(this.pattern);
  final String pattern;
  @override
  CommandKind get kind => CommandKind.rename;
  @override
  AskJson toJson() => {'kind': kind.name, 'pattern': pattern};
}

/// A colour label ("red", "orange", "yellow", "green", "blue", "purple", "grey"); null clears it.
class LabelAction extends CommandAction {
  const LabelAction(this.color);
  final String? color;
  @override
  CommandKind get kind => CommandKind.label;
  @override
  AskJson toJson() => {'kind': kind.name, 'color': color};
}

class BookmarkAction extends CommandAction {
  const BookmarkAction({required this.on});
  final bool on;
  @override
  CommandKind get kind => CommandKind.bookmark;
  @override
  AskJson toJson() => {'kind': kind.name, 'on': on};
}

class ProxyAction extends CommandAction {
  const ProxyAction();
  @override
  CommandKind get kind => CommandKind.proxy;
}

class SheetAction extends CommandAction {
  const SheetAction();
  @override
  CommandKind get kind => CommandKind.sheet;
}

class CsvAction extends CommandAction {
  const CsvAction();
  @override
  CommandKind get kind => CommandKind.csv;
}

class TransferAction extends CommandAction {
  const TransferAction();
  @override
  CommandKind get kind => CommandKind.transfer;
}

class SummarizeAction extends CommandAction {
  const SummarizeAction();
  @override
  CommandKind get kind => CommandKind.summarize;
}

/// [to]: a language code, null for the reader's language.
class TranslateAction extends CommandAction {
  const TranslateAction(this.what, this.to);
  final TranslateWhat what;
  final String? to;
  @override
  CommandKind get kind => CommandKind.translate;
  @override
  AskJson toJson() => {'kind': kind.name, 'what': what.name, 'to': to};
}

class SuggestAction extends CommandAction {
  const SuggestAction(this.what);
  final SuggestWhat what;
  @override
  CommandKind get kind => CommandKind.suggest;
  @override
  AskJson toJson() => {'kind': kind.name, 'what': what.name};
}

/// Markers at the clip's chapters (topics) or, with [key], at its key moments.
class ChaptersAction extends CommandAction {
  const ChaptersAction({required this.key});
  final bool key;
  @override
  CommandKind get kind => CommandKind.chapters;
  @override
  AskJson toJson() => {'kind': kind.name, 'key': key};
}

/// A command read from a message.
class AskCommand with JsonValue {
  const AskCommand({required this.action, required this.target, required this.lang, this.search});

  factory AskCommand.fromJson(AskJson j) => AskCommand(
    action: CommandAction.fromJson(asJson(j['action'])),
    target: CommandTarget.fromJson(asJson(j['target'])),
    lang: AskLang.byId(asString(j['lang'])) ?? AskLang.en,
    search: asString(j['search']),
  );

  final CommandAction action;
  final CommandTarget target;
  final AskLang lang;

  /// "find drone shots and tag them aerial": the search to run first, as typed.
  final String? search;

  AskCommand copyWith({CommandAction? action, CommandTarget? target, AskLang? lang, Object? search = _keep}) =>
      AskCommand(
        action: action ?? this.action,
        target: target ?? this.target,
        lang: lang ?? this.lang,
        search: identical(search, _keep) ? this.search : search as String?,
      );

  @override
  AskJson toJson() =>
      compact({'action': action.toJson(), 'target': target.toJson(), 'lang': lang.name, 'search': search});
}

// ---------------------------------------------------------------- Words and patterns

final _token = RegExp('⟨(\\w+)⟩');

/// A pattern with ⟨NAME⟩ fragments filled in.
String _p(String template) => template.replaceAllMapped(_token, (m) => _fragment(m[1]!));

String _fragment(String name) => switch (name) {
  'L' => _l,
  'QUOTE' => _quote,
  'PHRASE' => _phrase,
  'TC' => _tc,
  'DUR' => _dur,
  'T' => _t,
  'HERE' => _here,
  'U_H' => _uH,
  'U_M' => _uM,
  'U_S' => _uS,
  'NUMBER' => _number,
  'SHARE_TR' => _shareTr,
  'CUT_TR' => _cutTr,
  'COLOUR' => _colour,
  'LANGUAGE' => _language,
  _ => throw ArgumentError(name),
};

RegExp _iu(String source) => RegExp(source, caseSensitive: false, unicode: true);
RegExp _i(String source) => RegExp(source, caseSensitive: false);

const _l = r'\p{L}\p{N}';

/// A whole word (Unicode-aware: \b does not know ç, ğ, ı, ö, ş, ü).
String _wSource(String body) => '(?<![$_l])(?:$body)(?![$_l])';
RegExp _w(String body) => _iu(_wSource(body));

const _quote = '"([^"]+)"|“([^”]+)”|‘([^’]+)’|«([^»]+)»|\'([^\']+)\'';

String? _quoteOf(RegExpMatch m, int from) {
  for (var i = from; i < from + 5 && i <= m.groupCount; i++) {
    final g = m[i];
    if (g != null) return g.trim();
  }
  return null;
}

/// One to five words, or a quote; unquoted words run to the end, a comma, or a joining word.
final _phrase = _p(
  r'''(?:⟨QUOTE⟩|([⟨L⟩][⟨L⟩'’.-]*(?: [⟨L⟩][⟨L⟩'’.-]*){0,4}?)(?=\s*$|\s*[,.;!?]|\s+(?:and|then|in|on|from|for|to|as|at|with|into|of the|ve|ile|olarak|diye|dediği|dedigi|dedikleri|denilen|diyen|geçen|gecen|söylediği|soyledigi|söylenen|soylenen|bahsettiği|bahsedilen|yazan|yazdığı|yazdigi|yazılı|yazili|yazısının|yazisinin|is|appears?)(?:\s|$)))''',
);

const _tc = r'\d{1,2}:\d{2}(?::\d{2})?(?:\.\d{1,3}|[:;]\d{2})?';
const _uH = r'h|hrs?|hours?|saat\p{L}*';
const _uM = r'm|mins?|minutes?|dk|dakika\p{L}*';
const _uS = r's|secs?|seconds?|sn|saniye\p{L}*';
const _number = r'\d+(?:[.,]\d+)?';

/// A unit is a whole word: "10 sec" is ten seconds, not "10 s" and a stray "ec" (digits may
/// follow: "1m20s").
String _unit(String u) => '(?:$u)(?!\\p{L})';
final _dur =
    '$_number\\s*${_unit('$_uH|$_uM|$_uS')}(?:\\s*\\d+\\s*${_unit('$_uM|$_uS')})?(?:\\s*\\d+\\s*${_unit(_uS)})?';
final _t = '(?:$_tc|$_dur)';

final _durationUnit = _iu('($_number)\\s*($_uH|$_uM|$_uS)(?!\\p{L})');
final _hours = RegExp('^(h|hr|hour|saat)');
final _minutes = RegExp('^(m|min|dk|dakika)');
final _ms = RegExp('^ms');

/// "1m20s", "90 s", "2 minutes", "1 dk 20 sn" → seconds.
double? durationSeconds(String text) {
  var total = 0.0;
  var found = false;
  for (final m in _durationUnit.allMatches(text)) {
    final n = jsNumber(m[1]!.replaceFirst(',', '.'));
    final u = fold(m[2]!);
    total += n * (_hours.hasMatch(u) ? 3600 : (_minutes.hasMatch(u) && !_ms.hasMatch(u) ? 60 : 1));
    found = true;
  }
  return found ? total : null;
}

final _tcOnly = RegExp('^$_tc\$');
final _tcSeparators = RegExp('[:;]');

/// "1:20", "01:02:03", "00:01:20:05" (frames), "90s" → a time.
CommandTime? readTime(String text) {
  final s = text.trim();
  if (_tcOnly.hasMatch(s)) {
    final parts = s.split(_tcSeparators).map(jsNumber).toList();
    if (parts.length == 4) return TcTime(s);
    // Fractions of a second on the last part ("1:20.5").
    if (parts.length == 3) return AtTime(parts[0] * 3600 + parts[1] * 60 + parts[2]);
    return AtTime(parts[0] * 60 + parts[1]);
  }
  final d = durationSeconds(s);
  return d == null ? null : AtTime(d);
}

const _here =
    r'here|right here|now|right now|this (?:moment|point|spot|frame|time)|the (?:current (?:time|position|frame)|playhead)|(?:at )?the playhead|current position|where (?:i am|it is|the player is)|burada|burayı|buraya|burası|şu an\p{L}*|şimdi|bu an\p{L}*|bu nokta\p{L}*|bu kare\p{L}*';

const _ordinals = {
  'first': 0,
  '1st': 0,
  'second': 1,
  '2nd': 1,
  'third': 2,
  '3rd': 2,
  'fourth': 3,
  '4th': 3,
  'fifth': 4,
  '5th': 4,
  'sixth': 5,
  '6th': 5,
  'seventh': 6,
  '7th': 6,
  'eighth': 7,
  '8th': 7,
  'ninth': 8,
  '9th': 8,
  'tenth': 9,
  '10th': 9,
  'ilk': 0,
  'birinci': 0,
  'ikinci': 1,
  'üçüncü': 2,
  'ucuncu': 2,
  'dördüncü': 3,
  'dorduncu': 3,
  'beşinci': 4,
  'besinci': 4,
  'altıncı': 5,
  'altinci': 5,
  'yedinci': 6,
  'sekizinci': 7,
  'dokuzuncu': 8,
  'onuncu': 9,
};

// ---------------------------------------------------------------- Verbs

const _leadSource =
    r"^(?:(?:please|pls|can you|could you|would you|will you|now|ok(?:ay)?|then|and|also|let'?s|go ahead and|i want to|i'd like to|i would like to|i need to|help me)[\s,]+)*";
final _lead = _i(_leadSource);
final _tailEn = _i(r'[\s,]*(?:please|pls|thanks|thank you)?[.!?]*\s*$');
final _tailTr = _iu(r'[\s,]*(?:lütfen|lutfen|rica ederim|teşekkürler)?[.!?]*\s*$');

/// English verbs open the message. Each: kind ("imageVerb" for a picture edit), the verb pattern.
final _enVerbs = <(String, RegExp)>[
  (
    'untag',
    _i(r'^(?:remove|delete|drop|clear|take off|take away)\s+(?:the\s+|a\s+)?(?:tags?|labels?|keywords?)\b|^untag\b'),
  ),
  (
    'tag',
    _i(r'^(?:add|put|attach|apply|set)\s+(?:the\s+|a\s+|an\s+)?(?:tags?|labels?|keywords?)\b|^(?:tag|label)\b(?!ged)'),
  ),
  (
    'trim',
    _i(
      r'^(?:add|create|make|set|log|save)\s+(?:a\s+|an\s+|the\s+)?(?:trims?|in[- ]?(?:and[- ]?)?out|in\/out|ranges?|segments?)\b|^trim\b',
    ),
  ),
  (
    'marker',
    _i(
      r'^(?:add|put|drop|place|set|create|make|log|save)\s+(?:a\s+|an\s+|the\s+)?(?:markers?|marks?|cues?|cue points?|bookmarks?|points?)\b|^mark\b',
    ),
  ),
  (
    'cut',
    _i(
      r'^(?:cut|export|extract|render|clip|make\s+(?:a\s+)?(?:new\s+)?(?:sub-?)?clip(?:\s+of)?|create\s+(?:a\s+)?(?:new\s+)?(?:sub-?)?clip(?:\s+of)?)\b',
    ),
  ),
  (
    'imageVerb',
    _i(
      r'^(?:rotate|turn|flip|mirror|crop|straighten|brighten|darken|lighten|desaturate|saturate|enhance|auto[- ]?enhance|edit|retouch|convert|increase|reduce|boost|lower|raise|make)\b',
    ),
  ),
  (
    'rate',
    _i(r'^(?:rate|give|star)\b|^(?:clear|remove)\s+(?:the\s+)?(?:rating|stars)\b|^unrate\b|^[1-5]\s*stars?\b|^★'),
  ),
  ('open', _i(r'^(?:open|play|watch|preview|go to|jump to)\b')),
  ('download', _i(r'^download\b')),
  ('share', _i(r'^share\b')),
];

/// "… ve paylaş", "… ve bağlantı oluştur": a cut that ends with a link to the new clip.
const _shareTr =
    r'(?:paylaş|paylas|(?:bağlantı|baglanti|link)\p{L}*\s+(?:oluştur|olustur|gönder|gonder|ver|paylaş|paylas))';
const _cutTr =
    r'kes(?:\s+ve\s+(?:dışa|disa)\s+aktar)?|(?:dışa|disa)\s+aktar|(?:alt\s+)?klip\s+(?:oluştur|olustur|çıkar|cikar|yap)|ayrı\s+medya\s+yap';

class _TrVerb {
  _TrVerb(this.kind, String body)
    : source = _wSource(body),
      end = _iu('${_wSource(body)}\\s*\$'),
      start = _iu('^\\s*${_wSource(body)}\\s*:?'),
      last = _iu('${_wSource(body)}[.!?\\s]*\$');

  final String kind;
  final String source;

  /// The verb closing the message, opening it, and closing it before punctuation.
  final RegExp end;
  final RegExp start;
  final RegExp last;
}

/// Turkish verbs close the message ("bunları seçim olarak etiketle"); a few open it ("etiket
/// ekle: seçim").
final _trVerbs = <_TrVerb>[
  _TrVerb('untag', r'etiket(?:i|ini|leri|lerini)?\s+(?:kaldır|kaldir|sil|çıkar|cikar)'),
  _TrVerb('tag', r'etiketle|etiket(?:i|ini|leri|lerini)?\s+(?:ekle|koy|ver)|etiket ekle'),
  _TrVerb(
    'trim',
    r'trim(?:le)?\s*(?:ekle|koy|oluştur|olustur|yap)?|kesit(?:le|\s+(?:ekle|koy|oluştur|olustur|yap|kaydet))|giriş[- ]?çıkış\s+(?:ekle|koy)',
  ),
  _TrVerb(
    'marker',
    r'işaretle|isaretle|işaret(?:çi)?\s+(?:ekle|koy|bırak|birak)|isaret(?:ci)?\s+(?:ekle|koy)|marker\s+(?:ekle|koy)',
  ),
  _TrVerb('cut', _p(r'(?:⟨CUT_TR⟩)(?:\s*(?:,|ve)\s*(?:sonra\s+)?⟨SHARE_TR⟩)?')),
  _TrVerb(
    'imageVerb',
    r'döndür|dondur|çevir|cevir|aynala|kırp|kirp|siyah[- ]?beyaz\s+yap|parlaklaştır|parlaklastir|aydınlat|aydinlat|karart|iyileştir|iyilestir|güzelleştir|canlandır|canlandir|düzenle|duzenle|artır|artir|azalt|yap',
  ),
  _TrVerb('rate', r'yıldız\s+ver|yildiz\s+ver|puan\s+ver|puanla|puanı\s+kaldır|puani\s+kaldir'),
  _TrVerb('open', r'aç|ac|oynat|izle'),
  _TrVerb('download', r'indir'),
  _TrVerb('share', r'paylaş|paylas'),
];

// ---------------------------------------------------------------- Reading

class _Reader {
  _Reader(String text) : rest = ' $text ';

  String rest;

  bool take(RegExp re, [void Function(RegExpMatch m)? fn]) {
    final m = re.firstMatch(rest);
    if (m == null) return false;
    fn?.call(m);
    rest = '${rest.substring(0, m.start)} ${rest.substring(m.end)}';
    return true;
  }
}

/// The verb of a message, and the message without it.
({String kind, String rest, String verb})? _verbOf(String text, AskLang lang) {
  final lead = text.replaceFirst(_lead, '');
  for (final (kind, re) in _enVerbs) {
    final m = re.firstMatch(lead);
    if (m != null) return (kind: kind, rest: lead.substring(m[0]!.length), verb: m[0]!);
  }
  if (lang != AskLang.tr) return null;
  // Turkish: the verb is last ("… olarak etiketle"), or first with a colon ("etiket ekle: seçim").
  final body = lead.replaceFirst(_tailTr, '');
  for (final v in _trVerbs) {
    final end = v.end.firstMatch(body);
    if (end != null) return (kind: v.kind, rest: body.substring(0, end.start), verb: end[0]!);
    final start = v.start.firstMatch(body);
    if (start != null && v.kind != 'imageVerb' && v.kind != 'open') {
      return (kind: v.kind, rest: body.substring(start[0]!.length), verb: start[0]!);
    }
  }
  return null;
}

final _rangeEn = _iu(
  _p(r'(?:(?:from|between)\s+)?(⟨T⟩|⟨HERE⟩)\s*(?:to|until|till|through|-|–|—|and|>|→)\s*(⟨T⟩|⟨HERE⟩|the end)'),
);
final _rangeTr = _iu(_p(r'(⟨T⟩|⟨HERE⟩)\s*(?:ile|ila|-|–)?\s*(⟨T⟩|sona|sonuna)\s*(?:kadar|arası\p{L}*|arasi\p{L}*)'));
final _hereOnly = _iu('^(?:$_here)\$');
final _theEnd = _i(r'^(the end|sona|sonuna)$');
final _headTail = _w(
  _p(r'(?:the\s+)?(first|opening|last|final|closing|ilk|son)\s+(⟨DUR⟩|minute|second|dakika\p{L}*|saniye\p{L}*)'),
);
final _minuteWord = _i(r'^(minute|dakika)');
final _secondWord = _i(r'^(second|saniye)');
final _headWord = _i(r'^(first|opening|ilk)$');
final _around = _iu(
  _p(r'(⟨DUR⟩)\s+(?:around|either side of|on each side of|civarında|civarinda|etrafında)\s+(⟨T⟩|⟨HERE⟩)'),
);

CommandTime? _time(String s) => _hereOnly.hasMatch(s.trim()) ? const HereTime() : readTime(s);

/// "the first 30 seconds", "son 10 saniye", "0:10 to 0:25", "0:10 ile 0:25 arası", "10 s around 1:20".
CommandSpan? _takeSpan(_Reader r) {
  CommandSpan? span;
  for (final re in [_rangeTr, _rangeEn]) {
    if (span != null) break;
    r.take(re, (m) {
      final from = _time(m[1]!);
      final to = _theEnd.hasMatch(m[2]!) ? null : _time(m[2]!);
      if (from != null && to != null) {
        span = RangeSpan(from, to);
      } else if (from is AtTime && to == null) {
        span = TailSpan(-from.seconds);
      }
    });
  }
  if (span == null) {
    r.take(_headTail, (m) {
      final seconds = _minuteWord.hasMatch(m[2]!)
          ? 60.0
          : (_secondWord.hasMatch(m[2]!) ? 1.0 : (durationSeconds(m[2]!) ?? 0));
      if (seconds > 0) span = _headWord.hasMatch(m[1]!) ? HeadSpan(seconds) : TailSpan(seconds);
    });
  }
  if (span == null) {
    r.take(_around, (m) {
      final at = _time(m[2]!);
      final seconds = durationSeconds(m[1]!);
      if (at != null && seconds != null && seconds != 0) span = AroundSpan(at, seconds);
    });
  }
  return span;
}

final _atHere = _w('(?:at\\s+)?(?:$_here)');
final _atTime = _iu(_p(r'(?<![⟨L⟩:])(?:at|from|@)?\s*(⟨TC⟩|⟨DUR⟩)(?![⟨L⟩]|:\d)'));

/// One moment: "at 1:20", "1:20'ye", "here", "burada".
CommandTime? _takeTime(_Reader r) {
  CommandTime? at;
  if (r.take(_atHere)) return const HereTime();
  r.take(_atTime, (m) => at = readTime(m[1]!));
  return at;
}

const _where =
    r'(?:where|when|wherever|whenever|every time|each time|anywhere|the (?:moments?|parts?|bits?|places?|spots?|times?|segments?)\s+(?:where|when|that))';
const _who = r'(?:(?:he|she|they|someone|somebody|anyone|people|we|you|it|the speaker|the reporter|the host)\s+)?';
final _saidEn = _iu(
  '$_where\\s+$_who(?:says?|said|is saying|mentions?|mentioned|talks? about|is talking about|speaks? about|discuss(?:es)?|uses? the words?)\\s+$_phrase',
);
final _saidTr = _iu(
  '$_phrase\\s+(?:dediği|dedigi|dedikleri|denilen|diyen|geçen|gecen|söylediği|soyledigi|söylenen|soylenen|bahsettiği|bahsedilen)\\s+(?:yer|an|kısım|kisim|bölüm|bolum|sahne)\\p{L}*',
);
final _writtenEn = _iu(
  '$_where\\s+$_phrase\\s+(?:is\\s+|appears\\s+)?(?:written|on[- ]screen|in the picture|shown as text)',
);
final _signEn = _iu(
  '$_where\\s+(?:the\\s+)?(?:text|sign|caption|screen|banner|title|lower third)\\s+(?:says|reads|shows)\\s+$_phrase',
);
final _writtenTr = _iu(
  '(?:ekranda\\s+)?$_phrase\\s+(?:yazan|yazdığı|yazdigi|yazılı olan|yazili olan|yazısının geçtiği|yazisinin gectigi)\\s+(?:yer|an|kısım|kisim|kare|sahne)\\p{L}*',
);
final _personEn = _iu(
  "$_where\\s+([\\p{L}][\\p{L}'’.-]*(?: [\\p{L}][\\p{L}'’.-]*){0,3}?)\\s+(?:appears?|is on screen|is on camera|is visible|is seen|shows up|is in (?:the )?(?:shot|picture|frame)|speaks|talks)",
);
final _personTr = _iu(
  r'([\p{L}][\p{L}.-]*(?: [\p{L}][\p{L}.-]*){0,3}?)\s+(?:göründüğü|gorundugu|görüldüğü|goruldugu|olduğu|oldugu|çıktığı|ciktigi|geçtiği|gectigi|konuştuğu|konustugu)\s+(?:yer|an|kısım|kisim|bölüm|bolum|sahne)\p{L}*',
);
final _genitive = RegExp(r'(?:ın|in|un|ün|nın|nin|nun|nün)$', unicode: true);
final _foundMoments = _w(
  r'(?:the|these|those|all|each|every)?\s*(?:found\s+|matched\s+|matching\s+)?(?:moments?|matches|hits)(?:\s+(?:found|it found))?|where (?:it|they) matched|each match|every match|eşleşen\s+(?:an|yer|kısım)\p{L}*|bulunan\s+(?:an|yer|kısım)\p{L}*|bu\s+anlar\p{L}*|bu\s+yerler\p{L}*',
);

/// "where she says 'welcome'", "every time Elif appears", "where 'SALE' is on screen", "the moments".
MomentSpec? _takeMoments(_Reader r, List<AskPerson> people) {
  MomentSpec? spec;
  // Spoken.
  r.take(_saidEn, (m) => spec = MomentSpec(said: _quoteOf(m, 1) ?? m[6]?.trim()));
  if (spec == null) r.take(_saidTr, (m) => spec = MomentSpec(said: _quoteOf(m, 1) ?? m[6]?.trim()));
  // Written in the picture.
  if (spec == null) r.take(_writtenEn, (m) => spec = MomentSpec(text: _quoteOf(m, 1) ?? m[6]?.trim()));
  if (spec == null) r.take(_signEn, (m) => spec = MomentSpec(text: _quoteOf(m, 1) ?? m[6]?.trim()));
  if (spec == null) r.take(_writtenTr, (m) => spec = MomentSpec(text: _quoteOf(m, 1) ?? m[6]?.trim()));
  // A person.
  if (spec == null) {
    r.take(_personEn, (m) {
      final who = findPerson(m[1]!, people);
      if (who != null) spec = MomentSpec(person: who.person);
    });
  }
  if (spec == null) {
    r.take(_personTr, (m) {
      final who = findPerson(m[1]!.replaceFirst(_genitive, ''), people) ?? findPerson(m[1]!, people);
      if (who != null) spec = MomentSpec(person: who.person);
    });
  }
  // What the search found.
  if (spec == null && r.take(_foundMoments)) spec = const MomentSpec(found: true);
  return spec;
}

final _selected = _w(
  r'(?:the\s+)?selected(?:\s+(?:ones?|clips?|videos?|photos?|images?|pictures?|items?|files?|assets?|results?))?|(?:the|my)\s+selection|seçilen\p{L}*|secilen\p{L}*|seçili\p{L}*|secili\p{L}*|seçtiklerim\p{L}*',
);
final _firstN = _w(
  r'(?:the\s+)?(?:first|top)\s+(\d{1,3})(?:\s+(?:results?|clips?|videos?|photos?|images?|pictures?|ones|items|files))?|ilk\s+(\d{1,3})(?:\s+(?:sonuc\p{L}*|sonuç\p{L}*|video\p{L}*|klib\p{L}*|tane\p{L}*|fotoğraf\p{L}*))?',
);
final _numbered = _w(
  r'#(\d{1,3})|(?:number|result|no\.?|item)\s+(\d{1,3})|(\d{1,3})\.\s*(?:sonuc\p{L}*|sonuç\p{L}*|video\p{L}*)',
);
final _ordinalEn = _w(
  r'(?:the\s+)?(first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|1st|2nd|3rd|[4-9]th|10th|last)(?:\s+(?:one|result|clip|video|photo|image|picture|item|file))?',
);
final _ordinalTr = _iu(
  _p(
    r'(?<![⟨L⟩])(ilk|birinci|ikinci|üçüncü|ucuncu|dördüncü|dorduncu|beşinci|besinci|altıncı|altinci|yedinci|sekizinci|dokuzuncu|onuncu|sonuncu)(?:\s*(?:sonuc|sonuç|video|klib|klip|fotoğraf|fotograf|resm|olan)\p{L}*|\p{L}*)',
  ),
);
final _allResults = _w(
  r'these|those|them|all of (?:them|these|those|the results)|all(?:\s+(?:the\s+)?(?:results|clips|videos|photos|images|pictures|files|assets|of it))?|every(?:thing|one|\s+(?:one|result|clip|video|photo|image|file))|each(?:\s+(?:one|of them|result|clip|video|photo))?|the results|bunlar\p{L}*|şunlar\p{L}*|sunlar\p{L}*|onlar\p{L}*|hepsi\p{L}*|tümü\p{L}*|tumu\p{L}*|tümün\p{L}*|bütün\s+sonuç\p{L}*|tüm\s+sonuç\p{L}*|sonuçlar\p{L}*|sonuclar\p{L}*',
);
final _thisOne = _w(
  r'(?:this|that|the current|current)(?:\s+(?:one|clip|video|photo|image|picture|file|asset|shot|item|result))?|it|bu(?:nu|na|nun)?(?:\s+(?:video\p{L}*|klib\p{L}*|klip\p{L}*|fotoğraf\p{L}*|fotograf\p{L}*|resm\p{L}*|resim\p{L}*|görsel\p{L}*|gorsel\p{L}*|dosya\p{L}*))?|şu(?:nu|na)?|onu|ona',
);

/// Which results: "these", "it", "the second one", "the first 5", "bunları", "ikincisini", "seçilenleri".
CommandTarget _takeTarget(_Reader r) {
  CommandTarget target = const AutoTarget();
  if (r.take(_selected, (_) => target = const SelectedTarget())) return target;
  if (r.take(_firstN, (m) => target = FirstTarget(int.parse(m[1] ?? m[2]!)))) return target;
  if (r.take(_numbered, (m) => target = NthTarget(int.parse(m[1] ?? m[2] ?? m[3]!) - 1))) return target;
  if (r.take(_ordinalEn, (m) {
    final w = jsLower(m[1]!);
    target = w == 'last' ? const NthTarget(-1) : NthTarget(_ordinals[w]!);
  })) {
    return target;
  }
  if (r.take(_ordinalTr, (m) {
    final w = lowerTr(m[1]!);
    target = w == 'sonuncu' ? const NthTarget(-1) : NthTarget(_ordinals[w] ?? 0);
  })) {
    return target;
  }
  if (r.take(_allResults, (_) => target = const ResultsTarget())) return target;
  if (r.take(_thisOne, (_) => target = const ThisTarget())) return target;
  return target;
}

final _nameLead = _i(
  r'^\s*(?:,|:|-|–)?\s*(?:as|called|named|titled|labell?ed|label|with (?:the )?(?:name|label|title)|name it|and (?:call|name) it)?\s*[:,]?\s*',
);
final _nameTailTr = _iu(
  r'\s*(?:olarak|diye|adıyla|adiyla|ismiyle|adlı|adli|isimli|başlıklı|baslikli|adında|adinda)\s*$',
);

/// Words that only join the sentence once the rest is read.
final _joiners =
    ('a an the to on onto in into at for of from with as and called named titled label labelled add put set create '
            'make log save new please also then it them these those this that one ones bir ve ile için icin olarak diye '
            'adıyla adiyla ekle koy yap oluştur olustur ver kadar arası arasini arasını yeri yerleri')
        .split(' ')
        .toSet();

final _quoteRe = RegExp(_quote, unicode: true);
final _named = RegExp(
  r'^\s*(?:as|called|named|titled|labell?ed)\s+(\S.*?)[\s,;]*$',
  caseSensitive: false,
  unicode: true,
  dotAll: true,
);
final _ws = RegExp(r'\s+');
final _wordPunct = RegExp(r'^[,.;:!?()]+|[,.;:!?()]+$');

/// What is left once everything else was read: the name or tags the user gave, as typed.
String _leftover(_Reader r) {
  final quoted = _quoteRe.firstMatch(r.rest);
  if (quoted != null) return _quoteOf(quoted, 1) ?? '';
  // After "as" / "called" the name is kept as typed, punctuation and all ("Elif: Good evening, …").
  final named = _named.firstMatch(r.rest);
  if (named != null) return named[1]!;
  final words = [
    for (final w in r.rest.replaceFirst(_nameTailTr, ' ').replaceFirst(_nameLead, '').split(_ws))
      if (w.replaceAll(_wordPunct, '') case final word when word.isNotEmpty) word,
  ];
  // Joining words at the edges only ("as goal", "goal to it"); inside a name they stay ("man of the match").
  while (words.isNotEmpty && _joiners.contains(lowerTr(words.first))) {
    words.removeAt(0);
  }
  while (words.isNotEmpty && _joiners.contains(lowerTr(words.last))) {
    words.removeLast();
  }
  return words.join(' ');
}

final _hashTags = RegExp(r'#([\p{L}\p{N}_-]+)', unicode: true);
final _tagSplit = _iu(r'\s*(?:,|;|\band\b|(?<![\p{L}])ve(?![\p{L}])|&|\+)\s*');
final _tagLead = _i(r'^(?:(?:as|with|the|a|an|tag|tags|label|labels|to|on)\s+)+');
final _tagTail = _i(r'\s+(?:to|on|onto|for)$');
final _tagWord = _iu(r'^(?:etiket\p{L}*\s+)|(?:\s+etiket\p{L}*)$');

/// Tags in what is left: quotes, hashtags, or words split at commas and "and"/"ve".
List<String> _tagsOf(String text) {
  final quoted = [for (final m in _quoteRe.allMatches(text)) _quoteOf(m, 1)!];
  if (quoted.isNotEmpty) return _unique(quoted);
  final hashes = [for (final m in _hashTags.allMatches(text)) m[1]!];
  if (hashes.isNotEmpty) return _unique(hashes);
  return _unique([
    for (final s in text.split(_tagSplit))
      if (s.replaceFirst(_tagLead, '').replaceFirst(_tagTail, '').replaceFirst(_tagWord, '').trim() case final tag
          when tag.isNotEmpty && !_joiners.contains(lowerTr(tag)))
        tag,
  ]);
}

List<String> _unique(List<String> list) => {
  for (final x in list)
    if (x.isNotEmpty) lowerTr(x): x,
}.values.toList();

const _shapes = {
  'square': '1:1',
  'kare': '1:1',
  'instagram': '4:5',
  'portrait': '4:5',
  'vertical': '9:16',
  'dikey': '9:16',
  'story': '9:16',
  'landscape': '16:9',
  'widescreen': '16:9',
  'yatay': '16:9',
};

final _clauseBreak = RegExp(r',|;|\band\b|\bthen\b|\bve\b|\bsonra\b');
final _much = RegExp(r'\b(much|a lot|lots|very|really|far|cok|epey|iyice)\b');
final _bit = RegExp(r'\b(a bit|a little|slightly|bit|biraz|hafif|hafifce)\b');

/// Image edits in a message ("rotate left", "crop to square", "make it brighter", "siyah beyaz yap").
ImageEdit? readImageEdit(String text) {
  final s = ' ${fold(text)} ';
  bool has(String re) => RegExp(re).hasMatch(s);
  // "much darker and a bit more contrast": each change reads its own amount, in its own clause.
  final clauses = s.split(_clauseBreak);
  var current = s;
  int amount(int base) => _much.hasMatch(current) ? base * 2 : (_bit.hasMatch(current) ? jsRound(base / 2) : base);
  bool clause(String re) {
    final pattern = RegExp(re);
    final hit = clauses.where((c) => pattern.hasMatch(' $c ')).firstOrNull;
    if (hit != null && hit.isNotEmpty) current = hit;
    return hit != null && hit.isNotEmpty;
  }

  int? turns;
  bool? flipH, flipV, grayscale;
  String? aspect;
  int? brightness, contrast, saturation;
  if (has(r'\b(upside down|180|ters cevir|bas asagi cevir)\b') && has(r'\b(rotate|turn|upside|180|cevir|dondur)\b')) {
    turns = 2;
  } else if (has(r'\b(rotate|turn|dondur)\b')) {
    turns = has(r'\b(left|counter-?clockwise|anti-?clockwise|ccw|270|sola)\b') ? 3 : 1;
  }
  if (has(r'\b(flip|mirror|aynala|ayna|cevir)\b') && turns == null) {
    if (has(r'\b(vertical(ly)?|top to bottom|up(side)? down|dikey|bas asagi)\b')) {
      flipV = true;
    } else {
      flipH = true;
    }
  }
  final shape = RegExp(
    r'\b(square|1:1|16:9|9:16|4:5|3:2|portrait|vertical|instagram|story|landscape|widescreen|kare|dikey|yatay)\b',
  ).firstMatch(s);
  if (shape != null && has(r'\b(crop|kirp|kes)\b')) aspect = _shapes[shape[1]] ?? shape[1];
  if (has(r'\b(black and white|black & white|b&w|b\/w|gr[ae]yscale|monochrome|mono|siyah[- ]?beyaz|gri ton\w*)\b')) {
    grayscale = true;
  }
  if (clause(
    r'\b(brighter|brighten|lighten|lighter|more light|increase (the )?brightness|raise (the )?brightness|boost (the )?brightness|parlak\w*|aydinlat\w*|daha acik|parlakligi artir)\b',
  )) {
    brightness = amount(20);
  }
  if (clause(
    r'\b(darker|darken|less bright|reduce (the )?brightness|lower (the )?brightness|karart\w*|daha koyu|daha karanlik|parlakligi azalt)\b',
  )) {
    brightness = -amount(20);
  }
  if (clause(
    r'\b(more contrast|increase (the )?contrast|boost (the )?contrast|punchier|contrastier|kontrasti artir|daha kontrastli)\b',
  )) {
    contrast = amount(20);
  }
  if (clause(r'\b(less contrast|reduce (the )?contrast|lower (the )?contrast|flatter|kontrasti azalt)\b')) {
    contrast = -amount(20);
  }
  if (clause(
        r'\b(more saturated|more vivid|vivid|more colou?rful|saturate|boost (the )?colou?rs?|richer colou?rs|canli|canlandir|renkleri canlandir|doygunlugu artir)\b',
      ) &&
      grayscale != true) {
    saturation = amount(25);
  }
  if (clause(r'\b(desaturate|less saturated|muted|less colou?rful|washed out|soluk|doygunlugu azalt)\b')) {
    saturation = -amount(30);
  }
  if (has(r'\b(enhance|auto[- ]?enhance|improve|make it pop|iyilestir|guzellestir)\b')) {
    brightness ??= 5;
    contrast ??= 15;
    saturation = grayscale == true ? null : (saturation ?? 15);
  }
  final explicit = RegExp(
    r'\b(brightness|contrast|saturation|parlaklik|kontrast|doygunluk)\s*(?:to|by|=|:)?\s*([+-]?\d{1,3})\s*%?',
  ).firstMatch(s);
  if (explicit != null) {
    final value = int.parse(explicit[2]!).clamp(-100, 100);
    switch (explicit[1]) {
      case 'brightness' || 'parlaklik':
        brightness = value;
      case 'contrast' || 'kontrast':
        contrast = value;
      default:
        saturation = value;
    }
  }
  final edit = ImageEdit(
    turns: turns,
    flipH: flipH,
    flipV: flipV,
    aspect: aspect,
    brightness: brightness,
    contrast: contrast,
    saturation: saturation,
    grayscale: grayscale,
  );
  return edit.isEmpty ? null : edit;
}

final _clearStars = _iu(
  r'\b(clear|remove|no)\s+(the\s+)?(rating|stars)\b|\bunrate\b|puan\p{L}*\s+kaldır|puan\p{L}*\s+kaldir',
);
final _starDigit = _iu(r'(?<!\d)([0-5])(?:\s*(?:\/\s*5|stars?|yıldız\p{L}*|yildiz\p{L}*|puan\p{L}*|out of 5))?(?!\d)');

/// Stars: "4 stars", "★★★", "4 yıldız", "puanla 3"; `(stars: null)` clears; null when there is
/// no rating in it.
({int? stars})? _readStars(String text) {
  if (_clearStars.hasMatch(text)) return (stars: null);
  final int? stars;
  if (text.contains('★')) {
    stars = '★'.allMatches(text).length;
  } else {
    final digit = _starDigit.firstMatch(text)?[1];
    stars = digit == null ? null : int.parse(digit);
  }
  if (stars == null || stars < 0 || stars > 5) return null;
  return (stars: stars == 0 ? null : stars);
}

final _downloadVerb = _i(r'^download|indir');
final _fileOutput = _w(
  r'(?:and\s+)?(?:download(?:\s+it)?|as\s+(?:a\s+)?(?:file|download|mp4)|to\s+(?:my\s+)?(?:computer|disk|desktop)|(?:ve\s+)?indir|dosya\s+olarak(?:\s+indir)?|bilgisayar\p{L}*)',
);
final _assetOutput = _w(
  r'(?:and\s+)?(?:export\s+)?(?:as\s+(?:a\s+)?(?:new\s+)?(?:asset|clip|sub-?clip|file in the library)|in(?:to)? the library|(?:ve\s+)?(?:dışa|disa)\s+aktar|yeni\s+(?:medya|varlık|varlik|klip)\s+olarak|(?:in|in the background|arka\s*planda))',
);
final _background = _i('background|arka');

/// "cut … and download", "export as a file", "dosya olarak indir" → a file; otherwise a new asset.
CutOutput _takeOutput(_Reader r, String verb) {
  var out = _downloadVerb.hasMatch(verb.trim()) ? CutOutput.file : CutOutput.asset;
  r.take(_fileOutput, (_) => out = CutOutput.file);
  r.take(_assetOutput, (m) {
    if (!_background.hasMatch(m[0]!)) out = CutOutput.asset;
  });
  return out;
}

const _it = r'(?:\s+(?:it|them|that|this|the\s+(?:clip|clips|result|results)))?';
const _link = r'(?:a|the|its|their)?\s*(?:public\s+|share\s+|sharing\s+)?links?';
final _shareThen = _i('[\\s,]+(?:and\\s+then|and|then)\\s+share$_it(?:\\s+(?:as|with|via|by)\\s+$_link)?\\s*\$');
final _shareLink = _i(
  '[\\s,]+(?:(?:and\\s+then|and|then)\\s+)?(?:share|send|give|get|make|create|copy)$_it(?:\\s+(?:me|us))?\\s+$_link(?:\\s+(?:to|for|of)\\s+(?:it|them))?\\s*\$',
);
final _withLink = _i('[\\s,]+with\\s+$_link\\s*\$');

/// "cut … and share a link", "… then send me the link", "… with a public link": the clip gets a link.
bool _takeShare(_Reader r) => r.take(_shareThen) || r.take(_shareLink) || r.take(_withLink);

// ---------------------------------------------------------------- The command

final _apostrophe = RegExp('([\\p{L}\\p{N}])[\'’](?:[\\p{L}]{1,5})(?![\\p{L}])', unicode: true);
final _toEnd = _w(r'(?:to|on|onto|from|for)\s*$');
final _shareTrEnd = _iu('$_shareTr\\s*\$');
final _quoteMark = RegExp('["“‘«\']');
final _asName = _i(r'^\s*(?:as|called|named|:)\s');
final _opensEditor = _iu(r'^(?:edit|retouch)\b|düzenle|duzenle|kırp\s*$|kirp\s*$|^crop\b');

/// Reads a message as a command, or null when it is a search. [people] turns names into faces for
/// "every time Elif appears".
AskCommand? readCommand(String input, {List<AskPerson> people = const []}) {
  // Endings after an apostrophe belong to the word before ("1:20'ye", "Elif'in").
  final text = input.trim().replaceAllMapped(_apostrophe, (m) => m[1]!).replaceAll(_ws, ' ');
  if (text.isEmpty) return null;
  // The language of the sentence, not of the names in it ("Elif Yılmaz" in an English request).
  var plain = text;
  for (final p in people) {
    if (p.name?.isNotEmpty ?? false) plain = plain.replaceAll(_iu(escapeRegExp(p.name!)), ' ');
  }
  final lang = looksTurkish(plain) || _trVerbs.any((v) => v.last.hasMatch(plain)) ? AskLang.tr : AskLang.en;

  // "find drone shots and tag them aerial": a search first, then the command on its results. In
  // English a command opens the message, so the split is tried only when it does not; in Turkish
  // the verb closes it, so the split comes first, after a search verb ("… bul ve … etiketle").
  final split = lang == AskLang.tr ? _splitSearch(text, lang, people) : null;
  // Work's actions (folders, names, fields, labels, summaries…) are read first: their verbs overlap
  // with the ones below ("label these red" is a colour, "export as CSV" is not a cut).
  final managed = split != null ? null : _readManage(text, lang, people);
  if (managed != null) return managed;
  final verb = split != null ? null : _verbOf(text, lang);
  if (verb == null) return _splitSearch(text, lang, people);
  final r = _Reader(verb.rest.replaceFirst(lang == AskLang.tr ? _tailTr : _tailEn, ''));
  AskCommand done(CommandAction action, CommandTarget target) => AskCommand(action: action, target: target, lang: lang);

  if (verb.kind == 'tag' || verb.kind == 'untag') {
    final target = _takeTarget(r);
    r.take(_toEnd);
    final tags = _tagsOf(r.rest.replaceFirst(_nameTailTr, ' ').trim());
    return done(verb.kind == 'tag' ? TagAction(tags) : UntagAction(tags), target);
  }

  if (verb.kind == 'marker' || verb.kind == 'trim' || verb.kind == 'cut') {
    // A link points at an asset, so a shared cut is always a new clip.
    final share = verb.kind == 'cut' && (_takeShare(r) || _shareTrEnd.hasMatch(verb.verb));
    final moments = _takeMoments(r, people);
    final output = verb.kind == 'cut' && !share ? _takeOutput(r, verb.verb) : CutOutput.asset;
    final span = _takeSpan(r);
    final at = span != null ? null : _takeTime(r);
    final target = _takeTarget(r);
    final name = _leftover(r);
    // Strict: "cut scenes in the stadium" is a search, not a cut. Something to act on must be said.
    final said =
        moments != null ||
        span != null ||
        at != null ||
        target is! AutoTarget ||
        _quoteMark.hasMatch(verb.rest) ||
        _asName.hasMatch(r.rest) ||
        name.isEmpty;
    if (!said) return null;
    if (verb.kind == 'marker') {
      // A marker over a range is a trim.
      if (span != null) return done(TrimAction(name, span: span), target);
      return done(MarkerAction(name, at: at, moments: moments), target);
    }
    final range = span ?? (at != null ? AroundSpan(at, 5) : null);
    if (verb.kind == 'trim') return done(TrimAction(name, span: range, moments: moments), target);
    return done(CutAction(name, span: range, moments: moments, output: output, share: share), target);
  }

  if (verb.kind == 'imageVerb') {
    final edit = readImageEdit(text);
    // "edit this photo", "resmi düzenle": the editor, with nothing changed yet.
    final opens = _opensEditor.hasMatch('${verb.verb.trim()} ${verb.rest}');
    if (edit == null && !opens) return null;
    final target = _takeTarget(r);
    return done(ImageAction(edit ?? const ImageEdit()), target);
  }

  if (verb.kind == 'rate') {
    final stars = _readStars(text);
    if (stars == null) return null;
    final target = _takeTarget(r);
    return done(RateAction(stars.stars), target);
  }

  if (verb.kind == 'open') {
    final at = _takeTime(r);
    final target = _takeTarget(r);
    // "play drone shots" is a search: open needs a result to open (or nothing else at all).
    if (target is AutoTarget && _leftover(r).isNotEmpty) return null;
    return done(OpenAction(at: at), target);
  }

  if (verb.kind == 'download') {
    // "download 0:10–0:20" is a cut to a file.
    final moments = _takeMoments(r, people);
    final span = _takeSpan(r);
    final target = _takeTarget(r);
    if (span != null || moments != null) {
      return done(CutAction(_leftover(r), span: span, moments: moments, output: CutOutput.file), target);
    }
    if (target is AutoTarget && _leftover(r).isNotEmpty) return null;
    return done(const DownloadAction(), target);
  }

  if (verb.kind == 'share') {
    final target = _takeTarget(r);
    if (target is AutoTarget && _leftover(r).isNotEmpty) return null;
    return done(const ShareAction(), target);
  }
  return null;
}

final _jointsTr = _iu(r'\s*(?:,\s*)?(?:(?<![\p{L}])ve\s+(?:sonra\s+)?|(?<![\p{L}])sonra\s+|,\s+)');
final _jointsEn = _i(r'\s*(?:,\s*)?(?:\band then\s+|\band\s+|\bthen\s+|,\s+)');
final _searchVerbTr = _iu(r'(?<![\p{L}])(?:bul|göster|goster|getir|ara|listele)\s*$');

/// "`<search>` and `<command>` them" / "`<arama>` bul ve `<komut>`": both parts, when the second is a command.
AskCommand? _splitSearch(String text, AskLang lang, List<AskPerson> people) {
  for (final m in (lang == AskLang.tr ? _jointsTr : _jointsEn).allMatches(text)) {
    final left = text.substring(0, m.start).trim();
    final right = text.substring(m.end).trim();
    if (left.isEmpty || right.isEmpty) continue;
    if (lang == AskLang.tr && !_searchVerbTr.hasMatch(left)) continue;
    // The left part must not itself be an action ("tag these and mark 1:20" is not a search).
    if (_verbOf(left, lang) != null) continue;
    final command = readCommand(right, people: people);
    if (command == null || command.search != null) continue;
    // "… and tag them": the results of that search.
    final target = command.target is AutoTarget || command.target is ThisTarget
        ? const ResultsTarget()
        : command.target;
    return command.copyWith(lang: lang, target: target, search: left);
  }
  return null;
}

// ---------------------------------------------------------------- Times in a clip

/// A time in seconds for a clip (timecodes with frames need its frame rate; "here" the player).
double? secondsOf(CommandTime time, double fps, [double? here]) {
  switch (time) {
    case AtTime(:final seconds):
      return seconds;
    case HereTime():
      return here;
    case TcTime(:final value):
      final parts = value.split(_tcSeparators).map(jsNumber).toList();
      double part(int i) => i < parts.length ? parts[i] : double.nan;
      final rate = fps > 0 ? fps : 25;
      return part(0) * 3600 + part(1) * 60 + part(2) + part(3) / rate;
  }
}

/// A span as start and end seconds in a clip of [duration] seconds (null when it needs the player).
({double start, double end})? rangeOf(CommandSpan span, double duration, double fps, [double? here]) {
  double clamp(double v) {
    final x = duration > 0 ? (v < duration ? v : duration) : v;
    return x < 0 ? 0 : x;
  }

  switch (span) {
    case HeadSpan(:final seconds):
      return (start: 0, end: clamp(seconds));
    case TailSpan(:final seconds):
      return duration > 0 ? (start: clamp(duration - seconds.abs()), end: duration) : null;
    case AroundSpan(:final at, :final seconds):
      final t = secondsOf(at, fps, here);
      return t == null ? null : (start: clamp(t - seconds), end: clamp(t + seconds));
    case RangeSpan(:final from, :final to):
      final a = secondsOf(from, fps, here);
      final b = secondsOf(to, fps, here);
      if (a == null || b == null) return null;
      return (start: clamp(a < b ? a : b), end: clamp(a < b ? b : a));
  }
}

/// What a command needs that the message did not say (the card asks for it).
enum CommandNeed { tags, time, span, stars, folder, name }

/// Things a command needs that the message did not say (the card asks for them).
List<CommandNeed> missing(AskCommand c) => switch (c.action) {
  MoveAction(:final folder) when folder.trim().isEmpty => [CommandNeed.folder],
  RenameAction(:final pattern) when pattern.trim().isEmpty => [CommandNeed.name],
  TagAction(:final tags) || UntagAction(:final tags) when tags.isEmpty => [CommandNeed.tags],
  MarkerAction(:final at, :final moments) when at == null && moments == null => [CommandNeed.time],
  TrimAction(:final span, :final moments) when span == null && moments == null => [CommandNeed.span],
  CutAction(:final span, :final moments) when span == null && moments == null => [CommandNeed.span],
  _ => [],
};

// ---------------------------------------------------------------- Work: managing the media

const _colours = {
  'red': 'red',
  'orange': 'orange',
  'yellow': 'yellow',
  'green': 'green',
  'blue': 'blue',
  'purple': 'purple',
  'violet': 'purple',
  'grey': 'grey',
  'gray': 'grey',
  'kirmizi': 'red',
  'turuncu': 'orange',
  'sari': 'yellow',
  'yesil': 'green',
  'mavi': 'blue',
  'mor': 'purple',
  'gri': 'grey',
};
const _colour =
    'red|orange|yellow|green|blue|purple|violet|grey|gray|kırmızı|kirmizi|turuncu|sarı|sari|yeşil|yesil|mavi|mor|gri';
String? _colourOf(String word) => _colours[fold(word)];

/// Languages by name, in English and Turkish ("into English", "Türkçeye").
const _languages = {
  'english': 'en',
  'ingilizce': 'en',
  'turkish': 'tr',
  'turkce': 'tr',
  'arabic': 'ar',
  'arapca': 'ar',
  'german': 'de',
  'almanca': 'de',
  'french': 'fr',
  'fransizca': 'fr',
  'spanish': 'es',
  'ispanyolca': 'es',
  'italian': 'it',
  'italyanca': 'it',
  'russian': 'ru',
  'rusca': 'ru',
  'persian': 'fa',
  'farsi': 'fa',
  'farsca': 'fa',
  'portuguese': 'pt',
  'portekizce': 'pt',
  'dutch': 'nl',
  'hollandaca': 'nl',
  'chinese': 'zh',
  'cince': 'zh',
  'japanese': 'ja',
  'japonca': 'ja',
  'korean': 'ko',
  'korece': 'ko',
  'greek': 'el',
  'yunanca': 'el',
  'kurdish': 'ku',
  'kurtce': 'ku',
  'azerbaijani': 'az',
  'azerice': 'az',
  'hindi': 'hi',
  'urdu': 'ur',
  'ukrainian': 'uk',
  'ukraynaca': 'uk',
};
const _language =
    'english|ingilizce|turkish|türkçe|turkce|arabic|arapça|arapca|german|almanca|french|fransızca|fransizca|spanish|ispanyolca|italian|italyanca|russian|rusça|rusca|persian|farsi|farsça|farsca|portuguese|portekizce|dutch|hollandaca|chinese|çince|cince|japanese|japonca|korean|korece|greek|yunanca|kurdish|kürtçe|kurtce|azerbaijani|azerice|hindi|urdu|ukrainian|ukraynaca';
String? _languageCode(String word) => _languages[fold(word)];

/// Words that only say what the results are ("these files", "the selected clips", "from the library").
final _nouns = _w(
  r'(?:the\s+|all\s+)?(?:files?|assets?|clips?|videos?|photos?|pictures?|images?|items?|results?|media|ones?|recordings?|interviews?)|from\s+(?:the\s+)?(?:library|project)|(?:to|into)\s+(?:the\s+)?(?:recycle\s+bin|trash|bin)|dosya\p{L}*|medya\p{L}*|video\p{L}*|fotoğraf\p{L}*|fotograf\p{L}*|klip\p{L}*|resim\p{L}*|görsel\p{L}*|gorsel\p{L}*|kütüphane\p{L}*|kutuphane\p{L}*',
);

/// The results a phrase names, and whether anything else is in it.
({CommandTarget target, String rest}) _targetIn(String text) {
  final r = _Reader(text);
  final target = _takeTarget(r);
  while (r.take(_nouns)) {}
  return (target: target, rest: _leftover(r));
}

final _valueEdges = RegExp(r'^[:,\s]+|[\s,.;!?]+$');

/// A name or value as typed: the quote if there is one, else the words (edges trimmed).
String _valueOf(String text) {
  final q = _quoteRe.firstMatch(text);
  return (q != null ? _quoteOf(q, 1) ?? '' : text).trim().replaceAll(_valueEdges, '');
}

bool _test(String re, String s) => _i(re).hasMatch(s);

/// Work's actions: folders, deleting, names and fields, colour labels, bookmarks, proxies, contact
/// sheets, CSV, transfers, and the clip's words (summaries, translations, suggestions, chapters).
/// Strict like the rest: only the results and joining words may be left over, so "delete the
/// marker" or "move scenes at the airport" are not read as deleting or moving files.
AskCommand? _readManage(String text, AskLang lang, List<AskPerson> people) {
  AskCommand done(CommandAction action, CommandTarget target, [String? search]) => AskCommand(
    action: action,
    target: target,
    lang: lang,
    search: search != null && search.isNotEmpty ? search : null,
  );

  /// What is left is either the results ("these", "the selected") or a search ("today's uploads").
  AskCommand? onOrSearch(CommandAction action, String phrase) {
    final (:target, :rest) = _targetIn(phrase);
    if (rest.isEmpty) return done(action, target);
    if (target is! AutoTarget) return null;
    return done(action, const ResultsTarget(), phrase.trim());
  }

  AskCommand? only(CommandAction action, String phrase) {
    final (:target, :rest) = _targetIn(phrase);
    return rest.isNotEmpty ? null : done(action, target);
  }

  final body = text.replaceFirst(_lead, '').replaceFirst(lang == AskLang.tr ? _tailTr : _tailEn, '').trim();
  RegExpMatch? x(String re) => _iu(re).firstMatch(body);
  RegExpMatch? m;

  if (lang == AskLang.en) {
    // ---- The clip's words (on this device)
    if ((m = x(
          r'^(?:summari[sz]e|sum up|recap|give me (?:a\s+|the\s+)?(?:short\s+)?(?:summary|recap|gist|tl;?dr|rundown)|write (?:a\s+|the\s+)?summary|tl;?dr)(?:\s+(?:of|for))?\s*(.*)$',
        )) !=
        null) {
      return onOrSearch(const SummarizeAction(), m![1]!);
    }
    if ((m = x(
          r"^what(?:'s| is| are| was| were)\s+(it|this|these|they|that|those|the (?:clip|video|interview|selected(?: ones)?))\s+about\??$",
        )) !=
        null) {
      return only(const SummarizeAction(), m![1]!.replaceFirst(_i(r'^they$'), 'these'));
    }
    if ((m = x('^translate\\s+(.*?)(?:\\s+(?:in)?to\\s+($_language))?\$')) != null) {
      final what = m![1]!;
      final kind = _test(r'\b(?:text|ocr|on[- ]?screen|in the picture|writing|signs?)\b', what)
          ? TranslateWhat.ocr
          : _test(r'\b(?:titles?|names?)\b', what)
          ? TranslateWhat.title
          : _test(r'\bdescriptions?\b', what)
          ? TranslateWhat.description
          : TranslateWhat.transcript;
      final phrase = what
          .replaceAll(
            _i(
              r'\b(?:the\s+)?(?:transcripts?|subtitles?|captions?|what (?:is|was|they|she|he|it) (?:says?|said)|speech|text in the picture|on[- ]?screen text|text|ocr|on[- ]?screen|in the picture|titles?|names?|descriptions?)\b',
            ),
            ' ',
          )
          .replaceAll(_i(r'\b(?:of|for|in)\b'), ' ');
      return only(TranslateAction(kind, m[2] != null ? _languageCode(m[2]!) : null), phrase);
    }
    if ((m = x(
              r'^(?:auto-?tag|suggest|recommend|propose|generate|write|create|draft|come up with|give me|think of|find)\s+(?:me\s+)?(?:(?:some|a|an|the|new|better|good|a few|catchy)\s+)*(tags?|keywords?|titles?|names?|headlines?|descriptions?|captions?)?\s*(?:for|of|to)?\s*(.*)$',
            )) !=
            null &&
        (m![1] != null || _test(r'^auto-?tag', body))) {
      final word = m[1];
      final what = word == null || _test(r'^(?:tag|keyword)', word)
          ? SuggestWhat.tags
          : _test(r'^(?:title|name|headline)', word)
          ? SuggestWhat.title
          : SuggestWhat.description;
      return onOrSearch(SuggestAction(what), m[2]!);
    }
    if ((m = x(
          r'^(?:mark|add|make|create|find|show|detect|split\s+(?:it|them|this)?\s*into)\s+(?:the\s+)?(chapters?|sections?|topics?|(?:key|important|main|best|notable)\s+(?:moments?|parts?|points?|quotes?|lines?)|highlights?)(?:\s+as\s+markers?)?(?:\s+(?:of|in|for|on))?\s*(.*)$',
        )) !=
        null) {
      return onOrSearch(ChaptersAction(key: !_test(r'^(?:chapter|section|topic)', m![1]!)), m[2]!);
    }

    // ---- Colour labels: "label these red", "colour it blue", "give them a green label", "clear the colour"
    if ((m = x(
          '^(?:colou?r(?:-code)?|label|mark|flag)\\s+(.*?)\\s*(?:as\\s+|with\\s+(?:a\\s+|the\\s+)?|in\\s+)?($_colour)(?:\\s+(?:label|colou?r))?\$',
        )) !=
        null) {
      final r = only(LabelAction(_colourOf(m![2]!)), m[1]!);
      if (r != null) return r;
    }
    if ((m = x(
          '^(?:give|add|put|set|apply)\\s+(.*?)\\s*(?:a\\s+|the\\s+)?($_colour)\\s+(?:colou?r\\s+)?label(?:\\s+(?:to|on))?\\s*(.*)\$',
        )) !=
        null) {
      final r = only(LabelAction(_colourOf(m![2]!)), '${m[1]} ${m[3]}');
      if (r != null) return r;
    }
    if ((m = x(
          r'^(?:clear|remove|delete|drop)\s+(?:the\s+)?colou?r(?:\s+labels?)?(?:\s+(?:from|of|on))?\s*(.*)$|^unlabel\b\s*(.*)$',
        )) !=
        null) {
      return only(const LabelAction(null), m![1] ?? m[2] ?? '');
    }

    // ---- Bookmarks
    if ((m = x(r'^(?:un-?bookmark|un-?favou?rite)\b\s*(.*)$')) != null) {
      return only(const BookmarkAction(on: false), m![1]!);
    }
    if ((m = x(
          r'^(?:remove|take|delete|drop)\s+(.*?)\s+(?:from|out of)\s+(?:my\s+|the\s+)?(?:bookmarks|favou?rites)$',
        )) !=
        null) {
      return only(const BookmarkAction(on: false), m![1]!);
    }
    if ((m = x(r'^(?:bookmark|favou?rite)\b\s*(.*)$')) != null) return only(const BookmarkAction(on: true), m![1]!);
    if ((m = x(r'^(?:add|save|put|pin)\s+(.*?)\s+(?:to|in|into)\s+(?:my\s+|the\s+)?(?:bookmarks|favou?rites)$')) !=
        null) {
      return only(const BookmarkAction(on: true), m![1]!);
    }

    // ---- CSV, contact sheet, proxies, transfer
    if ((m = x(
          r'^(?:export|download|save|make|create|get|give me)\s+(.*?)\s*(?:as|to|in(?:to)?)\s+(?:an?\s+)?(?:csv|excel|spreadsheet|xlsx)(?:\s+file)?$',
        )) !=
        null) {
      return only(const CsvAction(), m![1]!);
    }
    if ((m = x(
          r'^(?:export|download|make|create|get|give me)\s+(?:a\s+|the\s+)?(?:csv|spreadsheet|excel(?:\s+file)?|list)(?:\s+(?:of|for|with))?\s*(.*)$',
        )) !=
        null) {
      return only(const CsvAction(), m![1]!);
    }
    if ((m = x(
          r'^(?:(?:make|create|build|print|show|open|generate)\s+)?(?:me\s+)?(?:a\s+|the\s+)?contact\s*-?\s*sheet(?:\s+(?:of|for|with))?\s*(.*)$',
        )) !=
        null) {
      return only(const SheetAction(), m![1]!);
    }
    if ((m = x(
          r'^(?:re-?)?transcode\b\s*(.*)$|^(?:make|create|generate|build|render|redo|regenerate|re-?create)\s+(?:(?:a|the|new)\s+)*(?:proxy|proxies|proxy files?|low-?res(?:olution)?(?:\s+(?:copies|versions?))?)(?:\s+(?:for|of))?\s*(.*)$',
        )) !=
        null) {
      return only(const ProxyAction(), m![1] ?? m[2] ?? '');
    }
    if ((m = x(r'^transfer\b\s*(.*?)(?:\s+to\s+.+)?$')) != null) return only(const TransferAction(), m![1]!);

    // ---- Names and fields
    if ((m = x(r'^rename\s+(.*)$')) != null) {
      final split = _i(r'^(.*?)\s+(?:to|as)\s+(.+)$').firstMatch(m![1]!);
      final (:target, :rest) = _targetIn(split != null ? split[1]! : m[1]!);
      if (split != null) return done(RenameAction(_valueOf(split[2]!)), target);
      // "rename these Election ###": what is left after the results is the new name.
      return done(RenameAction(_valueOf(rest)), target);
    }
    if ((m = x(
          r'^(?:set|change|update|edit|make)\s+(?:the\s+)?(names?|titles?|file\s*names?)(?:\s+(?:of|for|on)\s+(.+?))?\s+(?:to|as|=|:)\s*(.+)$',
        )) !=
        null) {
      return only(RenameAction(_valueOf(m![3]!)), m[2] ?? '');
    }
    if ((m = x(
          r'^(?:set|change|update|edit|write|make)\s+(?:the\s+)?([\p{L}][\p{L}\p{N} _-]{1,40}?)(?:\s+field)?(?:\s+(?:of|for|on)\s+(.+?))?\s+(?:to|as|=|:)\s*(.+)$',
        )) !=
        null) {
      final field = m![1]!.trim();
      if (!_test(
        r'^(?:tags?|labels?|markers?|marks?|trims?|rating|stars?|in|out|time|brightness|contrast|saturation|colou?r|it|them|these|this)$',
        field,
      )) {
        final value = _test(r'^(?:nothing|empty|blank|none)$', m[3]!.trim()) ? null : _valueOf(m[3]!);
        final r = only(
          FieldAction(_test(r'^(?:description|caption|summary)$', field) ? 'description' : field, value),
          m[2] ?? '',
        );
        if (r != null) return r;
      }
    }
    if ((m = x(r'^describe\s+(.*?)\s+as\s+(.+)$')) != null) {
      return only(FieldAction('description', _valueOf(m![2]!)), m[1]!);
    }
    if ((m = x(
          r'^(?:clear|empty|remove|delete|erase|blank)\s+(?:the\s+)?(?:(description|caption)|([\p{L}][\p{L}\p{N} _-]{1,30}?)\s+field)(?:\s+(?:of|from|on|for))?\s*(.*)$',
        )) !=
        null) {
      return only(FieldAction(m![1] != null ? 'description' : m[2]!.trim(), null), m[3]!);
    }

    // ---- Folders: "move these to Archive 2026", "copy the selected into Sports", "move today's uploads to Archive"
    if ((m = x(r'^(move|copy|duplicate|relocate|file)\s+(.*)\s+(?:to|into)\s+(.+)$')) != null ||
        (m = x(r'^(put|place|file)\s+(.*?)\s+(?:in|under)\s+(.+)$')) != null) {
      final copy = _test(r'^(?:copy|duplicate)$', m![1]!);
      final folder = _valueOf(
        m[3]!
            .replaceFirst(_i(r'^(?:the\s+)?(?:folder|directory|bin)\s+'), '')
            .replaceFirst(_i(r'\s+(?:folder|directory|bin)$'), '')
            .replaceFirst(_i(r'^the\s+'), ''),
      );
      if (_test(r'^(?:the\s+)?(?:clipboard|my clipboard)$', folder)) return null;
      // "move it to the trash" is deleting it (to the recycle bin).
      if (!copy && _test(r'^(?:the\s+)?(?:trash|recycle\s*bin|bin|rubbish|garbage)$', folder)) {
        return only(const DeleteAction(), m[2]!);
      }
      if (_test(r'^(?:put|place)$', m[1]!) && _targetIn(m[2]!).target is AutoTarget) return null;
      return onOrSearch(MoveAction(folder, copy: copy), m[2]!);
    }
    if ((m = x(r'^(move|copy)\s+(.+)$')) != null) {
      final (:target, :rest) = _targetIn(m![2]!);
      if (target is! AutoTarget && rest.isEmpty) {
        return done(MoveAction('', copy: _test(r'^copy$', m[1]!)), target);
      }
    }

    // ---- Delete (to the recycle bin): only the results may be named.
    if ((m = x(r'^(?:delete|trash|bin|remove|discard|erase|throw (?:away|out)|get rid of)\b\s*(.*)$')) != null) {
      return only(const DeleteAction(), m![1]!);
    }
    return null;
  }

  // ---- Turkish: the verb closes the message.
  RegExpMatch? tail(String verbs) => _iu('^(.*?)\\s*(?:$verbs)\$').firstMatch(body);
  if ((m = tail(
        r'özetle|ozetle|özetini\s+(?:çıkar|cikar|ver|yaz)|özet\s+(?:çıkar|cikar|ver|yaz)|ne\s+anlatıyor\??|ne\s+anlatiyor\??',
      )) !=
      null) {
    return onOrSearch(const SummarizeAction(), m![1]!);
  }
  // "İngilizceye": Turkish capitals lower-case the Turkish way, or "İ" never matches "i".
  if ((m = _iu('^(.*?)\\s*(?:($_language)(?:y?[ae])?\\s+)?(?:çevir|cevir|tercüme\\s+et|tercume\\s+et)\$')
              .firstMatch(lowerTr(body))) !=
          null &&
      (m![2] != null ||
          _iu(r'transkript|altyazı|altyazi|deşifre|desifre|yazı|yazi|başlı|basli|açıklama|aciklama|metn|metin')
              .hasMatch(m[1]!))) {
    final what = m[1]!;
    final kind = _iu('ekrandaki|yazı|yazi|ocr').hasMatch(what)
        ? TranslateWhat.ocr
        : _iu('başlı|basli|ad[ıi]n').hasMatch(what)
        ? TranslateWhat.title
        : _iu('açıklama|aciklama').hasMatch(what)
        ? TranslateWhat.description
        : TranslateWhat.transcript;
    final phrase = what.replaceAll(
      _iu(
        r'(?:transkript|altyazı|altyazi|deşifre|desifre|ekrandaki\s+yazı|ekrandaki\s+yazi|yazı|yazi|başlı|basli|açıklama|aciklama|metin|metn)\p{L}*',
      ),
      ' ',
    );
    return only(TranslateAction(kind, m[2] != null ? _languageCode(m[2]!) : null), phrase);
  }
  if ((m = tail(
        r'(etiket|anahtar\s+kelime|başlık|baslik|isim|açıklama|aciklama)\p{L}*\s+(?:öner|oner|yaz|üret|uret|oluştur|olustur|bul)',
      )) !=
      null) {
    final w = fold(m![2]!);
    final what = RegExp('^(?:etiket|anahtar)').hasMatch(w)
        ? SuggestWhat.tags
        : RegExp('^(?:baslik|isim)').hasMatch(w)
        ? SuggestWhat.title
        : SuggestWhat.description;
    return onOrSearch(SuggestAction(what), m[1]!);
  }
  if ((m = tail(
        r'(bölüm\p{L}*|bolum\p{L}*|(?:önemli|onemli|kilit|ana)\s+an\p{L}*)\s+(?:işaretle|isaretle|ayır|ayir|ekle|bul|göster|goster)|bölümlere\s+ayır|bolumlere\s+ayir',
      )) !=
      null) {
    final part = m![2];
    return onOrSearch(
      ChaptersAction(key: part != null && _iu('an').hasMatch(part) && !_iu('^b').hasMatch(part)),
      m[1]!,
    );
  }
  if ((m = tail(
        '($_colour)\\s+(?:renk\\p{L}*\\s+)?(?:etiket\\p{L}*\\s+)?(?:ver|koy|yap|ile işaretle|ile isaretle|olarak işaretle|olarak isaretle)',
      )) !=
      null) {
    final r = only(LabelAction(_colourOf(m![2]!)), m[1]!.replaceAll(_iu(r'renk\p{L}*'), ' '));
    if (r != null) return r;
  }
  if ((m = tail(r'renk\p{L}*\s+(?:etiket\p{L}*\s+)?(?:kaldır|kaldir|sil)')) != null) {
    return only(const LabelAction(null), m![1]!);
  }
  if ((m = tail(r'(?:yer\s+imlerinden|favorilerden)\s+(?:çıkar|cikar|kaldır|kaldir)')) != null) {
    return only(const BookmarkAction(on: false), m![1]!);
  }
  if ((m = tail(r'(?:yer\s+imlerine|favorilere)\s+(?:ekle|kaydet)')) != null) {
    return only(const BookmarkAction(on: true), m![1]!);
  }
  if ((m = tail(
        r'(?:csv|excel)\p{L}*\s+(?:olarak\s+)?(?:dışa\s+aktar|disa\s+aktar|indir|aktar|kaydet)|liste\p{L}*\s+(?:dışa\s+aktar|disa\s+aktar|indir)',
      )) !=
      null) {
    return only(const CsvAction(), m![1]!);
  }
  if ((m = tail(
        r'kontak\s+(?:baskı|baski|sayfa)\p{L}*(?:\s+(?:oluştur|olustur|yap|hazırla|hazirla|göster|goster|çıkar|cikar))?',
      )) !=
      null) {
    return only(const SheetAction(), m![1]!);
  }
  if ((m = tail(r'proxy\p{L}*\s+(?:oluştur|olustur|yap|üret|uret)|dönüştür|donustur|transcode\s+et')) != null) {
    return only(const ProxyAction(), m![1]!);
  }
  if ((m = tail(r'transfer\s+et')) != null) return only(const TransferAction(), m![1]!);
  if ((m = tail(r'(?:yeniden\s+adlandır|yeniden\s+adlandir)')) != null) {
    final named = _iu('^(.*?)\\s*(?:\'([^\']+)\'|"([^"]+)"|(\\S+))\\s+olarak\\s*\$').firstMatch(m![1]!);
    if (named != null) return only(RenameAction((named[2] ?? named[3] ?? named[4])!.trim()), named[1]!);
  }
  if ((m = tail(
        r'(?:adını|adini|adlarını|adlarini|ismini|isimlerini)\s+(.+?)\s+(?:olarak\s+)?(?:yap|değiştir|degistir|koy)',
      )) !=
      null) {
    return only(RenameAction(_valueOf(m![2]!)), m[1]!);
  }
  if ((m = tail(
        r'(?:açıklama|aciklama)\p{L}*\s+(.+?)\s+(?:olarak\s+)?(?:yap|değiştir|degistir|ayarla|güncelle|guncelle)',
      )) !=
      null) {
    return only(FieldAction('description', _valueOf(m![2]!)), m[1]!);
  }
  if ((m = tail(r'(?:açıklama|aciklama)\p{L}*\s+(?:sil|temizle|kaldır|kaldir)')) != null) {
    return only(const FieldAction('description', null), m![1]!);
  }
  if ((m = tail(
        r'([\p{L}][\p{L}\p{N} ]{1,30}?)\s+alan\p{L}*\s+(.+?)\s+(?:olarak\s+)?(?:yap|değiştir|degistir|ayarla|güncelle|guncelle)',
      )) !=
      null) {
    return only(FieldAction(m![2]!.trim(), _valueOf(m[3]!)), m[1]!);
  }
  if ((m = tail(r'(taşı|tasi|kopyala|kopyasını\s+(?:al|oluştur|olustur)|kopyasini\s+(?:al|olustur))')) != null) {
    final copy = _iu('^kop').hasMatch(m![2]!);
    final r = _Reader(m[1]!);
    final target = _takeTarget(r);
    while (r.take(_nouns)) {}
    final folder = _valueOf(
      r.rest
          .replaceAll(_iu(r'(?<![\p{L}])(?:klasör|klasor|dizin)\p{L}*'), ' ')
          .replaceAll(_iu(r'(?<![\p{L}])(?:içine|icine|altına|altina)(?![\p{L}])'), ' '),
    );
    if (folder.isEmpty && target is AutoTarget) return null;
    // "bağlantıyı kopyala", "adını kopyala": copying words, not files.
    if (_iu(r'^(?:bağlantı|baglanti|link|ad|isim|metin|yazı|yazi)\p{L}*$').hasMatch(folder)) return null;
    return done(MoveAction(folder, copy: copy), target);
  }
  if ((m = tail(
        r'sil|çöpe\s+at|cope\s+at|geri\s+dönüşüm\s+kutusuna\s+(?:at|gönder|taşı)|geri\s+donusum\s+kutusuna\s+(?:at|gonder|tasi)',
      )) !=
      null) {
    return only(const DeleteAction(), m![1]!);
  }
  return null;
}
