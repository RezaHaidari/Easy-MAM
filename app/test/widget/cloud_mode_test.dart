import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_search_page.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:easy_mam/features/search/search_page.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:easy_mam/features/setup/setup_controller.dart';
import 'package:easy_mam/domain/entities/auto_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

void main() {
  test('new installs work fully in the cloud; the settings keep what was chosen', () {
    const fresh = AppSettings();
    expect(fresh.localAiOn, isFalse);
    expect(fresh.localProcessingOn, isFalse);
    expect(fresh.localLibrary, isFalse);
    final chosen = AppSettings.fromJson(fresh.copyWith(localAi: true, localProcessing: false).toJson());
    expect(chosen.localAi, isTrue);
    expect(chosen.localProcessing, isFalse);
    expect(chosen.localLibrary, isTrue);
    expect(AppSettings.fromJson(const {}).localAi, isNull); // decided at start (bootstrap)
  });

  testWidgets(
    'cloud only: no models, no posters or analysis, and the library is the cloud',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      final h = TestHarness(
        settings: const AppSettings(localAi: false, localProcessing: false),
        videos: [sampleVideo()],
        device: const DeviceProfile(deviceBytes: 16 << 30, mobile: false),
      );
      await pumpApp(tester, h);
      await settle(tester, steps: 20);
      final c = containerOf(tester);
      // No first-run model download.
      expect(c.read(setupProvider).active, isFalse);
      expect(find.text('Getting ready'), findsNothing);
      // Opened on the cloud: the local pages are not in the sidebar.
      expect(GoRouter.of(tester.element(find.byType(Navigator).first)).state.uri.path, '/library');
      expect(find.text('Saved'), findsOneWidget); // the cloud's starred files, as the web's Saved
      expect(find.text('Recently opened'), findsNothing);
      expect(find.text('Library'), findsOneWidget);
      // Nothing made or analysed on this device.
      expect(h.engine.posterRequests, isEmpty);
      expect(h.engine.indexRequests, isEmpty);
      expect(await c.read(libraryProvider.notifier).analyze('v1'), isFalse);

      // Turned on in Settings: the library of files here comes back, and its posters are made.
      await c.read(settingsProvider.notifier).update((s) => s.copyWith(localProcessing: true));
      await settle(tester, steps: 20);
      expect(find.text('Recently opened'), findsOneWidget);
      expect(h.engine.posterRequests, isNotEmpty);
      expect(h.engine.indexRequests, isEmpty); // (indexing is for on-device AI)
      expect(c.read(setupProvider).showSplash, isFalse); // no full-screen setup later on
    },
  );

  group('cloud search', () {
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
      'the toolbar searches the cloud; its filters dock on the left',
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      (tester) async {
        await tester.runAsync(() async => cloud = await FakeCloud.start());
        addTearDown(() => tester.runAsync(cloud.close));
        final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
        h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
        await pumpApp(tester, h);
        final c = containerOf(tester);
        await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
        await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
        await wait(tester, () => c.read(cloudAccountProvider).signedIn);

        // Words in the toolbar, Enter: the cloud's Search page with what matches.
        await tester.enterText(find.byType(TextField).first, 'clip7');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await wait(tester, () => find.text('clip7.mp4').evaluate().isNotEmpty);
        expect(find.byType(CloudSearchPage), findsOneWidget);
        expect(find.byType(SearchPage), findsNothing); // not the library's
        expect(find.byType(CloudFilterPanel), findsOneWidget);
        expect(find.text('clip75.mp4'), findsOneWidget);

        // A media type: filtered on the server, the words matched against names.
        await tester.tap(find.descendant(of: find.byType(CloudTextSearch), matching: find.text('Video')).first);
        await wait(tester, () => cloud.searches.any((b) => b['type'] == 'Video'));
        expect(cloud.searches, contains(equals({'type': 'Video', 'asset_name': 'clip7'})));
        expect(find.text('Text matches names'), findsOneWidget);

        // A filter from the panel shows as a chip; its × removes it.
        final week = find.descendant(of: find.byType(CloudFilterPanel), matching: find.text('Last 7 days'));
        await tester.scrollUntilVisible(
          week,
          200,
          scrollable: find.descendant(of: find.byType(CloudFilterPanel), matching: find.byType(Scrollable)).first,
        );
        await tester.tap(week);
        await wait(tester, () => cloud.searches.last.containsKey('create_date_min'));
        expect(find.text('Date created'), findsOneWidget); // the section
        expect(_pill('Created'), findsOneWidget); // the pill in the search box
        await tester.tap(find.byTooltip('Remove filter').first);
        await wait(tester, () => !cloud.searches.last.containsKey('create_date_min'));
        expect(cloud.searches.last['type'], 'Video');
        await tester.pump(const Duration(seconds: 20)); // idle connections close
      },
    );
  });
}

/// A filter pill in the search box, by its filter's name.
Finder _pill(String name) =>
    find.byWidgetPredicate((w) => w is Tooltip && (w.message?.startsWith('$name: ') ?? false));
