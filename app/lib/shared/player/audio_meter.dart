import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/services/media_player.dart';

const _dbMin = -60.0;

/// At or above this a peak counts as clipping (the web's `CLIP_DB`).
const _clipDb = -0.5;
const _scale = [0, -6, -12, -18, -24, -36, -48];

/// Stereo peak meter beside the picture, as on a desk (the web's `AudioMeter`): dBFS −60…0,
/// green to −18, amber to −6, red above, with peak hold (1.5 s) and clip lamps (2 s). It reads
/// the player's levels (before mute and volume, like PFL), following the track played.
class AudioMeter extends StatefulWidget {
  const AudioMeter({super.key, required this.levels, this.slim = false});

  final bool slim;

  /// The player's peaks (see [MediaPlayer.levelsStream]).
  final Stream<AudioLevels> levels;

  /// The meter's width (`w-14`).
  static const width = 56.0;

  @override
  State<AudioMeter> createState() => _AudioMeterState();
}

/// Display ballistics for one channel. Accumulate all readings received between
/// paints so a later quiet reading cannot erase a transient in the same frame.
class PeakMeterChannel {
  double level = _dbMin;
  double hold = _dbMin;
  bool clipped = false;
  double _pending = double.negativeInfinity;
  double _latest = double.negativeInfinity;
  bool _received = false;
  Duration _signalUntil = Duration.zero;
  Duration _lastFrame = Duration.zero;
  Duration _holdUntil = Duration.zero;
  Duration _clipUntil = Duration.zero;

  void add(double db) {
    if (db.isNaN) return;
    _received = true;
    _latest = db;
    _pending = math.max(_pending, db);
  }

  void advance(Duration now) {
    final release = (now - _lastFrame).inMicroseconds * 20 / Duration.microsecondsPerSecond;
    _lastFrame = now;
    final peak = _pending.clamp(_dbMin, 0.0);
    if (_received) _signalUntil = now + const Duration(milliseconds: 66);
    final current = now < _signalUntil ? _latest.clamp(_dbMin, 0.0) : _dbMin;
    level = math.max(math.max(peak, current), level - release);
    if (_pending.isFinite && peak >= hold) {
      hold = peak;
      _holdUntil = now + const Duration(milliseconds: 1500);
    } else if (now >= _holdUntil) {
      hold = level;
    }
    if (_pending >= _clipDb) _clipUntil = now + const Duration(seconds: 2);
    clipped = now < _clipUntil;
    _received = false;
    _pending = double.negativeInfinity;
  }

  /// At rest at the floor, with nothing to animate until the next reading.
  bool idleAt(Duration now) => !_received && now >= _signalUntil && level <= _dbMin && hold <= _dbMin && !clipped;
}

class _AudioMeterState extends State<AudioMeter> with SingleTickerProviderStateMixin {
  /// Runs only while something moves (a reading came, a bar falls, a lamp is lit).
  late final Ticker _ticker = createTicker((_) => _tick());
  StreamSubscription<AudioLevels>? _sub;
  final _channels = [PeakMeterChannel(), PeakMeterChannel()];
  final _repaint = ValueNotifier(0);
  final _unavailable = ValueNotifier(false);
  final _lamps = [ValueNotifier(false), ValueNotifier(false)];

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(AudioMeter old) {
    super.didUpdateWidget(old);
    if (old.levels != widget.levels) _listen();
  }

  void _listen() {
    unawaited(_sub?.cancel());
    _reset();
    _unavailable.value = false;
    _sub = widget.levels.listen((reading) {
      _unavailable.value = reading.status == AudioLevelStatus.unavailable;
      if (reading.status != AudioLevelStatus.measured) {
        _reset();
      } else {
        _channels[0].add(reading.left);
        _channels[1].add(reading.right);
        if (!_ticker.isActive) unawaited(_ticker.start());
      }
    });
  }

  void _reset() {
    if (_ticker.isActive) _ticker.stop();
    for (var i = 0; i < _channels.length; i++) {
      _channels[i] = PeakMeterChannel();
      _lamps[i].value = false;
    }
    _repaint.value++;
  }

