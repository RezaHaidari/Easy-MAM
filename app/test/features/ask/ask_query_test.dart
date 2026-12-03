import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/ask/logic/query.dart';
import 'package:flutter_test/flutter_test.dart';

import 'match.dart';

const people = [AskPerson(id: 9, name: 'Maya Torres'), AskPerson(id: 4, name: 'Elif Yılmaz'), AskPerson(id: 5)];
final now = DateTime(2026, 11, 16);
AskQuery ask(String text, [AskQuery? previous]) =>
    interpret(text, previous, AskContext(people: people, now: now)).query;
Interpretation interp(String text, AskQuery? previous, [List<AskPerson> crowd = people]) =>
    interpret(text, previous, AskContext(people: crowd, now: now));
Map<String, Object?> json(Interpretation i) => {'refined': i.refined, 'query': i.query.toJson()};

void main() {
  group('Ask: reading a request', () {
    test('reads a person, the media type, the picture class and the aspect ratio', () {
      final q = ask('describe Maya Torres in a video HD with 16:9 aspect ratio');
      expect(
        q,
        matchesObject({
          'person': {'id': 9, 'name': 'Maya Torres'},
          'type': 'video',
          'res': 'hd',
          'aspect': '16:9',
          'scene': '',
        }),
      );
    });

    test('finds a person by a unique first or last name, ignoring case and accents', () {
      expect(ask('torres at the stadium').person?.id, 9);
      expect(ask('elif yilmaz interview').person?.id, 4);
      expect(ask('torres at the stadium').scene, 'stadium');
    });

    test('keeps describing words as the scene', () {
      expect(ask('someone smiling'), matchesObject({'scene': 'someone smiling', 'type': 'all'}));
      expect(ask('some object in 60fps video'), matchesObject({'scene': 'object', 'fps': '60', 'type': 'video'}));
      expect(
        ask('drone shots at sunset in 4K'),
        matchesObject({'scene': 'drone sunset', 'type': 'video', 'res': 'uhd'}),
      );
    });

    test('reads durations, dates, speech and text on screen', () {
      expect(
        ask('interviews longer than 2 minutes from this year'),
        matchesObject({'scene': 'interviews', 'dur': '120-', 'created': '2026-01-01..2026-11-16'}),
      );
      expect(ask('clips that mention election'), matchesObject({'said': 'election', 'type': 'video'}));
      expect(ask('photos with text "breaking news"'), matchesObject({'onScreen': 'breaking news', 'type': 'image'}));
      expect(ask('vertical clips under 30 seconds'), matchesObject({'aspect': '9:16', 'dur': '-30', 'type': 'video'}));
    });
  });

  group('Ask: file size', () {
    test('reads sizes without taking their units for minutes', () {
      expect(ask('videos bigger than 10 GB'), matchesObject({'type': 'video', 'size': '10000000000-', 'scene': ''}));
      expect(ask('photos under 500 MB'), matchesObject({'type': 'image', 'size': '-500000000'}));
      expect(
        ask('clips between 1 and 10 GB longer than 5 minutes'),
        matchesObject({'size': '1000000000-10000000000', 'dur': '300-'}),
      );
      expect(ask('larger than 10 GB and smaller than 1 TB').size, '10000000000-1000000000000');
      expect(ask('clips under 5 m'), matchesObject({'dur': '-300'}));
      expect(ask('clips under 5 m').size, isNull);
    });

    test('narrows and widens step by step', () {
      final big = ask('Maya Torres bigger than 10 GB');
      final range = interp('smaller than 1 TB', big);
      expect(
        json(range),
        matchesObject({
          'refined': true,
          'query': {
            'person': {'id': 9},
            'size': '10000000000-1000000000000',
          },
        }),
      );
      expect(askChips(range.query).where((c) => c.key == AskChipKey.size).first.label, '10 GB – 1 TB');
      expect(interp('between 1 and 2 GB', range.query).query.size, '1000000000-2000000000');
      expect(
        json(interp('any size', range.query)),
        matchesObject({
          'refined': true,
          'query': {
            'person': {'id': 9},
          },
        }),
      );
      expect(interp('any size', range.query).query.size, isNull);
      expect(withoutChip(range.query, AskChipKey.size).size, isNull);
    });
  });

  group('Ask: follow-ups refine', () {
    final first = ask('Maya Torres in HD video');

    test('adds and replaces filters, keeping the rest', () {
      expect(
        ask('only 4K', first),
        matchesObject({
          'person': {'id': 9},
          'type': 'video',
          'res': 'uhd',
        }),
      );
      expect(
        ask('shorter than 1 minute', first),
        matchesObject({
          'person': {'id': 9},
          'dur': '-60',
        }),
      );
    });

    test('adds describing words only when the follow-up says it builds on the answer', () {
      expect(
        ask('also smiling', first),
        matchesObject({
          'person': {'id': 9},
          'scene': 'smiling',
        }),
      );
      expect(
        ask('at night', first),
        matchesObject({
          'person': {'id': 9},
          'scene': 'night',
        }),
      );
      // New words of their own are a new search, not "person speaking trump oreo".
      final speaking = ask('person speaking');
      expect(
        json(interp('trump', speaking)),
        matchesObject({
          'refined': false,
          'query': {'scene': 'trump'},
        }),
      );
      expect(interp('oreo', ask('only 4K', speaking)).query.scene, 'oreo');
    });

    test('a request of its own drops the filters before it', () {
      final fourK = ask('4k videos');
      expect(
        json(interp('find images', fourK)),
        matchesObject({
          'refined': false,
          'query': {'type': 'image', 'scene': ''},
        }),
      );
      expect(interp('find images', fourK).query.res, isNull);
      // Filters alone still refine.
      expect(
        json(interp('images', fourK)),
        matchesObject({
          'refined': true,
          'query': {'type': 'image', 'res': 'uhd'},
        }),
      );
    });

    test('drops what a follow-up removes', () {
      final q = ask('without the resolution', first);
      expect(q.res, isNull);
      expect(q.person?.id, 9);
      expect(ask('any type', first).type.id, 'all');
      expect(ask('remove HD', first).res, isNull);
    });

    test("starts again on a request of its own or 'new search'", () {
      expect(
        json(interp('show me drone shots at sunset', first)),
        matchesObject({
          'refined': false,
          'query': {'scene': 'drone sunset', 'type': 'video'},
        }),
      );
      expect(ask('new search photos', first).toJson(), {'type': 'image', 'scene': ''});
      expect(
        json(interp('Elif Yilmaz smiling', first)),
        matchesObject({
          'refined': false,
          'query': {
            'person': {'id': 4},
            'scene': 'smiling',
            'type': 'all',
          },
        }),
      );
      expect(interp('drone over the river', first).refined, isFalse);
      // "also" keeps the context even with several words.
      expect(
        ask('also at the stadium at night', first),
        matchesObject({
          'person': {'id': 9},
          'scene': 'stadium night',
        }),
      );
    });
  });

  group('Ask: chips', () {
    test('lists what is searched and removes a part', () {
      final q = ask('Maya Torres smiling in Full HD 16:9 video at 60 fps');
      expect(
        [for (final c in askChips(q)) c.label],
        ['Maya Torres', '“smiling”', 'Video', 'Full HD or better', '16:9', '60 fps'],
      );
      expect(withoutChip(q, AskChipKey.person).person, isNull);
      expect(withoutChip(q, AskChipKey.type).type.id, 'all');
    });
  });

  group('Ask: filters on results', () {
    CloudAsset asset(Map<String, Object?> patch) => CloudAsset.fromJson({
      'type': 'Video',
      'width': 1920,
      'height': 1080,
      'aspect': '16:9',
      'fps': 59.94,
      'real_duration': 42000,
      'file_duration': 42000,
      'createDate': '2026-11-10T10:00:00',
      'lastupdate': '2026-11-10T10:00:00',
      'format': 'mp4',
      'extension': 'mp4',
      'createdby': 'sara',
      'a_channels': 2,
      ...patch,
    });

    test('checks type, picture, frame rate, duration and date', () {
      final q = ask('HD 16:9 video at 60 fps shorter than 1 minute from this month');
      expect(passesFilters(asset({}), q, now), isTrue);
      expect(passesFilters(asset({'height': 576, 'width': 720}), q, now), isFalse);
      expect(passesFilters(asset({'width': 1080, 'height': 1920}), q, now), isFalse);
      expect(passesFilters(asset({'fps': 25}), q, now), isFalse);
      expect(passesFilters(asset({'real_duration': 90000}), q, now), isFalse);
      expect(passesFilters(asset({'createDate': '2025-01-01T00:00:00'}), q, now), isFalse);
      expect(passesFilters(asset({'type': 'Image'}), q, now), isFalse);
    });

    test('checks the file size', () {
      final q = ask('video between 1 and 10 GB');
      expect(passesFilters(asset({'file_size': 2e9}), q, now), isTrue);
      expect(passesFilters(asset({'file_size': 200e6}), q, now), isFalse);
      expect(passesFilters(asset({'file_size': 20e9}), q, now), isFalse);
    });

    test('treats HD as HD or better, and 4K as 2160 lines', () {
      expect(passesFilters(asset({'width': 3840, 'height': 2160}), ask('HD'), now), isTrue);
      expect(passesFilters(asset({}), ask('4K'), now), isFalse);
      expect(
        passesFilters(asset({'width': 1080, 'height': 1920, 'aspect': '9:16'}), ask('vertical full hd'), now),
        isTrue,
      );
    });
  });

  group('Ask: name suggestions while typing', () {
    const crowd = [
      AskPerson(id: 1, name: 'Donald Trump', media: 40),
      AskPerson(id: 2, name: 'Scott Bessent', media: 3),
      AskPerson(id: 3, name: 'Ingrid Tromsø', media: 9),
      AskPerson(id: 4),
    ];
    ({int from, int to, List<AskPerson> items})? at(String text) => personSuggestions(text, text.length, crowd);
    List<String?>? names(String text) => at(text)?.items.map((p) => p.name).toList();

    test('offers people whose name starts with what is typed, the most seen first', () {
      expect(names('tru'), ['Donald Trump']);
      expect(names('tro'), ['Ingrid Tromsø']);
      expect(names('scott b'), ['Scott Bessent']);
      final sco = at('clips of sco')!;
      expect((sco.from, sco.to), (9, 12));
      expect(sco.items.map((p) => p.name).toList(), ['Scott Bessent']);
      expect(names('donald t'), ['Donald Trump']);
    });

    test('stays quiet for short words, after a space, and once the name is complete', () {
      expect(at('in'), isNull);
      expect(at('tr'), isNull);
      expect(at('trump '), isNull);
      expect(at('Donald Trump'), isNull);
      expect(at('x'), isNull);
    });
  });

  group('Ask: more ways to ask', () {
    const crowd = [
      AskPerson(id: 9, name: 'Maya Torres'),
      AskPerson(id: 4, name: 'Elif Yılmaz'),
      AskPerson(id: 3, name: 'Daniel Okafor'),
    ];
    AskQuery read(String text) => interp(text, null, crowd).query;

    test('reads several people who must all be in it', () {
      expect(
        read('Elif and Daniel together'),
        matchesObject({
          'person': {'id': 4},
          'others': [
            {'id': 3},
          ],
          'scene': '',
        }),
      );
      expect(
        [for (final c in askChips(read('Maya Torres with Elif Yılmaz in HD'))) c.key.name],
        ['person', 'others', 'res'],
      );
      expect(
        withoutChip(read('Elif and Daniel'), AskChipKey.person),
        matchesObject({
          'person': {'id': 3},
          'others': null,
        }),
      );
    });

    test('reads unquoted text in the picture and what a talk is about', () {
      expect(read('photos with text breaking news'), matchesObject({'onScreen': 'breaking news', 'type': 'image'}));
      expect(read('a sign that says exit in 4K'), matchesObject({'onScreen': 'exit', 'res': 'uhd'}));
      expect(read('interviews about climate change'), matchesObject({'said': 'climate change', 'scene': 'interviews'}));
      expect(read('clips discussing the budget'), matchesObject({'said': 'the budget', 'type': 'video'}));
    });
  });
}
