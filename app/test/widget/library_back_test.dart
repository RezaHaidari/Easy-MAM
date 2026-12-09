import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_page.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp;

// The device's Back (Android) in the Library: out of folders one at a time, then out of the app.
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

  String where(WidgetTester tester) =>
      GoRouterState.of(tester.element(find.byType(CloudPage))).uri.toString();

  testWidgets(
    'Back climbs out of folders one at a time, then leaves the app at the top level',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      cloud.addFrameFolder(); // "shot_010 comp" (12) inside Projects (10)
      addTearDown(() => tester.runAsync(cloud.close));
      final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
      h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
      await pumpApp(tester, h, location: '/library');
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).signedIn);

      // Into Projects, then into its subfolder.
      GoRouter.of(tester.element(find.byType(CloudPage))).go('/library?bin=10');
      await wait(tester, () => find.text('shot_010 comp').evaluate().isNotEmpty);
      await tester.tap(find.text('shot_010 comp').last);
      await wait(tester, () => where(tester) == '/library?bin=12');

      // Back: up to Projects, then to the top level; the app is still open.
      expect(await tester.binding.handlePopRoute(), isTrue);
      await wait(tester, () => where(tester) == '/library?bin=10');
      expect(where(tester), '/library?bin=10');
      expect(await tester.binding.handlePopRoute(), isTrue);
      await wait(tester, () => where(tester) == '/library');
      expect(where(tester), '/library');

      // At the top level Back is the system's again (it leaves the app).
      expect(find.byType(CloudPage), findsOneWidget);
      final scope = find.descendant(of: find.byType(CloudPage), matching: find.byWidgetPredicate((w) => w is PopScope));
      expect((tester.widget(scope.first) as PopScope).canPop, isTrue);
      // Requests and timers still running finish before the fake server closes.
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(seconds: 2));
      }
    },
  );
}
