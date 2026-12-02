import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/shared/layout/navigation.dart';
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

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 100}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  Future<void> signIn(WidgetTester tester, {required String location}) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(
      () => tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
        await cloud.close();
      }),
    );
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h, location: location);
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
  }

  String location(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(Navigator).first)).routeInformationProvider.value.uri.toString();

  testWidgets(
    'the library follows its address, shows Bookmarks and Today over the tree, and keeps its place',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester, location: '/library?bin=11');
      // The folder in the address opens (not the first top-level folder).
      await wait(tester, () => find.text('Archive').evaluate().length >= 2);
      expect(location(tester), contains('bin=11'));
      // Desktop (1440 wide): the tree is docked, with the shortcuts above it.
      expect(find.text('Bookmarks'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Folders'), findsWidgets);

      // Opening a folder in the tree changes the address; the rail's Library comes back there.
      await tester.tap(find.text('Projects').first);
      await wait(tester, () => location(tester).contains('bin=10'));
      final c = containerOf(tester);
      await wait(tester, () => c.read(libraryPlaceProvider)?.contains('bin=10') ?? false);
      expect(c.read(libraryPlaceProvider), contains('bin=10'));
    },
  );

  testWidgets(
    'at 1024 wide the tree is not docked: the tree button opens it in a sheet',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester, location: '/library?bin=10');
      tester.view.physicalSize = const Size(1024, 768);
      await tester.pump();
      await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);
      expect(find.text('Bookmarks'), findsNothing);
      await tester.tap(find.byTooltip('Folder tree'));
      await wait(tester, () => find.text('Bookmarks').evaluate().isNotEmpty);
      expect(find.text('Bookmarks'), findsOneWidget);
    },
  );
}