  void _tick() {
    // The frame's time, not the ticker's elapsed time (which restarts with the ticker).
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    for (final (i, c) in _channels.indexed) {
      c.advance(now);
      _lamps[i].value = c.clipped;
    }
    _repaint.value++;
    if (_channels.every((c) => c.idleAt(now))) _ticker.stop();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _ticker.dispose();
    _repaint.dispose();
    _unavailable.dispose();
    for (final l in _lamps) {
      l.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Semantics(
      label: l10n.playerAudioLevel,
      container: true,
      child: GestureDetector(
        // Clicks on the meter do not reach the picture (which plays and pauses).
        onTap: () {},
        child: Container(
          width: widget.slim ? 38 : AudioMeter.width,
          padding: EdgeInsets.all(widget.slim ? 2 : 4),
          decoration: BoxDecoration(
            color: c.stage,
            border: const Border(left: BorderSide(color: Color(0x1AFFFFFF))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.only(left: widget.slim ? 12 : 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final (i, side) in ['L', 'R'].indexed)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Tooltip(
                            message: l10n.playerClip,
                            child: ValueListenableBuilder<bool>(
                              valueListenable: _lamps[i],
                              builder: (context, on, _) => Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: on ? c.danger : const Color(0x26FFFFFF),
                                  boxShadow: on ? [BoxShadow(color: c.danger, blurRadius: 4)] : null,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            side,
                            style: const TextStyle(
                              fontSize: 9,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                              color: Color(0x80FFFFFF),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Expanded(
                child: CustomPaint(
                  painter: _MeterPainter(channels: _channels, colors: c, repaint: _repaint),
                ),
              ),
              const SizedBox(height: 2),
              ValueListenableBuilder<bool>(
                valueListenable: _unavailable,
                builder: (context, unavailable, _) {
                  final label = Text(
                    unavailable ? '— dBFS' : 'dBFS',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 8, height: 1.2, color: Color(0x66FFFFFF)),
                  );
                  return unavailable ? Tooltip(message: l10n.playerWaitingForLevels, child: label) : label;
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MeterPainter extends CustomPainter {
  _MeterPainter({required this.channels, required this.colors, required Listenable repaint}) : super(repaint: repaint);
  final List<PeakMeterChannel> channels;
  final MamColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = colors;
    final w = size.width, h = size.height;
    if (h <= 0) return;
    const scaleW = 18.0;
    final barW = (w - scaleW) / 2;
    double y(double db) => h - ((db - _dbMin) / -_dbMin) * h;
    final gradient = LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: [c.ready, c.ready, c.warn, c.warn, c.danger],
      stops: const [0, 0.7, 0.7, 0.9, 0.9],
    ).createShader(Rect.fromLTWH(0, 0, w, h));
    for (final (i, ch) in channels.indexed) {
      final x = scaleW + i * barW + 1;
      final bw = math.max(1.0, barW - 2);
      canvas.drawRect(Rect.fromLTWH(x, 0, bw, h), Paint()..color = c.surface4);
      final top = y(ch.level);
      canvas.drawRect(Rect.fromLTWH(x, top, bw, h - top), Paint()..shader = gradient);
      // Segment gaps make it read as a desk meter.
      final gap = Paint()..color = c.stage;
      for (var s = h - 3; s > 0; s -= 3) {
        canvas.drawRect(Rect.fromLTWH(x, s, bw, 0.6), gap);
      }
      if (ch.hold > _dbMin) {
        final hy = y(ch.hold);
        canvas.drawRect(Rect.fromLTWH(x, math.max(0, hy - 1), bw, 2), Paint()..color = c.fg);
      }
    }
    final style = MamType.mono(size: 9, color: c.fgFaint).copyWith(letterSpacing: 0, height: 1);
    var last = double.negativeInfinity;
    for (final db in _scale) {
      // The text's baseline sits 3 px under its mark (as the canvas draws it on the web).
      final base = math.max(9.0, math.min(h, y(db.toDouble()) + 3));
      if (base - last < 11) continue;
      final text = TextPainter(
        text: TextSpan(text: '$db', style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(0, base - text.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
      last = base;
    }
  }

  @override
  bool shouldRepaint(_MeterPainter old) => old.colors != colors;
}
