import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/cloud_uploads.dart';
import 'package:easy_mam/features/cloud/upload_dialog.dart';
import 'package:easy_mam/features/cloud/upload_progress.dart';
import 'package:easy_mam/shared/layout/bottom_tabs.dart';
import 'package:easy_mam/shared/layout/compact_panel.dart';
import 'package:easy_mam/shared/layout/nav_rail.dart';
import 'package:easy_mam/shared/layout/top_bar.dart';
import 'package:easy_mam/shared/ui/lucide_icons.dart';
import 'package:easy_mam/shared/ui/page_bar.dart';
import 'package:easy_mam/shared/ui/results/result_cards.dart';
import 'package:easy_mam/shared/ui/results/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fakes.dart';
import '../helpers/fake_cloud.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

void main() {
  testWidgets(
    'tray navigation, uploads and window controls use the running session',
    variant: const TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.windows}),
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(CompactPanelHost.channel, (call) async {
        calls.add(call.method);
        return call.method == 'isCompact' ? false : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(CompactPanelHost.channel, null));
      Future<void> mode(bool compact) async {
        tester.view.physicalSize = compact ? const Size(452, 600) : const Size(1224, 975);
        await messenger.handlePlatformMessage(
          CompactPanelHost.channel.name,
          const StandardMethodCodec().encodeMethodCall(MethodCall('modeChanged', compact)),
          (_) {},
        );
        await settle(tester, steps: 15);
      }

      await pumpApp(
        tester,
        TestHarness(settings: const AppSettings(localAi: false, localProcessing: false)),
        location: '/ask',
      );
      final router = GoRouter.of(tester.element(find.byType(TopBar)));
      expect(find.byType(NavRail), findsOneWidget);
      await mode(true);
      final tabs = find.byType(BottomTabs);
      expect(tabs, findsOneWidget);
      expect(find.byType(NavRail), findsNothing);
      await tester.tap(find.byTooltip('Show topics'));
      await settle(tester, steps: 15);
      expect(find.text('No topics yet'), findsOneWidget);
      await tester.tap(find.byTooltip('Close').last);
      await settle(tester, steps: 15);
      await tester.tap(find.descendant(of: tabs, matching: find.text('Uploads')));
      await settle(tester, steps: 10);
      expect(router.state.uri.path, '/uploads');
      await tester.tap(find.descendant(of: find.byType(TopBar), matching: find.byTooltip('Upload files')));
      await settle(tester, steps: 15);
      await tester.tap(find.text('Files').last);
      await settle(tester, steps: 10);
      expect(find.text('Choose files'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await settle(tester, steps: 15);
      await tester.tap(find.descendant(of: tabs, matching: find.text('More')));
      await settle(tester, steps: 15);
      await tester.ensureVisible(find.text('Settings').last);
      await tester.tap(find.text('Settings').last);
      await settle(tester, steps: 15);
      expect(router.state.uri.path, '/settings');
      for (final route in ['/library', '/start', '/timeline', '/saved', '/activity', '/recycle-bin', '/settings']) {
        router.go(route);
        await settle(tester, steps: 10);
        expect(router.state.uri.path, route);
      }
      await tester.tap(find.byIcon(LucideIcons.x).first);
      await tester.tap(find.text('Open main window'));
      expect(calls, containsAllInOrder(['dismiss', 'restore']));
      await mode(false);
      expect(find.byType(NavRail), findsOneWidget);
      expect(find.text('Open main window'), findsNothing);
      expect(router.state.uri.path, '/settings');
      expect(GoRouter.of(tester.element(find.byType(TopBar))), same(router));
      router.go('/saved');
      tester.view.physicalSize = const Size(540, 700);
      await settle(tester, steps: 10);
      expect(find.byType(CompactToolbar), findsOneWidget);
      tester.view.physicalSize = const Size(1224, 975);
      await settle(tester, steps: 10);
      expect(find.byType(MamTabStrip), findsOneWidget);
    },
  );

  testWidgets(
    'the panel sizes library cards independently and uploads into the selected folder',
    variant: const TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.windows}),
    (tester) async {
      final overrides = HttpOverrides.current;
      CloudClient.ioZone = Zone.root;
      HttpOverrides.global = null;
      addTearDown(() {
        HttpOverrides.global = overrides;
        CloudClient.ioZone = null;
      });
      late FakeCloud cloud;
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      addTearDown(() => tester.runAsync(cloud.close));
      cloud.bins.addAll([
        for (final (i, name) in ['Graphics', 'Video', 'Audio'].indexed)
          {'id_bin': 12 + i, 'name': name, 'id_parent_bin': 10},
      ]);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(CompactPanelHost.channel, (_) async => true);
      addTearDown(() => messenger.setMockMethodCallHandler(CompactPanelHost.channel, null));
      final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
      h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
      await pumpApp(tester, h, location: '/library');
      tester.view.physicalSize = const Size(452, 600);
      final container = containerOf(tester);
      Future<void> waitFor(bool Function() done) async {
        for (var i = 0; i < 160 && !done(); i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 30));
        }
        expect(done(), isTrue);
      }

      await waitFor(() => container.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in').first);
      await waitFor(() => find.text('Projects').evaluate().isNotEmpty);
      final router = GoRouter.of(tester.element(find.byType(TopBar)));
      router.go('/library?bin=10');
      final folders = find.byType(FolderCardView);
      final assets = find.byType(ResultCard);
      await waitFor(() => find.text('Graphics').evaluate().isNotEmpty && assets.evaluate().isNotEmpty);
      expect(folders, findsNWidgets(3));
      for (final cards in [folders, assets]) {
        expect(tester.getTopLeft(cards.at(2)).dy, tester.getTopLeft(cards.first).dy);
        expect(tester.getSize(cards.first).width, inInclusiveRange(120, 140));
      }
      expect(find.byType(CompactToolbar), findsOneWidget);
      await tester.tap(find.byTooltip('Sort by'));
      await settle(tester, steps: 10);
      await tester.tap(find.text('Newest first').last);
      await settle(tester, steps: 10);
      await tester.tap(find.byTooltip('View'));
      await settle(tester, steps: 10);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      Future<void> hover(Finder item) async {
        await mouse.moveTo(tester.getCenter(item));
        await settle(tester, steps: 25);
      }

      await hover(find.widgetWithText(SubmenuButton, 'Thumbnail size'));
      // The compact View menu: the layout is one entry ("Layout: Grid ›").
      expect(find.widgetWithText(SubmenuButton, 'Layout: Grid'), findsOneWidget);
      await tester.tap(find.text('S').last);
      await waitFor(() => tester.getSize(assets.first).width < 110);
      expect(tester.getTopLeft(assets.at(3)).dy, tester.getTopLeft(assets.first).dy);
      expect(container.read(workspaceProvider).cardSize, CardSize.m);
      for (final index in [0, 3]) {
        await tester.tap(assets.at(index), buttons: kSecondaryMouseButton);
        await settle(tester, steps: 10);
        final download = find.widgetWithText(SubmenuButton, 'Download');
        final original = find.widgetWithText(MenuItemButton, 'Original file');
        await tester.ensureVisible(download);
        await hover(download);
        expect(find.widgetWithText(MenuItemButton, 'Open'), findsOneWidget);
        final child = tester.getRect(original);
        final parent = tester.getRect(download);
        expect(child.left, greaterThanOrEqualTo(0));
        expect(child.right, lessThanOrEqualTo(452));
        expect(child.center.dx, index == 0 ? greaterThan(parent.right) : lessThan(parent.left));
        await hover(original);
        expect(original.hitTestable(), findsOneWidget);
        await hover(find.widgetWithText(SubmenuButton, 'Copy'));
        expect(original, findsNothing);
        expect(find.widgetWithText(MenuItemButton, 'Media ID'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester, steps: 10);
        expect(find.widgetWithText(MenuItemButton, 'Open'), findsNothing);
      }
      router.go('/saved');
      await settle(tester, steps: 12);
      for (final width in [452.0, 360.0]) {
        tester.view.physicalSize = Size(width, 600);
        await settle(tester, steps: 8);
        final bar = find.byType(CompactToolbar);
        expect(bar, findsOneWidget);
        expect(tester.getSize(bar).height, 36);
        expect(find.byType(MamTabStrip), findsNothing);
        await tester.tap(find.descendant(of: bar, matching: find.byTooltip('Filters')));
        await settle(tester, steps: 10);
        await tester.tap(find.text('Folders').last);
        await settle(tester, steps: 10);
        await tester.tap(find.byTooltip('Saved'));
        await settle(tester, steps: 10);
        await tester.tap(find.textContaining('Recent searches').last);
        await settle(tester, steps: 10);
        expect(router.state.uri.queryParameters['tab'], 'history');
        expect(bar, findsOneWidget);
        await tester.tap(find.byTooltip('Saved'));
        await settle(tester, steps: 10);
        await tester.tap(find.textContaining('Bookmarks').last);
        await settle(tester, steps: 10);
      }
      tester.view.physicalSize = const Size(452, 600);
      router.go('/library?bin=10');
      await settle(tester, steps: 12);
      final file = File('${h.paths.root.path}/tray-test.mp4')..writeAsBytesSync(List.filled(4096, 1));
      final context = tester.element(find.byType(TopBar));
      unawaited(showUploadDialog(context, paths: [file.path], folder: (10, 'Projects')));
      await waitFor(() => find.text('tray-test.mp4').evaluate().isNotEmpty);
      await settle(tester, steps: 20);
      await tester.tap(find.text('Start upload'));
      await waitFor(() => container.read(cloudUploadsProvider).uploads.any((u) => u.stage == UploadStage.done));
      await settle(tester, steps: 20);
      await tester.tap(find.descendant(of: find.byType(BottomTabs), matching: find.text('Uploads')));
      await settle(tester, steps: 15);
      expect(find.widgetWithText(UploadProgressRow, 'tray-test.mp4'), findsOneWidget);
      expect(container.read(cloudUploadsProvider).uploads.single.binId, 10);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 16)); // Let idle thumbnail connections close.
    },
  );
}
