import 'package:easy_mam/features/cloud/widgets/mark_timeline.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:easy_mam/features/workspace/widgets/player_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

void main() {
  testWidgets('I, O and T make a trim on a library video; M a marker; both are kept in the library', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')]);
    await pumpApp(tester, h, location: '/video/v1');
    await settle(tester, steps: 5);
    expect(find.byType(PlayerBar), findsOneWidget);
    expect(find.byType(MarkTimeline), findsOneWidget);
    expect(find.text('00:00:00:00'), findsOneWidget); // the SMPTE timecode

    // In at the start, Out five seconds on, then T: the editor opens for its name.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(tester, steps: 5);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await settle(tester, steps: 10);
    expect(find.text('New trim'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first, 'Intro');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester, steps: 10);

    // M: a marker at the playhead.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await settle(tester, steps: 10);
    expect(find.text('New marker'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first, 'Goal');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester, steps: 10);

    final marks = containerOf(tester).read(libraryProvider).store.marks('v1');
    expect(marks.map((m) => (m.name, m.marker)), [('Intro', false), ('Goal', true)]);
    expect(marks.first.start, 0);
    expect(marks.first.end, 5);
    expect(marks.last.start, 5);

    // They are listed under Markers.
    await tester.tap(find.text('More'));
    await settle(tester, steps: 10);
    await tester.tap(find.text('Markers').last);
    await settle(tester, steps: 10);
    expect(find.text('Intro'), findsOneWidget);
    expect(find.text('Goal'), findsOneWidget);
  });
}
