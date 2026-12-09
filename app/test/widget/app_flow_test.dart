import 'dart:io';
import 'dart:async';

import 'package:easy_mam/app/app.dart';
import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:easy_mam/domain/entities/model_descriptor.dart';
import 'package:easy_mam/features/activity/notifications.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:easy_mam/features/script/widgets/insight_panels.dart';
import 'package:easy_mam/features/script/widgets/keywords_panel.dart';
import 'package:easy_mam/features/search/widgets/search_field.dart';
import 'package:easy_mam/features/search/widgets/search_filters.dart';
import 'package:easy_mam/shared/player/mam_player.dart';
import 'package:easy_mam/shared/ui/lucide_icons.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:easy_mam/domain/entities/app_settings.dart';

import '../helpers/fakes.dart';

Future<void> pumpApp(WidgetTester tester, TestHarness h, {String location = '/local'}) async {
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: h.overrides(),
      child: EasyMamApp(initialLocation: location),
    ),
  );
  await tester.pump();
}

/// Let the fake engine's timers run.
Future<void> settle(WidgetTester tester, {int steps = 40}) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));

void main() {
  testWidgets('empty library invites the user to import', (tester) async {
    await pumpApp(tester, TestHarness());
    expect(find.text('Find any moment in your videos'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
    expect(find.text('Library'), findsWidgets);
  });

  testWidgets('imported videos are indexed, then their script is written', (tester) async {
    final h = TestHarness();
    await pumpApp(tester, h);
    await containerOf(tester)
        .read(libraryProvider.notifier)
        .addFiles(['/videos/beach.mp4', '/docs/notes.txt'], depth: AnalysisDepth.quick);
    await tester.pump();
    expect(find.text('beach.mp4'), findsOneWidget);
    await settle(tester);
    final video = h.library.videos.single;
    expect(video.indexedWith, 'fake');
    expect(video.depth, AnalysisDepth.quick);
    expect(video.analyzedDepth, AnalysisDepth.quick);
    expect(video.annotationCount, greaterThan(0));
    expect(find.textContaining('Script · '), findsOneWidget);
  });

  testWidgets('the Script and Keywords tabs show what happens in the video', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')]);
    await pumpApp(tester, h, location: '/local/video/v1');
    await tester.tap(find.text('Script'));
    await settle(tester, steps: 25);
    expect(find.text('No script yet'), findsOneWidget);

    await tester.tap(find.text('Analyze'));
    await settle(tester, steps: 60);
    expect(find.text('A brown horse gallops across an open field at sunset.'), findsWidgets);
    expect(h.library.videos.single.analyzedDepth, AnalysisDepth.standard);

    // Filter chips narrow the script to one kind.
    await tester.tap(find.textContaining(RegExp(r'^Speech \d')));
    await tester.pump();
    expect(find.text('A brown horse gallops across an open field at sunset.'), findsNothing);

    // A keyword leads back to the script, filtered to where it occurs (Keywords may be
    // under "More" in a narrow side panel).
    if (find.text('Keywords').evaluate().isEmpty) {
      await tester.tap(find.text('More'));
      await settle(tester, steps: 25);
    }
    await tester.tap(find.text('Keywords').last);
    await settle(tester, steps: 25);
    final keywordList = find.descendant(of: find.byType(KeywordsPanel), matching: find.byType(ListView));
    await tester.dragUntilVisible(find.text('TEAMS'), keywordList, const Offset(0, -150));
    await tester.ensureVisible(find.textContaining('Manchester United').first);
    await tester.pump();
    await tester.tap(find.textContaining('Manchester United').first);
    await settle(tester, steps: 25);
    await tester.tap(find.textContaining(RegExp(r'^All \d')));
    await tester.pump();
    expect(find.textContaining('scoreboard shows 2-1'), findsWidgets);
    expect(find.text('A brown horse gallops across an open field at sunset.'), findsNothing);
  });

  testWidgets('library search finds moments across videos and opens them', (tester) async {
    final h = TestHarness(
      videos: [
        sampleVideo(indexedWith: 'fake'),
        sampleVideo(id: 'v2', indexedWith: 'fake'),
      ],
    );
    await pumpApp(tester, h);
    final library = containerOf(tester).read(libraryProvider.notifier);
    unawaited(library.analyze('v1'));
    unawaited(library.analyze('v2'));
    await settle(tester, steps: 60);
    await tester.tap(find.text('Browse').first);
    await settle(tester, steps: 25);
    expect(find.byType(SearchFilterPanel), findsOneWidget); // the search page (titles are in the rail)

    await tester.enterText(
      find.descendant(of: find.byType(LibrarySearchField), matching: find.byType(TextField)),
      'someone drinking',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester, steps: 10);
    expect(find.text('Two men drink beer at a crowded bar.'), findsWidgets);
    expect(find.textContaining('Holiday trip v1.mp4'), findsWidgets);
    expect(find.textContaining('Holiday trip v2.mp4'), findsWidgets);

    await tester.tap(find.text('Two men drink beer at a crowded bar.').first);
    await settle(tester, steps: 25);
    expect(find.text('Script'), findsOneWidget); // workspace opened on the script tab
  });

  testWidgets('the Transcript, On screen and People tabs come from the video\'s own analysis', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')]);
    await pumpApp(tester, h, location: '/local/video/v1');
    await tester.tap(find.text('Script'));
    await settle(tester, steps: 25);
    await tester.tap(find.text('Analyze'));
    await settle(tester, steps: 60);

    await tester.tap(find.text('Transcript'));
    await settle(tester, steps: 10);
    expect(find.byType(TranscriptPanel), findsOneWidget);
    expect(find.text('Find in transcript'), findsOneWidget);

    // On screen and People are under "More" in the narrow side panel.
    Future<void> openTab(String name) async {
      if (find.text(name).evaluate().isEmpty) {
        await tester.tap(find.text('More'));
        await settle(tester, steps: 25);
      }
      await tester.tap(find.text(name).last);
      await settle(tester, steps: 25);
    }

    await openTab('On screen');
    expect(find.text('MUN 2-1 LIV'), findsOneWidget);
    await openTab('People');
    expect(find.text('referee in black'), findsOneWidget);
  });

  testWidgets('finished analyses are told in the notification centre', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')]);
    await pumpApp(tester, h);
    await settle(tester, steps: 5);
    unawaited(containerOf(tester).read(libraryProvider.notifier).analyze('v1'));
    await settle(tester, steps: 60);
    expect(containerOf(tester).read(notificationsProvider).unread, greaterThan(0));
    await tester.tap(find.byIcon(LucideIcons.bell));
    await settle(tester, steps: 25);
    expect(find.text('Holiday trip v1.mp4 analysed'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester, steps: 25);
    expect(containerOf(tester).read(notificationsProvider).unread, 0);
  });

  testWidgets('searching a video shows labels and moments', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')]);
    await pumpApp(tester, h, location: '/local/video/v1');
    await tester.pump();
    expect(find.text('Holiday trip v1.mp4'), findsOneWidget);
    expect(find.text('What are you looking for?'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'a dog');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);

    expect(find.text('a dog'), findsWidgets);
    expect(find.textContaining('MOMENTS'), findsOneWidget);
    final labels = h.library.labels['v1']!;
    expect(labels.single.query, 'a dog');
    expect(labels.single.segments, isNotEmpty);

    // Feedback is stored with the label.
    await tester.tap(find.byTooltip('Correct').first);
    await tester.pump();
    expect(h.library.labels['v1']!.single.feedback.values.single, isTrue);
  });

  testWidgets('models page downloads and activates a model', (tester) async {
    final h = TestHarness(settings: _developer);
    await pumpApp(tester, h, location: '/local/models');
    expect(find.text('Frame encoder'), findsOneWidget);
    expect(find.text('SigLIP 2 · Base/16 · 224px'), findsOneWidget);

    final siglipCard = find.ancestor(of: find.text('SigLIP 2 · Base/16 · 224px'), matching: find.byType(Card));
    await tester.tap(find.descendant(of: siglipCard, matching: find.textContaining('Download')));
    await settle(tester, steps: 25);
    expect(h.models.installedDirs.containsKey('siglip2-base-p16-224'), isTrue);
    expect(h.settingsRepo.settings.activeModels[ModelRole.frameEncoder], 'siglip2-base-p16-224');
  });

  testWidgets('settings changes are persisted', (tester) async {
    final h = TestHarness();
    await pumpApp(tester, h, location: '/settings');
    await tester.tap(find.text('Light'));
    await tester.pump();
    expect(h.settingsRepo.settings.themeMode, ThemeMode.light);
    // Reset is with the app's own Storage section (the web's Appearance has none).
    await tester.tap(find.text('Storage').first);
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Reset'));
    await tester.pump();
    // Dark unless chosen otherwise.
    expect(h.settingsRepo.settings.themeMode, ThemeMode.dark);
  });

  testWidgets('memory is given back when the app is hidden, under pressure and on request', (tester) async {
    final h = TestHarness(settings: _developer);
    await pumpApp(tester, h, location: '/settings');
    await settle(tester, steps: 5);
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(h.engine.trims, [1]);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    binding.handleMemoryPressure();
    await tester.pump();
    expect(h.engine.trims, [1, 2]);

    // Settings -> Advanced -> Memory shows live usage and frees memory on request.
    await tester.tap(find.text('Advanced'));
    await settle(tester, steps: 5);
    final free = find.text('Free memory now');
    await tester.dragUntilVisible(free, find.byType(SingleChildScrollView).last, const Offset(0, -200));
    expect(find.text('200 MB of 16.0 GB'), findsOneWidget);
    expect(find.text('Ready'), findsWidgets);
    await tester.ensureVisible(free);
    await tester.pump();
    await tester.tap(free);
    await settle(tester, steps: 5);
    expect(h.engine.trims, [1, 2, 2]);
    expect(find.text('Freed 100 MB'), findsOneWidget);
  });

  testWidgets('existing videos get a proxy; cards show it and can rebuild it', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')]);
    await pumpApp(tester, h);
    await settle(tester, steps: 30); // startup proxy check
    final video = h.library.videos.single;
    expect(video.proxyPath, endsWith('.proxy.mp4'));
    expect(video.proxyHeight, 480);
    expect(video.proxyStatus, 'cached');
    expect(video.analyzedDepth, isNull); // proxy maintenance does not write scripts
    expect(find.byTooltip('P · Proxy ready (480p)'), findsOneWidget); // the card's green P

    await tester.tap(find.byTooltip('More actions'));
    await settle(tester, steps: 25);
    await tester.tap(find.text('Rebuild proxy'));
    await settle(tester, steps: 2);
    expect(find.textContaining('Creating proxy'), findsOneWidget);
    await settle(tester, steps: 30);
    expect(h.engine.indexRequests.last.rebuildProxy, isTrue);
    expect(h.library.videos.single.proxyStatus, 'built');
  });

  testWidgets('the workspace plays the proxy and switches to the original in place', (tester) async {
    final proxy = File('${Directory.systemTemp.path}/emai_widget_test_proxy.mp4')..writeAsBytesSync(const [0]);
    final video = sampleVideo(indexedWith: 'fake')
        .copyWith(proxyPath: () => proxy.path, proxyHeight: 480, proxyStatus: () => 'cached');
    final h = TestHarness(videos: [video]);
    await pumpApp(tester, h, location: '/local/video/v1');
    await settle(tester, steps: 5);
    expect(h.player.opened, proxy.path);
    // The picture's menu: Preview ▸ Proxy 480p / Original.
    await tester.tapAt(tester.getCenter(find.byType(MamPlayer)) - const Offset(0, 100), buttons: kSecondaryButton);
    await settle(tester, steps: 15);
    await tester.tap(find.text('Preview'));
    await settle(tester, steps: 15);
    expect(find.text('Proxy 480p'), findsOneWidget);
    await tester.tap(find.text('Original'));
    await settle(tester, steps: 5);
    expect(h.player.opened, video.path);
  });

  testWidgets('proxy settings are saved and can be applied to the library', (tester) async {
    final h = TestHarness(
      settings: _developer,
      videos: [sampleVideo(indexedWith: 'fake')],
    );
    await pumpApp(tester, h, location: '/settings');
    await settle(tester, steps: 30);
    await tester.tap(find.text('Advanced'));
    await settle(tester, steps: 5);
    final list = find.byType(SingleChildScrollView).last;
    await tester.dragUntilVisible(find.text('Resolution'), list, const Offset(0, -200));
    await tester.ensureVisible(find.text('480p'));
    await settle(tester, steps: 5);
    await tester.tap(find.text('480p'));
    await settle(tester, steps: 25);
    await tester.tap(find.text('720p').last);
    await settle(tester, steps: 25);
    final proxy = (h.settingsRepo.settings.pipeline['indexing'] as Map)['proxy'] as Map;
    expect(proxy['height'], 720);

    await tester.dragUntilVisible(find.text('Apply to all videos'), list, const Offset(0, -200));
    await tester.ensureVisible(find.text('Apply to all videos'));
    await tester.pump();
    final before = h.engine.indexRequests.length;
    await tester.tap(find.text('Apply to all videos'));
    await settle(tester, steps: 30);
    expect(h.engine.indexRequests.length, before + 1);
    expect(find.textContaining('1 proxy'), findsOneWidget);
  });
}

/// Models, engine logs and advanced settings are only shown in developer mode.
const _developer = AppSettings(developerMode: true);
