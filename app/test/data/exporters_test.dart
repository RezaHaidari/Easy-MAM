import 'dart:convert';

import 'package:easy_mam/data/export/exporters.dart';
import 'package:easy_mam/domain/entities/search_label.dart';
import 'package:emai_engine/emai_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  final label = SearchLabel(
    id: 'l1',
    query: 'red car',
    colorIndex: 0,
    mode: SearchMode.accurate,
    createdAt: DateTime(2026),
    status: LabelStatus.done,
    segments: const [
      SegmentResult(
        id: 's1',
        start: 1,
        end: 5.5,
        confidence: 0.8,
        status: SegmentStatus.verified,
        caption: 'A red car, parked.',
        verifierConfidence: 0.9,
      ),
      SegmentResult(id: 's2', start: 10, end: 12, confidence: 0.6, status: SegmentStatus.rejected),
      SegmentResult(id: 's3', start: 20, end: 25, confidence: 0.7),
    ],
    feedback: const {'s3': false},
  );

  test('JSON keeps accepted segments with captions', () {
    final j = jsonDecode(const ResultExporter().toJson(sampleVideo(), [label])) as Map<String, dynamic>;
    final firstLabel = (j['labels'] as List).single as Map<String, dynamic>;
    final segs = (firstLabel['segments'] as List).cast<Map<String, dynamic>>();
    expect(segs, hasLength(1)); // rejected and user-marked-wrong are excluded
    expect(segs.single['caption'], 'A red car, parked.');
    expect(segs.single['confidence'], 0.9);
  });

  test('CSV quotes fields with commas', () {
    final csv = const ResultExporter().toCsv([label]);
    expect(csv.split('\r\n').first, 'label,start_sec,end_sec,start,end,confidence,status,caption');
    expect(csv, contains('"A red car, parked."'));
    expect(csv, isNot(contains('10.0')));
  });

  test('WebVTT chapters are sorted and well formed', () {
    final vtt = const ResultExporter(includeRejected: true).toWebVtt([label]);
    expect(vtt, startsWith('WEBVTT\n'));
    expect(vtt, contains('00:00:01.000 --> 00:00:05.500\nred car: A red car, parked.'));
    expect(vtt.indexOf('00:00:10.000'), lessThan(vtt.indexOf('00:00:20.000')));
  });
}
