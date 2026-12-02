// Where the message box can help while an action is typed (the web's lib/ask/slots.ts): the caret
// is in a tag ("tag these as spo|") or in the name of a marker, trim or clip ("mark 1:20 as |").
// The box then offers names and tags to pick; nothing is written for the user.

import 'dart:convert';
import 'dart:math' as math;

import '../../ai/logic/unicode.dart';
import 'command.dart';
import 'query.dart';

enum SlotKind { tag, name }

/// The tag or name being typed at the caret.
class Slot {
  const Slot({
    required this.kind,
    required this.fragment,
    required this.from,
    required this.to,
    required this.command,
    required this.quoted,
  });

  final SlotKind kind;

  /// The words being typed, and where they are (to replace them).
  final String fragment;
  final int from;
  final int to;

  /// The command as it reads with something in the slot.
  final AskCommand command;

  /// Inside quotes ("bunları 'spo|' olarak etiketle"): the quote closes after the pick.
  final bool quoted;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'fragment': fragment,
    'from': from,
    'to': to,
    'command': command.toJson(),
    'quoted': quoted,
  };

  @override
  String toString() => 'Slot${jsonEncode(toJson())}';
}

const _probe = 'qzxprobe';

final _openQuote = RegExp('(["“‘\'])([^"“”‘’\']*)\$');
final _closeQuote = RegExp('^["”’\']');
final _starts = [
  RegExp(r'(?:^|\s)(?:as|called|named|with|olarak)\s+', caseSensitive: false),
  RegExp(r'[:,]\s*'),
  RegExp('#'),
  RegExp(r'\d{1,2}:\d{2}(?::\d{2})?(?:\.\d{1,3})?(?:\s*-\s*\d{1,2}:\d{2}(?::\d{2})?(?:\.\d{1,3})?)?\s+'),
];
final _doubleQuote = RegExp('["“”]');

/// The slot at the caret, if the message is an action with a tag or a name being typed there.
Slot? findSlot(String text, int caret, {List<AskPerson> people = const []}) {
  final before = text.substring(0, caret);
  final after = text.substring(caret);
  // Typing at the end, or inside quotes that close right after.
  final quote = _openQuote.firstMatch(before);
  if (after.trim().isNotEmpty && !(quote != null && _closeQuote.hasMatch(after))) return null;

  final starts = <({int at, bool quoted})>[];
  if (quote != null) {
    starts.add((at: before.length - quote[2]!.length, quoted: true));
  } else {
    // After "as", "called", "named", ":", a comma or "#", or (Turkish logging) after a time.
    for (final re in _starts) {
      final last = re.allMatches(before).lastOrNull?.end;
      if (last != null && !_doubleQuote.hasMatch(before.substring(last))) starts.add((at: last, quoted: false));
    }
  }
  // The latest place wins ("tag these as sport, fi|": after the comma).
  for (final (:at, :quoted) in stableSorted(starts, (a, b) => b.at - a.at)) {
    final fragment = before.substring(at);
    if (fragment.length > 60) continue;
    // A tag goes in as typed (other tags stay as they are); a name in quotes, so it is read whole.
    final tagged = readCommand('${text.substring(0, at)}$_probe$after', people: people);
    switch (tagged?.action) {
      case TagAction(:final tags) when tags.contains(_probe):
        return Slot(
          kind: SlotKind.tag,
          fragment: fragment,
          from: at,
          to: caret,
          command: tagged!.copyWith(
            action: TagAction([
              for (final t in tags)
                if (t != _probe) t,
            ]),
          ),
          quoted: quoted,
        );
      case UntagAction(:final tags) when tags.contains(_probe):
        return Slot(
          kind: SlotKind.tag,
          fragment: fragment,
          from: at,
          to: caret,
          command: tagged!.copyWith(
            action: UntagAction([
              for (final t in tags)
                if (t != _probe) t,
            ]),
          ),
          quoted: quoted,
        );
      default:
        break;
    }
    final named = readCommand('${text.substring(0, at)}${quoted ? _probe : '"$_probe"'}$after', people: people);
    final action = switch (named?.action) {
      final MarkerAction a when a.name == _probe => a.copyWith(name: ''),
      final TrimAction a when a.name == _probe => a.copyWith(name: ''),
      final CutAction a when a.name == _probe => a.copyWith(name: ''),
      _ => null,
    };
    if (action != null) {
      return Slot(
        kind: SlotKind.name,
        fragment: fragment,
        from: at,
        to: caret,
        command: named!.copyWith(action: action),
        quoted: quoted,
      );
    }
  }
  return null;
}

