import 'package:easy_mam/features/cloud/cloud_folder_follow.dart';
import 'package:easy_mam/features/cloud/cloud_page.dart' show formatTotalDuration;
import 'package:easy_mam/shared/ui/results/highlight.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('highlightWords (components/results/highlight.tsx)', () {
    test('drops filter tokens, quotes and words under two letters', () {
      expect(highlightWords('goal "final" a type:video #news'), ['goal', 'final', 'news']);
    });

    test('keeps each word once', () {
      expect(highlightWords('goal goal  Goal'), ['goal', 'Goal']);
    });

    test('nothing for empty text', () {
      expect(highlightWords(null), isEmpty);
      expect(highlightWords('   '), isEmpty);
    });
  });

  group('highlightParts', () {
    test('odd parts are the hits, case-insensitive', () {
      expect(highlightParts('Late Goal of the goalkeeper', ['goal']), ['Late ', 'Goal', ' of the ', 'goal', 'keeper']);
    });

    test('no words: the text as it is', () {
      expect(highlightParts('Concert 077', const []), ['Concert 077']);
    });

    test('regex characters are taken literally', () {
      expect(highlightParts('a (b) c', ['(b)']), ['a ', '(b)', ' c']);
    });
  });

  group('formatTotalDuration (lib/utils.ts)', () {
    test('minutes and hours', () {
      expect(formatTotalDuration(0), '0 min');
      expect(formatTotalDuration(3 * 60000), '3 min');
      expect(formatTotalDuration((4 * 60 + 5) * 60000), '4 h 5 min');
      expect(formatTotalDuration(2 * 3600000), '2 h');
    });

    test('under half a minute: seconds', () {
      expect(formatTotalDuration(20000), '20 s');
      expect(formatTotalDuration(200), '1 s');
    });
  });

  group('follow (lib/follow.ts)', () {
    test('localStamp is local wall-clock time without a zone', () {
      final t = DateTime(2026, 3, 4, 5, 6, 7);
      expect(localStamp(t), '2026-03-04T05:06:07');
      expect(localDay(t), '2026-03-04');
    });

    test('what is new opens Browse in the folder, newest first, from that day', () {
      final f = FollowedFolder(id: 11, name: 'News', lastSeen: DateTime(2026, 11, 30, 23));
      final uri = Uri.parse(whatsNewHref(f));
      expect(uri.path, '/search');
      expect(uri.queryParameters, {'bin': '11', 'created': '2026-11-30..', 'sort': 'newest'});
    });

    test('followed folders round-trip through JSON', () {
      final f = FollowedFolder(id: 3, name: 'Sports', lastSeen: DateTime.utc(2026, 1, 2, 3));
      final back = FollowedFolder.fromJson(f.toJson());
      expect((back.id, back.name, back.lastSeen.toUtc()), (3, 'Sports', DateTime.utc(2026, 1, 2, 3)));
    });
  });
}
