// Free-form generation and transcription. The native groups run against the real library:
//
//   EMAI_LIBRARY_PATH=core/build/libemai.dylib flutter test test/assist_test.dart
//
// and with real models (skipped otherwise):
//
//   EMAI_TEST_LLM=<llama_mtmd model folder> EMAI_TEST_WHISPER=<whisper model folder>
//   EMAI_TEST_AUDIO=<16 kHz mono 16-bit WAV with English speech, e.g. whisper.cpp's samples/jfk.wav>
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Samples of a 16-bit PCM WAV file as floats.
Float32List readWav16(String path) {
  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  var pos = 12;
  while (pos + 8 <= bytes.length) {
    final size = data.getUint32(pos + 4, Endian.little);
    if (ascii.decode(bytes.sublist(pos, pos + 4)) == 'data') {
      final n = (size.clamp(0, bytes.length - pos - 8)) ~/ 2;
      return Float32List.fromList([for (var i = 0; i < n; i++) data.getInt16(pos + 8 + i * 2, Endian.little) / 32768]);
    }
    pos += 8 + size;
  }
  return Float32List(0);
}

void main() {
  final env = Platform.environment;
  final lib = env['EMAI_LIBRARY_PATH'];
  final llm = env['EMAI_TEST_LLM'];
  final whisper = env['EMAI_TEST_WHISPER'];
  final audio = env['EMAI_TEST_AUDIO'];

  group('requests and results', () {
    test('generate request JSON', () {
      final j = const GenerateRequest(
        prompt: 'hi',
        system: 'be brief',
        history: [ChatTurn.user('a'), ChatTurn.assistant('b')],
        schema: {'type': 'object'},
        temperature: 0,
        maxTokens: 64,
      ).toJson();
      expect(j['prompt'], 'hi');
      expect(j['system'], 'be brief');
      expect(j['history'], [
        {'role': 'user', 'content': 'a'},
        {'role': 'assistant', 'content': 'b'},
      ]);
      expect(j['schema'], {'type': 'object'});
      expect(j['temperature'], 0);
      expect(j['max_tokens'], 64);
      expect(j.containsKey('image'), isFalse);
      expect(j.containsKey('json'), isFalse);
      expect(j.containsKey('think'), isFalse);
    });

    test('text events and results', () {
      final e = EngineEvent.parse('{"type": "text", "text": "Par"}');
      expect(e, isA<TextEvent>());
      expect((e as TextEvent).text, 'Par');
      final r = GenerateResult.fromJson({'text': 'Paris', 'tokens': 3, 'prompt_tokens': 20, 'finish': 'stop', 'model': 'm'});
      expect(r.text, 'Paris');
      expect(r.promptTokens, 20);
      final t = Transcript.fromJson({
        'segments': [
          {'start': 0.0, 'end': 1.5, 'text': 'Hello'},
          {'start': 1.5, 'end': 2.0, 'text': 'there'},
        ],
        'language': 'en',
        'duration_sec': 2.0,
      });
      expect(t.text, 'Hello there');
      expect(t.language, 'en');
      expect(t.segments.last.end, 2.0);
      expect(Transcript.fromJson({'segments': [], 'language': null}).language, isNull);
    });

    test('assist info', () {
      final none = AssistInfo.fromJson({'generate': null, 'transcribe': null});
      expect(none.canGenerate, isFalse);
      expect(none.canTranscribe, isFalse);
      final both = AssistInfo.fromJson({
        'generate': {'model': 'qwen', 'vision': true},
        'transcribe': {'model': 'whisper'},
      });
      expect(both.generateModel, 'qwen');
      expect(both.vision, isTrue);
      expect(both.transcribeModel, 'whisper');
    });
  });

  group('native, no models', () {
    late EmaiEngine engine;
    late Directory cache;
    setUpAll(() {
      cache = Directory.systemTemp.createTempSync('emai-assist-test');
      engine = EmaiEngine.create(EngineConfig(cacheDir: cache.path, logLevel: 'error'));
    });
    tearDownAll(() async {
      await engine.dispose();
      cache.deleteSync(recursive: true);
    });

    test('is the primary engine', () => expect(EmaiEngine.primary, same(engine)));

    test('reports what it can do', () async {
      final info = await engine.assistInfo();
      expect(info.canGenerate, isFalse);
      expect(info.canTranscribe, isFalse);
    });

    test('generate and transcribe fail as unsupported', () async {
      await expectLater(
        engine.generate(const GenerateRequest(prompt: 'hi')).toList(),
        throwsA(isA<EmaiException>().having((e) => e.code, 'code', 'unsupported')),
      );
      await expectLater(
        engine.transcribe(pcm: Float32List(1600)),
        throwsA(isA<EmaiException>().having((e) => e.code, 'code', 'unsupported')),
      );
      expect(() => engine.transcribeJob(), throwsArgumentError);
    });
  }, skip: lib == null ? 'set EMAI_LIBRARY_PATH to run' : null);

  group('native, real models', () {
    late EmaiEngine engine;
    late Directory cache;
    setUpAll(() {
      cache = Directory.systemTemp.createTempSync('emai-assist-models');
      engine = EmaiEngine.create(
        EngineConfig(
          cacheDir: cache.path,
          logLevel: 'warn',
          models: ModelSelection(verifier: llm, transcriber: whisper),
        ),
      );
    });
    tearDownAll(() async {
      await engine.dispose();
      cache.deleteSync(recursive: true);
    });

    test('generate streams the answer', () async {
      final pieces = await engine
          .generate(
            const GenerateRequest(
              system: 'You answer in as few words as possible.',
              prompt: 'What is the capital of France? Answer with the city name only.',
              temperature: 0,
              maxTokens: 24,
            ),
          )
          .toList();
      expect(pieces, isNotEmpty);
      expect(pieces.join(), contains('Paris'));
    }, skip: llm == null ? 'set EMAI_TEST_LLM' : null);

    test('generate follows a schema', () async {
      final result = await engine
          .generateJob(
            const GenerateRequest(
              system: 'You suggest search tags for a news clip.',
              prompt: 'The mayor of Istanbul opened a new metro line on Monday.',
              schema: {
                'type': 'object',
                'properties': {
                  'tags': {
                    'type': 'array',
                    'maxItems': 4,
                    'items': {'type': 'string', 'maxLength': 30},
                  },
                },
              },
              temperature: 0,
              maxTokens: 120,
            ),
          )
          .result;
      final tags = (jsonDecode(result.text) as Map)['tags'] as List;
      expect(tags.length, lessThanOrEqualTo(4));
    }, skip: llm == null ? 'set EMAI_TEST_LLM' : null);

    test('cancelling the stream stops the generation', () async {
      final job = engine.generateJob(
        const GenerateRequest(prompt: 'Count from 1 to 300, one number per line.', maxTokens: 1200),
      );
      await job.events.firstWhere((e) => e is TextEvent);
      job.cancel();
      await expectLater(job.result, throwsA(isA<EmaiException>().having((e) => e.code, 'code', 'cancelled')));
    }, skip: llm == null ? 'set EMAI_TEST_LLM' : null);

    test('transcribe samples and a file', () async {
      final segments = await engine.transcribe(pcm: readWav16(audio!));
      expect(segments, isNotEmpty);
      expect(segments.map((s) => s.text).join(' ').toLowerCase(), contains('ask not what your country can do for you'));
      final fromFile = await engine.transcribeJob(audioPath: audio).result;
      expect(fromFile.language, 'en');
      expect(fromFile.segments.first.start, greaterThanOrEqualTo(0));
    }, skip: whisper == null || audio == null ? 'set EMAI_TEST_WHISPER and EMAI_TEST_AUDIO' : null);
  }, skip: lib == null || (llm == null && whisper == null) ? 'set EMAI_LIBRARY_PATH and a model' : null);
}
