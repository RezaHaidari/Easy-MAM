import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/domain/services/media_player.dart';
import 'package:easy_mam/features/workspace/playback_clock.dart';
import 'package:easy_mam/l10n/app_localizations.dart';
import 'package:easy_mam/shared/player/asset_timeline.dart';
import 'package:easy_mam/shared/player/audio_meter.dart';
import 'package:easy_mam/shared/player/mam_player.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

const _marks = [
  CloudMark(id: 1, name: 'Goal', start: 30, marker: true),
  CloudMark(id: 2, name: 'Interview', start: 60, end: 90),
];

Future<void> _pump(WidgetTester tester, Widget child, {double width = 1000}) async {
  tester.view.physicalSize = Size(width, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('the player shows the meter and supports logging, shortcuts and the picture menu', (tester) async {
    final player = FakeMediaPlayer();
    final clock = PlaybackClock(player, vsync: const TestVSync(), duration: 300);
    addTearDown(clock.dispose);
    final ins = <double>[];
    final markers = <double>[];
    double? inPoint;
    late StateSetter set;
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          set = setState;
          return MamPlayer(
            player: player,
            clock: clock,
            duration: 300,
            fps: 25,
            marks: _marks,
            inPoint: inPoint,
            keys: PlayerKeys.window,
            onMarkIn: (s) {
              ins.add(s);
              setState(() => inPoint = s);
            },
            onMarkOut: (_) {},
            onAddMarker: markers.add,
            onAddTrim: (_) {},
            onClearMarks: () => setState(() => inPoint = null),
          );
        },
      ),
      width: 1600,
    );
    expect(tester.getSize(find.byType(AudioMeter)).width, AudioMeter.width);
    expect(find.text('IN'), findsOneWidget);
    // As the web: the out point names and saves the trim, so there is no Trim button.
    expect(find.text('Trim'), findsNothing);
    expect(find.text('Marker'), findsOneWidget);
    expect(find.textContaining('00:00:00:00 / 00:05:00:00', findRichText: true), findsOneWidget);

    // Keys anywhere on the page: I marks in, M drops a marker, L plays, K stops.
    clock.seek(12);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(ins, [12]);
    expect(find.textContaining('00:00:12:00', findRichText: true), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(markers, [12]);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(player.isPlaying, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(find.text('▶▶ 2×'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(player.isPlaying, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await tester.pump();
    set(() {});

    // The picture's menu: the timecode heading, logging and view options.
    await tester.tapAt(const Offset(300, 200), buttons: kSecondaryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Mark in here'), findsOneWidget);
    expect(find.text('Copy frame as image'), findsOneWidget);
    expect(find.text('Speed'), findsOneWidget);
    expect(find.text('Audio track'), findsOneWidget);
    await tester.tap(find.text('Add marker here'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(markers, hasLength(2));
  });

  testWidgets(
    'narrow desktop and mobile previews show a slim meter and retain editing controls',
    variant: const TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
    (tester) async {
      final player = FakeMediaPlayer();
      final clock = PlaybackClock(player, vsync: const TestVSync(), duration: 300);
      addTearDown(clock.dispose);
      await _pump(
        tester,
        MamPlayer(
          player: player,
          clock: clock,
          duration: 300,
          fps: 25,
          onMarkIn: (_) {},
          onMarkOut: (_) {},
          onAddMarker: (_) {},
        ),
        width: 400,
      );
      expect(tester.getSize(find.byType(AudioMeter)).width, 38);
      final controls = [
        find.textContaining('00:05:00:00', findRichText: true).first,
        find.text('IN'),
        find.text('OUT'),
        find.byTooltip('Add marker here (M)'),
        find.text('1×'),
      ];
      for (final (i, control) in controls.indexed) {
        expect(control.hitTestable(), findsOneWidget);
        if (i > 0) expect(tester.getCenter(control).dx, greaterThan(tester.getCenter(controls[i - 1]).dx));
      }
      await tester.tap(find.byTooltip('Full screen (F)'));
      await tester.pump();
      expect(find.byTooltip('Exit full screen').hitTestable(), findsOneWidget);
      expect(find.byType(AudioMeter), findsOneWidget);
      await tester.tap(find.byTooltip('Exit full screen'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the meter animates only while levels move and clears on a reset', (tester) async {
    final player = FakeMediaPlayer();
    addTearDown(player.dispose);
    await _pump(
      tester,
      SizedBox(
        height: 300,
        child: Row(children: [AudioMeter(levels: player.levelsStream)]),
      ),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    player.emitLevels(const AudioLevels(0, -20));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(milliseconds: 16));
    final lamps = find.descendant(of: find.byType(AudioMeter), matching: find.byType(Tooltip));
    BoxDecoration lamp(int i) =>
        (tester.widget<Container>(find.descendant(of: lamps.at(i), matching: find.byType(Container))).decoration!
            as BoxDecoration);
    expect(lamp(0).boxShadow, isNotNull, reason: 'a full-scale left peak lights its clip lamp');
    expect(lamp(1).boxShadow, isNull);
    // Bars fall at 20 dB/s, the hold waits 1.5 s and the lamp 2 s: then the ticker rests.
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 6),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(lamp(0).boxShadow, isNull);
    player.emitLevels(FakeMediaPlayer.tone);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    player.emitLevels(AudioLevels.reset);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    player.emitLevels(AudioLevels.unavailable);
    await tester.pump();
    await tester.pump();
    expect(find.text('— dBFS'), findsOneWidget);
    player.emitLevels(FakeMediaPlayer.tone);
    await tester.pump();
    await tester.pump();
    expect(find.text('dBFS'), findsOneWidget);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 6),
    );
  });

  testWidgets('the timeline: lanes, marks, the body menu and zoom', (tester) async {
    final time = ValueNotifier<double>(10);
    addTearDown(time.dispose);
    final seeks = <double>[];
    final selected = <int>[];
    final picked = <String>[];
    await _pump(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: AssetTimeline(
          duration: 120,
          fps: 25,
          time: time,
          marks: _marks,
          inPoint: 20,
          outPoint: 40,
          onSeek: seeks.add,
          onSelectMark: (m) => selected.add(m.id),
          onSelectItem: (lane, item) => picked.add('$lane:${item.id}'),
          lanes: const [
            TimelineLane(
              id: 'people',
              label: 'People',
              items: [
                TimelineLaneItem(id: 1, start: 5, end: 20, label: 'Ada', color: Colors.green),
                TimelineLaneItem(id: 2, start: 10, end: 30, label: 'Bo', color: Colors.pink),
              ],
            ),
          ],
        ),
      ),
    );
    expect(find.text('Markers'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('IN 00:00:20:00'), findsOneWidget);
    expect(find.text('DUR 00:00:20:00'), findsOneWidget);
    // Overlapping people take two rows.
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Bo'), findsOneWidget);
    await tester.tap(find.text('Interview'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(selected, [2]);
    // A lane item seeks there and tells the page which lane it was.
    await tester.tap(find.text('Ada'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(picked, ['people:1']);
    expect(seeks.last, 5);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Overlays menu: count in the bar, switches stay open, frame overlay on the picture', (tester) async {
    final player = FakeMediaPlayer();
    final clock = PlaybackClock(player, vsync: const TestVSync(), duration: 300);
    addTearDown(clock.dispose);
    var faces = false;
    var text = true;
    Rect? picture;
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => MamPlayer(
          player: player,
          clock: clock,
          duration: 300,
          fps: 25,
          pictureSize: const Size(1920, 1080),
          overlays: [
            PlayerOverlayOption(
              id: 'faces',
              label: 'Faces',
              icon: Icons.face,
              on: faces,
              onToggle: () => setState(() => faces = !faces),
            ),
            PlayerOverlayOption(
              id: 'text',
              label: 'Text (OCR)',
              icon: Icons.text_fields,
              on: text,
              onToggle: () => setState(() => text = !text),
            ),
          ],
          frameOverlay: (context, rect, time) {
            picture = rect;
            return const SizedBox(key: Key('frame-overlay'));
          },
        ),
      ),
      width: 1200,
    );
    expect(find.byKey(const Key('frame-overlay')), findsOneWidget);
    // 16:9 fitted in the picture (letterbox excluded).
    expect(picture!.width / picture!.height, closeTo(16 / 9, 0.01));
    // One overlay on: the count shows next to the icon.
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byTooltip('Overlays'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Show on the picture'), findsOneWidget);
    await tester.tap(find.text('Faces'));
    await tester.pump();
    expect(faces, isTrue);
    // The menu stays open, so a second one can be switched at once.
    expect(find.text('Show on the picture'), findsOneWidget);
    await tester.tap(find.text('Text (OCR)'));
    await tester.pump();
    expect(text, isFalse);
  });
}
