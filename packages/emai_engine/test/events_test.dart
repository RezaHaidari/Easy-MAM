import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses every event type', () {
    expect(
      EngineEvent.parse('{"type":"progress","stage":"indexing","fraction":0.5,"frames":12}'),
      isA<ProgressEvent>().having((e) => e.frames, 'frames', 12).having((e) => e.fraction, 'fraction', 0.5),
    );
    expect(
      EngineEvent.parse('{"type":"scores","times":[0,1],"probs":[0.1,0.9],"smoothed":[0.2,0.8]}'),
      isA<ScoresEvent>().having((e) => e.probs, 'probs', [0.1, 0.9]),
    );
    final segments = EngineEvent.parse(
      '{"type":"segments","phase":"candidates","segments":[{"id":"seg-1","start":1,"end":4.5,"confidence":0.8,"status":"candidate"}]}',
    );
    expect(segments, isA<SegmentsEvent>());
    final seg = (segments as SegmentsEvent).segments.single;
    expect(seg.duration, 3.5);
    expect(seg.status, SegmentStatus.candidate);
    expect(seg.verifierConfidence, isNull);

    final updated = EngineEvent.parse(
      '{"type":"segment","segment":{"id":"seg-1","start":2,"end":4,"confidence":0.8,"status":"verified","caption":"A bike.","verifier_confidence":0.9,"refined":true}}',
    );
    final s = (updated as SegmentUpdatedEvent).segment;
    expect(s.status, SegmentStatus.verified);
    expect(s.caption, 'A bike.');
    expect(s.displayConfidence, 0.9);
    expect(s.refined, isTrue);

    expect(EngineEvent.parse('{"type":"warning","message":"x"}'), isA<WarningEvent>());
    final log = EngineEvent.parse('{"type":"log","level":"warn","message":"provider failed"}') as LogEvent;
    expect((log.level, log.message), (2, 'provider failed'));
    expect((EngineEvent.parse('{"type":"log","level":"debug","message":""}') as LogEvent).level, 0);
    final annotation = EngineEvent.parse(
      '{"type":"annotation","annotation":{"id":"scenes-1","kind":"scene","source":"scenes","start":0,"end":5,'
      '"text":"A horse runs.","keywords":["horse"],"data":{"summary":"A horse runs.","teams":["A","B"],"score":"1-0"}}}',
    );
    final a = (annotation as AnnotationEvent).annotation;
    expect(a.kind, 'scene');
    expect(a.keywords, ['horse']);
    expect(a.scene!.teams, ['A', 'B']);
    expect(a.scene!.score, '1-0');
    expect(Annotation.fromJson(a.toJson()).toJson(), a.toJson());
    expect(
      EngineEvent.parse('{"type":"error","code":"not_indexed","message":"m"}'),
      isA<ErrorEvent>().having((e) => e.code, 'code', 'not_indexed'),
    );
    expect(EngineEvent.parse('{"type":"cancelled"}'), isA<CancelledEvent>());
    expect(EngineEvent.parse('{"type":"done","result":{"a":1}}'), isA<DoneEvent>());
    expect(EngineEvent.parse('{"type":"future_event"}'), isA<UnknownEvent>());
  });

  test('parses results', () {
    final r = QueryResult.fromJson({
      'query': 'red',
      'prompts': ['red'],
      'duration': 30.0,
      'fps': 1.0,
      'encoder': 'fake-clip',
      'verified': false,
      'segments': [
        {'id': 'seg-1', 'start': 0, 'end': 10, 'confidence': 0.99, 'status': 'candidate'},
      ],
      'stats': {'candidates': 1, 'verified': 0, 'rejected': 0},
      'elapsed_sec': 0.01,
    });
    expect(r.segments.single.end, 10);
    expect(r.candidates, 1);

    final i = IndexResult.fromJson({
      'fingerprint': 'abc',
      'info': {'duration_sec': 30.0, 'width': 320, 'height': 240, 'fps': 25},
      'thumbnails': [
        {'time_sec': 0.0, 'path': '/t/0.jpg'},
      ],
      'frames': 30,
      'shots': 2,
    });
    expect(i.info.width, 320);
    expect(i.thumbnails.single.path, '/t/0.jpg');
  });

  test('config serializes to the engine schema', () {
    const config = EngineConfig(
      cacheDir: '/c',
      resourcesDir: '/r',
      runtime: RuntimeOptions(onnxProviders: ['cuda', 'cpu'], llamaGpuLayers: 0),
      models: ModelSelection(frameEncoder: '/m/siglip', shotDetector: {'backend': 'histogram'}),
      pipeline: {
        'verification': {'enabled': false},
      },
    );
    final j = config.toJson();
    expect(j['cache_dir'], '/c');
    expect((j['runtime'] as Map)['llama_gpu_layers'], 0);
    expect((j['models'] as Map)['verifier'], isNull);
    expect(const QueryRequest(video: 'v', query: 'q', verify: false).toJson(), {
      'video': 'v',
      'query': 'q',
      'verify': false,
    });
  });

  test('image results carry objects with boxes and run-length masks', () {
    final r = ImageResult.fromJson({
      'image': '/p/a.jpg',
      'info': {'path': '/p/a.jpg', 'width': 4, 'height': 2, 'is_image': true},
      'stages': ['embed', 'describe', 'masks'],
      'counts': {'object': 1},
      'elapsed_sec': 1.5,
      'analysis': {
        'depth': 'standard',
        'stages': ['describe'],
        'annotations': [
          {
            'id': 'objects-1',
            'kind': 'object',
            'source': 'objects',
            'start': 0,
            'end': 0,
            'text': 'red car',
            'label': 'red car',
            'keywords': ['red car', 'sedan'],
            'data': {
              'box': [0.25, 0.0, 0.75, 1.0],
              'mask': {
                'width': 4,
                'height': 2,
                'rle': [1, 2, 2, 2, 1],
                'score': 0.9,
              },
            },
          },
        ],
        'keywords': [],
      },
    });
    expect(r.info.isImage, isTrue);
    final object = r.analysis.annotations.single;
    expect(object.scene, isNull);
    final region = object.region!;
    expect((region.left, region.right, region.width), (0.25, 0.75, 0.5));
    final mask = region.mask!;
    expect(mask.decode(), [0, 1, 1, 0, 0, 1, 1, 0]);
    expect(mask.coverage, 0.5);
    expect(mask.score, 0.9);

    final hit = SearchHit.fromJson({
      'video': '/p/a.jpg',
      'media': 'image',
      'start': 0,
      'end': 0,
      'score': 0.8,
      'matches': [
        {'kind': 'object', 'text': 'red car', 'annotation': 'objects-1', 'start': 0, 'end': 0, 'score': 0.8},
      ],
    });
    expect(hit.isImage, isTrue);
    expect(hit.matches.single.annotation, 'objects-1');
    expect(const AnalyzeImageRequest(image: '/p/a.jpg', depth: AnalysisDepth.quick).toJson(), {
      'image': '/p/a.jpg',
      'depth': 'quick',
    });
  });
}
