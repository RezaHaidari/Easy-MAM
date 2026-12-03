import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_asset_ocr.dart';
import 'package:easy_mam/features/cloud/cloud_asset_vision.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

OcrSegment _seg(int id, String text, double start, double end, {double conf = 0.96, VisionBox? box, int seen = 3}) =>
    OcrSegment(
      id: id,
      index: id,
      text: text,
      start: start,
      end: end,
      at: start + 0.5,
      confidence: conf,
      box: box,
      observations: seen,
      model: 'PP-OCRv6_small_rec',
    );

void main() {
  group('OCR API (lib/api/ocr.ts)', () {
    test('reads segments in seconds, with boxes', () {
      final s = OcrSegment.fromJson({
        'id_file_ocr': 1,
        'segment_index': 0,
        'text': 'T0',
        'start_ms': 12000,
        'end_ms': 14500,
        'representative_ms': 13000,
        'confidence': 0.96,
        'bbox': [0.1, 0.72, 0.55, 0.84],
        'polygon': [0.1, 0.72, 0.55, 0.72, 0.55, 0.84, 0.1, 0.84],
        'observations': 3,
        'model_name': 'PP-OCRv6_small_rec',
      }, 0);
      expect((s.id, s.start, s.end, s.at, s.confidence, s.observations), (1, 12.0, 14.5, 13.0, 0.96, 3));
      expect(s.box!.x, closeTo(0.1, 1e-9));
      expect(s.box!.w, closeTo(0.45, 1e-9));
      expect(s.box!.h, closeTo(0.12, 1e-9));
      expect(s.polygon, hasLength(4));
    });

    test('ignores boxes that are not boxes', () {
      expect(readBbox([0.5, 0.5, 0.4, 0.6]), isNull);
      expect(readBbox(null), isNull);
      expect(readPolygon([1, 2, 3]), isNull);
    });

    test('reads job states in the documented order', () {
      const done = '2026-11-15T10:00:00Z';
      expect(ocrJobState(complateTime: done, result: 'L*SuccessedL*').$1, OcrJobState.done);
      expect(ocrJobState(complateTime: done, result: 'L*CanceledL*').$1, OcrJobState.canceled);
      expect(ocrJobState(complateTime: done, result: 'L*FailedL* The media could not be decoded.'), (
        OcrJobState.failed,
        'The media could not be decoded.',
      ));
      expect(ocrJobState(complateTime: null, active: false).$1, OcrJobState.disabled);
      expect(ocrJobState(complateTime: '0001-01-01T00:00:00', active: true, startTime: done).$1, OcrJobState.running);
      expect(ocrJobState(complateTime: null, active: true, startTime: null).$1, OcrJobState.pending);
    });

    test('offers starting only with a valid license that includes OCR', () {
      final now = DateTime.parse('2026-11-15T00:00:00Z');
      Map<String, Object?> lic(Object? value, [Map<String, Object?> extra = const {}]) => {
        'status': 'Valid',
        'expiresAt': '2027-01-01T00:00:00Z',
        'fixedFeatures': [
          {'unique_name': 'ocr_generation', 'value': value},
        ],
        ...extra,
      };
      expect(ocrLicensed(lic(true), now: now), isTrue);
      expect(ocrLicensed(lic(2), now: now), isTrue);
      expect(ocrLicensed(lic('true'), now: now), isTrue);
      expect(ocrLicensed(lic('1'), now: now), isTrue);
      expect(ocrLicensed(lic(false), now: now), isFalse);
      expect(ocrLicensed(lic(0), now: now), isFalse);
      expect(ocrLicensed(lic(true, {'status': 'Expired'}), now: now), isFalse);
      expect(ocrLicensed(lic(true, {'expiresAt': '2026-01-01T00:00:00Z'}), now: now), isFalse);
      expect(ocrLicensed({'status': 'Valid', 'expiresAt': null, 'fixedFeatures': []}, now: now), isFalse);
      // Without a license answer the server decides.
      expect(ocrLicensed(null, now: now), isTrue);
    });
  });

  group('geometry (lib/vision/geometry.ts)', () {
    test('fittedRect leaves the bars out', () {
      final wide = fittedRect(const Size(1000, 500), const Size(1920, 1080));
      expect([wide.left, wide.top, wide.width, wide.height], [closeTo(55.556, 1e-3), 0, closeTo(888.889, 1e-3), 500]);
      expect(fittedRect(const Size(800, 800), const Size(1600, 900)), const Rect.fromLTWH(0, 175, 800, 450));
      expect(fittedRect(const Size(400, 300), Size.zero), const Rect.fromLTWH(0, 0, 400, 300));
    });

    test('linesAt keeps a short line half a second; photos (time 0) show every line', () {
      final lines = [_seg(1, 'A', 10, 12), _seg(2, 'B', 20, 20), _seg(3, 'C', 30, 40)];
      expect(linesAt(lines, 11).map((l) => l.id), [1]);
      expect(linesAt(lines, 20.4).map((l) => l.id), [2]);
      expect(linesAt(lines, 20.6), isEmpty);
      final photo = [_seg(1, 'A', 0, 0), _seg(2, 'B', 0, 0)];
      expect(linesAt(photo, 0), hasLength(2));
    });

    test('mergeRanges joins ranges that touch or overlap', () {
      expect(mergeRanges([(start: 10, end: 12), (start: 0, end: 2), (start: 2.4, end: 3), (start: 12.6, end: 14)]), [
        (start: 0.0, end: 3.0),
        (start: 10.0, end: 12.0),
        (start: 12.6, end: 14.0),
      ]);
      expect(mergeRanges([(start: 0, end: 10), (start: 2, end: 3)]), [(start: 0.0, end: 10.0)]);
      expect(screenTime([(start: 0, end: 2), (start: 1, end: 3)]), 3);
    });

    test('stepTo goes to the next or previous start, wrapping round', () {
      const starts = [5.0, 1.0, 9.0];
      expect(stepTo(starts, 1, 1), 5);
      expect(stepTo(starts, 9, 1), 1);
      expect(stepTo(starts, 5, -1), 1);
      expect(stepTo(starts, 1, -1), 9);
      expect(stepTo(const [], 1, 1), isNull);
    });

    test('formatSpan reads like screen time', () {
      expect(formatSpan(42.4), '42 s');
      expect(formatSpan(72), '1 min 12 s');
      expect(formatSpan(120), '2 min');
      expect(formatSpan(3720), '1 h 2 min');
    });
  });

  group('AssetOcrPanel', () {
    const asset = CloudAsset(id: 345, name: 'News', kind: CloudMediaKind.video, raw: {'id_file': 789});
    final lines = [_seg(41, 'ANKARA HABER', 12, 14.5), _seg(42, 'Breaking', 20, 22, conf: 0.85, seen: 1)];
    late List<double> seeks;
    late List<(double, double)> inOuts;
    late ValueNotifier<double> time;

    Future<void> pump(
      WidgetTester tester, {
      List<OcrSegment>? segments,
      List<OcrJob> jobs = const [],
      Map<String, Object?>? license,
      bool canEdit = true,
      ({int id, int n})? focus,
      bool settle = true,
    }) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ocrSegmentsProvider(789).overrideWith((ref) async => segments ?? lines),
            ocrJobsProvider(345).overrideWith((ref) async => jobs),
            ocrProjectLicenseProvider.overrideWith((ref) async => license),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: AssetOcrPanel(
                asset: asset,
                fps: 25,
                time: time,
                onSeek: seeks.add,
                canEdit: canEdit,
                focus: focus,
                onInOut: (a, b) => inOuts.add((a, b)),
              ),
            ),
          ),
        ),
      );
      // A running job's spinner never settles.
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    setUp(() {
      seeks = [];
      inOuts = [];
      time = ValueNotifier(0);
    });

    testWidgets('lists the text; a click plays from its frame and opens it with its actions', (tester) async {
      await pump(tester);
      expect(find.text('2 pieces of text'), findsOneWidget);
      expect(find.text('· PP-OCRv6_small_rec'), findsOneWidget);
      expect(find.text('ANKARA HABER'), findsOneWidget);
      expect(find.text('96%'), findsOneWidget);
      expect(find.text('00:00:12:00'), findsOneWidget);

      await tester.tap(find.text('Breaking'));
      await tester.pump(const Duration(milliseconds: 400)); // past the double-click wait
      await tester.pumpAndSettle();
      expect(seeks, [20.5]);
      expect(find.byKey(const ValueKey('ocr-focus')), findsOneWidget);
      expect(find.text('00:00:20:00 – 00:00:22:00'), findsOneWidget);

      await tester.tap(find.text('Use as in / out'));
      expect(inOuts, [(20.0, 22.0)]);

      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ocr-focus')), findsNothing);
    });

    testWidgets('a line picked on the timeline opens; copying all copies timecodes and text', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pump(tester, focus: (id: 41, n: 1));
      expect(find.byKey(const ValueKey('ocr-focus')), findsOneWidget);
      expect(find.text('00:00:12:00 – 00:00:14:13'), findsOneWidget);

      await tester.tap(find.text('Copy all'));
      await tester.pumpAndSettle();
      expect(copied, '00:00:12:00\tANKARA HABER\n00:00:20:00\tBreaking');
      expect(find.text('Copied'), findsOneWidget);
    });

    testWidgets('not analysed yet: Read the text, only with a license that has OCR', (tester) async {
      await pump(tester, segments: const []);
      expect(find.byKey(const ValueKey('ocr-not-analysed')), findsOneWidget);
      expect(find.text('Read the text'), findsOneWidget);

      await pump(
        tester,
        segments: const [],
        license: {
          'status': 'Valid',
          'fixedFeatures': [
            {'unique_name': 'ocr_generation', 'value': false},
          ],
        },
      );
      expect(find.text('This file has not been analysed yet'), findsOneWidget);
      expect(find.text('Read the text'), findsNothing);
    });

    testWidgets('shows the job: its progress, nothing found, or why it failed with Retry', (tester) async {
      await pump(
        tester,
        segments: const [],
        jobs: const [OcrJob(id: 987, state: OcrJobState.running, progress: 40)],
        settle: false,
      );
      expect(find.text('Reading the text… 40%'), findsOneWidget);
      expect(find.byKey(const ValueKey('ocr-not-analysed')), findsNothing);

      await pump(
        tester,
        segments: const [],
        jobs: const [OcrJob(id: 987, state: OcrJobState.done, progress: 100)],
      );
      expect(find.text('No text found'), findsOneWidget);

      await pump(
        tester,
        segments: const [],
        jobs: const [OcrJob(id: 987, state: OcrJobState.failed, progress: 0, error: 'The media could not be decoded.')],
      );
      expect(find.text('Reading the text failed.'), findsOneWidget);
      expect(find.text('The media could not be decoded.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await pump(
        tester,
        segments: const [],
        canEdit: false,
        jobs: const [OcrJob(id: 987, state: OcrJobState.canceled, progress: 0)],
      );
      expect(find.text('Reading the text was canceled.'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('OcrBoxesOverlay', () {
    testWidgets('boxes the text on screen at the time, on the picture only', (tester) async {
      final lines = [
        _seg(1, 'A', 10, 12, box: const VisionBox(0.1, 0.5, 0.5, 0.25)),
        _seg(2, 'B', 30, 31, box: const VisionBox(0, 0, 1, 1)),
        _seg(3, 'C', 10, 12),
      ];
      await tester.pumpWidget(
        ProviderScope(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 400,
                height: 300,
                child: OcrBoxesOverlay(lines: lines, time: 11, picture: const Rect.fromLTWH(0, 37.5, 400, 225)),
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('ocr-box-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('ocr-box-2')), findsNothing);
      final origin = tester.getTopLeft(find.byType(OcrBoxesOverlay));
      expect(
        tester.getRect(find.byKey(const ValueKey('ocr-box-1'))).shift(-origin),
        const Rect.fromLTWH(40, 150, 200, 56.25),
      );
    });
  });
}