enum SuggestionSource { library, recent, nearby, clip, search }

/// One suggestion: what is inserted, and where it comes from.
class Suggestion {
  const Suggestion(this.value, this.source, {this.count});

  final String value;
  final SuggestionSource source;

  /// Times used in the library (library tags).
  final int? count;

  @override
  bool operator ==(Object other) =>
      other is Suggestion && other.value == value && other.source == source && other.count == count;

  @override
  int get hashCode => Object.hash(value, source, count);

  @override
  String toString() => 'Suggestion($value, ${source.name}, $count)';
}

const _order = {
  SuggestionSource.library: 0,
  SuggestionSource.recent: 1,
  SuggestionSource.nearby: 2,
  SuggestionSource.search: 3,
  SuggestionSource.clip: 4,
};
final _hash = RegExp('^#');
final _wordBreak = RegExp(r'[\s_-]+');

/// Tags to offer for what is typed: tags already in the library first (the same spelling keeps the
/// archive tidy), then recent ones, tags on related clips, and words from the clip itself. Typed
/// letters must start a word of the tag; tags the message or the clip already has are left out.
List<Suggestion> rankTags(String fragment, List<Suggestion> sources, [List<String> exclude = const [], int limit = 6]) {
  final f = fold(fragment.trim().replaceFirst(_hash, ''));
  final out = <String, (Suggestion, double)>{};
  final skip = exclude.map(fold).toSet();
  for (final s in sources) {
    final v = s.value.trim();
    final k = fold(v);
    if (v.isEmpty || skip.contains(k) || v.length > 40) continue;
    final int match;
    if (f.isEmpty) {
      match = 1;
    } else if (k == f) {
      match = 0;
    } else if (k.startsWith(f)) {
      match = 1;
    } else if (k.split(_wordBreak).any((w) => w.startsWith(f))) {
      match = 2;
    } else {
      continue;
    }
    // Exactly what was typed is no help unless it exists (it says "yes, this tag is in use").
    if (match == 0 && s.source != SuggestionSource.library && s.source != SuggestionSource.recent) continue;
    final double score = match * 10 + _order[s.source]! - math.min(3.0, math.log(1 + (s.count ?? 0)) / math.ln10);
    final seen = out[k];
    if (seen == null || score < seen.$2) {
      out[k] = (Suggestion(v, s.source, count: math.max(s.count ?? 0, seen?.$1.count ?? 0)), score);
    }
  }
  return stableSorted(
    out.values,
    (a, b) => a.$2 != b.$2 ? cmpNum(a.$2 - b.$2) : localeCompare(a.$1.value, b.$1.value),
  ).take(limit).map((x) => x.$1).toList();
}

/// Names (marker, trim, clip) matching what is typed; all of them while nothing is.
List<String> rankNames(String fragment, List<String> names, [int limit = 6]) {
  final f = fold(fragment.trim());
  return names.where((n) => f.isEmpty || (fold(n).contains(f) && fold(n) != f)).take(limit).toList();
}

// ---------------------------------------------------------------- Recent tags

/// Where the web keeps the recent tags (localStorage), as a JSON list of strings.
const recentTagsKey = 'mam.ask.recentTags';

/// Tags used lately, newest first (at most 30). [load] and [save] read and write the JSON list the
/// web keeps under [recentTagsKey]; without them the list lives in memory.
class RecentTags {
  RecentTags({this.load, this.save});

  final String? Function()? load;
  final void Function(String json)? save;
  List<String>? _tags;

  List<String> get tags {
    if (_tags != null) return _tags!;
    try {
      final list = jsonDecode(load?.call() ?? '[]');
      _tags = list is List
          ? [
              for (final x in list)
                if (x is String) x,
            ]
          : [];
    } catch (_) {
      _tags = [];
    }
    return _tags!;
  }

  /// Tags just used go first next time.
  void remember(List<String> used) {
    _tags = [...used, ...tags.where((x) => !used.any((t) => fold(t) == fold(x)))].take(30).toList();
    try {
      save?.call(jsonEncode(_tags));
    } catch (_) {
      // Nothing remembered beyond this run.
    }
  }
}
