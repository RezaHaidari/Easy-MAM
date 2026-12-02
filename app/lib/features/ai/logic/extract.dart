// Instant, model-free reading of a clip's text (the web's lib/ai/extract.ts): the key moments of
// its transcript, where its topic changes (chapters), the names and terms it keeps coming back to
// (tags), and a description and title ideas built from those. Runs in a few milliseconds in any
// language with spaces between words (English and Turkish stop words are known). It never writes
// new words: everything it returns is said, written or shown in the clip, so nothing is invented.

import 'dart:math' as math;

import 'unicode.dart';

const _stopWords =
    // English
    'a an and are as at be been being but by can could did do does doing done for from had has have having he her '
    "here hers him his how i if in into is it its it's just let me more most my no nor not now of off on once only or "
    "other our ours out over own same she should so some such than that that's the their theirs them then there "
    'these they this those through to too under until up very was we were what when where which while who whom why '
    'will with would you your yours yourself also about again against all am any because before below between both '
    'down during each few further get got go going gone like make made many may might much must new one per said '
    'say says see seen still take thing things think through today tonight told us use used way well went yes yeah '
    'okay ok really right back even ever every first last next look lot little big good great know want need come '
    'came after outside inside around across since toward towards without within among near onto upon though '
    'although whether already almost always never often perhaps quite rather soon yet ago away either neither else '
    "enough there's we're they're i'm don't didn't can't won't"
    // Turkish
    ' ve ile de da bu şu o bir için gibi ama fakat ancak çok daha en mi mı mu mü ne neden nasıl her hiç ki ya yani '
    'diye olan olarak oldu olur olacak var yok ise eğer sonra önce şimdi bugün burada orada ben sen biz siz onlar '
    'bunu şunu onu bunun onun bize size kadar göre karşı üzerinde altında içinde arasında tüm bütün bazı birçok '
    'değil evet hayır sadece bile artık hem veya yada ayrıca şöyle böyle çünkü hep hala hâlâ kendi aynı başka şey '
    'şeyi biraz tabii zaten işte';

final _ws = RegExp(r'\s+');

/// Lower case without accents (so "İstanbul" and "istanbul", "için" and "icin" match).
String _fold(String w) => stripNfkd(lowerTr(w).replaceAll('ı', 'i'));

final Set<String> _stop = () {
  final words = _stopWords.split(_ws).toSet();
  return {...words, ...words.map(_fold)};
}();

final _wordRe = RegExp('[\\p{L}\\p{N}\'’]+', unicode: true);
final _apostropheTail = RegExp('[\'’].*\$');
final _digits = RegExp(r'^\d+$');

/// Content words of a text (no stop words, numbers or one-letter words).
List<String> contentWords(String text) => [
  for (final m in _wordRe.allMatches(text))
    if (_fold(m[0]!.replaceFirst(_apostropheTail, '')) case final w
        when w.length > 2 && !_stop.contains(w) && !_digits.hasMatch(w))
      w,
];

final _stemEnd = RegExp(r'(lerin|ların|leri|ları|ler|lar|ings|ing|ies|es|s)$', unicode: true);

/// A light stem, so "elections" and "election", "videolar" and "video" count as one word.
String _stem(String w) {
  final s = w.replaceFirst(_stemEnd, '');
  return s.isEmpty ? w : s;
}

typedef _Vec = Map<String, double>;

_Vec _vector(String text) {
  final v = <String, double>{};
  for (final w in contentWords(text)) {
    final k = _stem(w);
    v[k] = (v[k] ?? 0) + 1;
  }
  return v;
}

double _cosine(_Vec a, _Vec b) {
  var dot = 0.0, na = 0.0, nb = 0.0;
  for (final MapEntry(key: k, value: x) in a.entries) {
    na += x * x;
    dot += x * (b[k] ?? 0);
  }
  for (final x in b.values) {
    nb += x * x;
  }
  return na != 0 && nb != 0 ? dot / math.sqrt(na * nb) : 0;
}

