import 'package:easy_mam/features/ai/logic/text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('on-device AI text helpers', () {
    test('hashes text stably and differently', () {
      expect(hashText('hello'), hashText('hello'));
      expect(hashText('hello'), isNot(hashText('hellp')));
    });

    test('chunks parts in order under the limit', () {
      expect(chunkParts(['aaa', 'bbb', 'ccc', 'ddd'], 8, ' '), ['aaa bbb', 'ccc ddd']);
      expect(chunkParts(['x' * 20], 8), ['xxxxxxxx', 'xxxxxxxx', 'xxxx']);
      expect(chunkParts(['', '  '], 8), <String>[]);
    });

    test('compares languages by their base tag', () {
      expect(baseLanguage('tr-TR'), 'tr');
      expect(sameLanguage('en-US', 'en'), isTrue);
      expect(sameLanguage('de', 'en'), isFalse);
      expect(sameLanguage(null, 'en'), isFalse);
    });

    test('keeps quoted words and known names out of a translation', () async {
      final pieces = splitProtected('Elif Yılmaz Rede über "Klimawandel" in Berlin', ['Elif Yılmaz']);
      expect([for (final p in pieces) if (p.keep) p.text], ['Elif Yılmaz', '"Klimawandel"']);
      final out = await translateProtected(pieces, (text) async => '[$text]');
      expect(out, 'Elif Yılmaz [Rede über] "Klimawandel" [in Berlin]');
    });

    test('does not match a name inside a longer word', () {
      expect(splitProtected('Elifcan spricht', ['Elif']).any((p) => p.keep), isFalse);
    });

    test('grounds values in the source text (prefixes, Turkish letters, accents)', () {
      expect(grounded('election', 'talks about the elections tonight'), isTrue);
      expect(grounded('İstanbul', "istanbul'da çekim"), isTrue);
      expect(grounded('Paris', 'a clip from Berlin'), isFalse);
      expect(grounded('a', 'a'), isFalse);
    });

    test('parses JSON from a model reply, with fences or text around it', () {
      expect(parseJson('```json\n{"a":1}\n```'), {'a': 1});
      expect(parseJson('Sure! {"tags":["x"]} hope it helps'), {
        'tags': ['x'],
      });
      expect(parseJson('not json'), isNull);
    });

    test("keeps only grounded, new, short tags and prefers the archive's spelling", () {
      final tags = cleanTags(
        {
          'tags': ['Election', '#Ankara', 'Mars landing', 'election', 'a very long tag that goes on', 'Parliament'],
        },
        source: 'The election debate in Ankara parliament',
        existing: ['Parliament'],
        vocabulary: ['ankara'],
      );
      expect(tags, ['Election', 'ankara']);
    });

    test('cleans title ideas', () {
      expect(cleanTitles('["Budget debate in parliament", "budget debate in parliament", "x"]'), [
        'Budget debate in parliament',
      ]);
      expect(cleanTitles('1. First title\n2. Second title'), ['First title', 'Second title']);
    });

    test('reads key points as lines', () {
      expect(bulletLines('* **One** point\n- Two\n\n3) Three'), ['One point', 'Two', 'Three']);
    });
  });
}
