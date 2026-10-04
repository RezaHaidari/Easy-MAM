import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../playback_clock.dart';
import '../../../shared/widgets/native_menu.dart';

/// The player on phones: the video edge to edge, with controls over it that show on a
/// tap and hide while it plays. Double-tap the left or right half to skip 10 s.
class PhonePlayer extends StatefulWidget {
  const PhonePlayer({
    super.key,
    required this.view,
    required this.clock,
    required this.duration,
    required this.aspectRatio,
    required this.fullscreen,
    required this.onFullscreen,
    this.title,
    this.onBack,
    this.onPanel,
  });

  final Widget view;
  final PlaybackClock clock;
  final double duration;
  final double aspectRatio;
  final bool fullscreen;
  final ValueChanged<bool> onFullscreen;

  /// Full screen: the name, a way back, and the script/search panel as a side sheet.
  final String? title;
  final VoidCallback? onBack;
  final VoidCallback? onPanel;

  @override
  State<PhonePlayer> createState() => _PhonePlayerState();
}

class _PhonePlayerState extends State<PhonePlayer> {
  bool _visible = true;
  Timer? _hide;
  String? _skipHint;
  Timer? _skipHintTimer;
  (DateTime, Offset)? _lastTap;

  static const _rates = [0.5, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    widget.clock.playing.addListener(_onPlaying);
  }

  @override
  void dispose() {
    widget.clock.playing.removeListener(_onPlaying);
    _hide?.cancel();
    _skipHintTimer?.cancel();
    super.dispose();
  }

  void _onPlaying() {
    if (widget.clock.playing.value) {
      _scheduleHide();
    } else {
      _hide?.cancel();
      if (mounted) setState(() => _visible = true);
    }
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && widget.clock.playing.value) setState(() => _visible = false);
    });
  }

  void _toggle() {
    setState(() => _visible = !_visible);
    if (_visible && widget.clock.playing.value) _scheduleHide();
  }

  void _skip(double seconds) {
    final t = (widget.clock.position.value + seconds).clamp(0, widget.duration).toDouble();
    widget.clock.seek(t);
    setState(() => _skipHint = seconds > 0 ? '+${seconds.round()} s' : '${seconds.round()} s');
    _skipHintTimer?.cancel();
    _skipHintTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _skipHint = null);
    });
    if (_visible && widget.clock.playing.value) _scheduleHide();
  }

  static String _rateLabel(double r) => '${r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString()}×';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final clock = widget.clock;
    const white = Colors.white;
    return ColoredBox(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, c) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Taps act at once (a double-tap recogniser would hold every button for 300 ms):
          // a second tap soon after on the same side skips instead.
          onTapUp: (d) {
            final now = DateTime.now();
            final last = _lastTap;
            _lastTap = (now, d.localPosition);
            if (last != null &&
                now.difference(last.$1) < const Duration(milliseconds: 300) &&
                (last.$2 - d.localPosition).distance < 80) {
              _lastTap = null;
              _toggle(); // undo the first tap's show/hide
              _skip(d.localPosition.dx < c.maxWidth / 2 ? -10 : 10);
              return;
            }
            _toggle();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: AspectRatio(aspectRatio: widget.aspectRatio, child: widget.view),
              ),
              if (_skipHint != null)
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.xs),
                      child: Text(
                        _skipHint!,
                        style: const TextStyle(color: white, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              IgnorePointer(
                ignoring: !_visible,
                child: AnimatedOpacity(
                  opacity: _visible ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x66000000), Color(0x22000000), Color(0x88000000)],
                      ),
                    ),
                    child: SafeArea(
                      top: widget.fullscreen,
                      bottom: widget.fullscreen,
                      child: Column(
                        children: [
                          if (widget.fullscreen)
                            Row(
                              children: [
                                if (widget.onBack != null)
                                  IconButton(
                                    tooltip: l10n.back,
                                    color: white,
                                    onPressed: widget.onBack,
                                    icon: const Icon(Icons.arrow_back_rounded),
                                  ),
                                Expanded(
                                  child: Text(
                                    widget.title ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: white, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                if (widget.onPanel != null)
                                  IconButton(
                                    tooltip: l10n.tabScript,
                                    color: white,
                                    onPressed: widget.onPanel,
                                    icon: const Icon(Icons.subject_rounded),
                                  ),
                              ],
                            ),
                          const Spacer(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                tooltip: l10n.skipBack,
                                iconSize: 32,
                                color: white,
                                onPressed: () => _skip(-10),
                                icon: const Icon(Icons.replay_10_rounded),
                              ),
                              const SizedBox(width: Gap.xl),
                              ValueListenableBuilder<bool>(
                                valueListenable: clock.playing,
                                builder: (context, playing, _) => IconButton.filled(
                                  tooltip: l10n.playPause,
                                  iconSize: 40,
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white24,
                                    foregroundColor: white,
                                    minimumSize: const Size(64, 64),
                                  ),
                                  onPressed: () => unawaited(clock.togglePlay()),
                                  icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                                ),
                              ),
                              const SizedBox(width: Gap.xl),
                              IconButton(
                                tooltip: l10n.skipForward,
                                iconSize: 32,
                                color: white,
                                onPressed: () => _skip(10),
                                icon: const Icon(Icons.forward_10_rounded),
                              ),
                            ],
                          ),
                          const Spacer(),
                          // The scrubber, the time, speed and full screen.
                          ValueListenableBuilder<double>(
                            valueListenable: clock.position,
                            builder: (context, t, _) => SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                                activeTrackColor: white,
                                inactiveTrackColor: Colors.white30,
                                thumbColor: white,
                              ),
                              child: SizedBox(
                                height: 32,
                                child: Slider(
                                  value: t.clamp(0, widget.duration > 0 ? widget.duration : 1).toDouble(),
                                  max: widget.duration > 0 ? widget.duration : 1,
                                  onChangeStart: (_) => clock.beginScrub(),
                                  onChanged: clock.scrubTo,
                                  onChangeEnd: (_) => clock.endScrub(),
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.xs, Gap.xs),
                            child: Row(
                              children: [
                                ValueListenableBuilder<double>(
                                  valueListenable: clock.position,
                                  builder: (context, t, _) => Text(
                                    '${formatClock(t)} / ${formatClock(widget.duration)}',
                                    style: const TextStyle(
                                      color: white,
                                      fontSize: 13,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                ValueListenableBuilder<double>(
                                  valueListenable: clock.rate,
                                  builder: (context, rate, _) => PopupMenuButton<double>(
                                    tooltip: l10n.playbackSpeed,
                                    initialValue: rate,
                                    onSelected: (r) => unawaited(clock.setRate(r)),
                                    itemBuilder: (context) => [
                                      for (final r in _rates) NativeMenuItem(value: r, label: _rateLabel(r)),
                                    ],
                                    child: SizedBox(
                                      height: 44,
                                      child: Center(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                                          child: Text(
                                            _rateLabel(rate),
                                            style: const TextStyle(color: white, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: widget.fullscreen ? l10n.exitFullScreen : l10n.fullScreen,
                                  color: white,
                                  onPressed: () => widget.onFullscreen(!widget.fullscreen),
                                  icon: Icon(
                                    widget.fullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
