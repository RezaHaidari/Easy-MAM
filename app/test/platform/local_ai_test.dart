import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:easy_mam/domain/entities/model_descriptor.dart';
import 'package:easy_mam/platform/local_ai.dart';
import 'package:easy_mam/platform/local_ai_engine.dart';
import 'package:emai_engine/emai_engine.dart'
    show AssistInfo, EmaiEngine, EmaiException, EngineConfig, GenerateRequest, ModelSelection;
import 'package:flutter_test/flutter_test.dart';

/// Answers from a script; records every request.
class FakeModels implements LocalModels {
  FakeModels({this.info = const AssistInfo(generateModel: 'qwen', vision: true, transcribeModel: 'whisper')});

  AssistInfo info;
  final requests = <GenerateRequest>[];
  final transcribed = <String>[];
  List<String> Function(GenerateRequest r) answer = (r) => ['ok'];
  Object? error;
  bool cancelled = false;

  /// Waits forever after the first piece (to test cancelling).
  bool hang = false;

  @override
  Future<AssistInfo> assistInfo() async => info;

  @override
  Stream<String> generate(GenerateRequest request) {
    requests.add(request);
    late final StreamController<String> c;
    c = StreamController<String>(
      onListen: () async {
        if (error != null) {
          c.addError(error!);
          await c.close();
          return;
        }
        for (final piece in answer(request)) {
          c.add(piece);
          if (hang) return;
        }
        await c.close();
      },
      onCancel: () => cancelled = true,
    );
    return c.stream;
  }

  @override
  Future<Transcript> transcribe({Float32List? pcm, String? audioPath, String language = 'auto', Future<void>? abort}) async {
    transcribed.add(language);
    return const Transcript(segments: [TranscriptSegment(start: 0, end: 1, text: 'hello')], language: 'en');
  }
}

