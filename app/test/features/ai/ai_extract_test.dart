import 'package:easy_mam/features/ai/logic/extract.dart';
import 'package:flutter_test/flutter_test.dart';

const news = [
  'Good evening, and welcome to the programme.',
  'Tonight the city council approved the new budget after a six hour debate at city hall.',
  'The budget doubles spending on public transport and the river district.',
  'Council members argued about the cost of the river district plan.',
  'Outside city hall, crowds gathered from early this morning.',
  'Thank you.',
  'Now to the weather, and a storm is moving in from the west.',
  'The storm will bring heavy rain and strong winds overnight.',
  'Flood warnings are in place along the coast until Friday.',
  'Drivers are asked to avoid coastal roads during the storm.',
  'In sport, Galatasaray won the derby two nil at the stadium.',
  'Galatasaray fans celebrated in the streets after the derby.',
];
final lines = [
  for (final (i, text) in news.indexed) TimedLine(text: text, start: i * 5.0, end: i * 5.0 + 4),
];

void main() {
  group('instant clip reading (no model)', () {
    test('drops stop words in English and Turkish', () {
      expect(contentWords('The budget and the river'), ['budget', 'river']);
      expect(contentWords('bu seçim ve ekonomi için'), ['secim', 'ekonomi']);
    });

    test('picks informative, different moments in the order they are said', () {
      final moments = keyMoments(lines, 4);
      expect(moments, hasLength(4));
      final order = [for (final m in moments) m.index];
      expect(order, [...order]..sort());
      expect(moments.any((m) => m.text == 'Thank you.'), isFalse);
      // Each of the three stories is represented, at least the budget and the storm.
      expect(moments.any((m) => m.text.contains('budget')), isTrue);
      expect(moments.any((m) => m.text.contains('storm')), isTrue);
    });

    test('finds where the topic changes and names each part', () {
      final sections = topicSections(lines);
      expect(sections[0].start, 0);
      expect(sections.length, greaterThanOrEqualTo(2));
      expect(sections.length, lessThanOrEqualTo(4));
      // A boundary near the weather (line 6) and near sport (line 10).
      expect(sections.any((s) => s.start >= 5 && s.start <= 7), isTrue);
      for (final s in sections) {
        expect(s.title.length, greaterThan(2));
      }
    });

    test('returns names and terms as written in the text', () {
      final phrases = keyPhrases(news.join(' '), count: 8);
      final all = news.join(' ').toLowerCase();
      for (final p in phrases) {
        expect(all, contains(p.toLowerCase()));
      }
      expect(phrases.join(' | '), contains('Galatasaray'));
      expect(phrases.join(' | ').toLowerCase(), matches(RegExp('city hall|river district|storm')));
    });

    test('builds a short description from the moments and title ideas from the phrases', () {
      final text = describeFrom(keyMoments(lines, 3));
      expect(text.length, lessThanOrEqualTo(320));
      expect(text, matches(RegExp('budget|council')));
      final titles = titleIdeas(news.join(' '));
      expect(titles, isNotEmpty);
      expect(titles[0][0], titles[0][0].toUpperCase());
    });

    test('is fast on a long transcript', () {
      final long = [
        for (var i = 0; i < 2000; i++)
          TimedLine(text: '${news[i % news.length]} Segment $i.', start: i.toDouble(), end: i + 1.0),
      ];
      final watch = Stopwatch()..start();
      keyMoments(long, 5);
      topicSections(long);
      // Generous: the suite runs files in parallel.
      expect(watch.elapsedMilliseconds, lessThan(5000));
    });
  });
}
