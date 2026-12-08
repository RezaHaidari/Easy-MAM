import 'dart:async';
import 'dart:io';

import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/bulk/batch_edit.dart';
import 'package:easy_mam/features/bulk/csv_export.dart';
import 'package:easy_mam/features/bulk/tag_tool.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:easy_mam/shared/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_cloud.dart';
import '../../helpers/fakes.dart';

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
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  List<CloudAsset> assetsOf(List<int> ids) => [
    for (final id in ids) CloudAsset.fromJson(cloud.assets.firstWhere((a) => a['id_asset'] == id)),
  ];

  /// A signed-in window with a button that runs [open].
  Future<void> pump(
    WidgetTester tester,
    Future<void> Function(BuildContext context, WidgetRef ref) open, {
    bool mobile = false,
  }) async {
    MamLayout.phone = false;
    addTearDown(() => MamLayout.phone = !isDesktopPlatform);
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(() => tester.runAsync(cloud.close));
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url), mobile: mobile);
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await tester.pumpWidget(
      ProviderScope(
        overrides: h.overrides(),
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => Center(
                child: TextButton(onPressed: () => unawaited(open(context, ref)), child: const Text('Open')),
              ),
            ),
          ),
        ),
      ),
    );
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.runAsync(() => c.read(cloudAccountProvider.notifier).signIn());
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    expect(c.read(cloudAccountProvider).signedIn, isTrue);
  }

  Finder field(String semanticLabel) => find.descendant(
    of: find.bySemanticsLabel(semanticLabel),
    matching: find.byType(EditableText),
  );

  testWidgets('batch edit adds and removes tags on each asset, with Undo', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (
    tester,
  ) async {
    await pump(tester, (context, ref) => showBatchEdit(context, ref, assetsOf([101, 102])));
    cloud.bulk
      ..tag(101, 'Draft')
      ..tag(101, 'news')
      ..tag(102, 'flood');
    await tester.tap(find.text('Open'));
    await frames(tester);
    expect(find.text('Edit 2 assets'), findsOneWidget);
    expect(find.text('Rename'), findsOneWidget);
    // No Rating field in the project: no Rating tab.
    expect(find.text('Rating'), findsNothing);

    // Nothing typed: nothing to apply.
    final apply = find.widgetWithText(MamButton, 'Update 2 assets');
    expect(tester.widget<MamButton>(apply).onPressed, isNull);
    await tester.enterText(field('Tags to add').first, 'flood, aerial');
    await tester.enterText(field('Tags to remove').first, 'DRAFT');
    await tester.pump();
    expect(
      find.text('Adds “flood”, “aerial” and removes “DRAFT” on 2 assets. Assets that already match are left as they are.'),
      findsOneWidget,
    );
    await tester.tap(apply);
    await wait(tester, () => find.textContaining('Tags updated on 2 assets').evaluate().isNotEmpty);
    await tester.pump(const Duration(milliseconds: 600)); // the panel slides away
    expect(find.text('Edit 2 assets'), findsNothing);
    expect(cloud.bulk.tagsOf(101), ['news', 'flood', 'aerial']);
    expect(cloud.bulk.tagsOf(102), ['flood', 'aerial']);

    await tester.tap(find.text('Undo'));
    await wait(tester, () => find.text('Undone').evaluate().isNotEmpty);
    expect(cloud.bulk.tagsOf(101)..sort(), ['Draft', 'news']);
    expect(cloud.bulk.tagsOf(102), ['flood']);
  });

  testWidgets('batch edit sets one metadata field and renames by a pattern', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (
    tester,
  ) async {
    await pump(tester, (context, ref) => showBatchEdit(context, ref, assetsOf([101, 102, 103])));
    await tester.tap(find.text('Open'));
    await frames(tester);
    await tester.tap(find.text('Metadata'));
    await wait(tester, () => find.text('Choose a field').evaluate().isNotEmpty);
    await tester.tap(find.text('Choose a field'));
    await frames(tester);
    await tester.tap(find.text('Story · Reporter').last);
    await frames(tester);
    await tester.enterText(field('Reporter').first, 'Sam');
    await tester.pump();
    expect(find.text('Changes 1 field on 3 assets. Fields you don\'t list stay as they are.'), findsOneWidget);
    await tester.tap(find.widgetWithText(MamButton, 'Update 3 assets'));
    await wait(tester, () => find.textContaining('Set “Reporter” on 3 assets').evaluate().isNotEmpty);
    expect([for (final id in [101, 102, 103]) cloud.bulk.values[id]?[1]], ['Sam', 'Sam', 'Sam']);

    // Rename: numbered names, previewed before anything is sent.
    await tester.tap(find.text('Open'));
    await frames(tester);
    await tester.tap(find.text('Rename'));
    await frames(tester);
    // Every name the same: refused until numbered.
    await tester.enterText(field('Name pattern').first, 'Flood');
    await tester.pump();
    expect(find.text('Some names would be the same; add {n} to number them.'), findsOneWidget);
    await tester.tap(find.text('{n}'));
    await tester.pump();
    expect(find.text('Flood001'), findsOneWidget);
    expect(find.text('Flood003'), findsOneWidget);
    await tester.tap(find.widgetWithText(MamButton, 'Rename 3 assets'));
    await wait(tester, () => find.textContaining('Renamed 3 assets').evaluate().isNotEmpty);
    expect([for (final a in cloud.assets.take(3)) a['name']], ['Flood001', 'Flood002', 'Flood003']);
  });

  testWidgets('a failed asset is reported with Retry', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (
    tester,
  ) async {
    await pump(tester, (context, ref) => showBatchEdit(context, ref, assetsOf([101, 102])));
    cloud.bulk.readOnly.add(102);
    await tester.tap(find.text('Open'));
    await frames(tester);
    await tester.tap(find.text('Metadata'));
    await wait(tester, () => find.text('Choose a field').evaluate().isNotEmpty);
    await tester.tap(find.text('Choose a field'));
    await frames(tester);
    await tester.tap(find.text('Story · Reporter').last);
    await frames(tester);
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(find.text('Changes 1 field on 2 assets. Fields you don\'t list stay as they are.'), findsOneWidget);
    cloud.bulk.values[101] = {1: 'Old'};
    await tester.tap(find.widgetWithText(MamButton, 'Update 2 assets'));
    await wait(tester, () => find.textContaining('Cleared “Reporter”').evaluate().isNotEmpty);
    // The read-only one is skipped with its reason.
    expect(find.textContaining('1 skipped (no permission)'), findsOneWidget);
    expect(cloud.bulk.values[101]?[1], isNull);
  });

  testWidgets('the tag tool renames a tag on the selection, merging into one that exists', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (
    tester,
  ) async {
    await pump(tester, (context, ref) => showTagTool(context, ref, assetsOf([101, 102, 103])));
    cloud.bulk
      ..tag(101, 'flod')
      ..tag(102, 'Flod')
      ..tag(104, 'flood');
    await tester.tap(find.text('Open'));
    await frames(tester);
    expect(find.text('Tags of 3 assets'), findsOneWidget);
    await tester.enterText(field('Tag to find').first, 'flod');
    await tester.pump();
    await tester.tap(find.widgetWithText(MamButton, 'Find'));
    await wait(tester, () => find.text('“flod” is on 2 assets').evaluate().isNotEmpty);
    expect(find.text('clip1.mp4'), findsOneWidget);
    expect(find.text('clip2.mp4'), findsOneWidget);
    // Its other spelling is shown.
    expect(find.text('Flod'), findsOneWidget);

    await tester.enterText(field('New tag name').first, 'flood');
    await wait(tester, () => find.textContaining('already exists').evaluate().isNotEmpty);
    expect(find.text('“flood” already exists: the two tags will be merged into one.'), findsOneWidget);
    await tester.tap(find.widgetWithText(MamButton, 'Merge on 2 assets'));
    await frames(tester);
    expect(find.text('Merge “flod” into “flood”?'), findsOneWidget);
    await tester.tap(find.widgetWithText(MamButton, 'Merge tags'));
    await wait(tester, () => find.textContaining('Renamed “flod” to “flood” on 2 assets').evaluate().isNotEmpty);
    expect(cloud.bulk.tagsOf(101), ['flood']);
    expect(cloud.bulk.tagsOf(102), ['flood']);
    expect(cloud.bulk.tagsOf(104), ['flood']);
    await tester.pump(const Duration(seconds: 40)); // toasts end, idle connections close
  });

  testWidgets('the tag tool finds a tag across the library and removes it', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (
    tester,
  ) async {
    await pump(tester, (context, ref) => showTagTool(context, ref, const [], tag: 'news'));
    cloud.bulk
      ..tag(101, 'news')
      ..tag(105, 'breaking news')
      ..tag(106, 'News');
    await tester.tap(find.text('Open'));
    await wait(tester, () => find.text('“news” is on 2 assets').evaluate().isNotEmpty);
    expect(find.text('Tag “news” everywhere'), findsOneWidget);
    // "breaking news" matched the search but is another tag.
    expect(find.text('clip5.mp4'), findsNothing);
    await tester.tap(find.widgetWithText(MamButton, 'Remove from all'));
    await frames(tester);
    await tester.tap(find.widgetWithText(MamButton, 'Remove tag'));
    await wait(tester, () => find.textContaining('Removed “news” from 2 assets').evaluate().isNotEmpty);
    expect(cloud.bulk.tagsOf(101), isEmpty);
    expect(cloud.bulk.tagsOf(106), isEmpty);
    expect(cloud.bulk.tagsOf(105), ['breaking news']);
    // Nothing left: the search says so.
    await tester.tap(find.widgetWithText(MamButton, 'Find'));
    await wait(tester, () => find.text('No asset has the tag “news”.').evaluate().isNotEmpty);
    expect(find.text('No asset has the tag “news”.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 40)); // toasts end, idle connections close
  });

  testWidgets('CSV export reads tags and metadata for each asset and hands the file over', variant: TargetPlatformVariant.only(TargetPlatform.macOS), (
    tester,
  ) async {
    final tmp = Directory.systemTemp.createTempSync('bulk_csv');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmp.path,
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        null,
      ),
    );
    late TestHarness harness;
    await pump(
      tester,
      (context, ref) => openCsvExport(context, ref, title: 'News/Raw', assets: assetsOf([101, 102])),
      mobile: true,
    );
    harness = TestHarness();
    expect(harness, isNotNull);
    cloud.bulk
      ..tag(101, 'flood')
      ..tag(101, 'aerial')
      ..values[102] = {1: 'Sam, Jr'};
    await tester.tap(find.text('Open'));
    final reporter = find.text('Reporter · Story', findRichText: true);
    await wait(tester, () => reporter.evaluate().isNotEmpty);
    expect(find.text('Export 2 assets as CSV'), findsOneWidget);
    expect(find.text('Tags and metadata are read for each asset, which takes a moment for long lists.'), findsOneWidget);
    await tester.tap(reporter);
    await tester.tap(find.text('Link'));
    await tester.pump();
    await tester.tap(find.widgetWithText(MamButton, 'Export'));
    await wait(tester, () => find.text('Export 2 assets as CSV').evaluate().isEmpty);
    expect(find.text('Export 2 assets as CSV'), findsNothing);

    final files = tmp.listSync(recursive: true).whereType<File>().toList();
    expect(files.single.path, endsWith('News Raw ${_today()}.csv'));
    final text = files.single.readAsStringSync();
    final lines = text.split('\r\n');
    // A byte order mark first, for Excel (the decoder drops it).
    expect(files.single.readAsBytesSync().take(3), [0xEF, 0xBB, 0xBF]);
    expect(lines.first.replaceFirst('\ufeff', ''), 'Name,Media ID,Type,Duration,Width,Height,Format,Size (MB),Added,Folder,Tags,Reporter');
    expect(lines[1], 'clip1.mp4,101,Video,,,,,0,,Projects,"flood, aerial",');
    expect(lines[2], 'clip2.mp4,102,Image,,,,,0,,Projects,,"Sam, Jr"');
  });
}

String _today() {
  final d = DateTime.now();
  String two(int n) => '$n'.padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}
