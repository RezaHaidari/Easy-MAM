import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/data/cloud/cloud_api.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_asset_transcript.dart';
import 'package:easy_mam/features/cloud/cloud_asset_tabs.dart';
import 'package:easy_mam/features/cloud/cloud_asset_vision.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:easy_mam/platform/local_ai.dart' show UnavailableLocalAi;
import 'package:easy_mam/platform/local_ai_engine.dart' show localAiProvider;
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

TranscriptSegment seg(int id, String text, double start, double end) =>
    TranscriptSegment(id: id, text: text, start: start, end: end, model: 'base');

final segments = [
  seg(41, 'Good evening, and welcome to the programme.', 1, 3.5),
  seg(42, 'We begin tonight at City Hall.', 5, 7),
  seg(43, 'Thank you.', 9, 9.6),
];

/// A cloud client that records calls and answers from a script.
class _Server extends CloudClient {
  _Server() : super('https://example.invalid');

  final calls = <(String, String, Object?)>[];

  @override
  Future<Object?> send(
    String method,
    String endpoint, {
    Map<String, Object?> query = const {},
    Object? body,
    bool auth = true,
    void Function(int sent)? onProgress,
    Duration timeout = const Duration(seconds: 30),
    bool retried = false,
    int? attempts,
    Map<String, String> headers = const {},
    bool signInStep = false,
  }) async {
    calls.add((method, endpoint, body));
    if (method == 'PUT') {
      final text = (body! as Map)['text'];
      return {'id_file_transcript': 42, 'text': text, 'start_time': '00:00:05', 'end_time': '00:00:07'};
    }
    return null;
  }
}

