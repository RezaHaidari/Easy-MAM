import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/shared/ui/lucide_icons.dart';
import 'package:easy_mam/shared/ui/results/quick_look.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  int parentOf(String name) => cloud.assets.singleWhere((a) => a['name'] == name)['id_parent_bin']! as int;

  /// A mouse drag from [from] to the centre of [to].
  Future<void> drag(WidgetTester tester, Finder from, Finder to) async {
    final gesture = await tester.startGesture(tester.getCenter(from), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 50));
    final start = tester.getCenter(from);
    final end = tester.getCenter(to);
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(Offset.lerp(start, end, i / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('1 item'), findsOneWidget); // the drag's badge
    await gesture.up();
    await tester.pump();
  }

  testWidgets(
    'select cloud files, move them from the bar, drag onto a folder (⌥ copies)',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      addTearDown(
        () => tester.runAsync(() async {
          await Future<void>.delayed(const Duration(seconds: 1)); // requests in flight end
          await cloud.close();
        }),
      );
      final h = TestHarness(settings: AppSettings(cloudServer: cloud.url));
      h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
      await pumpApp(tester, h, location: '/library');
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).signedIn);
      await wait(tester, () => find.text('Projects').evaluate().isNotEmpty);
      await tester.tap(find.text('Projects').last);
      await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);

      // A click selects (it does not open); ⌘-click adds.
      await tester.tap(find.text('clip1.mp4'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('clip1.mp4'), findsWidgets); // still the folder (and the preview)
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.tap(find.text('clip3.mp4').first);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('2 selected'), findsOneWidget);

      // Move to… from the bar: both go to Archive.
      await tester.tap(find.byIcon(LucideIcons.folderInput).first);
      await frames(tester);
      final archive = find.descendant(of: find.byType(AlertDialog), matching: find.text('Archive'));
      await wait(tester, () => archive.evaluate().isNotEmpty);
      await tester.tap(archive);
      await wait(tester, () => find.text('Move here').evaluate().isNotEmpty);
      await tester.tap(find.text('Move here'));
      await frames(tester); // the picker closes
      await wait(tester, () => parentOf('clip1.mp4') == 11);
      expect(parentOf('clip1.mp4'), 11);
      expect(parentOf('clip3.mp4'), 11);
      await wait(tester, () => find.text('clip1.mp4').evaluate().isEmpty);
      expect(find.textContaining(' selected'), findsNothing);

      // Drag a file onto Archive in the sidebar: moved.
      await wait(tester, () => find.text('clip5.mp4').evaluate().isNotEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      await drag(tester, find.text('clip5.mp4').first, find.text('Archive').first);
      await wait(tester, () => parentOf('clip5.mp4') == 11);
      expect(parentOf('clip5.mp4'), 11);

      // With ⌥ held: copied.
      await wait(tester, () => find.text('clip5.mp4').evaluate().isEmpty);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await wait(tester, () => find.text('clip7.mp4').evaluate().isNotEmpty);
      await drag(tester, find.text('clip7.mp4').first, find.text('Archive').first);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await wait(tester, () => cloud.copies.isNotEmpty);
      expect(cloud.copies, [(107, 11)]);
      expect(cloud.assets.singleWhere((a) => a['id_asset'] == 107)['id_parent_bin'], 10); // the original stays

      // ⌘A selects every file shown; Esc clears.
      await wait(tester, () => find.text('clip7.mp4').evaluate().isNotEmpty);
      await tester.tap(find.text('clip7.mp4').first);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(find.textContaining(' selected'), findsWidgets); // the bar (and the preview's "+n selected")
      expect(find.text('1 selected'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.textContaining(' selected'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await tester.pump(const Duration(seconds: 20));
    },
  );

  testWidgets(
    'Space shows a cloud document in Quick Look, read once into a cache',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await tester.runAsync(() async => cloud = await FakeCloud.start());
      addTearDown(
        () => tester.runAsync(() async {
          await Future<void>.delayed(const Duration(seconds: 1)); // requests in flight end
          await cloud.close();
        }),
      );
      cloud.assets.insert(0, {
        'id_asset': 900,
        'name': 'Brief.docx',
        'type': 'Document',
        'id_parent_bin': 10,
        'file_size': 4,
        'security_status': 'Completed',
      });
      cloud.files[900] = [1, 2, 3, 4];
      final cache = Directory('${Directory.systemTemp.path}/easymam-preview/900');
      if (cache.existsSync()) cache.deleteSync(recursive: true);
      final h = TestHarness(settings: AppSettings(cloudServer: cloud.url));
      h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
      await pumpApp(tester, h, location: '/library');
      final c = containerOf(tester);
      await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await wait(tester, () => c.read(cloudAccountProvider).signedIn);
      await wait(tester, () => find.text('Projects').evaluate().isNotEmpty);
      await tester.tap(find.text('Projects').last);
      await wait(tester, () => find.text('Brief.docx').evaluate().isNotEmpty);

      // Space opens Quick Look over the window; a document shows in the system's Quick
      // Look from there, read once into a cache.
      await tester.tap(find.text('Brief.docx').first);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await frames(tester);
      expect(find.byType(QuickLook<CloudAsset>), findsOneWidget);
      expect(find.textContaining('1 / '), findsOneWidget);
      await tester.tap(find.text('Quick Look').last);
      await wait(tester, () => h.platform.quickLooks.isNotEmpty);
      final path = h.platform.quickLooks.single.single;
      expect(path, endsWith('Brief.docx'));
      expect(File(path).readAsBytesSync(), [1, 2, 3, 4]);
      await tester.tap(find.text('Quick Look').last);
      await wait(tester, () => h.platform.quickLooks.length == 2);
      expect(h.platform.quickLooks.last.single, path);
      expect(cloud.requests.where((r) => r.startsWith('GET /files/900')), hasLength(1));

      // → steps to the next result; Esc closes, the selection follows.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await frames(tester);
      expect(find.textContaining('2 / '), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      expect(find.byType(QuickLook<CloudAsset>), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await tester.pump(const Duration(seconds: 20)); // the toasts and idle connections go
    },
  );
}
