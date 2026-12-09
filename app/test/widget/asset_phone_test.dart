// The cloud asset page on a phone (iPhone 17 Pro, 402 × 874 pt): one compact header row, a
// 16:9 picture with a one-row transport bar, tabs that keep their names whole, and the tabs'
// tools in one row of icons (no counts line, find behind an icon, no copy / paste buttons).
// Larger windows keep the full header and the meter.
import 'dart:async';
import 'dart:io';

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_asset_rating.dart';
import 'package:easy_mam/features/cloud/cloud_asset_tabs.dart';
import 'package:easy_mam/features/cloud/cloud_asset_transcript.dart' show transcriptJobsProvider;
import 'package:easy_mam/features/cloud/cloud_asset_vision.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/metadata_copy.dart' show CopiedMetadata, copiedMetadataProvider;
import 'package:easy_mam/shared/player/asset_timeline.dart';
import 'package:easy_mam/shared/player/audio_meter.dart';
import 'package:easy_mam/shared/player/mam_player.dart';
import 'package:easy_mam/shared/ui/ui.dart';
import 'package:flutter/cupertino.dart' show CupertinoActionSheet;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf;

const _phone = Size(402, 874);
const _name = 'TRUMP WARNS OF STRIKES ON BRIDGES AND POWER PLANTS IF NO DEAL BY TUESDAY.mxf';
const _mediaId = 'BBED4773-1D2C-4E5F-9A0B-112233445566';

