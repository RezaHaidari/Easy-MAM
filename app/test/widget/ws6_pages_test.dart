// Saved (server bookmarks), the share dialog with chosen people, the public shared page and
// Help, against the fake cloud.
import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_favorites.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/widgets/cloud_share.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp;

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

  Future<void> frames(WidgetTester tester, [int n = 10]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> signIn(WidgetTester tester, {void Function(FakeCloud cloud)? setUp}) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(() => tester.runAsync(cloud.close));
    setUp?.call(cloud);
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h);
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
  }

  Future<void> go(WidgetTester tester, String location) async {
    GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);
    await frames(tester);
  }

  Future<void> done(WidgetTester tester) async {
    // Requests in flight (the plan, the licence) end before the app goes.
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(seconds: 20));
  }

  testWidgets(
    'Saved lists the server bookmarks, removes one, and keeps the tab in the address',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(
        tester,
        setUp: (cloud) => cloud
          ..favoritesApi = true
          ..favorites['a:101'] = '2026-11-30T10:00:00Z'
          ..favorites['b:11'] = '2026-11-29T10:00:00Z',
      );
      final c = containerOf(tester);
      await wait(tester, () => c.read(bookmarksProvider).mode == BookmarkMode.server);
      await go(tester, '/saved');
      await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);
      expect(find.text('Bookmarks · 2'), findsOneWidget);
      expect(find.text('Archive'), findsWidgets);

      await tester.tap(find.text('clip1.mp4'), buttons: kSecondaryButton);
      await frames(tester);
      await tester.tap(find.text('Remove bookmark'));
      await wait(tester, () => !cloud.favorites.containsKey('a:101'));
      expect(cloud.favorites.keys, ['b:11']);
      await wait(tester, () => find.text('Bookmarks · 1').evaluate().isNotEmpty);

      await tester.tap(find.text('Recent searches · 0'));
      await frames(tester);
      expect(GoRouter.of(tester.element(find.byType(Navigator).first)).state.uri.toString(), '/saved?tab=history');
      expect(find.text('No recent searches'), findsOneWidget);
      await done(tester);
    },
  );

  testWidgets(
    'a link for chosen people: picked in the dialog, opened on the shared page',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester);
      final context = tester.element(find.byType(Navigator).first);
      unawaited(shareCloudItem(context, id: 101, folder: false, name: 'clip1.mp4'));
      await wait(tester, () => find.text('Selected people').evaluate().isNotEmpty);
      expect(find.text('No active links yet.'), findsOneWidget);

      await tester.tap(find.text('Selected people'));
      await frames(tester);
      await tester.enterText(find.bySemanticsLabel('Add people'), 'ali');
      await wait(tester, () => find.text('alice@example.com').evaluate().isNotEmpty);
      await tester.tap(find.text('Alice Martin'));
      await frames(tester);
      await tester.tap(find.text('Create link'));
      await wait(tester, () => cloud.shareLinks.isNotEmpty);
      expect(cloud.shareLinks.single['accessType'], 'SelectedUsers');
      expect(cloud.shareLinks.single['recipientGlobalUserIds'], [101]);
      await wait(tester, () => find.text('Link created').evaluate().isNotEmpty);
      expect(find.text('Send it to the people you chose. They sign in to open it.'), findsOneWidget);
      Navigator.of(tester.element(find.text('Link created'))).pop();
      await frames(tester);

      // The shared page, as the signed-in account.
      await go(tester, '/share?p=1&t=1.token1');
      await wait(tester, () => find.text('Shared with you').evaluate().isNotEmpty);
      expect(find.text('clip1.mp4'), findsOneWidget);
      expect(find.text('Video · 1:05'), findsOneWidget);

      await go(tester, '/share?p=1&t=gone.link');
      await wait(tester, () => find.text('This shared content is no longer available.').evaluate().isNotEmpty);
      await go(tester, '/share');
      await wait(tester, () => find.text('This shared content is no longer available.').evaluate().isNotEmpty);
      await done(tester);
    },
  );

  testWidgets('Help: versions, shortcuts and the release notes with search', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (
    tester,
  ) async {
    await signIn(tester);
    await go(tester, '/help');
    await wait(tester, () => find.text('Release notes').evaluate().isNotEmpty);
    await wait(tester, () => find.text('3.0.0').evaluate().isNotEmpty);
    expect(find.text('Easy MAM Cloud'), findsOneWidget);
    expect(find.text('Keyboard shortcuts'), findsOneWidget);
    expect(find.text('Features'), findsWidgets);

    await tester.enterText(find.bySemanticsLabel('Search the release notes'), 'zzzz nothing');
    await frames(tester);
    expect(find.text('No release mentions “zzzz nothing”.'), findsOneWidget);
    await done(tester);
  });
}
