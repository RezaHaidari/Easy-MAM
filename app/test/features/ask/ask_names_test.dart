import 'package:easy_mam/features/ask/logic/names.dart';
import 'package:easy_mam/features/ask/logic/query.dart';
import 'package:flutter_test/flutter_test.dart';

const src = MomentSources(
  transcript: [
    TimedLine(start: 0.2, end: 1.7, text: 'Good evening, and welcome to the programme.'),
    TimedLine(start: 2.2, end: 3.7, text: 'We begin tonight at city hall.'),
  ],
  ocr: [
    TimedLine(start: 0, end: 8, text: 'BREAKING NEWS'),
    TimedLine(start: 2, end: 6, text: 'ELIF YILMAZ · REPORTER'),
  ],
  faces: [
    MomentFace(start: 2, end: 4, personName: 'Elif Yılmaz'),
    MomentFace(start: 6, end: 7, personName: 'Daniel Okafor'),
  ],
);

void main() {
  group('Find: names for a marker or range', () {
    test('offers who is there and what is said, best first', () {
      final names = suggestNames(src.copyWith(query: const AskQuery(scene: 'city hall')), 2.6);
      expect(names[0], 'Elif Yılmaz: We begin tonight at city hall');
      expect(names, contains('Elif Yılmaz'));
      expect(names, contains('Breaking news'));
      // The name super is the person already.
      expect(names.any((n) => n.contains('REPORTER')), isFalse);
      expect(names, contains('city hall'));
    });
    test('reads a range by what happens inside it', () {
      expect(suggestNames(src, 5.5, 7.5), ['Daniel Okafor', 'Breaking news']);
    });
    test('shortens quotes and calms shouting capitals', () {
      expect(
        shortQuote('Every morning, thousands of people pass through here on their way.'),
        'Every morning, thousands of people pass…',
      );
      expect(readableText('CITY ARENA'), 'City arena');
      expect(readableText('4K'), '4K');
    });
  });

  group('Find: names for a new clip', () {
    const file =
        "TRUMP WARNS IRAN： “They Won't Exist” | U.S. President Reacts To Death Threats On Scott Bessent [tY9DfOKJngo].mp4";
    test("makes a source's file name a readable title", () {
      expect(sourceTitle(file), 'Trump Warns Iran');
      expect(sourceTitle('interview_city_hall (1080p).mov'), 'Interview City Hall');
      expect(sourceTitle('Final cut v2.mxf'), 'Final cut v2');
      expect(
        sourceTitle('A very long documentary title that just keeps going and going.mp4').length,
        lessThanOrEqualTo(40),
      );
    });
    test('names the clip by the source and who is in it, with the plain title and range always offered', () {
      final names = clipNames(
        const MomentSources(
          transcript: [TimedLine(start: 11, end: 16, text: 'He further said that the whole thing was a mistake.')],
          ocr: [
            TimedLine(start: 0, end: 30, text: 'BREAKING NEWS'),
            TimedLine(start: 0, end: 30, text: 'SCAN THE QR CODE & SUBSCRIBE TO OUR CHANNEL'),
          ],
          faces: [
            MomentFace(start: 9, end: 25, personName: 'scott bessent'),
            MomentFace(start: 12, end: 14, personName: 'Trump'),
          ],
        ),
        file,
        10,
        20,
      );
      expect(names[0], 'Trump Warns Iran – Scott Bessent');
      // Already in the title, and a crawl of on-screen text, are not offered.
      expect(names, isNot(contains('Trump Warns Iran – Trump')));
      expect(names.any((n) => n.toLowerCase().contains('subscribe')), isFalse);
      expect(names, contains('Trump Warns Iran – Breaking News'));
      expect(names.last, 'Trump Warns Iran 0:10–0:20');
      expect(names.every((n) => !RegExp(r'\[|\.mp4|ec$').hasMatch(n)), isTrue);
    });
    test('falls back to the title and the range', () {
      expect(clipNames(const MomentSources(), file, 10, 20), ['Trump Warns Iran 0:10–0:20']);
      expect(plainClipName('match.mp4', 3725, 3790), 'Match 1:02:05–1:03:10');
    });
  });
}
