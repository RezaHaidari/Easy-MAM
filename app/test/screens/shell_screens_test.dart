// Renders the window's frame (sidebar, toolbar, status strip; iPhone top bar and tabs) signed
// in to a test cloud, with its popovers and the command palette, for a side-by-side check
// with the web app:
//
//   SCREENS=1 flutter test test/screens/shell_screens_test.dart
//
// The pictures land in build/screens/shell-*.png. Skipped in normal test runs.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/account/account_menu.dart';
import 'package:easy_mam/features/account/plan.dart';
import 'package:easy_mam/features/activity/notifications.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/shared/ui/lucide_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'screens_test.dart' show loadScreenFonts;

final _enabled = Platform.environment['SCREENS'] == '1';
final _out = Directory('build/screens');

typedef _Device = ({String name, TargetPlatform platform, Size size, double ratio});

const List<_Device> _devices = [
  (name: 'mac', platform: TargetPlatform.macOS, size: Size(1280, 800), ratio: 2),
  (name: 'iphone', platform: TargetPlatform.iOS, size: Size(393, 852), ratio: 3),
];

/// What is open over the frame.
enum _State { frame, notifications, account, palette, more }

void main() {
  setUpAll(() async {
    if (_enabled) await loadScreenFonts();
    _out.createSync(recursive: true);
  });
  setUp(() => CloudClient.ioZone = Zone.root);
  tearDown(() => CloudClient.ioZone = null);

  for (final device in _devices) {
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      for (final state in _State.values) {
        if (state == _State.more && device.name != 'iphone') continue;
        if (state == _State.palette && device.name == 'iphone') continue;
        testWidgets('shell ${device.name} ${mode.name} ${state.name}', skip: !_enabled, (tester) async {
          final overrides = HttpOverrides.current;
          HttpOverrides.global = null;
          addTearDown(() => HttpOverrides.global = overrides);
          late FakeCloud cloud;
          await tester.runAsync(() async => cloud = await FakeCloud.start());
          debugDefaultTargetPlatformOverride = device.platform;
          tester.view.physicalSize = device.size * device.ratio;
          tester.view.devicePixelRatio = device.ratio;
          addTearDown(tester.view.reset);
          final h = TestHarness(
            settings: AppSettings(themeMode: mode, cloudServer: cloud.url, localAi: false, localProcessing: false),
            mobile: device.platform == TargetPlatform.iOS,
          );
          h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: ProviderScope(
                overrides: [
                  ...h.overrides(),
                  // A trial with 12 days left: the plan chip shows.
                  cloudLicenseProvider.overrideWith(
                    (ref) async => CloudLicense(
                      status: 'DefaultTrial',
                      expiresAt: DateTime.now().add(const Duration(days: 11, hours: 12)),
                    ),
                  ),
                ],
                child: const EasyMamApp(initialLocation: '/library'),
              ),
            ),
          );
          final c = ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
          Future<void> wait(bool Function() done) async {
            for (var i = 0; i < 100 && !done(); i++) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
              await tester.pump(const Duration(milliseconds: 20));
            }
            for (var i = 0; i < 5; i++) {
              await tester.pump(const Duration(milliseconds: 20));
            }
          }

          await wait(() => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
          await tester.tap(find.widgetWithText(FilledButton, 'Sign in').first);
          await wait(() => c.read(cloudAccountProvider).signedIn && c.read(cloudAccountProvider).quota != null);
          // The library's folders (no request left in flight at the end).
          await wait(() => find.text('Projects').evaluate().isNotEmpty);
          final notices = c.read(notificationsProvider.notifier)
            ..push(
              kind: NoticeKind.job,
              level: NoticeLevel.error,
              title: (_) => 'Transcode failed',
              detail: 'Job 4211 · Codec not supported',
              at: DateTime.now().subtract(const Duration(days: 1)),
            )
            ..push(
              kind: NoticeKind.asset,
              level: NoticeLevel.info,
              title: (_) => 'Asset 1042: updated',
              at: DateTime.now().subtract(const Duration(hours: 3)),
            )
            ..push(
              kind: NoticeKind.upload,
              level: NoticeLevel.success,
              title: (_) => 'Uploaded 3 files to Projects',
              detail: 'clip1.mp4, clip2.mp4, clip3.mp4',
            );
          notices.markRead([notices.state.items.last.id]);
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 20));
          }
          switch (state) {
            case _State.frame:
              break;
            case _State.notifications:
              await tester.tap(find.byIcon(LucideIcons.bell));
            case _State.account:
              await tester.tap(find.byType(AccountButton));
            case _State.palette:
              await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
              await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
              await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
            case _State.more:
              await tester.tap(find.text('More'));
          }
          for (var i = 0; i < 25; i++) {
            await tester.pump(const Duration(milliseconds: 20));
          }
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: device.ratio);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('${_out.path}/shell-${device.name}-${mode.name}-${state.name}.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          });
          debugDefaultTargetPlatformOverride = null;
          // Unmount, and let the client's connections close before the server does.
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
          await tester.runAsync(cloud.close);
        });
      }
    }
  }
}
