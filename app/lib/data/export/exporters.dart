import 'dart:convert';

import 'package:emai_engine/emai_engine.dart' show Annotation, SegmentResult, SegmentStatus, VideoAnalysis;

import '../../core/formatters.dart';
import '../../domain/entities/search_label.dart';
import '../../domain/entities/video_item.dart';

enum ExportFormat {
  json('json', 'JSON'),
  csv('csv', 'CSV'),
  vtt('vtt', 'WebVTT chapters');

  const ExportFormat(this.extension, this.label);
  final String extension;
  final String label;
}

/// Serializes search results of a video. Rejected segments are left out, and
/// segments the user marked as wrong are excluded unless [includeRejected].
class ResultExporter {
  const ResultExporter({this.includeRejected = false});

  final bool includeRejected;

  String export(ExportFormat format, VideoItem video, List<SearchLabel> labels) => switch (format) {
    ExportFormat.json => toJson(video, labels),
    ExportFormat.csv => toCsv(labels),
    ExportFormat.vtt => toWebVtt(labels),
  };

  Iterable<(SearchLabel, SegmentResult)> _rows(List<SearchLabel> labels) sync* {
    for (final label in labels) {
      for (final s in label.segments) {
        final wrong = label.feedback[s.id] == false;
        if (!includeRejected && (s.status == SegmentStatus.rejected || wrong)) continue;
        yield (label, s);
      }
    }
  }

  String toJson(VideoItem video, List<SearchLabel> labels) {
    final data = {
      'video': {'path': video.path, 'name': video.name, 'duration_sec': video.durationSec},
      'labels': [
        for (final label in labels)
          {
            'query': label.query,
            'mode': label.mode.name,
            'segments': [
              for (final (_, s) in _rows([label]))
                {
                  'start': _round(s.start),
                  'end': _round(s.end),
                  'confidence': _round(s.displayConfidence),
                  'status': s.status.name,
                  if (s.caption != null) 'caption': s.caption,
                  if (label.feedback.containsKey(s.id)) 'feedback': label.feedback[s.id]! ? 'correct' : 'wrong',
                },
            ],
          },
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  String toCsv(List<SearchLabel> labels) {
    final b = StringBuffer('label,start_sec,end_sec,start,end,confidence,status,caption\r\n');
    for (final (label, s) in _rows(labels)) {
      b.write(
        [
          _csv(label.query),
          _round(s.start),
          _round(s.end),
          formatClock(s.start),
          formatClock(s.end),
          _round(s.displayConfidence),
          s.status.name,
          _csv(s.caption ?? ''),
        ].join(','),
      );
      b.write('\r\n');
    }
    return b.toString();
  }

  String toWebVtt(List<SearchLabel> labels) {
    final rows = _rows(labels).toList()..sort((a, b) => a.$2.start.compareTo(b.$2.start));
    final b = StringBuffer('WEBVTT\n');
    var n = 1;
    for (final (label, s) in rows) {
      final caption = s.caption?.trim();
      b
        ..write('\n${n++}\n')
        ..write('${formatVttTimestamp(s.start)} --> ${formatVttTimestamp(s.end)}\n')
        ..write(caption == null || caption.isEmpty ? '${label.query}\n' : '${label.query}: $caption\n');
    }
    return b.toString();
  }

  static double _round(double v) => (v * 1000).round() / 1000;

  static String _csv(String v) {
    if (v.contains(RegExp(r'[",\r\n]'))) return '"${v.replaceAll('"', '""')}"';
    return v;
  }
}

enum ScriptFormat {
  markdown('md', 'Markdown'),
  srt('srt', 'SubRip subtitles'),
  json('json', 'JSON');

  const ScriptFormat(this.extension, this.label);
  final String extension;
  final String label;
}

/// Serializes a video's script (scene descriptions, transcript, tags, safety flags).
class ScriptExporter {
  const ScriptExporter();

  String export(ScriptFormat format, VideoItem video, VideoAnalysis analysis) => switch (format) {
    ScriptFormat.markdown => toMarkdown(video, analysis),
    ScriptFormat.srt => toSrt(analysis),
    ScriptFormat.json => const JsonEncoder.withIndent('  ').convert({
      'video': {'path': video.path, 'name': video.name, 'duration_sec': video.durationSec},
      ...analysis.toJson(),
    }),
  };

  /// A readable, segment-by-segment script.
  String toMarkdown(VideoItem video, VideoAnalysis analysis) {
    final b = StringBuffer('# ${video.name}\n\n');
    final scenes = analysis.annotations.where((a) => a.kind == 'scene').toList();
    final others = analysis.annotations.where((a) => a.kind == 'speech' || a.kind == 'safety').toList();
    Iterable<Annotation> within(Annotation scene) =>
        others.where((o) => o.start >= scene.start - 1e-6 && o.start < scene.end - 1e-6);
    final placed = <Annotation>{};
    for (final scene in scenes) {
      final d = scene.scene;
      b.write('## ${formatClock(scene.start)} – ${formatClock(scene.end)}\n\n');
      b.write('${scene.text}\n\n');
      if (d != null) {
        void line(String name, List<String> items) {
          if (items.isNotEmpty) b.write('- **$name:** ${items.join(', ')}\n');
        }

        line('Setting', [if (d.setting.isNotEmpty) d.setting]);
        line('Actions', d.actions);
        line('People', d.people);
        line('Animals', d.animals);
        line('Objects', d.objects);
        line('On-screen text', d.text);
        line('Sport', [
          if (d.sport.isNotEmpty) d.sport,
          if (d.teams.isNotEmpty) d.teams.join(' vs '),
          if (d.score.isNotEmpty) 'score ${d.score}',
        ]);
        line('Content flags', [for (final s in d.safety) s.replaceAll('_', ' ')]);
        line('Tags', d.tags);
      }
      for (final o in within(scene)) {
        placed.add(o);
        if (o.kind == 'speech') b.write('- *${formatClock(o.start)}* “${o.text}”\n');
      }
      b.write('\n');
    }
    final speech = others.where((o) => o.kind == 'speech' && !placed.contains(o)).toList();
    if (speech.isNotEmpty) {
      b.write('## Transcript\n\n');
      for (final o in speech) {
        b.write('- *${formatClock(o.start)}* ${o.text}\n');
      }
      b.write('\n');
    }
    if (analysis.keywords.isNotEmpty) {
      b.write('## Keywords\n\n${analysis.keywords.map((k) => k.keyword).join(', ')}\n');
    }
    return b.toString();
  }

  /// The transcript as subtitles; scene summaries when the video has no speech.
  String toSrt(VideoAnalysis analysis) {
    final speech = analysis.annotations.where((a) => a.kind == 'speech').toList();
    final rows = speech.isNotEmpty ? speech : analysis.annotations.where((a) => a.kind == 'scene').toList();
    final b = StringBuffer();
    var n = 1;
    for (final a in rows) {
      b
        ..write('${n++}\n')
        ..write('${_srtTime(a.start)} --> ${_srtTime(a.end)}\n')
        ..write('${a.text.trim()}\n\n');
    }
    return b.toString();
  }

  static String _srtTime(double seconds) => formatVttTimestamp(seconds).replaceAll('.', ',');
}