void main() {
  // The web's tests/unit/speech.test.ts ("transcript helpers"), against the Dart port.
  group('transcript helpers', () {
    test('reads .NET TimeSpan durations', () {
      expect(parseTimeSpan('00:00:10'), 10);
      expect(parseTimeSpan('00:01:02.5000000'), 62.5);
      expect(parseTimeSpan('1.02:00:00'), 93600);
      expect(parseTimeSpan({'ticks': 25000000}), 2.5);
      expect(parseTimeSpan({'totalSeconds': 4}), 4);
      expect(parseTimeSpan('not a time'), isNull);
      expect(parseTimeSpan(null), isNull);
    });

    test('finds phrases across case and accents', () {
      expect(findHits(segments, 'welcome'), [0]);
      expect(findHits(segments, 'city hall'), [1]);
      expect(findHits([seg(1, 'Le café est fermé', 0, 1)], 'cafe'), [0]);
      expect(findHits(segments, '   '), isEmpty);
    });

    test('lights the segment being said, through a short pause', () {
      final s = spans(segments);
      expect(segmentAt(s, 0.5), -1);
      expect(segmentAt(s, 2), 0);
      expect(segmentAt(s, 3.8), 0);
      expect(segmentAt(s, 4.5), -1);
      expect(segmentAt(s, 9.2), 2);
    });

    test('exports captions and text', () {
      expect(
        toSrt(segments),
        contains('1\n00:00:01,000 --> 00:00:03,500\nGood evening, and welcome\nto the programme.\n'),
      );
      expect(toVtt(segments).startsWith('WEBVTT\n\n00:00:01.000 --> 00:00:03.500'), isTrue);
      expect(
        toText(segments, 25, timecodes: false),
        'Good evening, and welcome to the programme. We begin tonight at City Hall. Thank you.',
      );
      expect(toText(segments, 25).split('\n'), hasLength(3));
    });

    test('splits a long segment into readable cues that share its time', () {
      final long = seg(1, [for (var i = 0; i < 40; i++) 'word$i'].join(' '), 0, 20);
      final cues = toCues([long]);
      expect(cues.length, greaterThan(1));
      expect(cues.first.start, 0);
      expect(cues.last.end, closeTo(20, 1e-9));
      for (final c in cues) {
        expect(c.text.split('\n').length, lessThanOrEqualTo(2));
      }
    });

    test('reads why a job failed', () {
      expect(transcriptJobDetail('Failed: no audio'), 'no audio');
      expect(transcriptJobDetail('Success'), '');
      expect(transcriptJobDetail('something else'), '');
    });
  });

  group('AssetTranscriptPanel', () {
    late ValueNotifier<double> time;
    late _Server server;
    final seeks = <double>[];

    Future<void> pump(
      WidgetTester tester, {
      bool canEdit = false,
      bool toolsVisible = true,
      ({int id, int n})? focus,
      Future<List<TranscriptSegment>> Function()? load,
    }) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            transcriptProvider(1).overrideWith((ref) => (load ?? () async => segments)()),
            transcriptJobsProvider(1).overrideWith((ref) async => <AssetJob>[]),
            localAiProvider.overrideWithValue(const UnavailableLocalAi()),
            cloudApiProvider.overrideWithValue(CloudApi(server)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 420,
                height: 600,
                child: AssetTabTools(
                  visible: toolsVisible,
                  child: AssetTranscriptPanel(
                    asset: const CloudAsset(id: 1, name: 'news.mp4', kind: CloudMediaKind.video, raw: {'id_file': 7}),
                    fps: 25,
                    time: time,
                    canEdit: canEdit,
                    focus: focus,
                    onSeek: seeks.add,
                    onPlay: seeks.add,
                    onInOut: (a, b) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      time = ValueNotifier(0);
      server = _Server();
      seeks.clear();
    });

    testWidgets('collapsed tab tools leave the transcript rows immediately usable', (tester) async {
      await pump(tester, toolsVisible: false);
      expect(find.text('3 segments'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('00:00:05:00'));
      expect(seeks, contains(5.0));
    });

    testWidgets('lists the segments, lights the one being said and plays from a click', (tester) async {
      await pump(tester);
      expect(find.text('3 segments'), findsOneWidget);
      expect(find.text('00:00:05:00'), findsOneWidget);
      expect(find.textContaining('We begin tonight', findRichText: true), findsOneWidget);

      Color? tcColor() => tester.widget<Text>(find.text('00:00:05:00')).style?.color;
      expect(tcColor(), isNot(MamColors.dark.accent));
      time.value = 5.5;
      await tester.pump();
      expect(tcColor(), MamColors.dark.accent);

      await tester.tap(find.textContaining('Thank you', findRichText: true));
      await tester.pumpAndSettle();
      expect(seeks, [9]);
    });

    testWidgets('on desktop the text is selectable, a click still plays and a right-click opens the menu', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await pump(tester);
        expect(find.byType(SelectionArea), findsOneWidget);
        await tester.tap(find.textContaining('We begin tonight', findRichText: true));
        await tester.pumpAndSettle();
        expect(seeks, [5]);
        await tester.tap(find.textContaining('Thank you', findRichText: true), buttons: kSecondaryButton);
        await tester.pumpAndSettle();
        expect(find.text('Copy as a quote with timecodes'), findsOneWidget);
        expect(find.text('Set in and out to this segment'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('finds in the transcript and steps through the matches', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'city hall');
      await tester.pump();
      expect(find.text('1/1'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'nowhere');
      await tester.pump();
      expect(find.text('No match'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'o');
      await tester.pump();
      expect(find.text('1/3'), findsOneWidget);
      await tester.tap(find.byTooltip('Next match'));
      await tester.pump();
      expect(find.text('2/3'), findsOneWidget);
    });

    testWidgets('a segment picked on the timeline opens for correction, and Enter saves it', (tester) async {
      await pump(tester, canEdit: true, focus: (id: 42, n: 1));
      expect(find.text('Enter to save · Esc to cancel'), findsOneWidget);
      final editor = find.descendant(of: find.byType(AssetTranscriptPanel), matching: find.byType(TextField)).last;
      await tester.enterText(editor, 'We begin tonight at the City Hall.');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Enter to save · Esc to cancel'), findsNothing);
      final puts = server.calls.where((c) => c.$1 == 'PUT').toList();
      expect(puts, hasLength(1));
      expect(puts.single.$2, 'Asset/transcript/42');
      expect(puts.single.$3, {'text': 'We begin tonight at the City Hall.'});
      expect(find.text('Transcript corrected'), findsOneWidget);
    });

    testWidgets('says when the license has no speech to text', (tester) async {
      await pump(tester, load: () async => throw const CloudException('Forbidden', status: 403));
      expect(find.text('Speech to text is not available in this project'), findsOneWidget);
    });

    testWidgets('says when the asset has no media file', (tester) async {
      await pump(tester, load: () async => throw const CloudException('Not found', status: 404));
      expect(find.text('Nothing to transcribe'), findsOneWidget);
      expect(find.text('This asset has no media file.'), findsOneWidget);
    });

    testWidgets('says what a transcript is for when there is none yet', (tester) async {
      await pump(tester, load: () async => const <TranscriptSegment>[]);
      expect(find.text('No transcript yet'), findsOneWidget);
    });
  });
}
