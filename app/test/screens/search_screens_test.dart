// Renders the cloud search's states to PNG files, to compare with the web side by side:
//
//   SCREENS=1 flutter test test/screens/search_screens_test.dart
//
// The pictures land in build/screens/search-*.png. Skipped in normal test runs.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_search.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/search/media_search.dart';
import 'package:easy_mam/features/cloud/search/search_home.dart';
import 'package:easy_mam/features/cloud/search/search_library.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'screens_test.dart' show loadScreenFonts;

final _enabled = Platform.environment['SCREENS'] == '1';
final _out = Directory('build/screens');

typedef _Step = Future<void> Function(WidgetTester tester, ProviderContainer c, Future<void> Function() idle);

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

  void go(WidgetTester tester, String location) =>
      GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);

  final states = <String, _Step>{
    // The search page as it opens (everything, newest first) with the panel docked.
    'search': (tester, c, idle) async {
      go(tester, '/search');
      await idle();
    },
    // Words and filters: the chips, the names tip, Save search.
    'search-filters': (tester, c, idle) async {
      go(tester, '/search');
      unawaited(
        c
            .read(cloudSearchProvider.notifier)
            .go(
              const SearchState(
                q: 'clip',
                type: MediaTab.video,
                res: 'uhd',
                created: '7d',
                has: ['proxy'],
                dur: '60-600',
              ),
            ),
      );
      await idle();
    },
    // The panel's customise mode with one section hidden.
    'search-customize': (tester, c, idle) async {
      go(tester, '/search');
      await idle();
      await tester.tap(find.byTooltip('Reorder, hide or show filters'));
      await idle();
      await tester.tap(find.byTooltip('Hide Duration'));
      await idle();
    },
    'search-noresults': (tester, c, idle) async {
      go(tester, '/search');
      unawaited(c.read(cloudSearchProvider.notifier).go(const SearchState(q: 'zebra', type: MediaTab.video)));
      await idle();
    },
    // The search box's suggestions and tips.
    'search-suggestions': (tester, c, idle) async {
      c.read(searchLibraryProvider.notifier)
        ..remember('q=flood&type=video')
        ..remember('q=storm&created=7d')
        ..save('UHD drone shots', 'res=uhd&q=drone');
      go(tester, '/search');
      await idle();
      await tester.tap(find.byType(TextField).first);
      await idle();
    },
    // The classic start page.
    'search-home': (tester, c, idle) async {
      c.read(homeLayoutProvider.notifier).set(HomeLayout.classic);
      c.read(searchLibraryProvider.notifier)
        ..remember('q=flood&type=video')
        ..save('UHD drone shots', 'res=uhd&q=drone');
      go(tester, '/search');
      await idle();
    },
    // Find by media: the matches and the compare view.
    'search-matches': (tester, c, idle) async {
      unawaited(
        c
            .read(mediaSearchProvider.notifier)
            .byAsset(const CloudAsset(id: 101, name: 'clip1.mp4', kind: CloudMediaKind.video)),
      );
      go(tester, '/search?fp=1');
      await idle();
    },
  };

  const devices = [
    ('mac', TargetPlatform.macOS, Size(1280, 800), 2.0),
    ('iphone', TargetPlatform.iOS, Size(393, 852), 3.0),
  ];

  for (final (device, platform, size, ratio) in devices) {
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      for (final MapEntry(key: name, value: step) in states.entries) {
        if (device == 'iphone' && name == 'search-customize') continue;
        testWidgets('$device ${mode.name} $name', skip: !_enabled, (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          tester.view.physicalSize = size * ratio;
          tester.view.devicePixelRatio = ratio;
          addTearDown(tester.view.reset);
          await tester.runAsync(() async {
            cloud = await FakeCloud.start();
            cloud
              ..fingerprinting = true
              ..storageMode = 'SharedPath';
            for (final (i, a) in cloud.assets.indexed) {
              a['width'] = i.isEven ? 3840 : 1920;
              a['height'] = i.isEven ? 2160 : 1080;
              a['createDate'] = DateTime(2026, 11, 9 - i % 9).toIso8601String();
              if (a['type'] == 'Video') a['real_duration'] = 30000 + i * 7000;
            }
          });
          final h = TestHarness(
            settings: AppSettings(themeMode: mode, cloudServer: cloud.url, localAi: false, localProcessing: false),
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
          Future<void> idle({int steps = 40}) async {
            for (var i = 0; i < steps; i++) {
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
              await tester.pump(const Duration(milliseconds: 20));
            }
          }

          final signIn = find.widgetWithText(FilledButton, 'Sign in');
          for (var i = 0; i < 300 && signIn.evaluate().isEmpty; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
            await tester.pump(const Duration(milliseconds: 20));
          }
          await tester.tap(signIn.first);
          for (var i = 0; i < 300 && !c.read(cloudAccountProvider).signedIn; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
            await tester.pump(const Duration(milliseconds: 20));
          }
          await step(tester, c, idle);
          await idle();
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: ratio);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('${_out.path}/$device-${mode.name}-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
          await tester.pumpWidget(const SizedBox());
          // Calls still under way finish, then their idle connections close.
          await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
          await tester.pump(const Duration(seconds: 20));
          await tester.runAsync(cloud.close);
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }
  }
}
