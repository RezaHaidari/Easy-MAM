import 'package:easy_mam/features/activity/activity_page.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show pumpApp, settle;

void main() {
  testWidgets('Activity opens on an overview of the library, with its history a tap away', (tester) async {
    final h = TestHarness(
      videos: [
        VideoItem(
          id: 'v1',
          path: '/media/one.mp4',
          name: 'one.mp4',
          addedAt: DateTime.now(),
          durationSec: 3600,
          analyzedDepth: AnalysisDepth.standard,
          posterPath: '/p/one.jpg',
        ),
        VideoItem(id: 'v2', path: '/media/two.mp4', name: 'two.mp4', addedAt: DateTime.now(), durationSec: 1800),
        VideoItem(
          id: 'i1',
          path: '/media/three.jpg',
          name: 'three.jpg',
          kind: MediaKind.image,
          addedAt: DateTime.now(),
        ),
      ],
    );
    await pumpApp(tester, h, location: '/activity');
    await settle(tester);
    expect(tester.takeException(), isNull);

    expect(find.text('Overview'), findsOneWidget);
    // (Not the sidebar's Files.)
    expect(find.descendant(of: find.byType(ActivityPage), matching: find.text('Files')), findsOneWidget);
    expect(find.text('2 videos · 1 image'), findsOneWidget);
    expect(find.text('Described by AI'), findsOneWidget);
    expect(find.text('1 of 3 files'), findsOneWidget);
    expect(find.text('of 1 h 30 min of video'), findsOneWidget); // one hour of it described
    expect(find.text('AI analysis'), findsOneWidget);
    expect(find.text('Last 14 days'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget); // the cloud card, signed out

    await tester.tap(find.text('History'));
    await settle(tester);
    expect(find.text('AI analysis'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
