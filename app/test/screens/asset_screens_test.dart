// Renders the asset page (player, audio meter, timeline, side tabs) to PNG files, to compare
// with the web's asset page:
//
//   SCREENS=1 flutter test test/screens/asset_screens_test.dart
//
// The pictures land in build/screens/asset-*.png. Skipped in normal test runs.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/domain/services/media_player.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'screens_test.dart' show loadScreenFonts;

final _enabled = Platform.environment['SCREENS'] == '1';
final _out = Directory('build/screens');

class _Device {
  const _Device(this.name, this.platform, this.size, this.ratio);
  final String name;
  final TargetPlatform platform;
  final Size size;
  final double ratio;
}

const _devices = [
  _Device('mac', TargetPlatform.macOS, Size(1440, 900), 2),
  _Device('mac-narrow', TargetPlatform.macOS, Size(1100, 760), 2),
  _Device('iphone', TargetPlatform.iOS, Size(393, 852), 3),
];

/// What is on screen besides the page: nothing, the logging bar (M), the picture's menu, a
/// marker selected in the Info tab.
const _states = ['page', 'marker-bar', 'picture-menu', 'timeline-menu', 'info'];

void main() {
  setUpAll(() async {
    if (_enabled) await loadScreenFonts();
    _out.createSync(recursive: true);
  });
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

  for (final device in _devices) {
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      for (final state in _states) {
        if (device.name == 'iphone' && state != 'page') continue;
        testWidgets('asset ${device.name} ${mode.name} $state', skip: !_enabled, (tester) async {
          debugDefaultTargetPlatformOverride = device.platform;
          tester.view.physicalSize = device.size * device.ratio;
          tester.view.devicePixelRatio = device.ratio;
          addTearDown(tester.view.reset);
          late FakeCloud cloud;
          await tester.runAsync(() async => cloud = await FakeCloud.start());
          cloud.assets[0].addAll({
            'name': 'Evening news 2026-11-09.mxf',
            'id': 'EN-20261109-01',
            'hlsProxyList': ['/media/101/master.m3u8'],
            'width': 1920,
            'height': 1080,
            'fps': 25,
            'real_duration': 1834000,
            'a_channels': 2,
            'extension': '.mxf',
            'format': 'MXF OP1a',
            'bitrate': 50000000,
            'createDate': '2026-11-09T18:02:00',
            'createdby': 'reza',
            'complated': true,
          });
          cloud.trimPoints[101] = [
            {'id_trim_point': 1, 'name': 'Opening titles', 'type': 0, 'mark_in': 0, 'mark_out': 42000},
            {'id_trim_point': 2, 'name': 'Goal', 'type': 1, 'mark_in': 312400, 'mark_out': 0},
            {'id_trim_point': 3, 'name': 'Interview: mayor', 'type': 0, 'mark_in': 540000, 'mark_out': 734000},
            {'id_trim_point': 4, 'name': 'Weather', 'type': 1, 'mark_in': 1210000, 'mark_out': 0},
            {'id_trim_point': 5, 'name': 'Sport', 'type': 0, 'mark_in': 1300000, 'mark_out': 1560000},
          ];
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
                overrides: h.overrides(),
                child: const EasyMamApp(initialLocation: '/'),
              ),
            ),
          );
          final c = ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
          Future<void> wait(bool Function() done) async {
            for (var i = 0; i < 150 && !done(); i++) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
              await tester.pump(const Duration(milliseconds: 20));
            }
          }

          await wait(() => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
          await tester.runAsync(() => c.read(cloudAccountProvider.notifier).signIn());
          await wait(() => c.read(cloudAccountProvider).signedIn);
          GoRouter.of(tester.element(find.byType(Navigator).first)).go('/cloud/asset/101');
          await wait(() => find.text('Interview: mayor').evaluate().isNotEmpty);
          // Playing, at the interview, with the levels on the meter.
          h.player.emitLevels(const AudioLevels(-14, -9));
          await tester.pump();
          final at = find.text('Interview: mayor').first;
          await tester.tap(at);
          for (var i = 0; i < 20; i++) {
            h.player.emitLevels(AudioLevels(-14 + (i % 3).toDouble(), -9 - (i % 4).toDouble()));
            await tester.pump(const Duration(milliseconds: 20));
          }
          final picture = tester.getCenter(find.byType(Scaffold).first);
          switch (state) {
            case 'marker-bar':
              await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
              await tester.pump(const Duration(milliseconds: 50));
            case 'picture-menu':
              await tester.tapAt(Offset(picture.dx * 0.6, picture.dy * 0.6), buttons: kSecondaryButton);
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
            case 'timeline-menu':
              final ruler = tester.getTopLeft(find.text('Timeline'));
              await tester.tapAt(ruler + const Offset(400, 90), buttons: kSecondaryButton);
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
            case 'info':
              await tester.tap(find.text('Info'));
              await tester.pump(const Duration(milliseconds: 100));
          }
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 20));
          }
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: device.ratio);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('${_out.path}/asset-${device.name}-${mode.name}-$state.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          });
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
          await tester.runAsync(cloud.close);
          // Idle HTTP connections (thumbnails) close on a timer of their own.
          await tester.pump(const Duration(seconds: 16));
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }
  }
}
