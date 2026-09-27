import 'dart:convert';

import 'package:easy_mam/data/export/exporters.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/features/script/widgets/keywords_panel.dart';
import 'package:easy_mam/features/script/widgets/script_view.dart';
import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

const _match = Annotation(
  id: 'scenes-1',
  kind: 'scene',
  source: 'scenes',
  start: 10,
  end: 25,
  text: 'Two teams play soccer.',
  keywords: ['soccer', 'manchester united'],
  scene: SceneDetails(
    summary: 'Two teams play soccer.',
    actions: ['kicking a ball'],
    people: ['referee in black'],
    objects: ['ball', 'scoreboard'],
    text: ['MUN 2-1 LIV'],
    sport: 'soccer',
    teams: ['Manchester United', 'Liverpool'],
    score: '2-1',
    safety: ['alcohol'],
  ),
);
const _speech = Annotation(id: 'speech-1', kind: 'speech', source: 'speech', start: 12, end: 14, text: 'What a goal!');
const _late = Annotation(id: 'speech-2', kind: 'speech', source: 'speech', start: 40, end: 42, text: 'Back soon.');
const _tag = Annotation(
  id: 'tags-1',
  kind: 'tag',
  source: 'tags',
  start: 0,
  end: 9,
  confidence: 0.8,
  text: 'horse',
  label: 'horse',
  category: 'animal',
  keywords: ['horse'],
);
const _flag = Annotation(
  id: 'safety-1',
  kind: 'safety',
  source: 'tags',
  start: 30,
  end: 33,
  text: 'revealing clothing',
  label: 'revealing_clothing',
);

void main() {
  test('filters and text matching', () {
    expect(ScriptFilter.all.accepts(_match), isTrue);
    expect(ScriptFilter.all.accepts(_tag), isFalse); // tags are listed under their own filter
    expect(ScriptFilter.tag.accepts(_tag), isTrue);
    expect(annotationMatches(_match, 'liverpool'), isTrue);
    expect(annotationMatches(_match, 'MUN 2-1'), isTrue);
    expect(annotationMatches(_match, 'horse'), isFalse);
    expect(annotationMatches(_speech, 'goal'), isTrue);
    expect(safetyLabel('revealing_clothing'), 'Revealing clothing');
  });

  test('keywords are grouped by what they describe', () {
    final groups = {
      for (final g in groupKeywords([_match, _match, _tag, _flag])) g.id: g.counts,
    };
    expect(groups.keys.first, 'safety');
    expect(groups['teams']!.map((e) => e.key), ['Liverpool', 'Manchester United']);
    expect(groups['teams']!.first.value, 2);
    expect(groups['text']!.single.key, 'MUN 2-1 LIV');
    expect(groups['detected']!.single.key, 'horse');
    // VLM flags arrive as their own safety annotations; scene data alone does not count twice.
    expect(groups['safety']!.map((e) => e.key), ['Revealing clothing']);
  });

  test('script exports as Markdown, SRT and JSON', () {
    final video = sampleVideo();
    const analysis = VideoAnalysis(
      depth: 'standard',
      stages: ['scenes', 'speech'],
      annotations: [_match, _speech, _late],
      keywords: [KeywordCount('soccer', 1, 10)],
    );
    const exporter = ScriptExporter();
    final md = exporter.export(ScriptFormat.markdown, video, analysis);
    expect(md, contains('## 0:10 – 0:25'));
    expect(md, contains('- **Sport:** soccer, Manchester United vs Liverpool, score 2-1'));
    expect(md, contains('- **On-screen text:** MUN 2-1 LIV'));
    expect(md, contains('“What a goal!”'));
    expect(md, contains('## Transcript'));
    expect(md, contains('Back soon.'));

    final srt = exporter.export(ScriptFormat.srt, video, analysis);
    expect(srt, startsWith('1\n00:00:12,000 --> 00:00:14,000\nWhat a goal!\n\n2\n'));

    final json = jsonDecode(exporter.export(ScriptFormat.json, video, analysis)) as Map<String, dynamic>;
    expect((json['annotations'] as List).length, 3);
    expect((json['video'] as Map)['name'], video.name);
  });

  test('analysis settings and per-video depth persist', () {
    final settings = AppSettings.fromJson(
      const AppSettings(autoAnalyze: false, defaultDepth: AnalysisDepth.deep, speechLanguage: 'fa').toJson(),
    );
    expect(settings.autoAnalyze, isFalse);
    expect(settings.defaultDepth, AnalysisDepth.deep);
    expect(settings.speechLanguage, 'fa');

    final v = VideoItem.fromJson(
      sampleVideo()
          .copyWith(depth: () => AnalysisDepth.quick, analyzedDepth: () => AnalysisDepth.quick, annotationCount: 7)
          .toJson(),
    );
    expect(v.depth, AnalysisDepth.quick);
    expect(v.analyzedDepth, AnalysisDepth.quick);
    expect(v.annotationCount, 7);
    expect(VideoItem.fromJson(sampleVideo().toJson()).analyzedDepth, isNull);
  });
}
