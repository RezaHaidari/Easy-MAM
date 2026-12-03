import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/timeline/timeline_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

/// People, Timeline, the contact sheet and the duplicates review against the fake cloud.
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

  Future<void> waitText(WidgetTester tester, String text) => wait(tester, () => find.text(text).evaluate().isNotEmpty);

  /// Signs in to the fake cloud and goes to [location].
  Future<void> open(WidgetTester tester, String location, {void Function(FakeCloud cloud)? setup}) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    setup?.call(cloud);
    addTearDown(() => tester.runAsync(cloud.close));
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h);
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);
    await settle(tester, steps: 10);
  }

  Future<void> close(WidgetTester tester) async {
    // Requests in flight end, the app goes, then its idle connections close.
    await wait(tester, () => false, tries: 40);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
    await tester.pump(const Duration(seconds: 20));
  }

  testWidgets(
    'Timeline: day headings, media types and the date scrubber',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      String stamp(DateTime d) => d.toIso8601String().substring(0, 19);
      final now = DateTime.now();
      final earlier = DateTime(now.year, now.month - 1, 3, 12);
      await open(
        tester,
        '/timeline',
        setup: (c) {
          // Ten files added today, the rest early last month.
          for (final (i, a) in c.assets.indexed) {
            a['createDate'] = stamp(i < 10 ? now : earlier);
          }
        },
      );
      await waitText(tester, 'Newest first');
      expect(find.byType(TimelinePage), findsOneWidget);
      expect(find.text('By date added'), findsOneWidget);
      for (final tab in ['All', 'Video', 'Images', 'Audio', 'Documents']) {
        expect(find.text(tab), findsWidgets);
      }
      await waitText(tester, 'clip1.mp4');
      // A heading for today with its count.
      expect(find.text('Today'), findsWidgets);
      expect(find.text('10 items'), findsWidgets);
      expect(find.text('Days'), findsOneWidget);
      // The year of the whole library in the scrubber.
      await waitText(tester, '${DateTime.now().year}');
      await tester.tap(find.text('Images').first);
      await settle(tester, steps: 10);
      expect(GoRouter.of(tester.element(find.byType(TimelinePage))).state.uri.toString(), '/timeline?type=image');
      await wait(tester, () => cloud.searches.any((s) => s['type'] == 'Image'));
      await close(tester);
    },
  );
}
