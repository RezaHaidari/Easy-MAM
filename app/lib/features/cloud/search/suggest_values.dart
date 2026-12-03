import 'prompt_filters.dart';

/// Autocomplete from the data (the web's `lib/search/suggest-values.ts`): while the search box
/// is typed in, real values (people, tags, uploaders, formats) are offered as the phrase the
/// prompt reads ("flo" → "tagged flood", "may" → "with Maya Torres", "ale" → "uploaded by
/// alex", "mx" → "mxf files"). Pure: the values come from a [Vocabulary], gathered from what
/// the app has already loaded (`vocabulary.dart`).
///
/// API: `valueSuggestions(input, vocabulary, limit: 4)` → [ValueSuggestion]s; picking one
/// puts `s.text` in the box (Tab completes), and `applyPrompt` reads it back into the filter.
enum ValueKind { person, tag, uploader, format }

class Vocabulary {
  const Vocabulary({this.tags = const [], this.people = const [], this.uploaders = const [], this.formats = const []});

  /// Most used first.
  final List<String> tags;
  final List<AskPerson> people;
  final List<String> uploaders;
  final List<String> formats;

  static const empty = Vocabulary();
}

class ValueSuggestion {
  const ValueSuggestion({required this.kind, required this.value, required this.text});
  final ValueKind kind;
  final String value;

  /// The whole box after picking it.
  final String text;

  @override
  String toString() => 'ValueSuggestion($kind, $value, $text)';
}

const _order = ValueKind.values;

/// Words too common to complete on their own ("in", "by" start phrases rather than values).
final _stop = 'in on at by of to the and with from for only also all any'.split(' ').toSet();

final _plainValue = RegExp(r'^[\p{L}\p{N}._-]+$', unicode: true);
bool _plain(String v) => _plainValue.hasMatch(v);

/// The phrase that `applyPrompt` (`prompt_filters.dart`) turns back into the filter.
String phraseFor(ValueKind kind, String value) => switch (kind) {
  ValueKind.tag => _plain(value) ? 'tagged $value' : 'tagged "$value"',
  ValueKind.person => 'with $value',
  ValueKind.uploader => _plain(value) ? 'uploaded by $value' : 'by:"$value"',
  ValueKind.format => askFormats.contains(value) ? '$value files' : 'format:$value',
};

/// The value as written after its lead-in ("tagged …", "uploaded by …"), quoted when it must
/// be.
String _valueAfterLead(ValueKind kind, String value) => kind == ValueKind.tag && !_plain(value) ? '"$value"' : value;

List<String> _values(Vocabulary vocab, ValueKind kind) => switch (kind) {
  ValueKind.tag => vocab.tags,
  ValueKind.person => [
    for (final p in vocab.people)
      if (p.name != null && p.name!.isNotEmpty) p.name!,
  ],
  ValueKind.uploader => vocab.uploaders,
  ValueKind.format => vocab.formats,
};

/// Starts with the typed text, or (for one word) one of its words does.
int _matches(String value, String typed, bool anyWord) {
  final v = value.toLowerCase();
  if (v.startsWith(typed)) return 2;
  return anyWord && v.split(RegExp(r'[\s._-]+')).any((w) => w.startsWith(typed)) ? 1 : 0;
}

/// Lead-ins that say which kind of value follows; the value being typed is the last group.
final _leads = <(RegExp, ValueKind)>[
  (RegExp(r'(?:^|\s)(tagged(?: with| as)? "?)([^"]*)$', caseSensitive: false), ValueKind.tag),
  (
    RegExp(r"(?:^|\s)((?:with|featuring|showing) )([\p{L}\p{N}' .-]*)$", caseSensitive: false, unicode: true),
    ValueKind.person,
  ),
  (
    RegExp(r'(?:^|\s)((?:uploaded|created|added) by )([\p{L}\p{N}._-]*)$', caseSensitive: false, unicode: true),
    ValueKind.uploader,
  ),
];

