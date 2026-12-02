import 'dart:async';
import 'dart:convert';

import 'package:easy_mam/features/ai/ai_run.dart';
import 'package:easy_mam/features/ai/logic/cache.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_local_ai.dart';

void main() {
  late FakeLocalAi ai;
  late AiRun run;
  var target = 'en';

  setUp(() {
    clearAiCache();
    target = 'en';
    ai = FakeLocalAi();
    run = AiRun(ai, target: () => target);
  });

  const english = 'The minister spoke about the budget at the city hall this morning.';

  group('detectLanguage', () {
    test('skips short text, reads the base code and caches it', () async {
      expect(await run.detectLanguage('hi there'), isNull);
      expect(ai.detections, isEmpty);
      ai.detect = (_) => 'de-DE';
      final found = await run.detectLanguage(english);
      expect(found?.language, 'de');
      expect(await run.detectLanguage('  $english  '), isNotNull);
      expect(ai.detections, hasLength(1));
    });

    test('is unsure below the confidence the web asks for', () async {
      ai.confidence = 0.6;
      expect(await run.detectLanguage('Bugün hava çok güzel.'), isNull); // short: 0.75 needed
      expect((await run.detectLanguage(english))?.language, 'en'); // long: 0.55 is enough
    });
  });

  group('translate', () {
    test('leaves the same language alone and caches a translation', () async {
      expect(await run.translate('Hello', 'en', 'en-GB'), 'Hello');
      expect(ai.translations, isEmpty);
      expect(await run.translate('Hello', 'en', 'de'), '[de] Hello');
      expect(await run.translate('Hello ', 'en', 'de'), '[de] Hello');
      expect(ai.translations, hasLength(1));
      expect(run.cachedTranslation('Hello', 'en', 'de'), '[de] Hello');
      expect(run.cachedTranslation('Other', 'en', 'de'), isNull);
    });

    test('translates long text in parts of at most 1200 characters', () async {
      final sentence = 'This sentence is about forty-five characters. ';
      final text = sentence * 60;
      ai.translator = (t, _, _) => 'X';
      final out = await run.translate(text, 'en', 'tr');
      expect(ai.translations.length, greaterThan(1));
      expect(ai.translations.every((t) => t.$1.length <= 1200), isTrue);
      expect(out, List.filled(ai.translations.length, 'X').join(' '));
    });

    test('translateMany goes in order and stops when aborted', () async {
      final abort = AiAbort();
      final got = <int>[];
      await run.translateMany<int>(
        [(1, 'one'), (2, 'two'), (3, 'three')],
        'en',
        'de',
        abort: abort,
        onEach: (id, _) {
          got.add(id);
          if (id == 2) abort.abort();
        },
      );
      expect(got, [1, 2]);
    });
  });

  group('summarize', () {
    test('asks in the reader\'s language with the context, and caches it', () async {
      target = 'tr';
      final partial = <String>[];
      final req = SummaryRequest(
        text: english,
        type: SummaryType.tldr,
        length: 'short',
        from: 'en',
        context: 'A clip.',
        onPartial: partial.add,
      );
      expect(run.cachedSummary(req), isNull);
      final out = await run.summarize(req);
      expect(out, 'A short summary.');
      expect(partial.first, 'A short ');
      expect(partial.last, 'A short summary.');
      final call = ai.summaries.single;
      expect(call.type, SummaryType.tldr);
      expect(call.length, SummaryLength.short);
      expect(call.context, 'A clip.');
      expect(call.outputLanguage, 'tr');
      expect(run.cachedSummary(req), out);
      final again = <String>[];
      await run.summarize(req.copyWith(onPartial: again.add));
      expect(ai.summaries, hasLength(1));
      expect(again, [out]);
    });

    test('detects the language when it is not given', () async {
      await run.summarize(const SummaryRequest(text: english, type: SummaryType.keyPoints));
      expect(ai.detections, hasLength(1));
    });
  });

  group('promptJson', () {
    test('passes the system prompt and schema and parses the answer', () async {
      ai.reply = (_) => '```json\n{"a": 1}\n```';
      final out = await run.promptJson(
        const PromptRequest(system: 'Be brief.', input: 'Question', schema: {'type': 'object'}),
      );
      expect(out, {'a': 1});
      expect(ai.prompts.single.system, 'Be brief.');
      expect(ai.prompts.single.schema, {'type': 'object'});
    });

    test('caches named answers only', () async {
      const req = PromptRequest(system: 's', input: 'i', schema: {}, cache: 'x');
      await run.promptJson(req);
      await run.promptJson(req);
      expect(ai.prompts, hasLength(1));
      const once = PromptRequest(system: 's', input: 'i', schema: {});
      await run.promptJson(once);
      await run.promptJson(once);
      expect(ai.prompts, hasLength(3));
    });

    test('is cancelled by its timeout', () async {
      final slow = _SlowAi();
      final r = AiRun(slow);
      await expectLater(
        r.promptJson(
          const PromptRequest(system: 's', input: 'i', schema: {}, timeout: Duration(milliseconds: 10)),
        ),
        throwsA(predicate(aiCancelled)),
      );
    });
  });

  group('errors', () {
    test('unavailable and not set up are told apart', () async {
      ai.state = LocalAiAvailability.unavailable;
      await expectLater(run.translate('Hello', 'en', 'de'), throwsA(isA<AiUnavailable>()));
      ai.state = LocalAiAvailability.downloadable;
      await expectLater(run.translate('Hello', 'en', 'fr'), throwsA(isA<NotDownloaded>()));
      ai.state = LocalAiAvailability.downloading;
      await expectLater(
        run.promptJson(const PromptRequest(system: 's', input: 'i', schema: {})),
        throwsA(isA<NotDownloaded>()),
      );
    });
  });

  group('one clip', () {
    test('clipSource puts the telling parts first, once each', () {
      final text = clipSource(
        title: 'Budget',
        transcript: [' We met. ', 'We left.'],
        onScreen: ['NEWS', 'NEWS', 'Live'],
        markers: ['Start'],
        metadata: ['Tags: a, b'],
      );
      expect(
        text,
        'Title: Budget\nMarkers: Start\nText on screen: NEWS; Live\nDetails: Tags: a, b\nWhat is said: We met. We left.',
      );
      expect(clipSource(title: 'x' * 50, max: 10), hasLength(10));
    });

    test('suggestTags asks with the archive\'s tags and keeps what the clip says', () async {
      ai.reply = (_) => jsonEncode({
        'tags': ['#Budget', 'city hall', 'Moon landing', 'minister', 'Budget'],
      });
      final tags = await run.suggestTags(english, from: 'en', existing: ['Minister'], vocabulary: ['City Hall']);
      final call = ai.prompts.single;
      expect(call.system, tagsSystem);
      expect(call.schema, tagsSchema);
      expect(call.input, startsWith('Existing tags in the archive: City Hall\n\n'));
      expect(tags, ['Budget', 'City Hall']);
    });

    test('suggestTitles: three from the model, translated into the clip\'s language', () async {
      ai.reply = (_) => jsonEncode({
        'titles': ['Budget talks at city hall', '"Minister on the budget"', 'Budget talks at City Hall'],
      });
      final en = await run.suggestTitles(english, from: 'en', useModel: true);
      expect(ai.prompts.single.system, titlesSystem);
      expect(ai.prompts.single.schema, titlesSchema);
      expect(en, ['Budget talks at city hall', 'Minister on the budget']);
      final tr = await run.suggestTitles(english, from: 'tr', useModel: true);
      expect(tr, ['[tr] Budget talks at city hall', '[tr] Minister on the budget']);
    });

    test('suggestTitles without the model uses one headline', () async {
      ai.summary = (_) => 'Minister presents the budget';
      final titles = await run.suggestTitles(english, from: 'en', useModel: false);
      expect(titles, ['Minister presents the budget']);
      expect(ai.summaries.single.type, SummaryType.headline);
      expect(ai.summaries.single.length, SummaryLength.short);
      expect(ai.summaries.single.context, 'A clip in a broadcast archive.');
    });

    test('suggestDescription writes a teaser in the clip\'s language', () async {
      target = 'de';
      await run.suggestDescription(english, from: 'tr');
      final call = ai.summaries.single;
      expect(call.type, SummaryType.teaser);
      expect(call.length, SummaryLength.medium);
      expect(call.outputLanguage, 'tr');
      expect(call.context, 'Write the description of this clip for a broadcast archive catalogue.');
    });
  });
}

/// Never answers a prompt.
class _SlowAi extends FakeLocalAi {
  @override
  Stream<String> prompt(
    String input, {
    String? system,
    List<PromptMessage> history = const [],
    Map<String, Object?>? schema,
    String? imagePath,
    double? temperature,
    int? maxTokens,
  }) => StreamController<String>().stream;
}
