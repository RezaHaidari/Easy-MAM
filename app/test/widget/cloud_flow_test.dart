import 'dart:async';
import 'dart:io';

import 'package:easy_mam/features/settings/settings_page.dart';
import 'package:easy_mam/core/formatters.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/cloud_uploads.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp;

/// Lets menus and pages open (pumpAndSettle would wait for every spinner to stop).
Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  late FakeCloud cloud;
  // Real sockets, simulated clock: the cloud's network calls run outside the test's zone.
  // (The test binding also answers every HTTP request with 400 unless told not to.)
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

  /// Real sockets: time passes for real while the frames are pumped.
  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 100}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  testWidgets('sign in from the Cloud tab, browse, upload from the library and see it everywhere', (tester) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(() => tester.runAsync(cloud.close));
    final dir = Directory.systemTemp.createTempSync('emai_cloud_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/beach.mp4')..writeAsBytesSync(List.filled(3000, 1));
    final h = TestHarness(
      settings: AppSettings(cloudServer: cloud.url),
      videos: [VideoItem(id: 'v1', path: file.path, name: 'beach.mp4', addedAt: DateTime(2026), size: 3000)],
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h);
    final c = containerOf(tester);

    // Signed out: the Cloud tab invites to sign in or create an account.
    await tester.tap(find.text('Library').first);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    expect(find.text('Easy MAM Cloud'), findsWidgets);
    expect(find.text('Create account'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    await wait(tester, () => find.text('Projects').evaluate().isNotEmpty);
    // The folders in the sidebar (not repeated beside it).
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('Archive'), findsOneWidget);
    expect(find.textContaining('Newsroom'), findsWidgets);

    // A folder opens with its files.
    await tester.tap(find.text('Projects').first);
    await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);
    expect(find.text('clip1.mp4'), findsOneWidget);

    // As a list, then small icons: the same files, with their menus in the list.
    await tester.tap(find.byTooltip('List'));
    await frames(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('clip1.mp4'), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz), findsWidgets);
    await tester.tap(find.byTooltip('Small icons'));
    await frames(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('clip1.mp4'), findsOneWidget);
    await tester.tap(find.byTooltip('Large icons'));
    await frames(tester);

    // Library: right-click a card, upload it.
    await tester.tap(find.text('Files').first);
    await tester.pump();
    await tester.tap(find.text('beach.mp4'), buttons: kSecondaryButton);
    await frames(tester);
    // One entry; the folder picker offers the default upload folder first.
    expect(find.text('Upload to Cloud…'), findsOneWidget);
    expect(find.text('Upload to Cloud'), findsNothing);
    await tester.tap(find.text('Upload to Cloud…'));
    await frames(tester);
    await tester.tap(find.text(AppSettings.defaultUploadFolder));
    await wait(tester, () => c.read(cloudUploadsProvider).uploads.isNotEmpty);
    // The toast can be closed, and its button works after the menu that asked is gone.
    await wait(tester, () => find.byType(SnackBar).evaluate().isNotEmpty);
    expect(find.descendant(of: find.byType(SnackBar), matching: find.byIcon(Icons.close)), findsOneWidget);
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).persist, isFalse); // goes by itself
    await frames(tester); // slid in
    await tester.tap(find.widgetWithText(SnackBarAction, 'Show'));
    await frames(tester);
    expect(find.text('Uploads'), findsWidgets);
    GoRouter.of(tester.element(find.text('Uploads').first)).pop();
    await frames(tester);
    await wait(tester, () => c.read(cloudUploadsProvider).uploads.single.stage == UploadStage.done, tries: 300);
    expect(c.read(cloudUploadsProvider).uploads.single.binName, CloudUploads.defaultBin);
    expect(c.read(libraryProvider).store.cloudLink('v1'), isNotNull);
    expect(find.byIcon(Icons.cloud_done_rounded), findsOneWidget); // the card's badge

    // Its menu now offers the cloud copy.
    await tester.tap(find.text('beach.mp4'), buttons: kSecondaryButton);
    await frames(tester);
    expect(find.text('Show in Cloud'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape); // closes the menu
    await frames(tester);

    // Uploads page: the finished upload and where it went.
    unawaited(GoRouter.of(tester.element(find.text('beach.mp4'))).push('/cloud/uploads'));
    await frames(tester);
    expect(find.text('Uploads'), findsWidgets);
    expect(find.textContaining('In the cloud · ${CloudUploads.defaultBin}'), findsOneWidget);

    // Settings: the account, its project and storage.
    GoRouter.of(tester.element(find.text('Uploads').first)).go('/settings');
    await frames(tester);
    // ignore: avoid_print
    await tester.tap(find.text('Cloud').last); // its settings tab
    await frames(tester);
    expect(find.descendant(of: find.byType(SettingsPage), matching: find.text('Reza H')), findsOneWidget);
    expect(find.textContaining('Newsroom · Owner'), findsOneWidget);
    expect(c.read(cloudAccountProvider).quota?.capacityBytes, 100 << 30);
    final storage = find.text('${formatBytes(25 << 30)} of ${formatBytes(100 << 30)} used');
    await tester.scrollUntilVisible(storage, 200, scrollable: find.byType(Scrollable).first);
    expect(storage, findsOneWidget);

    // Uploads: the default folder; the plan and license; the members (an owner manages them).
    expect(find.text('Default upload folder'), findsOneWidget);
    expect(find.text(AppSettings.defaultUploadFolder), findsOneWidget);
    await wait(tester, () => find.textContaining('Active · until').evaluate().isNotEmpty);
    expect(find.textContaining('Active · until'), findsOneWidget);
    await wait(tester, () => find.text('Sam').evaluate().isNotEmpty);
    await tester.scrollUntilVisible(find.text('Sam'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Reza H (you)'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage').first);
    await frames(tester);
    await tester.tap(find.text('Make Admin'));
    await frames(tester);
    await tester.tap(find.text('Change').last);
    await wait(tester, () => cloud.members.last['role'] == 'Admin');
    await wait(tester, () => find.text('Admin').evaluate().isNotEmpty);
    expect(find.text('Admin'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Invite'));
    await frames(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Email address'), 'new@example.com');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send invitation'));
    await wait(tester, () => cloud.invitations.isNotEmpty);
    await wait(tester, () => find.text('Invitations (1)').evaluate().isNotEmpty);
    await frames(tester); // the dialog closes
    expect(cloud.invitations.single['role'], 'User');
    expect(find.text('new@example.com'), findsOneWidget);
    expect(find.text('Invitations (1)'), findsOneWidget);

    // Check connection: each service with its request; a failing one is named.
    await tester.scrollUntilVisible(find.text('Check connection'), -200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Check connection'));
    await wait(tester, () => find.text('Everything answers normally.').evaluate().isNotEmpty);
    expect(find.text('Everything answers normally.'), findsOneWidget);
    cloud.unavailable['/api/Bin/getSubBinList'] = 1;
    await tester.tap(find.text('Check again'));
    await wait(tester, () => find.textContaining('some of its services').evaluate().isNotEmpty);
    expect(find.textContaining('GET Bin/getSubBinList · HTTP 503'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await frames(tester);

    // Messages still on screen time out.
    await tester.pump(const Duration(minutes: 5));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
