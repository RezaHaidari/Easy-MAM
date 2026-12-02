import 'package:easy_mam/features/ask/logic/slots.dart';
import 'package:flutter_test/flutter_test.dart';

import 'match.dart';

Slot? at(String s) {
  final caret = s.indexOf('|');
  final text = s.replaceFirst('|', '');
  return findSlot(text, caret < 0 ? text.length : caret);
}

void main() {
  group('Find: the tag or name being typed', () {
    test('finds a tag being typed, after as, a comma or inside Turkish quotes', () {
      expect(at('tag these as spo')?.toJson(), matchesObject({'kind': 'tag', 'fragment': 'spo', 'quoted': false}));
      expect(at('tag these as ')?.toJson(), matchesObject({'kind': 'tag', 'fragment': ''}));
      expect(
        at('tag it as sport, fin')?.toJson(),
        matchesObject({
          'kind': 'tag',
          'fragment': 'fin',
          'command': {
            'action': {
              'tags': ['sport'],
            },
          },
        }),
      );
      expect(
        at("bunları 'arş|' olarak etiketle")?.toJson(),
        matchesObject({'kind': 'tag', 'fragment': 'arş', 'quoted': true}),
      );
    });
    test('finds a marker, trim or clip name being typed', () {
      expect(
        at('mark 1:20 as ')?.toJson(),
        matchesObject({
          'kind': 'name',
          'fragment': '',
          'command': {
            'action': {
              'kind': 'marker',
              'at': {'seconds': 80},
            },
          },
        }),
      );
      expect(
        at('trim from 0:10 to 0:25 as int')?.toJson(),
        matchesObject({
          'kind': 'name',
          'fragment': 'int',
          'command': {
            'action': {'kind': 'trim'},
          },
        }),
      );
      expect(
        at('işaretçi ekle: 0:32.8 gol')?.toJson(),
        matchesObject({
          'kind': 'name',
          'fragment': 'gol',
          'command': {
            'action': {
              'kind': 'marker',
              'at': {'seconds': 32.8},
            },
          },
        }),
      );
    });
    test('stays quiet in searches and mid-sentence', () {
      expect(at('drone shots as seen from above'), isNull);
      expect(at('tag these as sp|ort'), isNull);
      expect(at('photos with text breaking'), isNull);
    });
  });

  group('Find: ranking suggestions', () {
    test('puts tags in use first and leaves out what is there', () {
      final ranked = rankTags(
        'spo',
        const [
          Suggestion('Sport', SuggestionSource.library, count: 40),
          Suggestion('sports day', SuggestionSource.clip),
          Suggestion('spotlight', SuggestionSource.nearby),
          Suggestion('Sport', SuggestionSource.clip),
          Suggestion('transport', SuggestionSource.library),
        ],
        ['spotlight'],
      );
      expect([for (final s in ranked) s.value], ['Sport', 'sports day']);
    });
    test('offers names that contain what is typed', () {
      expect(rankNames('hall', ['We begin tonight at city hall', 'Elif Yılmaz', 'city hall']), [
        'We begin tonight at city hall',
        'city hall',
      ]);
      expect(rankNames('', ['a', 'b']), ['a', 'b']);
    });
  });

  test('remembers recent tags, newest first', () {
    String? stored;
    final recent = RecentTags(load: () => stored, save: (json) => stored = json);
    recent.remember(['Sport']);
    recent.remember(['news', 'sport']);
    expect(RecentTags(load: () => stored).tags, ['news', 'sport']);
  });
}
