import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_favorites.dart';
import 'package:easy_mam/features/cloud/saved_page.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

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

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 100}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  testWidgets(
    'files starred in the cloud are under Favorites; the welcome page is short',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      addTearDown(() => tester.runAsync(cloud.close));
      final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
      h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
      await pumpApp(tester, h);
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      // Signed out: the logo, one line, Sign in and Create account; nothing more.
      expect(find.text('Your media library, everywhere.'), findsOneWidget);
      expect(find.textContaining('secure page'), findsNothing);
      expect(
        find.textContaining('mamapi').evaluate().isEmpty && find.textContaining('127.0.0.1').evaluate().isEmpty,
        isTrue,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).signedIn);

      await wait(tester, () => find.text('Projects').evaluate().isNotEmpty);
      await tester.tap(find.text('Projects').last);
      await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);
      await tester.tap(find.text('clip1.mp4'), buttons: kSecondaryButton);
      await settle(tester, steps: 15);
      await tester.tap(find.text('Add to favorites'));
      // (Servers without UserFavorite keep bookmarks on this device.)
      await wait(tester, () => c.read(cloudFavoritesProvider).isNotEmpty);
      expect(c.read(cloudFavoritesProvider).map((a) => a.name), ['clip1.mp4']);
      expect(c.read(bookmarksProvider).mode, BookmarkMode.local);

      GoRouter.of(tester.element(find.text('Saved').first)).go('/saved?tab=favorites');
      await settle(tester, steps: 10);
      expect(find.byType(SavedPage), findsOneWidget);
      expect(find.text('clip1.mp4'), findsOneWidget);
      await tester.tap(find.text('clip1.mp4'), buttons: kSecondaryButton);
      await settle(tester, steps: 15);
      await tester.tap(find.text('Remove bookmark'));
      await wait(tester, () => find.text('No bookmarks yet').evaluate().isNotEmpty);
      expect(find.text('No bookmarks yet'), findsOneWidget);
      // The app goes, then its idle connections close.
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1))); // requests in flight end
      await tester.pump(const Duration(seconds: 20));
    },
  );
}
