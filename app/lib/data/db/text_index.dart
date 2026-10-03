import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart';

import 'sqlite.dart';

/// A moment whose text matches a search (one annotation of an analysis).
class TextHit {
  const TextHit({
    required this.key,
    required this.annotation,
    required this.kind,
    required this.start,
    required this.end,
    required this.score,
    required this.title,
  });

  /// The engine's cache key of the file (items share it when their content is the same).
  final String key;
  final String annotation;
  final String kind;
  final double start;
  final double end;

  /// Relevance, 0..1.
  final double score;
  final String title;
}

/// The words of every analysis (descriptions, speech, tags, objects) in a full-text index
/// in the library database (SQLite FTS5, with stemming). A search takes milliseconds in a
/// library of any size and needs nothing of the engine, so it is just as quick while files
/// are being analysed. Each file's rows have consecutive row ids, so replacing or removing
/// them touches only those rows.
class TextIndex {
  TextIndex._(this.db, this.available);

  /// Creates the tables when missing; [available] is false when this SQLite has no FTS5
  /// (searches then go to the engine).
  factory TextIndex.open(Database db) {
    try {
      db.execute(
        'CREATE VIRTUAL TABLE IF NOT EXISTS notes USING fts5(body, words, key UNINDEXED, aid UNINDEXED, '
        'kind UNINDEXED, t0 UNINDEXED, t1 UNINDEXED, conf UNINDEXED, title UNINDEXED, '
        "tokenize = 'porter unicode61 remove_diacritics 2', prefix = '2 3')",
      );
      db.execute(
        'CREATE TABLE IF NOT EXISTS notes_keys(key TEXT PRIMARY KEY, first INTEGER NOT NULL, last INTEGER NOT NULL)',
      );
      // Ranked by BM25 with the keywords counting twice (stored with the table, once: a
      // search's own connection must not write).
      if (db.scalar("SELECT v FROM notes_config WHERE k = 'rank'") == null) {
        db.execute("INSERT INTO notes(notes, rank) VALUES('rank', 'bm25(1.0, 2.0)')");
      }
      return TextIndex._(db, true);
    } on SqliteException {
      return TextIndex._(db, false);
    }
  }

  final Database db;
  final bool available;

  /// Whether [key]'s analysis is in the index.
  bool has(String key) => available && db.scalar('SELECT 1 FROM notes_keys WHERE key = ?', [key]) != null;

