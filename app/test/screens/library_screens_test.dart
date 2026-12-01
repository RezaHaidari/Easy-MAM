// Pictures of the cloud library, results views, preview, quick look and menus, signed in to
// the fake Easy MAM Cloud, for a side-by-side check with the web:
//
//   SCREENS=1 flutter test test/screens/library_screens_test.dart
//
// They land in build/screens/library-*.png. Skipped in normal test runs.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/shared/ui/lucide_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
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

/// What each picture shows, after signing in and opening "Projects".
typedef _Scene = Future<void> Function(WidgetTester tester, ProviderContainer c);

Future<void> _frames(WidgetTester tester, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _view(ProviderContainer c, String view) => c
    .read(settingsProvider.notifier)
    .update(
      (s) => s.copyWith(
        extra: {
          ...s.extra,
          'workspace': {
            'pages': {'library.view': view},
          },
        },
      ),
    );

Future<void> _rightClick(WidgetTester tester, Finder f) async {
  final g = await tester.startGesture(
    tester.getCenter(f),
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await g.up();
  await _frames(tester, 10);
}

Future<void> _select(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).first);
  await _frames(tester, 5);
  // Not a double click.
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 450)));
}

final _scenes = <String, _Scene>{
  'grid': (t, c) async {
    if (isDesktopPlatform) await _select(t, 'clip3.mp4');
  },
  'list': (t, c) async {
    await _view(c, 'list');
    await _frames(t);
    if (isDesktopPlatform) await _select(t, 'clip3.mp4');
  },
  'filmstrip': (t, c) async {
    await _view(c, 'filmstrip');
    await _frames(t);
  },
  'wall': (t, c) async {
    await _view(c, 'justified');
    await _frames(t);
  },
  'asset-menu': (t, c) async => _rightClick(t, find.text('clip3.mp4').first),
  'multi-menu': (t, c) async {
    await _select(t, 'clip3.mp4');
    await t.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await t.tap(find.text('clip5.mp4').first);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await _frames(t, 5);
    await _rightClick(t, find.text('clip4.mp4').first);
  },
  'folder-menu': (t, c) async => _rightClick(t, find.text('Archive').first),
  'background-menu': (t, c) async {
    final grid = find.byType(CustomScrollView).first;
    final box = t.getRect(grid);
    final g = await t.startGesture(
      box.bottomRight - const Offset(40, 40),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await g.up();
    await _frames(t, 10);
  },
  'quick-look': (t, c) async {
    await _select(t, 'clip2.mp4');
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await _frames(t);
  },
  'top-level': (t, c) async {
    await t.tap(find.ancestor(of: find.byIcon(LucideIcons.home), matching: find.byType(GestureDetector)).first);
    await _frames(t);
  },
  'folder-settings': (t, c) async {
    await _rightClick(t, find.text('Archive').first);
    await t.tap(find.text('Folder settings').last);
    await _frames(t, 10);
    await t.tap(find.text('General options').last);
    await _frames(t, 30);
  },
  'empty-folder': (t, c) async {
    await t.tap(find.text('Archive').first);
    await _frames(t, 30);
  },
};

void main() {
  late FakeCloud cloud;
  HttpOverrides? overrides;
  setUpAll(() async {
    if (_enabled) await loadScreenFonts();
    _out.createSync(recursive: true);
  });
  setUp(() {
    CloudClient.ioZone = Zone.root;
    overrides = HttpOverrides.current;
    HttpOverrides.global = null;
  });
  tearDown(() {
    CloudClient.ioZone = null;
    HttpOverrides.global = overrides;
  });

  const devices = [
    ('mac', TargetPlatform.macOS, Size(1280, 800), 2.0),
    ('iphone', TargetPlatform.iOS, Size(393, 852), 3.0),
  ];
  for (final (device, platform, size, ratio) in devices) {
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      for (final MapEntry(key: scene, value: run) in _scenes.entries) {
        if (device == 'iphone' && !const {'grid', 'list', 'top-level', 'asset-menu'}.contains(scene)) continue;
        testWidgets('library $device ${mode.name} $scene', skip: !_enabled, (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          tester.view.physicalSize = size * ratio;
          tester.view.devicePixelRatio = ratio;
          addTearDown(tester.view.reset);
          await tester.runAsync(() async => cloud = await FakeCloud.start());
          cloud.pictures = true;
          for (final (i, a) in cloud.assets.indexed) {
            final video = a['type'] == 'Video';
            a.addAll({
              'id': 'EM-${(48210 + i).toString().padLeft(6, '0')}',
              'width': video ? 1920 : 4032,
              'height': video ? 1080 : 3024,
              'fps': video ? 25 : 0,
              'a_channels': video ? 2 : 0,
              'real_duration': video ? (37 + i * 13) * 1000 : 0,
              'extension': video ? '.mp4' : '.jpg',
              'format': video ? 'MPEG-4' : 'JPEG',
              'createdby': 'reza',
              'createDate': DateTime.now().subtract(Duration(hours: 3 + i * 7)).toIso8601String(),
              'complated': true,
              'proxyUrl': '/api/MediaAccess/proxy/${a['id_asset']}',
              'description': i == 2 ? 'Wide shot of the stadium before kick-off.' : '',
            });
          }
          final h = TestHarness(
            settings: AppSettings(themeMode: mode, cloudServer: cloud.url, localAi: false, localProcessing: false),
            signInRequired: true,
            mobile: platform == TargetPlatform.iOS,
          );
          h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: ProviderScope(
                overrides: h.overrides(),
                child: const EasyMamApp(initialLocation: '/library'),
              ),
            ),
          );
          final c = ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
          Future<void> until(bool Function() done) async {
            for (var i = 0; i < 150 && !done(); i++) {
              await _frames(tester, 1);
            }
          }

          await until(() => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
          await _frames(tester, 10);
          await tester.tap(find.text('Sign in').first);
          await until(() => c.read(cloudAccountProvider).signedIn);
          await until(() => find.text('Projects').evaluate().isNotEmpty);

          await _frames(tester);
          if (find.text('clip1.mp4').evaluate().isEmpty) {
            await tester.tap(find.text('Projects').first);
            await until(() => find.text('clip1.mp4').evaluate().isNotEmpty);
          }
          await _frames(tester, 30);
          await run(tester, c);
          await _frames(tester, 20);
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: ratio);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('${_out.path}/library-$device-${mode.name}-$scene.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
          await tester.runAsync(cloud.close);
          await tester.pump(const Duration(seconds: 20));
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }
  }
}