/// A line of a clip's text and where it is (seconds).
class TimedLine {
  const TimedLine({required this.text, required this.start, required this.end});

  final String text;
  final double start;
  final double end;

  Map<String, Object?> toJson() => {'text': text, 'start': start, 'end': end};

  @override
  bool operator ==(Object other) =>
      other is TimedLine && other.runtimeType == runtimeType && other.text == text && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(text, start, end);

  @override
  String toString() => 'TimedLine($text, $start–$end)';
}

/// A line picked from a list, with its [index] in that list.
class Line extends TimedLine {
  const Line({required this.index, required super.text, required super.start, required super.end});

  final int index;

  @override
  Map<String, Object?> toJson() => {'index': index, ...super.toJson()};

  @override
  bool operator ==(Object other) => other is Line && other.index == index && super == other;

  @override
  int get hashCode => Object.hash(index, super.hashCode);
}

class _Scored {
  _Scored(this.line, this.index, this.v);
  final TimedLine line;
  final int index;
  final _Vec v;
}

/// The lines that say most about the clip, in the order they are said: the most telling line of
/// each topic (so every story in a bulletin is there), then the next most telling. Short fillers
/// ("Thank you.") never count.
List<Line> keyMoments(List<TimedLine> lines, [int count = 4]) {
  final all = [
    for (final (index, l) in lines.indexed)
      if (_vector(l.text) case final v when v.length >= 3) _Scored(l, index, v),
  ];
  if (all.isEmpty) return [];
  // How rare a word is across lines (common words say less).
  final df = <String, int>{};
  for (final l in all) {
    for (final k in l.v.keys) {
      df[k] = (df[k] ?? 0) + 1;
    }
  }
  double idf(String k) => math.log(1 + all.length / (df[k] ?? 1));
  _Vec sum(List<_Scored> list) {
    final v = <String, double>{};
    for (final l in list) {
      for (final MapEntry(key: k, value: x) in l.v.entries) {
        v[k] = (v[k] ?? 0) + x * idf(k);
      }
    }
    return v;
  }

  double score(_Scored l, _Vec around) =>
      _cosine({for (final MapEntry(key: k, value: x) in l.v.entries) k: x * idf(k)}, around) *
      (1 + math.min(1, l.v.length / 12) * 0.3);

  final sections = topicSections(lines, max: count);
  final picked = <int, _Scored>{};
  // The most telling line of each topic, central to its own part.
  for (final (i, s) in sections.indexed) {
    final end = i + 1 < sections.length ? sections[i + 1].start : lines.length;
    final part = all.where((l) => l.index >= s.start && l.index < end).toList();
    if (part.isEmpty || picked.length >= count) continue;
    final around = sum(part);
    final best = part.reduce((a, b) => score(b, around) > score(a, around) ? b : a);
    picked[best.index] = best;
  }
  // Then the most central lines overall, not repeating one already picked.
  final whole = sum(all);
  for (final l in stableSorted(all, (a, b) => cmpNum(score(b, whole) - score(a, whole)))) {
    if (picked.length >= count) break;
    if (picked.containsKey(l.index) || picked.values.any((p) => _cosine(p.v, l.v) > 0.5)) continue;
    picked[l.index] = l;
  }
  final out = picked.values.toList()..sort((a, b) => a.index - b.index);
  return [for (final p in out) Line(index: p.index, text: p.line.text, start: p.line.start, end: p.line.end)];
}

/// A chapter: the line it starts at, and its title.
class Section {
  const Section({required this.start, required this.title});

  /// Index of the line it starts at.
  final int start;
  final String title;

  Map<String, Object?> toJson() => {'start': start, 'title': title};

  @override
  bool operator ==(Object other) => other is Section && other.start == start && other.title == title;

  @override
  int get hashCode => Object.hash(start, title);

  @override
  String toString() => 'Section($start, $title)';
}

