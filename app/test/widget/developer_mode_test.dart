import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:easy_mam/shared/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp;

void main() {
  testWidgets('technical parts stay hidden until "ems developer" is searched in Settings', (tester) async {
    final h = TestHarness();
    await pumpApp(tester, h, location: '/settings');

    // Hidden: the Models page, advanced sections and engine versions.
    expect(find.text('Models'), findsNothing);
    expect(find.text('Performance'), findsNothing);
    expect(find.text('ONNX Runtime'), findsNothing);
    expect(find.text('Advanced'), findsNothing); // no Advanced tab
    await tester.tap(find.text('Storage').first);
    await tester.pump();
    expect(find.text('Space used by the app'), findsOneWidget);

    // The search (the app's own, with the on-device library) filters what is left.
    await tester.enterText(find.byType(TextField).last, 'cache');
    await tester.pump();
    expect(find.text('Clear analysis cache'), findsOneWidget);
    expect(find.text('Space used by the app'), findsNothing);

    await tester.enterText(find.byType(TextField).last, 'EMS Developer ');
    await tester.pump();
    expect(containerOf(tester).read(settingsProvider).developerMode, isTrue);
    expect(h.settingsRepo.settings.developerMode, isTrue); // saved
    expect(find.text('Models'), findsOneWidget); // navigation
    await tester.tap(find.text('Advanced'));
    await tester.pump();
    expect(find.text('Performance'), findsOneWidget);
    expect(find.text('Developer options'), findsOneWidget);

    // Off again from its own section.
    await tester.scrollUntilVisible(find.text('Developer options'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: find.text('Developer options'), matching: find.byType(Row)).first,
        matching: find.byType(MamSwitch),
      ),
    );
    await tester.pump();
    expect(containerOf(tester).read(settingsProvider).developerMode, isFalse);
    expect(find.text('Models'), findsNothing);
  });

  testWidgets('the Models page is not reachable without developer mode', (tester) async {
    await pumpApp(tester, TestHarness(), location: '/local/models');
    expect(find.text('Add from folder'), findsNothing);
    expect(find.text('Library'), findsWidgets);
  });
}
