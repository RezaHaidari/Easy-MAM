import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/login_page.dart';
import 'package:easy_mam/features/ask/ask_page.dart';
import 'package:easy_mam/shared/layout/app_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp;

void main() {
  test('everyone starts fully in the cloud, whatever an earlier version kept', () {
    // (An earlier version kept on-device work on for libraries in use.)
    final earlier = AppSettings.fromJson(const {'local_ai': true, 'local_processing': true});
    expect(earlier.localLibrary, isFalse);
    expect(earlier.toJson().containsKey('local_ai'), isFalse);
    final chosen = AppSettings.fromJson(const AppSettings(localAi: true).toJson());
    expect(chosen.localAiOn, isTrue);
  });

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

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 100}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  testWidgets(
    'signed out, only the login page shows; signed in, the app; signed out again, the login page',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      addTearDown(() => tester.runAsync(cloud.close));
      final h = TestHarness(
        settings: AppSettings(cloudServer: cloud.url, localAi: true, localProcessing: true),
        videos: [sampleVideo()],
        signInRequired: true,
      );
      h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
      await pumpApp(tester, h, location: '/settings');
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      // Even with on-device work on, a deep link or the library: the login page first.
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(AppFrame), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => find.byType(AppFrame).evaluate().isNotEmpty);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(AskPage), findsOneWidget); // the web's home: Find

      await tester.runAsync(() => c.read(cloudAccountProvider.notifier).signOut());
      await wait(tester, () => find.byType(LoginPage).evaluate().isNotEmpty);
      expect(find.byType(AppFrame), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1))); // requests in flight end
      await tester.pump(const Duration(seconds: 20));
    },
  );
}
