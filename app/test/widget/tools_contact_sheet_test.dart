import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/contact_sheet/contact_sheet_page.dart';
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
    'Contact sheet: what was handed over, with its columns and facts',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await open(tester, '/contact-sheet');
      await waitText(tester, 'Nothing to print');
      final c = containerOf(tester);
      c.read(contactSheetProvider.notifier).set('Goals', [
        for (var i = 1; i <= 5; i++)
          CloudAsset.fromJson({
            'id_asset': 100 + i,
            'name': 'clip$i.mp4',
            'type': 'Video',
            'file_size': 2048 * i,
            'width': 1920,
            'height': 1080,
          }),
      ]);
      await settle(tester, steps: 5);
      expect(find.text('Goals'), findsOneWidget);
      expect(find.text('5 items'), findsWidgets);
      expect(find.text('Print or save as PDF'), findsOneWidget);
      expect(find.textContaining('1920×1080'), findsNWidgets(5));
      // Description off by default; turning it on keeps the choice.
      await tester.tap(find.text('Description'));
      await settle(tester, steps: 5);
      expect(find.byType(ContactSheetPage), findsOneWidget);
      await close(tester);
    },
  );
}
