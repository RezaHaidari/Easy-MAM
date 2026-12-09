import 'dart:async';
import 'dart:io';

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/search/filter_panel.dart';
import 'package:easy_mam/features/people/people_page.dart';
import 'package:easy_mam/features/settings/settings_page.dart';
import 'package:easy_mam/features/settings/widgets/preference_cards.dart';
import 'package:easy_mam/features/settings/widgets/settings_frame.dart';
import 'package:easy_mam/shared/ui/results/results_view.dart';
import 'package:easy_mam/shared/ui/ui.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf;

/// An iPhone 17 (402 × 874 pt) upright: Settings, People and the sheets fit, with no title cut
/// short.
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

  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  Future<void> wait(WidgetTester tester, bool Function() done, {int tries = 150}) async {
    for (var i = 0; i < tries && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Signs in to the fake cloud on the phone and goes to [location].
  Future<void> open(WidgetTester tester, String location, {void Function(FakeCloud)? setUp}) async {
    // An overflow names the widget that made it (the error alone does not say where).
    final report = FlutterError.onError;
    FlutterError.onError = (details) {
      final where = details.toString().split('\n').where((l) => l.contains('file:///lib') || l.contains('/lib/'));
      debugPrint('LAYOUT ${where.take(4).join(' | ')}');
      report?.call(details);
    };
    addTearDown(() => FlutterError.onError = report);
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    setUp?.call(cloud);
    addTearDown(
      () => tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1)); // requests in flight end
        await cloud.close();
      }),
    );
    final h = TestHarness(
      settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false),
      mobile: true,
    );
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await tester.pumpWidget(
      ProviderScope(
        overrides: h.overrides(),
        child: const EasyMamApp(initialLocation: '/library'),
      ),
    );
    await tester.pump();
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);
    await frames(tester);
  }

  Future<void> end(WidgetTester tester) async {
    // Requests still in flight (status refetches) finish before the app and the server go.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(seconds: 2));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(seconds: 20)); // the toasts and idle connections go
  }

  /// Nothing overflowed (the error's details say where, when something did).
  void expectNoError(WidgetTester tester) {
    final error = tester.takeException();
    expect(error, isNull, reason: error is FlutterError ? error.toStringDeep() : '$error');
  }

  /// The text laid out under [of]: none may be cut short (an ellipsis or a clipped line).
  void expectWhole(WidgetTester tester, Finder of, {String? reason}) {
    final paragraphs = [
      for (final e in find.descendant(of: of, matching: find.byType(RichText)).evaluate())
        e.renderObject! as RenderParagraph,
    ];
    expect(paragraphs, isNotEmpty, reason: reason);
    for (final p in paragraphs) {
      expect(p.didExceedMaxLines, isFalse, reason: '${reason ?? ''} "${p.text.toPlainText()}" is cut short');
    }
  }

  /// Every switch is the smaller phone switch.
  void expectSmallSwitches(WidgetTester tester) {
    final switches = find.byType(MamSwitch);
    expect(switches, findsWidgets);
    for (final e in switches.evaluate()) {
      final size = (e.renderObject! as RenderBox).size;
      expect(size.width, lessThanOrEqualTo(48), reason: 'switch $size');
      expect(size.height, lessThanOrEqualTo(32), reason: 'switch $size');
    }
  }

  testWidgets('Settings → Preferences: rows fit, segment and section titles whole, small switches', variant: ios, (
    tester,
  ) async {
    await open(tester, '/settings/preferences');
    await wait(tester, () => find.text('Appearance').evaluate().isNotEmpty);
    expectNoError(tester);

    // Every segmented control shows its titles whole (Theme, Colour by media type …).
    final segmented = find.byWidgetPredicate((w) => w is MamSegmented);
    expect(segmented, findsWidgets);
    for (final e in segmented.evaluate()) {
      expectWhole(tester, find.byWidget(e.widget), reason: 'segmented');
    }
    for (final title in ['Dark', 'Light', 'System', 'Off', 'Subtle', 'Strong']) {
      expect(find.descendant(of: segmented, matching: find.text(title)), findsWidgets, reason: title);
    }

    // A switch row: the label on the left, the switch beside it; labels at most two lines.
    final names = find.text('Names under thumbnails');
    expect(names, findsOneWidget);
    final label = tester.renderObject<RenderParagraph>(find.descendant(of: names, matching: find.byType(RichText)));
    expect(label.textAlign, isNot(TextAlign.end));
    expect(label.size.height, lessThanOrEqualTo(2 * 14 * 1.3 + 1));
    final row = find.ancestor(of: names, matching: find.byType(PrefField));
    final sw = find.descendant(of: row, matching: find.byType(MamSwitch));
    expect(tester.getCenter(sw).dx, greaterThan(tester.getCenter(names).dx));
    expectSmallSwitches(tester);

    // The strip of sections: titles whole.
    final frame = find.byType(SectionFrame<SettingsTab>);
    for (final title in tester.widget<SectionFrame<SettingsTab>>(frame).sections.map((s) => s.label)) {
      expectWhole(tester, find.descendant(of: frame, matching: find.text(title)).first, reason: title);
    }

    // The page scrolls through every card without an overflow.
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -2000));
    await frames(tester);
    expectNoError(tester);
    await end(tester);
  });

  testWidgets('the Members link opens the Members section', variant: ios, (tester) async {
    await open(tester, '/settings/preferences');
    await wait(tester, () => find.text('Appearance').evaluate().isNotEmpty);
    final router = GoRouter.of(tester.element(find.byType(SettingsPage)));
    await wait(tester, () => find.text('Members').evaluate().isNotEmpty);
    await tester.tap(find.descendant(of: find.byType(SectionFrame<SettingsTab>), matching: find.text('Members')));
    await wait(tester, () => router.state.uri.path == '/settings/members');
    await frames(tester);
    expect(tester.widget<SectionFrame<SettingsTab>>(find.byType(SectionFrame<SettingsTab>)).selected, SettingsTab.members);
    expectNoError(tester);
    await end(tester);
  });

  testWidgets(
    'Manage → Users: Invite members opens Settings → Members',
    variant: ios,
    (tester) async {
      await open(tester, '/manage?section=users');
      await wait(tester, () => find.text('Invite members').evaluate().isNotEmpty);
      await tester.tap(find.text('Invite members'));
      await wait(tester, () => find.byType(SettingsPage).evaluate().isNotEmpty);
      await frames(tester);
      expect(GoRouter.of(tester.element(find.byType(SettingsPage))).state.uri.path, '/settings/members');
      expect(
        tester.widget<SectionFrame<SettingsTab>>(find.byType(SectionFrame<SettingsTab>)).selected,
        SettingsTab.members,
      );
      await end(tester);
    },
  );

  testWidgets('People: a one-line title, the photo search as an icon, three whole tabs', variant: ios, (tester) async {
    await open(tester, '/people');
    await wait(tester, () => find.text('Maya Torres').evaluate().isNotEmpty);
    expect(find.byType(PeoplePage), findsOneWidget);
    expectNoError(tester);
    expect(find.byTooltip('Search with a photo'), findsOneWidget);
    expect(find.widgetWithText(MamButton, 'Search with a photo'), findsNothing);
    expect(find.textContaining('Found on screen across the archive'), findsNothing);
    for (final tab in ['To identify', 'Analyse']) {
      expect(find.text(tab), findsOneWidget, reason: tab);
      expectWhole(tester, find.text(tab), reason: tab);
    }
    // Every tab fits the width (none runs off the screen).
    for (final tab in ['People', 'To identify', 'Analyse']) {
      final rect = tester.getRect(find.text(tab).last);
      expect(rect.right, lessThanOrEqualTo(402), reason: tab);
    }
    await tester.tap(find.text('Analyse'));
    await frames(tester);
    expectNoError(tester);
    await end(tester);
  });

  testWidgets('the library’s info and view options sheets, and the search box’s menu', variant: ios, (tester) async {
    // Projects: 75 clips.
    await open(tester, '/library?bin=10');
    await wait(tester, () => find.text('clip1.mp4').evaluate().isNotEmpty);
    await frames(tester);

    // Info: a short title, then the facts as label and value, without leading dots.
    await tester.tap(find.byTooltip('Info'));
    await wait(tester, () => find.byType(ResultsInfo).evaluate().isNotEmpty);
    await frames(tester);
    final info = find.byType(ResultsInfo);
    expect(find.descendant(of: info, matching: find.text('Projects')), findsOneWidget);
    for (final label in ['Results', 'Items', 'Duration', 'Size']) {
      expect(find.descendant(of: info, matching: find.text(label)), findsOneWidget, reason: label);
    }
    expect(find.descendant(of: info, matching: find.text('75')), findsWidgets);
    expect(find.descendant(of: info, matching: find.textContaining(RegExp(r'^·'))), findsNothing);
    expectNoError(tester);
    Navigator.of(tester.element(info)).pop();
    await frames(tester);

    // View: a few short rows, the layout and the actions each one row, no preview panel.
    await tester.tap(find.byTooltip('View'));
    await frames(tester);
    var sheet = find.byType(CupertinoActionSheet);
    expect(sheet, findsOneWidget);
    final rows = find.descendant(of: sheet, matching: find.byType(CupertinoActionSheetAction));
    expect(rows.evaluate().length - 1, lessThanOrEqualTo(6)); // and Cancel
    for (final title in ['Layout: Grid', 'Thumbnail size', 'Names', 'Group by type', 'Actions']) {
      expect(find.descendant(of: sheet, matching: find.text(title)), findsOneWidget, reason: title);
    }
    for (final title in ['Select all', 'Hide preview panel', 'Show preview panel', 'Photo wall']) {
      expect(find.descendant(of: sheet, matching: find.text(title)), findsNothing, reason: title);
    }
    expectWhole(tester, sheet, reason: 'View');
    await tester.tap(find.descendant(of: sheet, matching: find.text('Actions')));
    await frames(tester);
    sheet = find.byType(CupertinoActionSheet);
    expect(find.descendant(of: sheet, matching: find.text('Select all')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.textContaining('Contact sheet of these')), findsOneWidget);
    expectWhole(tester, sheet, reason: 'Actions');
    await tester.tap(find.descendant(of: sheet, matching: find.text('Cancel')));
    await frames(tester);
    expectNoError(tester);

    // Browse's View options, in the View menu (the bar has Filters there): short names,
    // smaller switches, nothing about double-clicks or hovering.
    GoRouter.of(tester.element(find.byType(Navigator).first)).go('/search');
    await frames(tester);
    await wait(tester, () => find.byTooltip('View').evaluate().isNotEmpty);
    await tester.tap(find.byTooltip('View').first);
    await frames(tester);
    sheet = find.byType(CupertinoActionSheet);
    await tester.tap(find.descendant(of: sheet, matching: find.text('View options')));
    await frames(tester);
    expect(find.text('File facts'), findsOneWidget);
    expect(find.text('Double-click opens Quick look'), findsNothing);
    expect(find.text('Play videos when hovering'), findsNothing);
    expect(find.text('All options'), findsOneWidget);
    expectSmallSwitches(tester);
    expectNoError(tester);
    Navigator.of(tester.element(find.text('File facts'))).pop();
    await frames(tester);

    // The search box's menu: short names, a check at visual search, two lines at most.
    final menu = find.byTooltip('Filters: narrow by date, duration, people, tags and more');
    await wait(tester, () => menu.evaluate().isNotEmpty);
    await tester.tap(menu.first);
    await frames(tester);
    sheet = find.byType(CupertinoActionSheet);
    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Filters')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Visual search')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Search by image or video')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.textContaining('describing')), findsNothing);
    expectWhole(tester, sheet, reason: 'action sheet');
    expectNoError(tester);
    await tester.tap(find.descendant(of: sheet, matching: find.text('Cancel')));
    await frames(tester);

    // Filters in the results bar: a sheet from the bottom, every section folded, a picked
    // value shown on its folded header and counted on the button; Reset beside the results.
    await tester.tap(find.widgetWithText(MamButton, 'Filters'));
    await frames(tester);
    final panel = find.byType(CloudFilterPanel);
    expect(panel, findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('Duration')), findsOneWidget);
    expect(find.text('Under 30 s'), findsNothing);
    expect(find.text('Asset name'), findsNothing); // labels sit inside the fields
    await tester.tap(find.descendant(of: panel, matching: find.text('Duration')));
    await frames(tester);
    await tester.tap(find.text('2 – 10 min'));
    await frames(tester);
    await tester.tap(find.descendant(of: panel, matching: find.text('Duration')));
    await frames(tester);
    expect(find.descendant(of: panel, matching: find.text('2 – 10 min')), findsOneWidget);
    expect(find.text('Under 30 s'), findsNothing);
    expect(find.widgetWithText(MamButton, 'Filters · 1'), findsOneWidget);
    await tester.tap(find.widgetWithText(MamButton, 'Reset'));
    await frames(tester);
    expect(find.descendant(of: panel, matching: find.text('2 – 10 min')), findsNothing);
    expectNoError(tester);
    Navigator.of(tester.element(panel)).pop();
    await frames(tester);
    await end(tester);
  });
}
