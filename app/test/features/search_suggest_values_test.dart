import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/search/prompt_filters.dart';
import 'package:easy_mam/features/cloud/search/refine.dart';
import 'package:easy_mam/features/cloud/search/search_query.dart';
import 'package:easy_mam/features/cloud/search/suggest_values.dart';
import 'package:easy_mam/features/cloud/search/vocabulary.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The web's tests/unit/suggest-values.test.ts (value suggestions and Refine).
void main() {
  const vocab = Vocabulary(
    tags: ['flood', 'football', 'breaking news', 'sport'],
    people: [
      AskPerson(id: 9, name: 'Maya Torres'),
      AskPerson(id: 4, name: 'Elif Yılmaz'),
      AskPerson(id: 5),
    ],
    uploaders: ['alex', 'sara', 'news desk'],
    formats: ['mxf', 'mov', 'r3d'],
  );
  List<String> texts(String input, [int limit = 6]) => [
    for (final s in valueSuggestions(input, vocab, limit: limit)) s.text,
  ];
  const start = SearchState.empty;

  group('Value suggestions', () {
    test('offers a value as the phrase that filters by it', () {
      expect(texts('flo'), ['tagged flood']);
      expect(texts('may'), ['with Maya Torres']);
      expect(texts('ale'), ['uploaded by alex']);
      expect(texts('mx'), ['mxf files']);
      expect(texts('r3'), ['format:r3d']);
    });

    test('keeps the words before it', () {
      expect(texts('goal flo'), ['goal tagged flood']);
      expect(texts('interview maya to'), ['interview with Maya Torres']);
    });

    test('finds a value by any of its words, and quotes one with a space', () {
      expect(texts('torr'), ['with Maya Torres']);
      expect(texts('break'), ['tagged "breaking news"']);
      expect(texts('desk'), ['by:"news desk"']);
    });

    test('completes only the value after a lead-in', () {
      expect(texts('goal tagged fo'), ['goal tagged football']);
      expect(texts('tagged '), ['tagged flood', 'tagged football', 'tagged "breaking news"', 'tagged sport']);
      expect(texts('uploaded by s'), ['uploaded by sara']);
      expect(texts('with el'), ['with Elif Yılmaz']);
      // "with subtitles" is a phrase, not a person.
      expect(texts('with subtitles'), isEmpty);
    });

    test('offers nothing for short or joining words, or what is typed already', () {
      expect(texts(''), isEmpty);
      expect(texts('f'), isEmpty);
      expect(texts('goal with'), isEmpty);
      expect(texts('goal '), isEmpty);
      expect(texts('tagged flood'), isEmpty);
    });

    test('keeps to the limit, people first', () {
      const many = Vocabulary(
        tags: ['match', 'mayor', 'maya'],
        people: [AskPerson(id: 9, name: 'Maya Torres')],
        uploaders: ['maya'],
        formats: ['mxf', 'mov', 'r3d'],
      );
      expect([for (final s in valueSuggestions('ma', many, limit: 3)) s.kind], [
        ValueKind.person,
        ValueKind.tag,
        ValueKind.tag,
      ]);
    });

    test('reads an extension as a format', () {
      expect(formatOf('.MXF'), 'mxf');
      expect(formatOf('mp4'), 'mp4');
      expect(formatOf('2024'), isNull);
      expect(formatOf(''), isNull);
      expect(formatOf(null), isNull);
    });
  });

  group('Value suggestions: every phrase goes back to its filter', () {
    SearchState read(String text, [SearchState base = start]) =>
        applyPrompt(base, text, PromptContext(people: vocab.people)).next;

    test('tags', () {
      for (final tag in vocab.tags) {
        final s = read(phraseFor(ValueKind.tag, tag));
        expect((s.tag, s.q), (tag, ''), reason: tag);
      }
    });

    test('people', () {
      final maya = read(phraseFor(ValueKind.person, 'Maya Torres'));
      expect((maya.face, maya.q), (9, ''));
      final elif = read(phraseFor(ValueKind.person, 'Elif Yılmaz'));
      expect((elif.face, elif.q), (4, ''));
    });

    test('uploaders', () {
      for (final by in vocab.uploaders) {
        final s = read(phraseFor(ValueKind.uploader, by));
        expect((s.by, s.q), (by, ''), reason: by);
      }
    });

    test('formats', () {
      for (final format in vocab.formats) {
        final s = read(phraseFor(ValueKind.format, format));
        expect((s.format, s.q), (format, ''), reason: format);
      }
    });

    test('beside the words already typed', () {
      for (final v in valueSuggestions('goal flo', vocab)) {
        final s = read(v.text);
        expect((s.q, s.tag), ('goal', 'flood'));
      }
      for (final v in valueSuggestions('interview maya to', vocab)) {
        final s = read(v.text);
        expect((s.q, s.face), ('interview', 9));
      }
      // A suggestion picked on a search narrows it.
      final s = read('tagged sport', start.copyWith(q: 'goal', res: 'uhd'));
      expect((s.q, s.res, s.tag), ('goal', 'uhd', 'sport'));
    });
  });

  group('Vocabulary', () {
    test('counts values by use, from assets, users and recent searches', () {
      CloudAsset asset(int id, String by, String ext) => CloudAsset(
        id: id,
        name: 'a',
        kind: CloudMediaKind.video,
        extension: ext,
        raw: {'type': 'Video', 'createdby': by},
      );
      final v = collectVocabulary(
        assets: [asset(1, 'sara', '.MXF'), asset(2, 'alex', 'mov'), asset(3, 'Sara', 'mxf')],
        searches: ['tag=flood&format=mov', 'by=alex'],
      );
      expect(v.uploaders, ['alex', 'sara']);
      expect(v.formats, ['mov', 'mxf']);
      expect(v.tags, ['flood']);
    });
  });

  group('Refine', () {
    final l = lookupAppLocalizations(const Locale('en'));
    CloudAsset asset(int id, {String type = 'Video', int width = 1920, int height = 1080, double seconds = 120}) =>
        CloudAsset(
          id: id,
          name: 'a',
          kind: type == 'Image' ? CloudMediaKind.image : CloudMediaKind.video,
          width: width,
          height: height,
          durationSec: seconds,
          size: 5000000,
          raw: {'type': type},
        );
    final items = [
      asset(1),
      asset(2, width: 3840, height: 2160, seconds: 1200),
      asset(3, type: 'Image', seconds: 0),
    ];
    List<String> labels(SearchState state, [int limit = 5]) => [
      for (final r in refinements(items, state, limit: limit)) r.label(l),
    ];

    test('offers only what would change the result', () {
      final all = labels(start, 10);
      expect(all, contains('Only videos'));
      expect(all, contains('Only 4K'));
      expect(all, contains('Longer than 10 min'));
      // No document is loaded, and nothing is bigger than 1 GB.
      expect(all, isNot(contains('Only documents')));
      expect(all, isNot(contains('Bigger than 1 GB')));
    });

    test('leaves out a filter that is already set', () {
      final set = labels(start.copyWith(type: MediaTab.video, res: 'uhd'), 10);
      expect(set, isNot(contains('Only videos')));
      expect(set, isNot(contains('Only photos')));
      expect(set, isNot(contains('Only 4K')));
    });

    test('offers nothing without results, and keeps to the limit', () {
      expect(refinements(const [], start), isEmpty);
      expect(labels(start, 2), hasLength(2));
      final uhd = refinements(items, start, limit: 10).firstWhere((r) => r.id == 'uhd');
      expect((uhd.count, uhd.apply(start).res), (1, 'uhd'));
    });
  });
}
