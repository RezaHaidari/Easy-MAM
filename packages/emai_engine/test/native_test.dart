// Runs against the real native library when EMAI_LIBRARY_PATH and
// EMAI_FIXTURES are set (see core/tests and tools/testdata/make_fixtures.py):
//
//   EMAI_LIBRARY_PATH=core/build/libemai.so EMAI_FIXTURES=core/build/fixtures flutter test
import 'dart:io';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lib = Platform.environment['EMAI_LIBRARY_PATH'];
  final fixtures = Platform.environment['EMAI_FIXTURES'];
  final skip = (lib == null || fixtures == null) ? 'set EMAI_LIBRARY_PATH and EMAI_FIXTURES to run' : null;

  group('native engine', () {
    late EmaiEngine engine;
    late Directory cache;

    setUpAll(() {
      cache = Directory.systemTemp.createTempSync('emai-dart-test');
      engine = EmaiEngine.create(
        EngineConfig(
          cacheDir: cache.path,
          resourcesDir: '${Directory.current.path}/../../config',
          logLevel: 'warn',
          models: ModelSelection(frameEncoder: '$fixtures/models/fake-clip'),
        ),
      );
    });

    tearDownAll(() async {
      await engine.dispose();
      cache.deleteSync(recursive: true);
    });

    test('version and backends', () async {
      expect(EmaiEngine.versionInfo()['emai'], isNotEmpty);
      final backends = await engine.listBackends();
      expect(backends.map((b) => b.id), containsAll(['ffmpeg', 'onnx_clip', 'histogram']));
    });

    test('probe and thumbnail', () async {
      final info = await engine.probe('$fixtures/colors.mp4');
      expect(info.durationSec, closeTo(30, 0.5));
      final thumb = await engine.extractThumbnail('$fixtures/colors.mp4', '${cache.path}/poster.jpg');
      expect(File(thumb.path).existsSync(), isTrue);
      await expectLater(engine.probe('/missing.mp4'), throwsA(isA<EmaiException>()));
    });

    test('index, then query streams events and returns segments', () async {
      final indexJob = engine.index(IndexRequest(video: '$fixtures/colors.mp4'));
      final events = <EngineEvent>[];
      indexJob.events.listen(events.add);
      final indexed = await indexJob.result;
      expect(indexed.frames, greaterThan(20));
      expect(indexed.shots, 2);
      expect(events.whereType<ProgressEvent>(), isNotEmpty);
      expect(events.last, isA<DoneEvent>());

      final queryJob = engine.query(QueryRequest(video: '$fixtures/colors.mp4', query: 'blue', verify: false));
      final qEvents = <EngineEvent>[];
      queryJob.events.listen(qEvents.add);
      final result = await queryJob.result;
      expect(result.segments, hasLength(1));
      expect(result.segments.single.start, closeTo(20, 0.6));
      expect(result.segments.single.end, closeTo(30, 0.6));
      expect(qEvents.whereType<ScoresEvent>(), isNotEmpty);
      expect(qEvents.whereType<SegmentsEvent>(), isNotEmpty);
    });

    test('analysis streams annotations and search finds moments', () async {
      final video = '$fixtures/colors.mp4';
      await engine.index(IndexRequest(video: video)).result;
      final job = engine.analyze(
        AnalyzeRequest(video: video, depth: AnalysisDepth.quick, stages: [AnalysisStage.tags, AnalysisStage.speech]),
      );
      final events = <EngineEvent>[];
      job.events.listen(events.add);
      final result = await job.result;
      expect(result.stages, ['tags']); // no transcriber configured: speech is skipped with a warning
      expect(events.whereType<WarningEvent>(), isNotEmpty);
      final stored = await engine.analysis(video);
      expect(stored, isNotNull);
      expect(stored!.stages, ['tags']);
      expect(await engine.analysis('$fixtures/models/fake-clip/model.json'), isNull);

      final search = await engine.search(const SearchRequest(query: 'green')).result;
      expect(search.hits, isNotEmpty);
      expect(search.hits.first.video, video);
      expect(search.hits.first.start, closeTo(10, 0.6));
      expect(search.hits.first.sources, contains('visual'));
    });

    test('a proxy is built for heavy videos and used for processing', () async {
      final result = await engine.index(IndexRequest(video: '$fixtures/motion60.mp4')).result;
      expect(result.proxyStatus, 'built');
      expect(result.decodedFromProxy, isTrue);
      final proxy = result.proxy!;
      expect(File(proxy.path).existsSync(), isTrue);
      expect(proxy.fps, closeTo(30, 0.01));
      expect(proxy.bytes, greaterThan(0));
      final again = await engine.index(IndexRequest(video: '$fixtures/motion60.mp4')).result;
      expect(again.proxyStatus, 'cached');
      final light = await engine.index(IndexRequest(video: '$fixtures/colors.mp4')).result;
      expect(light.proxyStatus, 'not_needed');
      expect(light.proxy, isNull);
    });

    test('memory info and trim', () async {
      await engine.index(IndexRequest(video: '$fixtures/colors.mp4')).result;
      final info = await engine.memoryInfo();
      expect(info.rssBytes, greaterThan(0));
      expect(info.models.single.role, 'frame_encoder');
      expect(info.models.single.state, 'ready');
      final trimmed = await engine.trim(2);
      expect(trimmed.released, contains('fake-clip'));
      expect((await engine.memoryInfo()).models, isEmpty);
      // The next job loads the encoder again.
      await engine.query(QueryRequest(video: '$fixtures/colors.mp4', query: 'red', verify: false)).result;
      expect((await engine.memoryInfo()).models, hasLength(1));
    });

    test('errors arrive through the result future', () async {
      final job = engine.query(QueryRequest(video: '$fixtures/does-not-exist.mp4', query: 'red'));
      await expectLater(job.result, throwsA(isA<EmaiException>()));
    });

    test('model validation', () async {
      final report = await engine.validateModel('$fixtures/models/fake-clip');
      expect(report.ok, isTrue, reason: report.checks.map((c) => '${c.name}: ${c.detail}').join('\n'));
    });
  }, skip: skip);
}