void main() {
  group('prompts', () {
    test('summary shapes follow the Summarizer lengths', () {
      expect(LocalAiPrompts.summaryShape(SummaryType.tldr, SummaryLength.short), contains('one sentence'));
      expect(LocalAiPrompts.summaryShape(SummaryType.keyPoints, SummaryLength.long), contains('7'));
      expect(LocalAiPrompts.summaryShape(SummaryType.headline, SummaryLength.medium), contains('17 words'));
      final system = LocalAiPrompts.summarizeSystem(
        type: SummaryType.teaser,
        length: SummaryLength.medium,
        context: 'A clip in a broadcast archive.',
        outputLanguage: 'tr-TR',
      );
      expect(system, contains('three sentences'));
      expect(system, contains('About the text: A clip in a broadcast archive.'));
      expect(system, contains('Write in Turkish.'));
      expect(
        LocalAiPrompts.summarizeSystem(type: SummaryType.tldr, length: SummaryLength.short),
        contains('same language as the text'),
      );
      expect(LocalAiPrompts.translateSystem('fa', 'en'), contains('from Persian to English'));
    });

    test('text helpers', () {
      expect(LocalAiPrompts.baseLanguage('tr-TR'), 'tr');
      expect(LocalAiPrompts.sameLanguage('en-US', 'en'), isTrue);
      expect(LocalAiPrompts.chunkParts(['aaa', 'bbb', 'cc'], 7), ['aaa\nbbb', 'cc']);
      expect(LocalAiPrompts.chunkParts(['abcdefghij'], 4), ['abcd', 'efgh', 'ij']);
      expect(LocalAiPrompts.sentences('One. Two!\nThree'), ['One.', 'Two!', 'Three']);
      expect(LocalAiPrompts.letterCount('a1 b2 ç'), 3);
    });
  });

  test('UnavailableLocalAi fails every request', () async {
    const ai = UnavailableLocalAi('no models here');
    expect(await ai.availability(LocalAiCapability.prompt), LocalAiAvailability.unavailable);
    await expectLater(ai.prompt('hi').toList(), throwsA(isA<LocalAiException>()));
    await expectLater(ai.summarize('text'), throwsA(isA<LocalAiException>()));
    await expectLater(ai.transcribe(Float32List(10)), throwsA(isA<LocalAiException>()));
    const later = UnavailableLocalAi('install one', LocalAiAvailability.downloadable);
    expect(await later.availability(LocalAiCapability.transcribe), LocalAiAvailability.downloadable);
  });

  group('EngineLocalAi', () {
    late FakeModels models;
    late EngineLocalAi ai;
    setUp(() {
      models = FakeModels();
      ai = EngineLocalAi(() => models);
    });

    test('availability follows the configured models and downloads', () async {
      expect(await EngineLocalAi(() => null).availability(LocalAiCapability.prompt), LocalAiAvailability.unavailable);
      expect(await ai.availability(LocalAiCapability.prompt), LocalAiAvailability.available);
      models.info = const AssistInfo(transcribeModel: 'whisper');
      expect(await ai.availability(LocalAiCapability.summarize), LocalAiAvailability.downloadable);
      expect(await ai.availability(LocalAiCapability.transcribe), LocalAiAvailability.available);
      final fetching = EngineLocalAi(() => models, downloading: (role) => role == ModelRole.verifier);
      expect(await fetching.availability(LocalAiCapability.translate), LocalAiAvailability.downloading);
      await expectLater(
        fetching.prompt('hi').toList(),
        throwsA(isA<LocalAiException>().having((e) => e.availability, 'availability', LocalAiAvailability.downloading)),
      );
      expect(models.requests, isEmpty);
    });

    test('prompt streams the pieces and passes the request on', () async {
      models.answer = (r) => ['Par', 'is'];
      final pieces = await ai
          .prompt(
            'Capital of France?',
            system: 'Be brief.',
            history: const [PromptMessage.user('Hi'), PromptMessage.assistant('Hello')],
            schema: const {'type': 'object'},
            imagePath: '/tmp/a.jpg',
          )
          .toList();
      expect(pieces, ['Par', 'is']);
      final r = models.requests.single.toJson();
      expect(r['system'], 'Be brief.');
      expect((r['history'] as List).last, {'role': 'assistant', 'content': 'Hello'});
      expect(r['schema'], {'type': 'object'});
      expect(r['image'], '/tmp/a.jpg');
    });

    test('engine errors become LocalAiExceptions', () async {
      models.error = const EmaiException('unsupported', 'no language model is configured');
      await expectLater(
        ai.prompt('hi').toList(),
        throwsA(
          isA<LocalAiException>()
              .having((e) => e.code, 'code', 'unsupported')
              .having((e) => e.availability, 'availability', LocalAiAvailability.downloadable),
        ),
      );
      await expectLater(ai.translate('merhaba', from: 'tr', to: 'en'), throwsA(isA<LocalAiException>()));
    });

    test('summaries: one pass, cached, streamed through onPartial', () async {
      models.answer = (r) => ['A short ', 'summary.'];
      final partial = <String>[];
      final out = await ai.summarize(
        'Some text to summarize.',
        type: SummaryType.keyPoints,
        outputLanguage: 'de',
        onPartial: partial.add,
      );
      expect(out, 'A short summary.');
      expect(partial, ['A short', 'A short summary.', 'A short summary.']);
      expect(models.requests.single.system, contains('Write in German.'));
      expect(await ai.summarize('Some text to summarize.', type: SummaryType.keyPoints, outputLanguage: 'de'), out);
      expect(models.requests, hasLength(1));
    });

    test('long text is summarized in parts, then as a whole', () async {
      models.answer = (r) => ['note'];
      final sentence = '${'word ' * 99}end.';
      final text = List.filled(30, sentence).join(' '); // ~15 000 characters
      await ai.summarize(text, type: SummaryType.tldr);
      expect(models.requests.length, 3); // two parts and the final summary
      expect(models.requests.last.prompt, 'note\nnote');
    });

    test('translation: same language is free, long text goes in parts', () async {
      expect(await ai.translate('hello', from: 'en-US', to: 'en'), 'hello');
      expect(models.requests, isEmpty);
      models.answer = (r) => ['merhaba'];
      expect(await ai.translate('hello', from: 'en', to: 'tr'), 'merhaba');
      expect(models.requests.single.system, contains('from English to Turkish'));
      expect(models.requests.single.temperature, 0);
      final long = List.filled(40, 'This is a sentence of about fifty characters long.').join(' ');
      await ai.translate(long, from: 'en', to: 'tr');
      expect(models.requests.length, greaterThan(2));
    });

    test('language detection: short text, scripts and the model', () async {
      expect(await ai.detectLanguage('hi there'), isNull);
      expect((await ai.detectLanguage('こんにちは、今日はいい天気ですね。散歩に行きましょう。'))!.language, 'ja');
      expect(models.requests, isEmpty);
      models.answer = (r) => [jsonEncode({'language': 'EN'})];
      final en = await ai.detectLanguage('The mayor of the city opened a new metro line on Monday morning in the old town centre.');
      expect(en!.language, 'en');
      expect(en.confidence, 0.8);
      expect(models.requests.single.schema, LocalAiPrompts.detectSchema);
      models.answer = (r) => ['not json'];
      expect(await ai.detectLanguage('Another sentence that is long enough to be detected.'), isNull);
    });

    test('abort cancels a running request', () async {
      models
        ..hang = true
        ..answer = (r) => ['first'];
      final abort = Completer<void>();
      final result = ai.summarize('Some text to summarize.', abort: abort.future);
      await Future<void>.delayed(Duration.zero);
      abort.complete();
      await expectLater(result, throwsA(isA<LocalAiException>().having((e) => e.cancelled, 'cancelled', isTrue)));
      expect(models.cancelled, isTrue);
    });

    test('transcription passes the base language', () async {
      final t = await ai.transcribe(Float32List(16000), language: 'tr-TR');
      expect(t.text, 'hello');
      await ai.transcribeFile('/tmp/a.wav');
      expect(models.transcribed, ['tr', 'auto']);
    });
  });

  // The whole chain on the native engine and real models (skipped otherwise):
  //   EMAI_LIBRARY_PATH=../core/build/libemai.dylib EMAI_TEST_LLM=<model folder>
  //   EMAI_TEST_WHISPER=<model folder> EMAI_TEST_AUDIO=<whisper.cpp samples/jfk.wav> flutter test test/platform
  group('on the native engine', () {
    final env = Platform.environment;
    late EmaiEngine engine;
    late Directory cache;
    late LocalAi ai;
    setUpAll(() {
      cache = Directory.systemTemp.createTempSync('local-ai-test');
      engine = EmaiEngine.create(
        EngineConfig(
          cacheDir: cache.path,
          logLevel: 'error',
          models: ModelSelection(verifier: env['EMAI_TEST_LLM'], transcriber: env['EMAI_TEST_WHISPER']),
        ),
      );
      ai = EngineLocalAi(() => EmaiLocalModels(engine));
    });
    tearDownAll(() async {
      await engine.dispose();
      cache.deleteSync(recursive: true);
    });

    test('summarizes, translates and detects', () async {
      expect(await ai.availability(LocalAiCapability.summarize), LocalAiAvailability.available);
      const text =
          'The city council approved a plan on Tuesday to build three new bridges over the river. '
          'Construction starts next spring and should take four years. The mayor said traffic in the old town '
          'would fall by a third once the bridges open.';
      final headline = await ai.summarize(text, type: SummaryType.headline, length: SummaryLength.short);
      expect(headline, isNotEmpty);
      expect(headline.split(' ').length, lessThanOrEqualTo(20));
      final tr = await ai.translate('Good morning, how are you?', from: 'en', to: 'tr');
      expect(tr.toLowerCase(), contains('günaydın'));
      expect((await ai.detectLanguage(text))?.language, 'en');
    }, skip: env['EMAI_TEST_LLM'] == null ? 'set EMAI_TEST_LLM' : null);

    test('transcribes a file', () async {
      final t = await ai.transcribeFile(env['EMAI_TEST_AUDIO']!);
      expect(t.language, 'en');
      expect(t.text.toLowerCase(), contains('your country'));
    }, skip: env['EMAI_TEST_WHISPER'] == null || env['EMAI_TEST_AUDIO'] == null ? 'set EMAI_TEST_WHISPER and EMAI_TEST_AUDIO' : null);
  }, skip: Platform.environment['EMAI_LIBRARY_PATH'] == null ? 'set EMAI_LIBRARY_PATH to run' : null);
}