/// Where the topic changes (TextTiling): the similarity of the words before and after each line
/// gap, cut at the deepest valleys. Each chapter is titled by the terms that mark it most.
List<Section> topicSections(List<TimedLine> lines, {int? max, int? minLines}) {
  final n = lines.length;
  final min = minLines ?? math.max(2, jsRound(n / 12));
  if (n < min * 2) return n > 0 ? [Section(start: 0, title: _sectionTitle([for (final l in lines) l.text]))] : [];
  final vecs = [for (final l in lines) _vector(l.text)];
  final w = math.max(2, math.min(6, jsRound(n / 10)));
  _Vec join(int from, int to) {
    final v = <String, double>{};
    for (var i = math.max(0, from); i < math.min(n, to); i++) {
      for (final MapEntry(key: k, value: x) in vecs[i].entries) {
        v[k] = (v[k] ?? 0) + x;
      }
    }
    return v;
  }

  // Similarity across each gap (between line i-1 and i).
  final sim = [for (var i = 1; i < n; i++) _cosine(join(i - w, i), join(i, i + w))];
  // Depth of each valley: how far it sits below the peaks on either side.
  final depth = [
    for (final (i, s) in sim.indexed)
      () {
        var left = s;
        for (var j = i; j >= 0 && sim[j] >= left; j--) {
          left = sim[j];
        }
        var right = s;
        for (var j = i; j < sim.length && sim[j] >= right; j++) {
          right = sim[j];
        }
        return left - s + (right - s);
      }(),
  ];
  final count = depth.isEmpty ? 1 : depth.length;
  final mean = depth.fold(0.0, (a, b) => a + b) / count;
  final sd = math.sqrt(depth.fold(0.0, (a, b) => a + math.pow(b - mean, 2)) / count);
  final cuts = stableSorted(
    [
      for (final (i, d) in depth.indexed)
        if (d > 0 && d >= mean + sd * 0.5) (at: i + 1, d: d),
    ],
    (a, b) => cmpNum(b.d - a.d),
  );
  final starts = [0];
  for (final c in cuts) {
    if (starts.length >= (max ?? 8)) break;
    if (starts.every((s) => (s - c.at).abs() >= min) && n - c.at >= min) starts.add(c.at);
  }
  starts.sort();
  final texts = [for (final l in lines) l.text];
  final sections = [
    for (final (i, s) in starts.indexed)
      Section(start: s, title: _sectionTitle(texts.sublist(s, i + 1 < starts.length ? starts[i + 1] : n), texts)),
  ];
  // Neighbours with the same title are one chapter.
  return [
    for (final (i, s) in sections.indexed)
      if (i == 0 || jsLower(s.title) != jsLower(sections[i - 1].title)) s,
  ];
}

String _capitalized(String s) => s.isEmpty ? s : jsUpper(s[0]) + s.substring(1);

/// The terms that mark these lines most (against the whole text), as a short title.
String _sectionTitle(List<String> part, [List<String>? whole]) {
  final phrases = keyPhrases(part.join(' '), count: 3, against: (whole ?? part).join(' '));
  if (phrases.isEmpty) return part.isEmpty ? '' : part.first.split(_ws).take(5).join(' ');
  return _capitalized(phrases.take(2).join(', '));
}

class _Gram {
  _Gram(this.text, this.key, this.n, this.occ, this.name);
  final String text;
  final String key;
  final int n;
  int occ;
  bool name;
}

final _sentenceBreak = RegExp('[.!?;:,()"“”«»\\n]+', unicode: true);
final _wordEdges = RegExp('^[^\\p{L}\\p{N}]+|[^\\p{L}\\p{N}\'’]+\$', unicode: true);
final _suffix = RegExp('[\'’]\\p{L}{1,5}\$', unicode: true);
final _capital = RegExp(r'^\p{Lu}', unicode: true);

