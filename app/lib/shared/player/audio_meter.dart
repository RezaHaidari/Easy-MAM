import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/services/media_player.dart';

const _dbMin = -60.0;
const _scale = [0, -6, -12, -18, -24, -36, -48];

/// Above this a sample is treated as clipping (the red lamp latches for a moment).
const _clipDb = -0.5;

/// Stereo peak meter beside the picture, as on a desk (the web's `AudioMeter`): dBFS −60…0,
/// green to −18, amber to −6, red above, with peak hold (1.5 s) and clip lamps (2 s). It reads
/// the player's levels (before mute and volume, like PFL), following the track played.
class AudioMeter extends StatefulWidget {
  const AudioMeter({super.key, required this.levels});

  /// The player's peaks (see [MediaPlayer.levelsStream]).
  final Stream<AudioLevels> levels;

  /// The meter's width (`w-14`).
  static const width = 56.0;

  @override
  State<AudioMeter> createState() => _AudioMeterState();
}

class _Channel {
  double level = _dbMin;
  double hold = _dbMin;
  Duration holdAt = Duration.zero;
  Duration clipAt = const Duration(days: -1);
}

class _AudioMeterState extends State<AudioMeter> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  StreamSubscription<AudioLevels>? _sub;
  final _channels = [_Channel(), _Channel()];
  final _repaint = ValueNotifier(0);
  final _lamps = [ValueNotifier(false), ValueNotifier(false)];
  AudioLevels _last = AudioLevels.silence;
  Duration _now = Duration.zero;

  @override
  void initState() {
    super.initState();
    _listen();
    unawaited(_ticker.start());
  }

  @override
  void didUpdateWidget(AudioMeter old) {
    super.didUpdateWidget(old);
    if (old.levels != widget.levels) _listen();
  }

  void _listen() {
    unawaited(_sub?.cancel());
    _sub = widget.levels.listen((l) => _last = l);
  }

  /// Each frame: fast attack, ~20 dB/s release (as a PPM), the holds and the lamps.
  void _tick(Duration now) {
    _now = now;
    for (final (i, c) in _channels.indexed) {
      final raw = i == 0 ? _last.left : _last.right;
      final db = raw.isFinite ? math.max(_dbMin, math.min(0.0, raw)) : _dbMin;
      c.level = db > c.level ? db : math.max(db, c.level - 0.35);
      if (c.level >= c.hold || now - c.holdAt > const Duration(milliseconds: 1500)) {
        c.hold = c.level;
        c.holdAt = now;
      }
      if (raw.isFinite && raw >= _clipDb) c.clipAt = now;
      _lamps[i].value = now - c.clipAt < const Duration(seconds: 2);
    }
    _repaint.value++;
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _ticker.dispose();
    _repaint.dispose();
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
          width: AudioMeter.width,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: c.stage,
            border: const Border(left: BorderSide(color: Color(0x1AFFFFFF))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16),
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
                  painter: _MeterPainter(channels: _channels, colors: c, repaint: _repaint, now: () => _now),
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'dBFS',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 8, height: 1.2, color: Color(0x66FFFFFF)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MeterPainter extends CustomPainter {
  _MeterPainter({required this.channels, required this.colors, required Listenable repaint, required this.now})
    : super(repaint: repaint);
  final List<_Channel> channels;
  final MamColors colors;
  final Duration Function() now;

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
      final hy = y(ch.hold);
      canvas.drawRect(Rect.fromLTWH(x, math.max(0, hy - 1), bw, 2), Paint()..color = c.fg);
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
