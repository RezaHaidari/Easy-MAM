import 'dart:async';
import 'dart:io';

import 'package:easy_mam/core/json.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_search_page.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/shared/ui/data_grid.dart';
import 'package:easy_mam/shared/ui/mam_dialog.dart';
import 'package:easy_mam/shared/ui/results/folder_items.dart';
import 'package:easy_mam/shared/ui/results/library_options.dart';
import 'package:easy_mam/shared/ui/results/quick_look.dart';
import 'package:easy_mam/shared/ui/results/result_cards.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp;

// The web's tests/e2e/library-options.spec.ts.
void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;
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

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Signs in and opens Projects, which has a subfolder "Evening bulletin" and 75 clips
  /// ([cloudSearch]: on-device AI off, so search is the cloud's).
  Future<TestHarness> openProjects(WidgetTester tester, {bool cloudSearch = false}) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(
      () => tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1)); // requests in flight end
        await cloud.close();
      }),
    );
    cloud.bins.add({'id_bin': 12, 'name': 'Evening bulletin', 'id_parent_bin': 10});
    cloud.assets.add({
      'id_asset': 950,
      'name': 'archived.mp4',
      'type': 'Video',
      'id_parent_bin': 11,
      'security_status': 'Completed',
    });
    final h = TestHarness(
      settings: cloudSearch
          ? AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false)
          : AppSettings(cloudServer: cloud.url),
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h, location: '/library');
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    await wait(tester, () => find.text('Projects').evaluate().isNotEmpty);
    await tester.tap(find.text('Projects').last);
    await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);
    return h;
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(seconds: 20)); // the toasts and idle connections go
  }

  Finder inDialog(String text) => find.descendant(of: find.byType(MamDialog), matching: find.text(text));

  Future<void> popover(WidgetTester tester) async {
    await tester.tap(find.byTooltip('View options (⌥O)'));
    await frames(tester);
  }

  /// A switch in the popover, scrolled into view first.
  Future<void> toggle(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pump();
    await tester.tap(find.text(label));
    await frames(tester);
  }

  /// A click outside the popover closes it.
  Future<void> closePopover(WidgetTester tester) async {
    await tester.tapAt(const Offset(700, 990));
    await frames(tester);
  }

  final grid = find.byWidgetPredicate((w) => w is MamDataGrid);

  testWidgets(
    'hidden file types and Show all; the quick popover changes cards at once; the options are kept',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      final h = await openProjects(tester);
      expect(find.byKey(const ValueKey('library-options-changed')), findsNothing);

      // Alt+O opens the full window; "Only" keeps one file type.
      await tester.tap(find.text('clip1.mp4').first);
      await tester.pump(const Duration(milliseconds: 500));
      final loaded = find.byType(ResultCard).evaluate().length;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await frames(tester);
      expect(inDialog('Library options'), findsOneWidget);
      await tester.tap(inDialog('Show'));
      await frames(tester);
      // The tiles: Video, Photos, Audio, Documents, Graphics …
      await tester.tap(find.descendant(of: find.byType(MamDialog), matching: find.text('Only')).at(4));
      await tester.pump();
      await tester.tap(inDialog('Done'));
      await frames(tester);

      final notice = find.textContaining('hidden · Show all');
      expect(notice, findsOneWidget);
      expect(find.text('clip1.mp4'), findsNothing);
      expect(find.byType(ResultCard), findsNothing);
      await tester.tap(notice);
      await frames(tester);
      expect(find.text('clip1.mp4'), findsWidgets);
      expect(find.byType(ResultCard).evaluate().length, loaded);
      expect(notice, findsNothing);

      // The toolbar popover changes cards at once: no facts line, and subfolders only in the tree.
      final tall = tester.getSize(find.byType(ResultCard).first).height;
      await popover(tester);
      await toggle(tester, 'File facts and age');
      expect(tester.getSize(find.byType(ResultCard).first).height, tall - 20);
      expect(find.byType(FolderTile), findsOneWidget);
      await toggle(tester, 'Subfolders with the files');
      expect(find.byType(FolderTile), findsNothing);
      expect(find.text('Reset'), findsOneWidget);
      await closePopover(tester);
      expect(find.byKey(const ValueKey('library-options-changed')), findsOneWidget);

      // Kept with the workspace preferences, and the folder that was open is remembered.
      final saved = LibraryOptions.fromJson(asJsonMap(h.settingsRepo.settings.extra['workspace'])['library_options']);
      expect(saved.details, isFalse);
      expect(saved.showFolders, isFalse);
      expect(saved.hiddenTypes, isEmpty);
      expect(saved.lastBin, 10);
      await end(tester);
    },
  );

  testWidgets(
    'folders open with a double-click when chosen; right-click opens the options, and a folder keeps its view',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await openProjects(tester);
      await popover(tester);
      await toggle(tester, 'Open with a double-click');
      await closePopover(tester);

      // One click selects the folder; a second one opens it.
      final folder = find.descendant(of: find.byType(FolderTile), matching: find.text('Evening bulletin'));
      await tester.tap(folder);
      await frames(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      expect(folder, findsOneWidget); // still in Projects
      expect(find.text('clip1.mp4'), findsWidgets);
      await tester.tap(folder);
      await wait(tester, () => find.text('clip1.mp4').evaluate().isEmpty);
      expect(find.text('clip1.mp4'), findsNothing);

      // Back in Projects: right-click between two cards, "Library options".
      await tester.tap(find.text('Projects').last);
      await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);
      final card = find.byType(ResultCard).first;
      final gesture = await tester.startGesture(
        tester.getTopRight(card) + const Offset(6, 40),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await frames(tester);
      await tester.tap(find.text('Library options').last);
      await frames(tester);
      await tester.tap(inDialog('View'));
      await frames(tester);
      await tester.tap(inDialog('Each folder keeps its own view'));
      await tester.pump();
      await tester.tap(inDialog('List'));
      await tester.pump();
      await tester.tap(inDialog('Done'));
      await frames(tester);
      expect(grid, findsOneWidget);

      // Another folder still shows the default grid; Projects keeps its list.
      await tester.tap(find.text('Archive').last);
      await wait(tester, () => find.text('archived.mp4').evaluate().isNotEmpty);
      expect(grid, findsNothing);
      expect(find.byType(ResultCard), findsOneWidget);
      await tester.tap(find.text('Projects').last);
      await wait(tester, () => grid.evaluate().isNotEmpty);
      expect(grid, findsOneWidget);
      await end(tester);
    },
  );

  testWidgets(
    'Browse: the same card and opening options, without the library-only ones',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await openProjects(tester, cloudSearch: true);
      GoRouter.of(tester.element(find.byType(Navigator).first)).go('/search?type=video');
      final cards = find.descendant(of: find.byType(CloudTextSearch), matching: find.byType(ResultCard));
      await wait(tester, () => cards.evaluate().isNotEmpty);
      final tall = tester.getSize(cards.first).height;

      await popover(tester);
      expect(find.text('Subfolders with the files'), findsNothing);
      await toggle(tester, 'File facts and age');
      await toggle(tester, 'Double-click opens Quick look');
      await closePopover(tester);
      expect(tester.getSize(cards.first).height, tall - 20);

      // A double-click now opens Quick look in place instead of the asset page.
      await tester.tap(find.text('clip1.mp4').first);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('clip1.mp4').first);
      await frames(tester);
      expect(find.byType(QuickLook<CloudAsset>), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      expect(find.byType(QuickLook<CloudAsset>), findsNothing);

      // Alt+O: the shared options only (no Show tab).
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await frames(tester);
      expect(inDialog('View options'), findsOneWidget);
      expect(inDialog('General'), findsOneWidget);
      expect(inDialog('Show'), findsNothing);
      expect(inDialog('Open a folder'), findsNothing);
      await tester.tap(inDialog('Done'));
      await frames(tester);
      await end(tester);
    },
  );
}
