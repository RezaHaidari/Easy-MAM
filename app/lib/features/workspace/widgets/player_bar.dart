import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/ui/ui.dart';
import '../playback_clock.dart';

/// The web player's control bar (always dark, under the picture): play, frame steps, the
/// SMPTE timecode, In / Out with Make trim and Marker, speed and volume. The local video
/// page and the cloud one share it.
class PlayerBar extends StatelessWidget {
  const PlayerBar({
    super.key,
    required this.clock,
    required this.duration,
    required this.fps,
    this.inPoint,
    this.outPoint,
    this.onIn,
    this.onOut,
    this.onTrim,
    this.onMarker,
    this.onClear,
    this.extras = const [],
    this.keys = true,
  });

  final PlaybackClock clock;
  final double duration;
  final double fps;
  final double? inPoint;
  final double? outPoint;

  /// I and O at the playhead, T makes a trim of them, M a marker, X clears them (each
  /// null hides its button).
  final VoidCallback? onIn;
  final VoidCallback? onOut;
  final VoidCallback? onTrim;
  final VoidCallback? onMarker;
  final VoidCallback? onClear;

  /// Before the speed: what else the page offers (proxy / original, previous / next moment).
  final List<Widget> extras;

  /// Whether the page binds the bar's keys (I, O, T, M, X, comma and period), so the
  /// tooltips name them.
  final bool keys;

  static const background = Color(0xFF0D0F12);
  static const foreground = Color(0xFFE6E8EB);
  static const muted = Color(0xFF8B929C);
  static const height = 40.0;
  static const rates = [0.25, 0.5, 1.0, 1.25, 1.5, 2.0];

  static String rateLabel(double r) => '${r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString()}×';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final touch = isTouchPlatform(context);
    String hint(String label, String key) => touch || !keys ? label : '$label ($key)';
    final marking = onIn != null || onOut != null || onMarker != null;
    return Theme(
      // The bar is dark in both themes, as a player's controls are.
      data: Theme.of(context).copyWith(
        iconTheme: const IconThemeData(color: foreground, size: 16),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: foreground,
            disabledForegroundColor: muted.withValues(alpha: 0.5),
            minimumSize: const Size(30, 30),
            fixedSize: const Size(30, 30),
            padding: EdgeInsets.zero,
            iconSize: 16,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
        ),
      ),
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(MamRadius.card - 2)),
        child: LayoutBuilder(
          builder: (context, box) {
            // Narrower: no duration or volume slider; then no frame steps or In / Out.
            final narrow = box.maxWidth < 780;
            final tiny = box.maxWidth < 480;
            // (What does not fit on the left scrolls rather than spilling over.)
            final left = <Widget>[
              ValueListenableBuilder<bool>(
                valueListenable: clock.playing,
                builder: (context, playing, _) => IconButton(
                  tooltip: l10n.playPause,
                  onPressed: () => unawaited(clock.togglePlay()),
                  icon: Icon(playing ? LucideIcons.pause : LucideIcons.play),
                ),
              ),
              if (!tiny) ...[
                IconButton(
                  tooltip: hint(l10n.previousFrame, ','),
                  onPressed: () => unawaited(clock.stepFrame(forward: false)),
                  icon: const Icon(LucideIcons.stepBack),
                ),
                IconButton(
                  tooltip: hint(l10n.nextFrame, '.'),
                  onPressed: () => unawaited(clock.stepFrame()),
                  icon: const Icon(LucideIcons.stepForward),
                ),
              ],
              const SizedBox(width: 6),
              _Timecode(position: clock.position, duration: duration, fps: fps, showDuration: !narrow),
              if (marking && !tiny) ...[
                const SizedBox(width: 8),
                _Divider(),
                if (onIn != null)
                  _Key(
                    label: 'I',
                    tooltip: hint(inPoint == null ? l10n.markIn : l10n.markInAt(timecode(inPoint!, fps)), 'I'),
                    active: inPoint != null,
                    color: c.cued,
                    onPressed: onIn,
                  ),
                if (onOut != null)
                  _Key(
                    label: 'O',
                    tooltip: hint(outPoint == null ? l10n.markOut : l10n.markOutAt(timecode(outPoint!, fps)), 'O'),
                    active: outPoint != null,
                    color: c.cued,
                    onPressed: onOut,
                  ),
                if (onTrim != null)
                  IconButton(
                    tooltip: hint(l10n.markMakeTrim, 'T'),
                    onPressed: inPoint == null ? null : onTrim,
                    icon: Icon(LucideIcons.scissors, color: inPoint == null ? null : c.typeVideo),
                  ),
                if (onMarker != null)
                  IconButton(
                    tooltip: hint(l10n.markMarker, 'M'),
                    onPressed: onMarker,
                    icon: Icon(LucideIcons.bookmark, color: c.warn),
                  ),
                if (onClear != null && (inPoint != null || outPoint != null))
                  IconButton(
                    tooltip: hint(l10n.markClearInOut, 'X'),
                    onPressed: onClear,
                    icon: const Icon(LucideIcons.x),
                  ),
              ],
            ];
            return Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: left),
                  ),
                ),
                ...extras,
                ValueListenableBuilder<double>(
                  valueListenable: clock.rate,
                  builder: (context, rate, _) => MamMenuButton<double>(
                    tooltip: l10n.playbackSpeed,
                    title: l10n.playbackSpeed,
                    onSelected: (r) => unawaited(clock.setRate(r)),
                    itemBuilder: (context) => [
                      for (final r in rates) NativeMenuItem(value: r, checked: r == rate, label: rateLabel(r)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                      child: Text(
                        rateLabel(rate),
                        style: MamType.mono(
                          size: MamType.xs,
                          weight: FontWeight.w600,
                          color: rate == 1 ? muted : c.accent,
                        ),
                      ),
                    ),
                  ),
                ),
                _Volume(clock: clock, slider: !narrow),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 18, margin: const EdgeInsets.only(right: 6), color: const Color(0x1FFFFFFF));
}

