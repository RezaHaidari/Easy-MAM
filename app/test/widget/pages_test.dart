// The web v4 pages and dialogs against the fake cloud: Uploads (and the upload dialog),
// the Recycle bin, Activity (processing, exports, history). With SCREENS=1 each state is
// also drawn to build/screens/mac-page-*.png, to compare with the web.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/cloud_asset_details.dart';
import 'package:easy_mam/features/cloud/cloud_media.dart';
import 'package:easy_mam/shared/layout/compact_panel.dart';
import 'package:easy_mam/shared/player/asset_timeline.dart';
import 'package:easy_mam/shared/player/audio_meter.dart';
import 'package:easy_mam/shared/player/logging.dart' show QuickMarkBar;
import 'package:easy_mam/shared/player/mam_player.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/shared/ui/ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import '../screens/screens_test.dart' show loadScreenFonts;
import 'app_flow_test.dart' show containerOf, pumpApp;

final _screens = Platform.environment['SCREENS'] == '1';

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

  Future<void> frames(WidgetTester tester, [int n = 10]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (!_screens) return;
    await tester.runAsync(() async {
      // The whole window, dialogs and menus included.
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('build/screens').createSync(recursive: true);
      File('build/screens/mac-page-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> signIn(WidgetTester tester, {ThemeMode theme = ThemeMode.dark}) async {
    if (_screens) await tester.runAsync(loadScreenFonts);
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(() => tester.runAsync(cloud.close));
    final h = TestHarness(
      settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false, themeMode: theme),
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h);
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
  }

  Future<void> go(WidgetTester tester, String location) async {
    GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);
    await frames(tester);
  }

  Future<void> done(WidgetTester tester) async {
    // The app goes, then its idle connections close.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(seconds: 20));
  }

  testWidgets(
    'tray asset keeps preview, timeline and tabs in view',
    variant: const TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.windows}),
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(CompactPanelHost.channel, (_) async => true);
      addTearDown(() => messenger.setMockMethodCallHandler(CompactPanelHost.channel, null));
      await signIn(tester);
      cloud.assets.first['hlsProxyList'] = ['/api/MediaAccess/101/stream.m3u8'];
      tester.view.physicalSize = const Size(452, 600);
      await go(tester, '/asset?id=101');
      await wait(tester, () => find.byType(MamPlayer).evaluate().isNotEmpty);
      for (final width in [452.0, 360.0]) {
        tester.view.physicalSize = Size(width, 600);
        await frames(tester);
        await tester.tap(find.text('Markers').hitTestable().last);
        await frames(tester);
        expect(find.text('Filter rows'), findsNothing);
        expect(find.byType(AudioMeter), findsOneWidget);
        final options = find.byTooltip('Markers options');
        await tester.tap(options);
        await tester.pump();
        expect(find.text('Filter rows'), findsOneWidget);
        await tester.tap(options);
        await tester.pump();
        final timeline = find.byType(AssetTimeline);
        final toggle = find.widgetWithText(TextButton, 'Timeline');
        final height = tester.getSize(timeline).height;
        expect(find.byTooltip('Mark in (I)').hitTestable(), findsOneWidget);
        expect(find.byTooltip('Add marker here (M)').hitTestable(), findsOneWidget);
        expect(find.text('Info').hitTestable(), findsOneWidget);
        if (width == 452) await shot(tester, 'tray-asset');
        await tester.tap(toggle);
        await frames(tester);
        expect(tester.getSize(timeline).height, greaterThan(height));
        await tester.tap(find.text('Metadata').first);
        await frames(tester);
        await tester.tap(toggle);
        await frames(tester);
        expect(tester.getSize(timeline).height, height);
      }
      final container = containerOf(tester);
      await wait(tester, () {
        final details = container.read(cloudAssetDetailsProvider(101));
        return !details.metadata.loading && !details.marks.loading && !details.tags.loading;
      });
      await done(tester);
    },
  );

  testWidgets(
    'side preview saves a trim and a marker at the playhead and restores audio',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester);
      final raw = {
        ...cloud.assets.first,
        'hlsProxyList': ['/api/MediaAccess/101/stream.m3u8'],
        'real_duration': 60000,
        'fps': 25,
      };
      final context = tester.element(find.byType(Navigator).first);
      unawaited(
        showDialog<void>(
          context: context,
          builder: (_) => Dialog(
            child: SizedBox(width: 400, height: 240, child: CloudAssetMedia(asset: CloudAsset.fromJson(raw))),
          ),
        ),
      );
      await frames(tester);
      final state = tester.state<MamPlayerState>(find.byType(MamPlayer));
      final player = state.widget.player;
      await tester.tap(find.byTooltip('Mute'));
      expect(player.volume, 0);
      await tester.pump();
      await tester.tap(find.byTooltip('Unmute'));
      expect(player.volume, 1);
      state.seek(2);
      await frames(tester);
      await tester.tap(find.byTooltip('Mark in (I)'));
      state.seek(5);
      await frames(tester);
      await tester.tap(find.byTooltip('Mark out (O): name and save the trim'));
      await frames(tester);
      // Named in the quick bar over the picture (the asset page's logging); Enter saves.
      Future<void> save(String name) async {
        final bar = find.byType(QuickMarkBar);
        expect(bar, findsOneWidget);
        await tester.enterText(find.descendant(of: bar, matching: find.byType(TextField)), name);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await wait(tester, () => bar.evaluate().isEmpty);
        expect(bar, findsNothing);
      }

      await save('Preview range');
      await tester.tap(find.byTooltip('Add marker here (M)'));
      await frames(tester);
      await save('Preview cue');
      final saved = cloud.trimPoints[101]!;
      expect(saved.firstWhere((m) => m['name'] == 'Preview range'), containsPair('mark_in', 2000));
      expect(saved.firstWhere((m) => m['name'] == 'Preview range'), containsPair('mark_out', 5000));
      expect(saved.firstWhere((m) => m['name'] == 'Preview cue'), containsPair('mark_in', 5000));
      await done(tester);
    },
  );

  testWidgets(
    'Uploads, the upload dialog and the Recycle bin as on the web',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester);

      // Uploads: the empty grid with its action.
      await go(tester, '/uploads');
      expect(find.text('No uploads in this session'), findsOneWidget);
      expect(find.text('Drop files anywhere in the app, or use the Upload button.'), findsOneWidget);
      expect(find.text('0 rows'), findsOneWidget);
      await shot(tester, 'uploads-empty');

      // The upload dialog: a destination on the left, the files on the right.
      await tester.tap(find.widgetWithText(MamButton, 'Upload files').first);
      await frames(tester);
      Finder inDialog(Finder f) => find.descendant(of: find.byType(MamDialog), matching: f);
      expect(inDialog(find.text('Destination')), findsOneWidget);
      expect(find.text('Drop files or folders here'), findsOneWidget);
      expect(find.text('No files chosen'), findsOneWidget);
      await wait(tester, () => find.text('Projects').evaluate().isNotEmpty);
      await tester.tap(find.text('Projects').last);
      await frames(tester);
      expect(find.textContaining('· to Projects'), findsOneWidget);
      await shot(tester, 'upload-dialog');
      await tester.tap(inDialog(find.widgetWithText(MamButton, 'Cancel')));
      await frames(tester);

      // Recycle bin: two deleted files; restore one from its menu.
      cloud.deleted.addAll([
        {
          'id_asset': 201,
          'name': 'old take.mov',
          'type': 'Video',
          'file_size': 2400000,
          'lastupdate': '2026-11-02T09:15:00Z',
          'updatedby': 'reza',
        },
        {'id_asset': 202, 'name': 'Rushes', 'type': 'Bin', 'lastupdate': '2026-11-03T16:40:00Z', 'updatedby': 'sam'},
      ]);
      await go(tester, '/recycle-bin');
      await wait(tester, () => find.text('old take.mov').evaluate().isNotEmpty);
      expect(find.text('Folder'), findsOneWidget);
      expect(find.text('2.4 MB'), findsOneWidget);
      await shot(tester, 'recycle');
      await tester.tap(find.text('old take.mov'), buttons: kSecondaryButton);
      await frames(tester);
      await tester.tap(find.text('Restore').last);
      await wait(tester, () => !cloud.deleted.any((a) => a['id_asset'] == 201));
      expect(cloud.deleted.map((a) => a['id_asset']), [202]);
      await done(tester);
    },
  );

  testWidgets(
    'Activity: processing jobs, exports and the history',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await signIn(tester);
      await go(tester, '/activity');
      await wait(tester, () => find.text('clip5.mp4').evaluate().isNotEmpty);
      expect(find.text('Processing'), findsOneWidget);
      expect(find.text('Exports'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('Running'), findsWidgets);
      expect(find.text('Proxy'), findsOneWidget);
      expect(find.text('3 jobs'), findsOneWidget);
      expect(cloud.taskQueries.first['completed'], isFalse);
      expect(cloud.taskQueries.first['minCreateTime'], isNotNull);
      await shot(tester, 'activity-processing');

      // Retry the failed job from its menu.
      await tester.tap(find.text('clip5.mp4'), buttons: kSecondaryButton);
      await frames(tester);
      await tester.tap(find.text('Retry').last);
      await wait(tester, () => cloud.retried.isNotEmpty);
      expect(cloud.retried, [5]);

      await tester.tap(find.text('Exports'));
      await frames(tester);
      expect(find.text('No exports in this session'), findsOneWidget);

      await tester.tap(find.text('History'));
      await wait(tester, () => find.text('Rename Asset').evaluate().isNotEmpty);
      expect(find.text('Create Trimpoint'), findsOneWidget);
      expect(find.text('Asset 103'), findsOneWidget);
      expect(find.textContaining('1–3 of 3'), findsOneWidget);
      await shot(tester, 'activity-history');
      await done(tester);
    },
  );
}
