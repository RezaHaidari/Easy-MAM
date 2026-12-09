import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_capabilities.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/widgets/cloud_publish.dart' show socialPublishingProvider;
import 'package:easy_mam/features/manage/manage_page.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import '../screens/screens_test.dart' show loadScreenFonts;

/// Manage on an iPhone (402 × 874 pt): every section fits, lists its items full width and
/// opens one on a page of its own.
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
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// With SCREENS=1: the window as build/screens/phone-manage-[name].png.
  Future<void> shot(WidgetTester tester, String name) async {
    if (Platform.environment['SCREENS'] != '1') return;
    await tester.runAsync(() async {
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('build/screens').createSync(recursive: true);
      File('build/screens/phone-manage-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// ManagePage on a signed-in iPhone, opened at [section].
  Future<void> pump(WidgetTester tester, ManageSection section, {bool every = false}) async {
    if (Platform.environment['SCREENS'] == '1') await tester.runAsync(loadScreenFonts);
    MamLayout.phone = true;
    addTearDown(() => MamLayout.phone = !isDesktopPlatform);
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    addTearDown(
      () => tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1)); // requests in flight end
        await cloud.close();
      }),
    );
    final h = TestHarness(
      settings: AppSettings(cloudServer: cloud.url),
      mobile: true,
      // [every]: the sections only some servers and builds offer too.
      extraOverrides: [
        if (every) socialPublishingProvider.overrideWithValue(true),
        if (every) apiTokensAvailableProvider.overrideWithValue(true),
      ],
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await tester.pumpWidget(
      ProviderScope(
        overrides: h.overrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ManagePage(initial: section)),
        ),
      ),
    );
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.runAsync(() => c.read(cloudAccountProvider.notifier).signIn());
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    expect(c.read(cloudAccountProvider).signedIn, isTrue);
    await frames(tester);
  }

  Finder inManage(Finder f) => find.descendant(of: find.byType(ManagePage), matching: f);

  /// No layout errors (overflow stripes) were reported.
  void fits(WidgetTester tester, String where) {
    expect(tester.takeException(), isNull, reason: where);
  }

  /// [item] is listed; tapping it opens its page (showing [shows]), where [then] runs, and
  /// Back returns to the list.
  Future<void> opens(
    WidgetTester tester,
    String item, {
    required String shows,
    String? name,
    Future<void> Function()? then,
  }) async {
    await wait(tester, () => inManage(find.text(item)).evaluate().isNotEmpty);
    expect(inManage(find.text(item)), findsWidgets);
    fits(tester, 'the list of $item');
    if (name != null) await shot(tester, '$name-list');
    await tester.tap(inManage(find.text(item)).first);
    await frames(tester);
    await wait(tester, () => find.text(shows).evaluate().isNotEmpty);
    expect(find.text(shows), findsWidgets);
    fits(tester, 'the page of $item');
    if (name != null) await shot(tester, '$name-page');
    await then?.call();
    fits(tester, 'the page of $item, used');
    await tester.tap(find.byTooltip('Back'));
    await frames(tester);
    expect(find.text(shows), findsNothing);
  }

  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  testWidgets('Groups list full width and open a group with its members', variant: ios, (tester) async {
    await pump(tester, ManageSection.groups);
    expect(find.text('Teams that share the same access.'), findsNothing); // no section header
    await opens(
      tester,
      'Editors',
      shows: 'Members',
      name: 'groups',
      then: () async {
        // Add a member: the choices in the system's sheet.
        await wait(tester, () => find.text('Sam').evaluate().isNotEmpty);
        await tester.tap(find.text('Add a member'));
        await frames(tester);
        await tester.tap(find.text('Reza H').last);
        await wait(tester, () => cloud.memberships.contains((1, 1)));
        expect(cloud.memberships, contains((1, 1)));
      },
    );
    // + New opens a page to create one.
    await tester.tap(find.byTooltip('New group'));
    await frames(tester);
    await tester.enterText(find.byType(TextField).last, 'Producers');
    await tester.tap(find.text('Create'));
    await wait(tester, () => cloud.groups.any((g) => g['groupName'] == 'Producers'));
    await wait(tester, () => inManage(find.text('Producers')).evaluate().isNotEmpty);
    expect(inManage(find.text('Producers')), findsOneWidget);
    fits(tester, 'after creating a group');
    await tester.pump(const Duration(seconds: 10)); // the toasts go
  });

  testWidgets('Users list and open', variant: ios, (tester) async {
    await pump(tester, ManageSection.users);
    await opens(tester, 'Sam', shows: 'Administrator', name: 'users');
    expect(inManage(find.text('sam@example.com')), findsOneWidget); // the line under the name
  });

  testWidgets('Permissions: the picker full width, then who has access', variant: ios, (tester) async {
    await pump(tester, ManageSection.permissions);
    expect(find.text('Applies everywhere in the project unless a folder grants its own access.'), findsNothing);
    await shot(tester, 'permissions');
    await opens(
      tester,
      'Editors',
      shows: 'Download proxy',
      name: 'permissions',
      then: () async {
        await tester.tap(find.bySemanticsLabel('Delete: Editors'));
        await wait(tester, () => cloud.grants.first['canDelete'] == true);
        expect(cloud.grants.first['canRead'], isTrue);
      },
    );
  });

  testWidgets('Metadata fields and groups list and open', variant: ios, (tester) async {
    await pump(tester, ManageSection.metadata);
    await opens(
      tester,
      'Desk',
      shows: 'Sport',
      name: 'fields',
      then: () async {
        await tester.enterText(find.bySemanticsLabel('New choice').last, 'Weather');
        await tester.tap(find.byTooltip('Add choice'));
        await wait(tester, () => cloud.metaItems[2]!.contains('Weather'));
        await wait(tester, () => find.text('Weather').evaluate().length == 1, tries: 20); // the field is cleared
        expect(find.text('Weather'), findsOneWidget);
      },
    );
    await tester.tap(inManage(find.text('Groups')).last);
    await frames(tester);
    await opens(
      tester,
      'Story',
      shows: 'Used for',
      name: 'metagroups',
      then: () async {
        // Its field, and the others to add.
        await wait(tester, () => find.text('Desk').evaluate().isNotEmpty);
        expect(find.text('Reporter'), findsWidgets);
        expect(find.byTooltip('Add Desk'), findsOneWidget);
      },
    );
    fits(tester, 'metadata groups');
  });

  testWidgets('Formats list and open', variant: ios, (tester) async {
    await pump(tester, ManageSection.formats);
    await opens(tester, '.mp4', shows: 'MPEG-4', name: 'formats');
  });

  testWidgets('Transcode presets list and open', variant: ios, (tester) async {
    await pump(tester, ManageSection.presets);
    await opens(tester, 'H.264 1080p', shows: 'Preset XML', name: 'presets');
  });

  testWidgets('Overview and Shared links fit, and the tabs move between sections', variant: ios, (tester) async {
    await pump(tester, ManageSection.overview, every: true);
    await wait(tester, () => inManage(find.text('Project setup')).evaluate().isNotEmpty);
    await frames(tester);
    fits(tester, 'overview');
    await shot(tester, 'overview');
    // The strip scrolls sideways; short names (Presets, Links), none cut short.
    final links = inManage(find.text('Links'));
    await tester.ensureVisible(links);
    await frames(tester);
    await tester.tap(links);
    await frames(tester);
    fits(tester, 'shared links');
    await shot(tester, 'links');
    for (final name in ['Social', 'AI & API']) {
      final tab = inManage(find.text(name));
      await tester.ensureVisible(tab);
      await frames(tester);
      await tester.tap(tab);
      await frames(tester);
      fits(tester, name);
      await shot(tester, name == 'Social' ? 'social' : 'ai');
    }
    final presets = inManage(find.text('Presets'));
    await tester.ensureVisible(presets);
    await frames(tester);
    await tester.tap(presets);
    await wait(tester, () => inManage(find.text('H.264 1080p')).evaluate().isNotEmpty);
    fits(tester, 'presets from the tabs');
    await tester.pump(const Duration(seconds: 5));
  });
}
