import 'dart:async';

import 'package:easy_mam/features/script/widgets/script_view.dart';
import 'package:easy_mam/features/workspace/playback_clock.dart';
import 'package:easy_mam/shared/widgets/masonry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import '../widget/app_flow_test.dart' show pumpApp, settle;

/// A player whose seeks take a while, like mpv on long-GOP video.
class _SlowPlayer extends FakeMediaPlayer {
  final seeks = <(Duration, bool)>[];
  final _gates = <Completer<void>>[];

  @override
  Future<void> seek(Duration position, {bool fast = false}) {
    seeks.add((position, fast));
    final gate = Completer<void>();
    _gates.add(gate);
    return gate.future;
  }

  void finishSeek() => _gates.removeAt(0).complete();
}

/// A player whose position reports the test sends by hand.
class _ReportingPlayer extends FakeMediaPlayer {
  final _reports = StreamController<Duration>.broadcast(sync: true);

  void report(Duration d) => _reports.add(d);

  @override
  Stream<Duration> get positionStream => _reports.stream;

  @override
  Future<void> seek(Duration position, {bool fast = false}) async {}
}

void main() {
  test('scrubbing never queues up seeks: only the latest target is sent', () async {
    final player = _SlowPlayer();
    final clock = PlaybackClock(player, vsync: const TestVSync(), duration: 60);
    addTearDown(clock.dispose);

    clock.beginScrub();
    for (var t = 1.0; t <= 10; t++) {
      clock.scrubTo(t);
    }
    expect(clock.position.value, 10); // the playhead follows the pointer at once
    expect(player.seeks, [(const Duration(seconds: 1), true)]); // one in flight, the rest coalesced
    player.finishSeek();
    await Future<void>.delayed(Duration.zero);
    expect(player.seeks.last, (const Duration(seconds: 10), true));

    clock.endScrub();
    player.finishSeek();
    await Future<void>.delayed(Duration.zero);
    expect(player.seeks.last, (const Duration(seconds: 10), false)); // exact seek where the drag ended
  });

  test('reports from before a seek do not pull the playhead back', () async {
    final player = _ReportingPlayer();
    final clock = PlaybackClock(player, vsync: const TestVSync(), duration: 60);
    addTearDown(clock.dispose);

    clock.seek(30);
    player.report(const Duration(seconds: 2)); // mpv still reports the old position for a moment
    await Future<void>.delayed(Duration.zero);
    expect(clock.position.value, 30);

    player.report(const Duration(milliseconds: 30100)); // the seek has landed
    await Future<void>.delayed(Duration.zero);
    expect(clock.position.value, closeTo(30.1, 1e-9));
  });

  testWidgets('settings use one, two or three columns by width', (tester) async {
    expect(MasonryColumns.columnsFor(700), 1);
    expect(MasonryColumns.columnsFor(1100), 2);
    expect(MasonryColumns.columnsFor(1700), 3);
    expect(MasonryColumns.columnsFor(3000), 3);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 620,
            child: MasonryColumns(
              columns: 2,
              spacing: 20,
              runSpacing: 10,
              children: [SizedBox(height: 300), SizedBox(height: 100), SizedBox(height: 100), SizedBox(height: 50)],
            ),
          ),
        ),
      ),
    );
    Offset at(int i) => tester.getTopLeft(find.byType(SizedBox).at(i + 1));
    expect(at(0), Offset.zero);
    expect(at(1), const Offset(320, 0)); // right column
    expect(at(2), const Offset(320, 110)); // right column is still the shorter one
    expect(at(3), const Offset(320, 220));
  });

  testWidgets('the script highlights what plays and follows the playhead', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')]);
    await pumpApp(tester, h, location: '/local/video/v1');
    await tester.tap(find.text('Script'));
    await settle(tester, steps: 25);
    await tester.tap(find.text('Analyze'));
    await settle(tester, steps: 60);

    List<ScriptEntry> active() =>
        tester.widgetList<ScriptEntry>(find.byType(ScriptEntry)).where((e) => e.active).toList();

    // Playback reaches 2:30: the scene playing then is highlighted and scrolled into view.
    await h.player.seek(const Duration(seconds: 150));
    await settle(tester, steps: 10);
    final playing = active();
    expect(playing, isNotEmpty);
    expect(playing.every((e) => e.annotation.start <= 150 && e.annotation.end > 150), isTrue);
    expect(find.text('Back to playhead'), findsOneWidget); // present but hidden while following

    // Clicking an entry seeks there and highlights it.
    final first = tester.widgetList<ScriptEntry>(find.byType(ScriptEntry)).first;
    await tester.ensureVisible(find.byWidget(first));
    await tester.pump();
    // (on its time stamp: the middle of a scene entry may be a keyword chip)
    await tester.tapAt(tester.getTopLeft(find.byWidget(first)) + const Offset(40, 12));
    await settle(tester, steps: 5);
    expect(h.player.position.inMilliseconds / 1000, first.annotation.start);
    expect(active().map((e) => e.annotation.id), contains(first.annotation.id));
  });
}
