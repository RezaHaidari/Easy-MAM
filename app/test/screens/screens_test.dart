// Renders the main screens to PNG files for a visual check of the design, with the real
// fonts (San Francisco from the system, Inter, Material Icons):
//
//   SCREENS=1 flutter test test/screens/screens_test.dart
//
// The pictures land in build/screens/. Skipped in normal test runs.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/search/search_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

final _enabled = Platform.environment['SCREENS'] == '1';
final _out = Directory('build/screens');

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await loader.load();
}

/// The real fonts (San Francisco, Inter, the icon fonts), for pictures of the app.
Future<void> loadScreenFonts() async {
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  const sf = ['/System/Library/Fonts/SFNS.ttf'];
  for (final family in ['CupertinoSystemText', 'CupertinoSystemDisplay', '.AppleSystemUIFont']) {
    await _font(family, sf);
  }
  await _font('Menlo', ['/System/Library/Fonts/SFNSMono.ttf']);
  await _font('Inter', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/Inter-$w.ttf',
  ]);
  await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  final pubCache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
  await _font('Lucide', ['assets/fonts/Lucide.ttf']);
  await _font('packages/cupertino_icons/CupertinoIcons', [
    '$pubCache/hosted/pub.dev/cupertino_icons-1.0.9/assets/CupertinoIcons.ttf',
  ]);
}

class _Device {
  const _Device(this.name, this.platform, this.size, this.ratio);
  final String name;
  final TargetPlatform platform;
  final Size size;
  final double ratio;
}

const _devices = [
  _Device('mac', TargetPlatform.macOS, Size(1280, 800), 2),
  _Device('iphone', TargetPlatform.iOS, Size(393, 852), 3),
  _Device('ipad', TargetPlatform.iOS, Size(1180, 820), 2),
];

const _routes = {
  'library': '/',
  'search': '/search',
  'video': '/local/video/v1',
  'settings': '/settings',
  'activity': '/activity',
  'cloud': '/library',
  'library-wall': '/',
  'library-filmstrip': '/',
  'search-filters': '/search',
  'cloud-mode': '/',
};

/// The library's view in the screens named after one.
FileLayout _layoutOf(String name) => switch (name) {
  'library-wall' => FileLayout.wall,
  'library-filmstrip' => FileLayout.filmstrip,
  _ => FileLayout.large,
};

void main() {
  setUpAll(() async {
    if (_enabled) await loadScreenFonts();
    _out.createSync(recursive: true);
  });

  for (final device in _devices) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final MapEntry(key: name, value: location) in _routes.entries) {
        testWidgets('${device.name} ${mode.name} $name', skip: !_enabled, (tester) async {
          debugDefaultTargetPlatformOverride = device.platform;
          tester.view.physicalSize = device.size * device.ratio;
          tester.view.devicePixelRatio = device.ratio;
          addTearDown(tester.view.reset);
          final h = TestHarness(
            videos: [
              sampleVideo(indexedWith: 'fake'),
              sampleVideo(id: 'v2', indexedWith: 'fake'),
            ],
            settings: AppSettings(
              themeMode: mode,
              libraryLayout: _layoutOf(name),
              // The default for new installs: fully in the cloud.
              localAi: name == 'cloud-mode' ? false : null,
              localProcessing: name == 'cloud-mode' ? false : null,
            ),
            mobile: device.platform == TargetPlatform.iOS,
          );
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: ProviderScope(
                overrides: h.overrides(),
                child: EasyMamApp(initialLocation: location),
              ),
            ),
          );
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 20));
          }
          // A search with filters, for the filter panel and its chips.
          if (name == 'search-filters') {
            final container = ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
            await container.read(librarySearchProvider.notifier).search('type:video res:1080 has:script added:year');
            for (var i = 0; i < 20; i++) {
              await tester.pump(const Duration(milliseconds: 20));
            }
          }
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: device.ratio);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('${_out.path}/${device.name}-${mode.name}-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }
  }
}