/// Values for what is being typed at the end of [input]. After a lead-in ("tagged fl",
/// "uploaded by ", "with ma") only that kind is offered and only the value is completed;
/// otherwise the last words are matched against every kind and replaced by the whole phrase.
List<ValueSuggestion> valueSuggestions(String input, Vocabulary vocab, {int limit = 6}) {
  final out = <ValueSuggestion>[];
  final lower = input.toLowerCase();
  void add(ValueSuggestion s) {
    if (out.length >= limit || out.any((x) => x.text == s.text)) return;
    // Exactly what is typed already: nothing to complete.
    if (lower.trimRight() == s.text.toLowerCase().trimRight()) return;
    out.add(s);
  }

  for (final (re, kind) in _leads) {
    final m = re.firstMatch(input);
    if (m == null) continue;
    final typed = m[2]!.toLowerCase().trimLeft();
    final head = input.substring(0, m.end - m[2]!.length);
    // "with proxy" is a phrase, not a value: only offer what matches.
    final ranked = [
      for (final v in _values(vocab, kind))
        (v: v, score: typed.isNotEmpty ? _matches(v, typed, true) : 1),
    ].where((x) => x.score > 0 && x.v.toLowerCase() != typed).toList();
    _stableSort(ranked, (a, b) => b.score - a.score);
    for (final (:v, score: _) in ranked) {
      add(ValueSuggestion(kind: kind, value: v, text: head + _valueAfterLead(kind, v)));
    }
    if (out.isNotEmpty || typed.isNotEmpty) return out;
  }

  final words = input.split(RegExp(r'\s+'));
  if (words.last.isEmpty) return out;
  // The last three, two, then one words, so "maya to" finds "Maya Torres".
  for (var n = words.length < 3 ? words.length : 3; n >= 1; n--) {
    final typed = words.sublist(words.length - n).join(' ').toLowerCase();
    if (typed.length < 2 || (n == 1 && _stop.contains(typed))) continue;
    final head = words.sublist(0, words.length - n).join(' ');
    final found = <({ValueKind kind, String value, String text, int score, int rank})>[];
    for (final kind in _order) {
      var perKind = 0;
      for (final v in _values(vocab, kind)) {
        final score = _matches(v, typed, n == 1);
        if (score == 0 || perKind >= 2) continue;
        perKind++;
        // Typed in full ("flood"): still worth offering as the filter, not as itself.
        found.add((
          kind: kind,
          value: v,
          text: '$head${head.isNotEmpty ? ' ' : ''}${phraseFor(kind, v)}',
          score: score,
          rank: _order.indexOf(kind),
        ));
      }
    }
    if (found.isEmpty) continue;
    _stableSort(found, (a, b) => b.score != a.score ? b.score - a.score : a.rank - b.rank);
    for (final f in found) {
      if (!lower.contains(phraseFor(f.kind, f.value).toLowerCase())) {
        add(ValueSuggestion(kind: f.kind, value: f.value, text: f.text));
      }
    }
    return out;
  }
  return out;
}

/// Sorts in place keeping equal items in order (as the web's `Array.sort`).
void _stableSort<T>(List<T> list, int Function(T a, T b) compare) {
  final indexed = [for (final (i, x) in list.indexed) (i, x)]
    ..sort((a, b) {
      final c = compare(a.$2, b.$2);
      return c != 0 ? c : a.$1 - b.$1;
    });
  list
    ..clear()
    ..addAll([for (final (_, x) in indexed) x]);
}

/// Adds [value] to a frequency table (case-insensitive, first spelling kept).
void countValue(Map<String, ({String value, int n})> table, String? value) {
  final v = value?.trim();
  if (v == null || v.isEmpty) return;
  final key = v.toLowerCase();
  final hit = table[key];
  table[key] = hit == null ? (value: v, n: 1) : (value: hit.value, n: hit.n + 1);
}

/// Most frequent first.
List<String> byUse(Map<String, ({String value, int n})> table) {
  final list = table.values.toList()..sort((a, b) => b.n != a.n ? b.n - a.n : a.value.compareTo(b.value));
  return [for (final x in list) x.value];
}

/// A file extension as the prompt reads it ("MXF", ".mov" → "mxf", "mov"); null when it is
/// not one.
String? formatOf(String? extension) {
  final ext = extension?.trim().replaceFirst(RegExp(r'^\.'), '').toLowerCase();
  return ext != null && RegExp(r'^[a-z0-9]{2,5}$').hasMatch(ext) && RegExp('[a-z]').hasMatch(ext) ? ext : null;
}