/// "00:01:23:12 / 00:05:00:00" in the bar's monospaced figures.
class _Timecode extends StatelessWidget {
  const _Timecode({required this.position, required this.duration, required this.fps, required this.showDuration});
  final ValueNotifier<double> position;
  final double duration;
  final double fps;
  final bool showDuration;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: position,
    builder: (context, t, _) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: timecode(t, fps),
            style: MamType.mono(size: MamType.sm, color: PlayerBar.foreground),
          ),
          if (showDuration)
            TextSpan(
              text: '  /  ${timecode(duration, fps)}',
              style: MamType.mono(size: MamType.xs, color: PlayerBar.muted),
            ),
        ],
      ),
      maxLines: 1,
    ),
  );
}

/// A keycap-like toggle (I, O): lit in the cued colour once its point is set.
class _Key extends StatelessWidget {
  const _Key({required this.label, required this.tooltip, required this.active, required this.color, this.onPressed});
  final String label;
  final String tooltip;
  final bool active;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(backgroundColor: active ? color.withValues(alpha: 0.22) : null),
    icon: Text(
      label,
      style: MamType.mono(size: MamType.sm, weight: FontWeight.w700, color: active ? color : PlayerBar.foreground),
    ),
  );
}

/// Mute on a click; a small slider beside it when there is room.
class _Volume extends StatefulWidget {
  const _Volume({required this.clock, required this.slider});
  final PlaybackClock clock;
  final bool slider;

  @override
  State<_Volume> createState() => _VolumeState();
}

class _VolumeState extends State<_Volume> {
  double _before = 1;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ValueListenableBuilder<double>(
      valueListenable: widget.clock.volume,
      builder: (context, v, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: v == 0 ? l10n.playerUnmute : l10n.playerMute,
            onPressed: () {
              if (v > 0) _before = v;
              unawaited(widget.clock.setVolume(v == 0 ? (_before == 0 ? 1 : _before) : 0));
            },
            icon: Icon(
              v == 0
                  ? LucideIcons.volumeX
                  : v < 0.5
                  ? LucideIcons.volume1
                  : LucideIcons.volume2,
            ),
          ),
          if (widget.slider)
            SizedBox(
              width: 72,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                  overlayShape: SliderComponentShape.noOverlay,
                  activeTrackColor: PlayerBar.foreground,
                  inactiveTrackColor: const Color(0x33FFFFFF),
                  thumbColor: PlayerBar.foreground,
                ),
                child: Slider(
                  value: v,
                  semanticFormatterCallback: (v) => '${l10n.playerVolume} ${(v * 100).round()}%',
                  onChanged: (x) => unawaited(widget.clock.setVolume(x)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
