import 'dart:async';

import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/widgets/mark_batch_trims.dart';
import 'package:easy_mam/features/workspace/playback_clock.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:easy_mam/shared/player/asset_timeline.dart';
import 'package:easy_mam/shared/player/logging.dart';
import 'package:easy_mam/shared/player/mam_player.dart';
import 'package:easy_mam/shared/player/timecode.dart';
import 'package:easy_mam/shared/widgets/menu_entries.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// The web's tests/unit/timecode.test.ts, and the timeline's and logging's own rules.
void main() {
  group('timecode', () {
    test('formats SMPTE non-drop timecode', () {
      expect(toTimecode(0, 25), '00:00:00:00');
      expect(toTimecode(3661.48, 25), '01:01:01:12');
      expect(toTimecode(59.999, 25), '00:01:00:00');
      expect(msToTimecode(1500, 50), '00:00:01:25');
      expect(toTimecode(1 / 29.97, 29.97), '00:00:00:01');
      expect(toTimecode(double.nan), '--:--:--:--');
      expect(toTimecode(-1, 25), '-00:00:01:00');
    });

    test('parses the common entry forms', () {
      expect(readTimecode('01:00:00:12', 25), closeTo(3600.48, 1e-9));
      expect(readTimecode('00:00:00:25', 25), isNull);
      expect(readTimecode('1:30'), 90);
      expect(readTimecode('00:01:02.5'), 62.5);
      expect(readTimecode('90s'), 90);
      expect(readTimecode('abc'), isNull);
    });

    test('normalises rates and snaps to frames', () {
      expect(normalizeFps(0), 25);
      expect(normalizeFps(1000), 25);
      expect(normalizeFps(25000), 25);
      expect(normalizeFps(29970), closeTo(29.97, 1e-9));
      expect(normalizeFps(50000), 50);
      expect(fpsLabel(29970), '29.97');
      expect(toTimecode(1, 50000), '00:00:01:00');
      expect(snapToFrame(1.013, 25), 1);
      expect(fpsLabel(29.97), '29.97');
      expect(fpsLabel(25), '25');
      expect(fpsLabel(23.976), '23.976');
    });

    test('prints short durations for thumbnails', () {
      expect(shortDuration(42000), '0:42');
      expect(shortDuration(3753000), '1:02:33');
      expect(shortDuration(0), '');
    });

    test('trimRange puts in and out on whole frames, swaps, refuses one frame', () {
      expect(trimRange(1.013, 4.987, 25), (inS: 1.0, outS: 5.0));
      expect(trimRange(6, 2, 25), (inS: 2.0, outS: 6.0));
      expect(trimRange(3.001, 3.01, 25), isNull);
      expect(trimRange(-0.4, 1, 25), (inS: 0.0, outS: 1.0));
      final r = trimRange(10, 10 + 1 / 29.97, 29.97)!;
      expect(((r.outS - r.inS) * 29.97).round(), 1);
    });

    test('fittedRect places the picture inside the letterbox', () {
      final r = fittedRect(const Size(400, 400), const Size(1920, 1080));
      expect(r.width, 400);
      expect(r.height, closeTo(225, 1e-9));
      expect(r.top, closeTo(87.5, 1e-9));
      expect(fittedRect(const Size(400, 300), Size.zero), const Rect.fromLTWH(0, 0, 400, 300));
    });
  });

  group('timeline rows', () {
    (double, double) span((double, double) r) => r;

    test('overlapping items stack; touching ones share a row', () {
      final p = packTimelineRows<(double, double)>([(0, 10), (5, 15), (10, 20), (12, 14)], span, 0);
      expect(p.rows, 3);
      expect([for (final x in p.placed) x.row], [0, 1, 0, 2]);
    });

    test('the gap keeps room after each item', () {
      final p = packTimelineRows<(double, double)>([(0, 10), (11, 20)], span, 2);
      expect(p.rows, 2);
    });

    test('past the last row an item goes where a row frees up first', () {
      final p = packTimelineRows<(double, double)>([(0, 30), (0, 10), (0, 20), (5, 6)], span, 0, maxRows: 3);
      expect(p.rows, 3);
      // Row 1 (ends at 10) frees up first.
      expect(p.placed.last.row, 1);
    });

    test('items are placed in time order, ties in the order given', () {
      final p = packTimelineRows<(double, double)>([(20, 30), (0, 5), (0, 1)], span, 0);
      expect([for (final x in p.placed) x.item], [(0, 5), (0, 1), (20, 30)]);
      expect(packTimelineRows<(double, double)>(const [], span, 0).rows, 1);
    });

    test('row heights follow the web', () {
      expect(timelineMarkersHeight(1), 28);
      expect(timelineMarkersHeight(3), 66);
      expect(timelineTrimsHeight(1), 32);
      expect(timelineTrimsHeight(2), 60);
      expect(timelineLaneHeight(1), 32);
      expect(timelineLaneHeight(4), 64);
      expect(timelineTickStep(10), 10);
      expect(timelineTickStep(1000), 0.2);
    });
  });

  group('batch trims', () {
    test('ranges closer than a second merge; empty ones drop', () {
      expect(mergeRanges([(start: 6, end: 8), (start: 0, end: 2), (start: 2.5, end: 4), (start: 9, end: 9)]), [
        (start: 0.0, end: 4.0),
        (start: 6.0, end: 8.0),
      ]);
      expect(trimName('  Hello\n  world  '), 'Hello world');
      expect(trimName('x' * 50), '${'x' * 39}…');
    });
  });

  group('logging', () {
    Future<BuildContext> pumpContext(WidgetTester tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ctx = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      return ctx;
    }

    testWidgets('in and out land on frames; an out before the in swaps; one frame is refused', (tester) async {
      final context = await pumpContext(tester);
      final notices = <LoggingNotice>[];
      final log = AssetLogging(
        canEdit: true,
        save: (_) async => null,
        marks: () => const [],
        say: (_) {},
        notify: notices.add,
        fps: () => 25,
      );
      addTearDown(log.dispose);
      log.markIn(1.013);
      expect(log.inPoint, 1);
      log.markOut(context, 0.48);
      expect((log.inPoint, log.outPoint), (0.48, 1.0));
      expect(log.quick?.trim, isTrue);
      final seq = log.quick!.seq;
      // Moving the out keeps the same bar (the name typed so far).
      log.moveOut(2.01);
      expect(log.quick!.seq, seq);
      expect(log.quick!.outS, 2);
      log.clearMarks();
      expect(log.quick, isNull);
      log
        ..markIn(3)
        ..markOut(context, 3.01);
      expect(notices.single.tone, LoggingTone.warning);
      expect(notices.single.title, 'In and out are on the same frame');
      expect(log.quick, isNull);
    });

    testWidgets('a save shows saving, then slow, and clears in and out when done', (tester) async {
      final context = await pumpContext(tester);
      final done = Completer<String?>();
      final saved = <CloudMark>[];
      final notices = <LoggingNotice>[];
      final log = AssetLogging(
        canEdit: true,
        save: (m) {
          saved.add(m);
          return done.future;
        },
        marks: () => const [CloudMark(id: 1, name: 'A', start: 0, end: 1)],
        say: (_) {},
        notify: notices.add,
        fps: () => 25,
      );
      addTearDown(log.dispose);
      log
        ..markIn(1)
        ..markOut(context, 4);
      unawaited(log.saveQuick(context, ''));
      expect(log.saveState?.phase, SavePhase.saving);
      expect(log.busy, isTrue);
      // A second Enter while it saves is ignored.
      unawaited(log.saveQuick(context, ''));
      expect(saved, hasLength(1));
      expect(saved.single.name, 'Trim 2');
      await tester.pump(const Duration(seconds: 3));
      expect(log.saveState?.phase, SavePhase.slow);
      done.complete(null);
      await tester.pump();
      expect(log.saveState, isNull);
      expect(log.quick, isNull);
      expect((log.inPoint, log.outPoint), (null, null));
      expect(notices.single.tone, LoggingTone.success);
      expect(notices.single.description, '00:00:01:00 → 00:00:04:00');
    });

    testWidgets('the added toast offers Undo, which deletes the mark just saved', (tester) async {
      final context = await pumpContext(tester);
      final notices = <LoggingNotice>[];
      final removed = <CloudMark>[];
      var marks = const <CloudMark>[];
      final log = AssetLogging(
        canEdit: true,
        // The saved trim comes back from the server with its id.
        save: (m) async {
          marks = [const CloudMark(id: 3, name: 'Goal', start: 1, end: 2.5), CloudMark(id: 9, name: m.name, start: m.start, end: m.end)];
          return null;
        },
        remove: (m) async {
          removed.add(m);
          return 'Server down';
        },
        marks: () => marks,
        say: (_) {},
        notify: notices.add,
        fps: () => 25,
      );
      addTearDown(log.dispose);
      log
        ..markIn(1)
        ..markOut(context, 4);
      await log.saveQuick(context, 'Goal');
      expect(notices.single.actionLabel, 'Undo');
      notices.single.onAction!();
      await tester.pump();
      expect(removed.single.id, 9);
      expect(notices.last.tone, LoggingTone.error);
      expect(notices.last.title, 'Could not undo');
      expect(notices.last.description, 'Server down');
    });

    testWidgets('a failed save keeps the bar, its name and says why', (tester) async {
      final context = await pumpContext(tester);
      final notices = <LoggingNotice>[];
      final log = AssetLogging(
        canEdit: true,
        save: (_) async => 'Server down',
        marks: () => const [],
        say: (_) {},
        notify: notices.add,
      );
      addTearDown(log.dispose);
      log.addMarker(2);
      await log.saveQuick(context, 'Goal');
      expect(log.quick, isNotNull);
      expect(log.saveState?.phase, SavePhase.failed);
      expect(log.saveState?.message, 'Server down');
      expect(log.busy, isFalse);
      expect(notices, isEmpty);
      // Closed while it was saving: a toast with a way back to the bar and the name.
      final slow = Completer<String?>();
      final log2 = AssetLogging(canEdit: true, save: (_) => slow.future, marks: () => const [], say: (_) {}, notify: notices.add);
      addTearDown(log2.dispose);
      log2.addMarker(2);
      unawaited(log2.saveQuick(context, 'Goal'));
      log2.close();
      slow.complete('Server down');
      await tester.pump();
      expect(notices.single.tone, LoggingTone.error);
      expect(notices.single.title, 'The marker “Goal” was not saved');
      notices.single.onAction!();
      expect(log2.quick?.name, 'Goal');
    });

    testWidgets('the bar shows the save state and the failure line', (tester) async {
      final player = FakeMediaPlayer();
      final clock = PlaybackClock(player, vsync: const TestVSync(), duration: 300);
      addTearDown(clock.dispose);
      tester.view.physicalSize = const Size(1200, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget bar(SaveState? state) => MaterialApp(
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: MamPlayer(
            player: player,
            clock: clock,
            duration: 300,
            fps: 25,
            overlay: QuickMarkBar(
              mark: const QuickMark(trim: true, inS: 1, outS: 3, seq: 1),
              fps: 25,
              marks: const [],
              state: state,
              onSave: (_) {},
              onSaveShare: (_) {},
              onCancel: () {},
            ),
          ),
        ),
      );
      await tester.pumpWidget(bar(const SaveState(1, SavePhase.slow)));
      await tester.pump();
      expect(find.text('Saving'), findsOneWidget);
      expect(find.textContaining('the server is slow'), findsOneWidget);
      expect(find.text('Save & share'), findsOneWidget);
      await tester.pumpWidget(bar(const SaveState(1, SavePhase.failed, 'Server down')));
      await tester.pump();
      expect(find.text('Try again'), findsOneWidget);
      expect(find.textContaining('The trim was not saved. Server down'), findsOneWidget);
    });
  });

  testWidgets('the timeline: stacked marks, the overlap picker and the right-click submenus', (tester) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final time = ValueNotifier<double>(0);
    addTearDown(time.dispose);
    final selected = <int>[];
    final picked = <String>[];
    // Two trims and two lane items on top of each other at 10 s.
    const marks = [
      CloudMark(id: 1, name: 'One', start: 10, end: 20),
      CloudMark(id: 2, name: 'Two', start: 12, end: 22),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: AssetTimeline(
              duration: 100,
              fps: 25,
              time: time,
              marks: marks,
              inPoint: null,
              outPoint: null,
              onSeek: (_) {},
              onSelectMark: (m) => selected.add(m.id),
              onSelectItem: (lane, item) => picked.add('$lane:${item.id}'),
              markMenu: (m) => [MenuItem(label: 'probe ${m.name}')],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // The trims overlap, so they take two rows (both visible, each its own click).
    final one = tester.getRect(find.text('One'));
    final two = tester.getRect(find.text('Two'));
    expect(two.top, greaterThan(one.top));
    await tester.tapAt(two.center);
    await tester.pump(const Duration(milliseconds: 400));
    expect(selected, [2]);
    // Right-click on a trim: its own menu.
    await tester.tapAt(one.center, buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('probe One'), findsOneWidget);
  });
}