/// Runs of content words (between stop words and punctuation), as written, with name flags.
Map<String, _Gram> _grams(String text) {
  final out = <String, _Gram>{};
  for (final sentence in text.split(_sentenceBreak)) {
    final words = sentence.split(_ws).where((w) => w.isNotEmpty).toList();
    var run = <({String word, String key, bool name})>[];
    void flush() {
      for (var i = 0; i < run.length; i++) {
        for (var n = 1; n <= 3 && i + n <= run.length; n++) {
          final part = run.sublist(i, i + n);
          final key = part.map((w) => w.key).join(' ');
          final hit = out[key];
          final name = part.every((w) => w.name);
          if (hit != null) {
            hit.occ++;
            hit.name = hit.name || name;
          } else {
            out[key] = _Gram(part.map((w) => w.word).join(' '), key, n, 1, name);
          }
        }
      }
      run = [];
    }

    for (final (i, raw) in words.indexed) {
      final word = raw.replaceAll(_wordEdges, '').replaceFirst(_suffix, '');
      final folded = _fold(word);
      if (word.isEmpty || _stop.contains(folded) || folded.length < 3 || _digits.hasMatch(word)) {
        flush();
        continue;
      }
      // A capital that is not just the start of a sentence marks a name.
      run.add((word: word, key: _stem(folded), name: i > 0 && _capital.hasMatch(word)));
    }
    flush();
  }
  return out;
}

/// Key phrases: the names and terms a text keeps coming back to (repeated one- to three-word runs
/// of content words; names count extra), as written in the text, most telling first. With
/// [against], terms special to this part of a longer text rank first (for chapter titles).
List<String> keyPhrases(String text, {int count = 8, String? against}) {
  final local = _grams(text);
  final whole = against != null && against.isNotEmpty ? _grams(against) : null;
  // A name is a name wherever it was seen capitalised mid-sentence.
  final names = {for (final g in (whole ?? local).values) if (g.name) g.key};
  final ranked = stableSorted(
    [
      for (final g in local.values)
        () {
          final name = names.contains(g.key);
          var score = g.occ * math.pow(g.n, 0.7) * (name ? 1.6 : 1);
          if (g.occ < 2 && !name) score *= whole != null ? 0.6 : 0.3;
          if (whole != null) score *= 1 + g.occ / math.max(1, whole[g.key]?.occ ?? g.occ);
          return (g: g, score: score);
        }(),
    ],
    (a, b) => a.score != b.score ? cmpNum(b.score - a.score) : b.g.n - a.g.n,
  );
  final out = <_Gram>[];
  for (final (:g, score: _) in ranked) {
    // Not part of, nor containing, a phrase already taken.
    if (out.any((o) => ' ${o.key} '.contains(' ${g.key} ') || ' ${g.key} '.contains(' ${o.key} '))) continue;
    out.add(g);
    if (out.length >= count) break;
  }
  return [for (final g in out) g.text];
}

final _endsSentence = RegExp(r'[.!?…]$');
final _lastWord = RegExp(r'\s+\S*$');

/// A description from the key moments: the clip's own words, two or three sentences, ≤ [max]
/// characters.
String describeFrom(List<TimedLine> moments, [int max = 320]) {
  var out = '';
  for (final m in moments) {
    final s = m.text.trim().replaceAll(_ws, ' ');
    final next = out.isNotEmpty
        ? '$out ${_endsSentence.hasMatch(out) ? '' : '. '}$s'.replaceAll(_ws, ' ')
        : s;
    if (next.length > max && out.isNotEmpty) break;
    out = next;
  }
  return out.length > max ? '${out.substring(0, max - 1).replaceFirst(_lastWord, '')}…' : out;
}

/// Title ideas from the key phrases: "City hall budget", "Crowds at city hall".
List<String> titleIdeas(String text, [int count = 3]) => keyPhrases(text, count: count * 2)
    .where((p) => p.split(_ws).length >= 2 || _capital.hasMatch(p))
    .take(count)
    .map(_capitalized)
    .toList();
