import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/activity/notifications.dart';
import 'package:easy_mam/shared/layout/bottom_tabs.dart';
import 'package:easy_mam/shared/layout/nav_rail.dart';
import 'package:easy_mam/shared/ui/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

void main() {
  const cloudOnly = AppSettings(localAi: false, localProcessing: false);

  testWidgets(
    'the rail lists the web’s places in its order; ⌘K and F1 open the palette and the shortcuts',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await pumpApp(tester, TestHarness(settings: cloudOnly), location: '/library');
      await settle(tester, steps: 10);
      final rail = find.byType(NavRail);
      expect(rail, findsOneWidget);
      expect(tester.getSize(rail).width, 64);
      final labels = ['Find', 'Library', 'Browse', 'Timeline', 'Saved', 'Uploads', 'Activity', 'Recycle bin', 'Settings'];
      final ys = [for (final l in labels) tester.getTopLeft(find.descendant(of: rail, matching: find.text(l))).dy];
      expect(ys, [...ys]..sort());
      expect(find.descendant(of: rail, matching: find.text('People')), findsNothing); // no face recognition
      expect(find.byType(BottomTabs), findsNothing);
      expect(find.text('On this device'), findsNothing); // no on-device extras

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await settle(tester, steps: 10);
      expect(find.text('Command palette'), findsWidgets);
      expect(find.text('Go to'), findsOneWidget);
      expect(find.text('⌥⌘2'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'recycle');
      await tester.pump();
      expect(find.text('Focus search'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester, steps: 10);
      expect(find.text('Command palette'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.f1);
      await settle(tester, steps: 10);
      expect(find.text('Keyboard shortcuts'), findsWidgets);
      expect(find.text('Anywhere'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester, steps: 10);
    },
  );

  testWidgets(
    'the notification centre filters by kind, marks read when it closes, and clears',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await pumpApp(tester, TestHarness(settings: cloudOnly), location: '/library');
      await settle(tester, steps: 5);
      final notices = containerOf(tester).read(notificationsProvider.notifier)
        ..push(kind: NoticeKind.job, level: NoticeLevel.error, title: (_) => 'Transcode failed')
        ..push(kind: NoticeKind.upload, level: NoticeLevel.success, title: (_) => 'Uploaded 2 files');
      await settle(tester, steps: 2);
      expect(find.text('2'), findsOneWidget); // on the bell
      await tester.tap(find.byIcon(LucideIcons.bell));
      await settle(tester, steps: 10);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Transcode failed'), findsOneWidget);
      await tester.tap(find.text('Uploads · 1'));
      await settle(tester, steps: 5);
      expect(find.text('Transcode failed'), findsNothing);
      expect(find.text('Uploaded 2 files'), findsOneWidget);
      await tester.tap(find.text('Clear these'));
      await settle(tester, steps: 5);
      expect(find.text('No notifications'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester, steps: 10);
      expect(notices.state.items.map((n) => n.read), [true]);
    },
  );
}
