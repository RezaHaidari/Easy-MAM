import 'dart:async';
import 'dart:io';

import 'package:easy_mam/data/cloud/cloud_client.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:easy_mam/features/cloud/cloud_search.dart';
import 'package:easy_mam/features/cloud/cloud_search_page.dart';
import 'package:easy_mam/features/cloud/cloud_sign_in.dart';
import 'package:easy_mam/features/cloud/search/filter_layout.dart';
import 'package:easy_mam/features/cloud/search/match_results.dart';
import 'package:easy_mam/features/cloud/search/media_search.dart';
import 'package:easy_mam/features/cloud/search/search_home.dart';
import 'package:easy_mam/features/cloud/search/search_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;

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

  /// Signed in to the fake cloud, on [location].
  Future<ProviderContainer> start(WidgetTester tester, {void Function(FakeCloud)? setup}) async {
    await tester.runAsync(() async => cloud = await FakeCloud.start());
    setup?.call(cloud);
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url, localAi: false, localProcessing: false));
    h.platform.onAuthenticate = (_) async => '${CloudSignIn.appCallback}?code=good-code';
    await pumpApp(tester, h);
    final c = containerOf(tester);
    await wait(tester, () => c.read(cloudAccountProvider).phase == CloudPhase.signedOut);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await wait(tester, () => c.read(cloudAccountProvider).signedIn);
    return c;
  }

  /// The app gone, and its connections closed, before the server stops.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // Calls still under way finish, then their idle connections close.
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(seconds: 20));
    await tester.runAsync(cloud.close);
  }

  void go(WidgetTester tester, String location) =>
      GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);

  testWidgets(
    'the start page searches; the panel filters, can be arranged, and a search can be saved',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      final c = await start(tester);
      // As the web, the search page is the start page until another layout is chosen.
      expect(c.read(homeLayoutProvider), HomeLayout.search);
      c.read(homeLayoutProvider.notifier).set(HomeLayout.classic);
      go(tester, '/search');
      await wait(tester, () => find.byType(HeroSearch).evaluate().isNotEmpty);
      // The start page: the large box, media types the library has, the advanced search.
      expect(find.byType(SearchHome), findsOneWidget);
      expect(find.text('Advanced search'), findsOneWidget);
      await wait(tester, () => find.text('Photos').evaluate().isNotEmpty);
      expect(find.text('Everything'), findsOneWidget);
      expect(find.text('Video'), findsWidgets);

      // Words in the large box, Enter: the search page with what matches (text search).
      await tester.enterText(find.byType(TextField).last, 'clip7');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await wait(tester, () => find.text('clip75.mp4').evaluate().isNotEmpty);
      expect(cloud.textSearches.last, 'clip7');
      expect(find.byType(CloudTextSearch), findsOneWidget);
      expect(find.byType(CloudFilterPanel), findsOneWidget);
      expect(c.read(searchLibraryProvider).recent.first, 'q=clip7');

      // A media tab: the structured search, the words matched against names.
      await tester.tap(find.descendant(of: find.byType(CloudTextSearch), matching: find.text('Video')).first);
      await wait(tester, () => cloud.searches.isNotEmpty && cloud.searches.last['asset_name'] == 'clip7');
      expect(cloud.searches.last, {'asset_name': 'clip7', 'type': 'Video'});
      expect(find.text('Text matches names'), findsOneWidget);

      // A filter of the panel shows as a chip; Clear all removes it.
      final panel = find.byType(CloudFilterPanel);
      final week = find.descendant(of: panel, matching: find.text('Last 7 days'));
      await tester.scrollUntilVisible(
        week,
        200,
        scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)).first,
      );
      await tester.tap(week);
      await wait(tester, () => cloud.searches.last.containsKey('create_date_min'));
      expect(find.text('Created'), findsOneWidget);
      await tester.tap(find.text('Clear all'));
      await wait(tester, () => !cloud.searches.last.containsKey('create_date_min'));
      expect(cloud.searches.last['type'], 'Video');

      // Customize: hide a section, add it back from Add filter.
      await tester.tap(find.byTooltip('Reorder, hide or show filters'));
      await tester.pump();
      expect(find.text('Customize filters'), findsOneWidget);
      await tester.tap(find.byTooltip('Hide Duration'));
      await tester.pump();
      expect(c.read(filterLayoutProvider).hidden, ['duration']);
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(find.descendant(of: panel, matching: find.text('Duration')), findsNothing);
      expect(find.text('1 hidden'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Add filter'),
        200,
        scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)).first,
      );
      await tester.tap(find.text('Add filter'));
      await settle(tester, steps: 20);
      await tester.tap(find.text('Duration').last);
      await settle(tester, steps: 20);
      expect(c.read(filterLayoutProvider).hidden, isEmpty);
      // Reordering (as a drag or ⌥↑ / ⌥↓ does) is kept.
      c.read(filterLayoutProvider.notifier).move('state', 'text');
      expect(c.read(filterLayoutProvider).order.first, 'state');

      // A metadata group of the schema is a section; its field filters by value.
      await wait(tester, () => find.descendant(of: panel, matching: find.text('Story')).evaluate().isNotEmpty);
      await tester.scrollUntilVisible(
        find.descendant(of: panel, matching: find.text('Story')),
        200,
        scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)).first,
      );
      await tester.tap(find.descendant(of: panel, matching: find.text('Story')));
      await tester.pump();
      final reporter = find.descendant(
        of: find.ancestor(of: find.text('Reporter'), matching: find.byType(Column)).first,
        matching: find.byType(EditableText),
      );
      await tester.enterText(reporter, 'Ana');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await wait(tester, () => cloud.searches.last.containsKey('userdefined_filter_list'));
      expect(cloud.searches.last['userdefined_filter_list'], [
        {'id_metadata_group_relation': 1, 'metatype': 4, 'value1': 'Ana'},
      ]);

      // Save search, with a name.
      await tester.tap(find.text('Save search'));
      await settle(tester, steps: 20);
      await tester.enterText(find.byType(TextField).last, 'Ana’s clips');
      await tester.tap(find.text('Save'));
      await settle(tester, steps: 20);
      final saved = c.read(searchLibraryProvider).saved.single;
      expect(saved.name, 'Ana’s clips');
      expect(SearchState.parse(saved.query).meta, {'1': 'Ana'});

      // Sort is applied to what was found, without asking again.
      final asked = cloud.searches.length;
      unawaited(c.read(cloudSearchProvider.notifier).update((s) => s.copyWith(sort: SortKey.nameDesc), replace: true));
      await settle(tester, steps: 5);
      expect(c.read(cloudSearchProvider).search.sort, SortKey.nameDesc);
      expect(cloud.searches.length, asked);
      await finish(tester);
    },
  );

  testWidgets(
    'find by media lists the matching assets and compares each match',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      final c = await start(
        tester,
        setup: (cloud) => cloud
          ..fingerprinting = true
          ..storageMode = 'SharedPath',
      );
      await wait(tester, () => c.read(mediaEngineProvider) != null);
      expect(c.read(mediaEngineProvider), MediaEngine.fingerprint);
      unawaited(
        c
            .read(mediaSearchProvider.notifier)
            .byAsset(const CloudAsset(id: 101, name: 'clip1.mp4', kind: CloudMediaKind.video)),
      );
      go(tester, '/search?fp=1');
      await wait(tester, () => c.read(mediaSearchProvider).stage == MediaStage.done);
      await tester.pump();
      expect(find.byType(MatchResults), findsOneWidget);
      expect(cloud.fingerprintSearches.single.$1, 'fingerprintSearchByAsset');
      expect(cloud.fingerprintSearches.single.$2['minimumMatchPercent'], '70');
      expect(find.text('Assets containing “clip1.mp4”'), findsOneWidget);
      expect(find.byKey(const ValueKey('match-summary')), findsOneWidget);
      expect(find.text('2 assets'), findsOneWidget);
      expect(find.text('92% · Strong'), findsOneWidget);
      expect(find.text('Matches in this asset'), findsOneWidget);

      // A higher threshold searches again.
      unawaited(c.read(mediaSearchProvider.notifier).rerun(90));
      await wait(
        tester,
        () => cloud.fingerprintSearches.length == 2 && c.read(mediaSearchProvider).stage == MediaStage.done,
      );
      expect(cloud.fingerprintSearches.last.$2['minimumMatchPercent'], '90');
      expect(c.read(mediaSearchProvider).items.where((m) => m.segments.isNotEmpty).length, 1);
      await finish(tester);
    },
  );
}
