import 'dart:io';

import 'package:easy_mam/data/db/sqlite.dart';
import 'package:easy_mam/data/db/text_index.dart';
import 'package:easy_mam/features/search/search_ranking.dart';
import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Annotation note(
  String id,
  String text, {
  String kind = 'scene',
  double start = 0,
  double end = 5,
  List<String> keywords = const [],
  double confidence = 1,
}) => Annotation(
  id: id,
  kind: kind,
  source: kind,
  start: start,
  end: end,
  confidence: confidence,
  text: text,
  keywords: keywords,
);

void main() {
  late Directory dir;
  late Database db;
  late TextIndex index;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('emai_text');
    db = Database.open(p.join(dir.path, 'library.db'));
    index = TextIndex.open(db);
  });
  tearDown(() {
    db.close();
    dir.deleteSync(recursive: true);
  });

  List<String> found(String q, {List<String>? kinds}) => [for (final h in index.search(q, kinds: kinds)) h.annotation];

  test('words match in any form, best coverage first; a phrase ranks on top', () {
    expect(index.available, isTrue);
    index.put('k1', [
      note('a', 'A black dog runs on the beach.'),
      note('b', 'A dog sleeps in the shade.', start: 10, end: 20),
      note('c', 'Waves roll onto a black rock.', start: 30, end: 40, keywords: ['sea']),
    ]);
    index.put('k2', [note('d', 'Dogs running through a park.', kind: 'speech')]);

    expect(found('black dog').first, 'a'); // the phrase
    expect(found('black dog').toSet(), {'a', 'b', 'c', 'd'});
    expect(found('running dogs').take(2).toSet(), {'a', 'd'}); // "runs", "dog": both words, stemmed
    expect(found('sea'), ['c']); // keywords are searched
    expect(found('dog', kinds: ['speech']), ['d']);
    expect(found('the'), isNotEmpty); // a query of stop words only still searches
    final hit = index.search('beach').single;
    expect((hit.key, hit.start, hit.end, hit.title), ('k1', 0.0, 5.0, 'A black dog runs on the beach.'));
  });

  test('the word being typed matches as a prefix', () {
    index.put('k1', [note('a', 'Fireworks over the harbour.')]);
    expect(found('harb'), ['a']);
    expect(found('harb '), isEmpty); // a finished word must match whole
    expect(found('fireworks harb'), ['a']);
  });

  test('replacing and removing a file touches only its rows', () {
    index.put('k1', [note('a', 'A red car.')]);
    index.put('k2', [note('b', 'A red bicycle.')]);
    index.put('k1', [note('c', 'A blue car.')]);
    expect(found('red'), ['b']);
    expect(found('car'), ['c']);
    expect(index.has('k1'), isTrue);
    index.remove('k1');
    expect(found('car'), isEmpty);
    expect(index.has('k1'), isFalse);
    expect(found('bicycle'), ['b']);
    index.put('k3', const []); // analysed, nothing to find: remembered as done
    expect(index.has('k3'), isTrue);
  });

  test('text and visual evidence for the same moment fold together', () {
    final text = index
      ..put('k1', [note('a', 'A dog on the beach.', start: 10, end: 20)])
      ..put('k2', [note('b', 'A dog in a car.')]);
    final moments = rankMoments(text.search('dog beach'), const [
      SearchHit(
        video: '/v1',
        key: 'k1',
        start: 12,
        end: 18,
        score: 0.7,
        visual: 0.7,
        matches: [SearchMatch(kind: 'visual', text: 'dog beach', start: 12, end: 18, score: 0.7)],
      ),
      SearchHit(video: '/v3', key: 'k3', start: 0, end: 4, score: 0.6, visual: 0.6),
    ]);
    expect([for (final m in moments) m.key], ['k1', 'k3', 'k2']);
    expect(moments.first.lexical, greaterThan(0));
    expect(moments.first.visual, 0.7);
    expect(moments.first.matches.map((m) => m.kind), ['scene', 'visual']);
  });

  test('two hundred thousand annotations are searched in milliseconds', () {
    final words = ['dog', 'cat', 'car', 'tree', 'beach', 'city', 'night', 'person', 'boat', 'mountain'];
    final watch = Stopwatch()..start();
    db.transaction(() {
      for (var k = 0; k < 20000; k++) {
        index.put('k$k', [
          for (var a = 0; a < 10; a++)
            note('a$a', 'A ${words[(k + a) % 10]} near a ${words[(k * 7 + a) % 10]} at ${k % 97}', start: a * 5.0),
        ]);
      }
    });
    final built = watch.elapsedMilliseconds;
    watch.reset();
    final hits = index.search('dog beach');
    final first = watch.elapsedMilliseconds;
    watch.reset();
    index.search('mount');
    final typing = watch.elapsedMilliseconds;
    expect(hits, isNotEmpty);
    expect(first, lessThan(1000), reason: 'search');
    expect(typing, lessThan(1000), reason: 'prefix');
    expect(built, lessThan(60000), reason: 'indexing');
    // ignore: avoid_print
    print('200k notes: indexed in $built ms, search $first ms, prefix $typing ms');
  });
}
