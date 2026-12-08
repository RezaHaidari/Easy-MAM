import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_asset_page.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/sequence/sequence_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp;

// The web's tests/e2e/sequence.spec.ts, against the fake cloud's "shot_010 comp" folder:
// shot_010_comp.1001 … 1012 with 1005 missing.
void main() {
  late FakeCloud cloud;
  HttpOverrides? overrides;
  setUp(() {
    CloudClient.ioZone = Zone.root;
    overrides = HttpOverrides.current;
    HttpOverrides.global = null;
  });
  tearDown(() {
    CloudClient.ioZone = null;
    HttpOverrides.global = overrides;
  });

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 150}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  GoRouter router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Navigator).first));

  /// The address [page] was opened at (pushed pages included).
  String location(WidgetTester tester, Type page) => GoRouterState.of(tester.element(find.byType(page))).uri.toString();

  /// Signs in to the fake cloud (with its frames folder) and opens Projects.
  Future<void> openProjects(WidgetTester tester) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    cloud.addFrameFolder();
    addTearDown(() => tester.runAsync(cloud.close));
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h, location: '/library');
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    await wait(tester, () => find.text('Projects').evaluate().isNotEmpty);
    await tester.tap(find.text('Projects').last);
    await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);
  }

  Future<void> close(WidgetTester tester) async {
    // Requests in flight end, the app goes, then its idle connections close.
    await wait(tester, () => false, tries: 40);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
    await tester.pump(const Duration(seconds: 20));
  }

  /// The frame number on screen.
  int frame(WidgetTester tester) => tester.widget<SequenceFrameView>(find.byType(SequenceFrameView)).number;

  Future<void> key(WidgetTester tester, LogicalKeyboardKey k, {bool shift = false}) async {
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(k);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
  }

  testWidgets(
    'a folder of numbered frames plays as one clip, a missing frame is held',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await openProjects(tester);
      await tester.tap(find.text('shot_010 comp').last, buttons: kSecondaryButton);
      await frames(tester);
      await tester.tap(find.text('Play as sequence'));
      await frames(tester);
      expect(location(tester, SequencePage), '/sequence?bin=12');
      // Every frame read: no loading bar, the counts without "Loading".
      await wait(tester, () => find.text('11 frames · 1 missing').evaluate().isNotEmpty);
      expect(find.byKey(const ValueKey('sequence-pattern')), findsOneWidget);
      expect(find.text('shot_010_comp.####.png'), findsOneWidget);
      expect(find.text('shot_010 comp'), findsOneWidget); // the folder's name
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(frame(tester), 1001);

      // Frame by frame, ten at a time, and to the ends.
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(frame(tester), 1002);
      await key(tester, LogicalKeyboardKey.arrowRight, shift: true);
      expect(frame(tester), 1012);
      await key(tester, LogicalKeyboardKey.home);
      expect(frame(tester), 1001);
      await key(tester, LogicalKeyboardKey.end);
      expect(frame(tester), 1012);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      expect(frame(tester), 1011);

      // Frame 1005 has no file: the bar keeps its slot, says so, and holds 1004.
      await key(tester, LogicalKeyboardKey.home);
      expect(find.textContaining('is missing'), findsNothing);
      for (var i = 0; i < 4; i++) {
        await key(tester, LogicalKeyboardKey.arrowRight);
      }
      expect(frame(tester), 1005);
      expect(find.text('Frame 1005 is missing'), findsOneWidget);
      final open = find.byTooltip('Open this frame');
      expect(find.descendant(of: open, matching: find.text('shot_010_comp.1004')), findsOneWidget);

      // Play runs the frames at the chosen rate (25 fps); K again stops it.
      await key(tester, LogicalKeyboardKey.home);
      expect(find.byTooltip('Play (K)'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.keyK);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(frame(tester), greaterThan(1004));
      await key(tester, LogicalKeyboardKey.keyK);
      final stopped = frame(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(frame(tester), stopped);

      // "Open this frame" opens that frame's asset.
      await key(tester, LogicalKeyboardKey.home);
      for (var i = 0; i < 4; i++) {
        await key(tester, LogicalKeyboardKey.arrowRight);
      }
      await tester.tap(find.descendant(of: open, matching: find.text('shot_010_comp.1004')));
      await frames(tester);
      expect(location(tester, CloudAssetPage), '/asset?id=6004');
      await close(tester);
    },
  );

  testWidgets(
    'from a selection of frames; nothing to play in a folder of videos',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await openProjects(tester);
      router(tester).go('/library?bin=12');
      await wait(tester, () => find.text('shot_010_comp.1001').evaluate().isNotEmpty);
      await tester.tap(find.text('shot_010_comp.1001').first);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(find.text('11 selected'), findsOneWidget);
      await tester.tap(find.byTooltip('More').last);
      await frames(tester);
      await tester.tap(find.text('Play as sequence'));
      await frames(tester);
      expect(location(tester, SequencePage), startsWith('/sequence?ids='));
      await wait(tester, () => find.byType(SequenceFrameView).evaluate().isNotEmpty);
      expect(find.text('shot_010_comp.####.png'), findsOneWidget);
      expect(find.text('Selection'), findsOneWidget);

      router(tester).go('/sequence?bin=11');
      await wait(tester, () => find.text('No image sequence here').evaluate().isNotEmpty);
      expect(find.text('No image sequence here'), findsOneWidget);
      await close(tester);
    },
  );
}