final _segments = [
  for (var i = 0; i < 30; i++)
    TranscriptSegment(id: 500 + i, text: 'Line $i of what is said.', start: i * 4.0, end: i * 4.0 + 3, model: 'base'),
];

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

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 150}) async {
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

  /// Signs in and opens a video the user may edit, with markers and a transcript.
  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    cloud.assets[0].addAll({
      'name': _name,
      'id': _mediaId,
      'hlsProxyList': ['/api/MediaAccess/101/master.m3u8'],
      'width': 1920,
      'height': 1080,
      'fps': 25,
      'real_duration': 180000,
      'a_channels': 2,
      'complated': true,
      'authorization': {'canEdit': true, 'canWrite': true, 'canDownload': true},
    });
    cloud.trimPoints[101] = [
      {'id_trim_point': 1, 'name': 'Opening titles', 'type': 0, 'mark_in': 0, 'mark_out': 12000},
      {'id_trim_point': 2, 'name': 'Goal', 'type': 1, 'mark_in': 31240, 'mark_out': 0},
    ];
    final h = TestHarness(
      settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false),
      mobile: true,
      extraOverrides: [
        transcriptProvider(101).overrideWith((ref) async => _segments),
        transcriptJobsProvider(101).overrideWith((ref) async => <AssetJob>[]),
      ],
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides(), child: const EasyMamApp(initialLocation: '/')),
    );
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.runAsync(() => c.read(cloudAccountProvider.notifier).signIn());
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    GoRouter.of(tester.element(find.byType(Navigator).first)).go('/asset?id=101');
    await wait(
      tester,
      () =>
          find.byType(MamPlayer).evaluate().isNotEmpty &&
          find.text('Line 3 of what is said.').evaluate().isNotEmpty &&
          find.textContaining('Projects').evaluate().isNotEmpty,
    );
    await frames(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.runAsync(cloud.close);
    await tester.pump(const Duration(seconds: 20));
  }

  final strip = find.byType(AssetSideTabs);

  /// Opens a side tab: from the strip, or from its More menu when it did not fit.
  Future<void> openTab(WidgetTester tester, String label) async {
    final inStrip = find.descendant(of: strip, matching: find.text(label));
    if (inStrip.hitTestable().evaluate().isEmpty) {
      await tester.tap(find.descendant(of: strip, matching: find.text('More')));
      await frames(tester, 4);
      await tester.tap(find.text(label).last);
    } else {
      await tester.tap(inStrip);
    }
    await frames(tester);
  }

  /// No tab name in the strip is cut short.
  void expectWholeTabs(WidgetTester tester) {
    final labels = find.descendant(of: strip.first, matching: find.byType(RichText));
    expect(labels, findsWidgets);
    final row = tester.getRect(strip.first).top + 28;
    for (final e in labels.evaluate()) {
      final paragraph = e.renderObject! as RenderParagraph;
      if (paragraph.localToGlobal(Offset.zero).dy > row) continue; // The tab's content, not the strip.
      expect(paragraph.didExceedMaxLines, isFalse, reason: '"${paragraph.text.toPlainText()}" is cut short');
    }
  }

  testWidgets(
    'phone asset page: one header row, a 16:9 picture, compact tabs and tools',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      await open(tester, _phone);

      // One header row: back, the name on one line, one ⋯ (no rating, ID, folder, Share).
      final back = tester.getRect(find.byTooltip('Back (Esc)'));
      final more = tester.getRect(find.byTooltip('More actions'));
      expect(more.center.dy, back.center.dy);
      expect(back.height, lessThanOrEqualTo(44));
      final title = find.text(_name);
      expect(title, findsOneWidget);
      expect(tester.getCenter(title).dy, back.center.dy);
      expect((tester.renderObject(title) as RenderParagraph).maxLines, 1);
      expect(find.byType(AssetRating), findsNothing);
      expect(find.text(_mediaId), findsNothing);
      expect(find.text('Share'), findsNothing);
      expect(find.text('Download'), findsNothing);

      // The picture at 16:9 of the width, its transport in one row, no meter column.
      final player = tester.getRect(find.byType(MamPlayer));
      expect(player.width, _phone.width);
      expect(player.height, greaterThanOrEqualTo(_phone.width * 9 / 16 + 54));
      expect(find.byType(AudioMeter), findsNothing);
      final play = tester.getRect(find.byTooltip('Play (K)'));
      expect(tester.getRect(find.byTooltip('Full screen (F)')).center.dy, play.center.dy);
      expect(tester.getRect(find.byTooltip('Mark in (I)')).center.dy, play.center.dy);
      // The timeline folded to its header row, the tabs right under it.
      expect(tester.getSize(find.byType(AssetTimeline)).height, lessThanOrEqualTo(24));
      expect(tester.getRect(strip).top, lessThanOrEqualTo(tester.getRect(find.byType(AssetTimeline)).bottom + 1));
      expectWholeTabs(tester);

      // Transcript: no counts line; the tools are icons, find opens its field.
      expect(find.textContaining('segments'), findsNothing);
      expect(find.text('Export'), findsNothing);
      expect(find.byTooltip('Export'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is Tooltip && '${w.message}'.startsWith('Follow')), findsOneWidget);
      expect(find.text('Find in transcript'), findsNothing);
      await tester.tap(find.byTooltip('Find in transcript'));
      await frames(tester);
      expect(find.text('Find in transcript'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Line 7');
      await frames(tester);
      expect(find.text('1/1'), findsOneWidget);
      await tester.tap(find.byTooltip('Hide find'));
      await frames(tester);
      expect(find.text('Find in transcript'), findsNothing);
      expect(find.text('1/1'), findsNothing);

      // Metadata: no Copy / Paste buttons (they are in ⋯), 32-pt fields.
      await openTab(tester, 'Metadata');
      await wait(tester, () => find.text('Reporter').evaluate().isNotEmpty);
      expect(find.text('Copy metadata'), findsNothing);
      expect(find.text('Paste metadata'), findsNothing);
      final inputs = find.byType(MamInput);
      expect(inputs, findsWidgets);
      for (final e in inputs.evaluate()) {
        final input = e.widget as MamInput;
        if ((input.maxLines ?? 2) > 1) continue;
        expect(tester.getSize(find.byWidget(input)).height, 32);
      }
      expectWholeTabs(tester);

      // Info: the rating and the folder the header leaves out.
      await openTab(tester, 'Info');
      expect(find.byType(AssetRating), findsOneWidget);
      expect(find.text('Projects'), findsOneWidget);
      expectWholeTabs(tester);

      // Markers: the grid without its row count.
      await openTab(tester, 'Markers');
      expect(find.text('Opening titles'), findsWidgets);
      expect(find.text('2 rows'), findsNothing);
      expectWholeTabs(tester);

      // The other tabs fit the phone too.
      for (final tab in ['Collection & CC', 'Versions']) {
        await openTab(tester, tab);
        await frames(tester);
        expectWholeTabs(tester);
      }

      // The one ⋯ menu has what the header left out; Paste shows once metadata was copied.
      await tester.tap(find.byTooltip('More actions'));
      await frames(tester, 4);
      expect(find.text('Share link'), findsOneWidget);
      expect(find.text('Open folder “Projects”'), findsOneWidget);
      expect(find.text('Download original'), findsOneWidget);
      expect(find.text('Paste metadata'), findsNothing);
      // (This asset has nothing filled in to copy: the menu's Copy says so.)
      await tester.tap(find.text('Copy metadata'));
      await wait(tester, () => find.textContaining('has no metadata to copy').evaluate().isNotEmpty);
      expect(find.textContaining('has no metadata to copy'), findsOneWidget);
      final copied = containerOf(tester).read(copiedMetadataProvider.notifier);
      copied.put(const CopiedMetadata(source: 'clip3.mp4', pages: []));
      await frames(tester, 4);
      await tester.tap(find.byTooltip('More actions'));
      await frames(tester, 4);
      expect(find.text('Paste metadata'), findsOneWidget);
      Navigator.of(tester.element(find.byType(CupertinoActionSheet))).pop();
      await frames(tester, 4);

      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );

  testWidgets(
    'large-window asset page keeps the full header, the meter and the transcript summary',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      await open(tester, const Size(1376, 1032));
      expect(find.byType(AssetRating), findsOneWidget);
      expect(find.text(_mediaId), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.byType(AudioMeter), findsOneWidget);
      expect(find.textContaining('30 segments'), findsOneWidget);
      expect(find.text('Find in transcript'), findsOneWidget);
      await openTab(tester, 'Metadata');
      await wait(tester, () => find.text('Reporter').evaluate().isNotEmpty);
      expect(find.text('Copy metadata'), findsOneWidget);
      expect(find.text('Paste metadata'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );
}
