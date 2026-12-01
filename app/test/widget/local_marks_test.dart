import 'package:easy_mam/features/library/library_controller.dart';
import 'package:easy_mam/shared/player/asset_timeline.dart';
import 'package:easy_mam/shared/player/logging.dart';
import 'package:easy_mam/shared/player/mam_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

void main() {
  testWidgets('I, O and T make a trim on a library video; M a marker; both are kept in the library', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')]);
    await pumpApp(tester, h, location: '/local/video/v1');
    await settle(tester, steps: 5);
    expect(find.byType(MamPlayer), findsOneWidget);
    expect(find.byType(AssetTimeline), findsOneWidget);
    expect(find.textContaining('00:00:00:00', findRichText: true), findsWidgets); // the SMPTE timecode

    // In at the start, five frames on, Out: the logging bar opens over the picture for its name.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester, steps: 2);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await settle(tester, steps: 5);
    expect(find.byType(QuickMarkBar), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(QuickMarkBar), matching: find.byType(TextField)), 'Intro');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester, steps: 10);
    expect(find.byType(QuickMarkBar), findsNothing);

    // M: a marker at the playhead, named in the same bar.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await settle(tester, steps: 5);
    await tester.enterText(find.descendant(of: find.byType(QuickMarkBar), matching: find.byType(TextField)), 'Goal');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester, steps: 10);

    final marks = containerOf(tester).read(libraryProvider).store.marks('v1');
    expect(marks.map((m) => (m.name, m.marker)), [('Intro', false), ('Goal', true)]);
    expect(marks.first.start, 0);
    expect(marks.first.end, closeTo(0.2, 0.001));
    expect(marks.last.start, closeTo(0.2, 0.001));

    // They are listed under Markers.
    await tester.tap(find.text('More'));
    await settle(tester, steps: 10);
    await tester.tap(find.text('Markers').last);
    await settle(tester, steps: 10);
    expect(find.text('Goal'), findsWidgets);
  });
}