  /// Replaces [key]'s rows with [annotations].
  void put(String key, List<Annotation> annotations) {
    if (!available) return;
    db.transaction(() {
      remove(key);
      final last = db.scalar('SELECT rowid FROM notes ORDER BY rowid DESC LIMIT 1') as int? ?? 0;
      final insert = db.prepare(
        'INSERT INTO notes(rowid, body, words, key, aid, kind, t0, t1, conf, title) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      );
      var rowid = last;
      for (final a in annotations) {
        final body = [a.text, a.label, a.category, a.scene?.setting ?? ''].where((s) => s.isNotEmpty).join(' ');
        if (body.isEmpty && a.keywords.isEmpty) continue;
        insert.run([
          ++rowid,
          body,
          a.keywords.join(' '),
          key,
          a.id,
          a.kind,
          a.start,
          a.end,
          a.confidence,
          a.text.isEmpty ? a.label : a.text,
        ]);
      }
      db.execute('INSERT INTO notes_keys(key, first, last) VALUES (?, ?, ?)', [key, last + 1, rowid]);
    });
  }

  void remove(String key) {
    if (!available) return;
    final range = db.prepare('SELECT first, last FROM notes_keys WHERE key = ?').rows([key]);
    if (range.isEmpty) return;
    db.transaction(() {
      db.execute('DELETE FROM notes WHERE rowid BETWEEN ? AND ?', [range.first[0], range.first[1]]);
      db.execute('DELETE FROM notes_keys WHERE key = ?', [key]);
    });
  }

  /// Keys in the index (for maintenance).
  int get keyCount => available ? (db.scalar('SELECT COUNT(*) FROM notes_keys') as int? ?? 0) : 0;

  // ---- searching ---------------------------------------------------------------------------

  /// Searches [dbFile] on another isolate (its own connection), so the UI never waits.
  static Future<List<TextHit>> searchFile(String dbFile, String query, {List<String>? kinds, int limit = 400}) =>
      runner(() {
        final db = Database.open(dbFile);
        try {
          return TextIndex.open(db).search(query, kinds: kinds, limit: limit);
        } finally {
          db.close();
        }
      });

  /// Annotations matching [query], best first. Alternatives are separated with `|`; the last
  /// word also matches as the start of a word (results while typing). Ranking, as the
  /// engine's: the share of the query's words a moment has (squared), then BM25 (keywords
  /// count twice), an exact phrase on top, scaled by the annotation's confidence.
  ///
  /// Moments with every word come from one AND query (fast however common the words are);
  /// moments with only some of them are looked for only when those are few.
  List<TextHit> search(String query, {List<String>? kinds, int limit = 400}) {
    final parsed = SearchQuery.parse(query);
    if (!available || parsed.terms.isEmpty) return const [];
    final kindFilter = kinds == null || kinds.isEmpty
        ? ''
        : 'AND kind IN (${List.filled(kinds.length, '?').join(', ')})';
    final sql =
        'SELECT rowid, key, aid, kind, t0, t1, conf, title, rank, body FROM notes '
        'WHERE notes MATCH ? $kindFilter ORDER BY rank LIMIT ?';
    List<List<Object?>> rows(String match, int n) => db.prepare(sql).rows([match, ...?kinds, n]);

    final terms = parsed.terms;
    final all = rows(terms.join(' AND '), _candidates);
    final coverage = <int, double>{for (final r in all) r[0]! as int: 1.0};
    final candidates = [...all];
    if (terms.length > 1 && all.length < _enoughComplete) {
      final some = [
        for (final r in rows(terms.join(' OR '), _candidates))
          if (!coverage.containsKey(r[0])) r,
      ];
      if (terms.length == 2) {
        for (final r in some) {
          coverage[r[0]! as int] = 0.5;
        }
      } else if (some.isNotEmpty) {
        // Which words each has: one query per word, over these rows only.
        final ids = 'rowid IN (${some.map((r) => r[0]).join(',')})';
        final counts = <int, int>{};
        for (final term in terms) {
          for (final r in db.prepare('SELECT rowid FROM notes WHERE notes MATCH ? AND $ids').rows([term])) {
            counts[r[0]! as int] = (counts[r[0]! as int] ?? 0) + 1;
          }
        }
        for (final r in some) {
          coverage[r[0]! as int] = (counts[r[0]] ?? 1) / terms.length;
        }
      }
      candidates.addAll(some);
    }
    if (candidates.isEmpty) return const [];

    // rank (BM25) is negative: more negative is better.
    final best = math.max(1e-9, candidates.map((r) => -(r[8]! as num).toDouble()).reduce(math.max));
    final hits = <TextHit>[];
    for (final r in candidates) {
      final id = r[0]! as int;
      final isPhrase = parsed.phrases.isNotEmpty && parsed.phraseIn(r[9] as String? ?? '');
      final cover = isPhrase ? 1.0 : coverage[id] ?? 1.0;
      var rel = cover * cover * (0.6 + 0.4 * (-(r[8]! as num).toDouble() / best).clamp(0.0, 1.0));
      if (isPhrase) rel = math.min(1.0, rel + 0.1);
      rel *= ((r[6] as num?)?.toDouble() ?? 1).clamp(0.5, 1.0);
      hits.add(
        TextHit(
          key: r[1]! as String,
          annotation: r[2] as String? ?? '',
          kind: r[3] as String? ?? '',
          start: (r[4] as num?)?.toDouble() ?? 0,
          end: (r[5] as num?)?.toDouble() ?? 0,
          score: rel,
          title: r[7] as String? ?? '',
        ),
      );
    }
    hits.sort((a, b) => b.score.compareTo(a.score));
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  /// With this many moments having every word, those with only some are not looked for
  /// (they would rank below them).
  static const _enoughComplete = 400;

  /// Where [searchFile] runs (widget tests run it in place: their fake clock does not wait
  /// for other isolates).
  static Future<R> Function<R>(FutureOr<R> Function() work) runner = Isolate.run;

  /// Rows ranked per search before the finer ranking.
  static const _candidates = 2000;
}

/// A query as FTS5 expressions, one per word (the last one also as a prefix while typing),
/// and its phrases of two or more words.
class SearchQuery {
  const SearchQuery(this.terms, this.phrases);

  factory SearchQuery.parse(String query) {
    final terms = <String>[];
    final phrases = <String>[];
    final trimmed = query.trimRight();
    final typing = trimmed.isNotEmpty && trimmed == query && _word.hasMatch(trimmed[trimmed.length - 1]);
    final alternatives = trimmed.split('|');
    for (final (ai, alt) in alternatives.indexed) {
      final all = [for (final m in _word.allMatches(alt.toLowerCase())) m[0]!];
      var kept = all.where((w) => !stopwords.contains(w)).toList();
      if (kept.isEmpty) kept = List.of(all); // a query of stop words only still searches
      // The word being typed may be the start of any word ("in" of "indoor").
      final partial = typing && ai == alternatives.length - 1 && all.isNotEmpty ? all.last : null;
      if (partial != null && kept.last != partial) kept.add(partial);
      for (final (i, w) in kept.indexed) {
        final term = partial != null && i == kept.length - 1 && w.length >= 2 ? '"$w"*' : '"$w"';
        if (!terms.contains(term)) terms.add(term);
      }
      if (all.length >= 2) phrases.add(' ${all.join(' ')} ');
    }
    return SearchQuery(terms, phrases);
  }

  /// FTS5 expressions, one per word.
  final List<String> terms;

  /// Phrases of two or more words, as " w1 w2 " (lowercase).
  final List<String> phrases;

  /// Whether [text] has one of the phrases word for word (as the engine checks).
  bool phraseIn(String text) {
    final words = ' ${[for (final m in _word.allMatches(text.toLowerCase())) m[0]!].join(' ')} ';
    return phrases.any(words.contains);
  }

  static final _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

  /// As the engine's (words that would match nearly everything).
  static const stopwords = {
    'a', 'an', 'the', 'and', 'or', 'of', 'in', 'on', 'at', 'to', 'for', 'with', 'by', 'from', 'is', 'are', //
    'was', 'were', 'be', 'been', 'being', 'it', 'its', 'this', 'that', 'these', 'those', 'as', 'into', 'onto',
    'over', 'some', 'any', 'there', 'their', 'his', 'her', 'he', 'she', 'they', 'them', 'who', 'what', 'which',
    'while', 'very', 'just', 'then', 'than', 'also', 'can', 'do', 'does', 'did', 'has', 'have', 'had', 'not',
    'no', 'video', 'frame', 'scene', 'shows', 'showing', 'i', 'you', 'we', 'me', 'my', 'our', 'your', 'one', 'two',
  };
}
