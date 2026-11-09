import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../shared/ui/ui.dart';
import 'media_search.dart';

/// What the compare view can do with one side (the library player, or the searched media).
class CompareSide {
  const CompareSide({
    required this.time,
    required this.seek,
    required this.play,
    required this.pause,
    required this.duration,
  });
  final double Function() time;
  final void Function(double seconds) seek;
  final VoidCallback play;
  final VoidCallback pause;
  final double? Function() duration;
}

/// Ruler steps: at most eight ticks over [total] seconds.
List<double> compareTicks(double total) {
  const steps = [1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600];
  final step = steps.firstWhere((s) => total / s <= 8, orElse: () => 3600);
  return [for (var i = 0; i <= total ~/ step; i++) (i * step).toDouble()];
}

Color qualityColor(BuildContext context, int score) => switch (quality(score)) {
  MatchQuality.strong => context.mam.ready,
  MatchQuality.good => context.mam.accent,
  MatchQuality.weak => context.mam.warn,
};

/// The compare timeline, as an NLE's source / record pair: the library asset's track with every
/// match, the searched media's track with the matched range, live playheads on both, and a
/// transport that drives both players. Seeking either side moves the other to the same moment
/// of the match; they stay in step while playing. Space plays, ← → step a frame, [ ] go to the
/// previous / next match, O loops the match, Z zooms.
class CompareTimeline extends StatefulWidget {
  const CompareTimeline({
    super.key,
    required this.match,
    required this.segment,
    required this.onSelect,
    required this.fps,
    required this.srcAt,
    required this.lib,
    required this.src,
  });

  final MatchedAsset match;
  final MatchSegment segment;
  final ValueChanged<MatchSegment> onSelect;
  final double fps;

  /// Where the match starts in the searched media (seconds).
  final double srcAt;
  final CompareSide lib;
  final CompareSide? src;

  @override
  State<CompareTimeline> createState() => _CompareTimelineState();
}

class _CompareTimelineState extends State<CompareTimeline> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_frame);
  final _focus = FocusNode(debugLabel: 'compare timeline');
  double? _libMedia;
  double? _srcTotal;
  var _zoom = false;
  var _loop = false;
  var _playing = false;
  var _lastSync = Duration.zero;
  double _libTime = 0;
  double _srcTime = 0;

  MatchSegment get _seg => widget.segment;
  double get _libTotal => [
    1.0,
    _libMedia ?? widget.match.asset.durationSec,
    for (final s in widget.match.segments) s.libEnd,
  ].reduce((a, b) => a > b ? a : b);
  double get _pad => (_seg.libEnd - _seg.libStart) * 0.5 < 2 ? 2 : (_seg.libEnd - _seg.libStart) * 0.5;
  double get _v0 => _zoom ? (_seg.libStart - _pad).clamp(0, _libTotal) : 0;
  double get _v1 => _zoom ? (_seg.libEnd + _pad).clamp(0, _libTotal) : _libTotal;
  double _pos(double sec) => (sec - _v0) / (_v1 - _v0 < 0.001 ? 0.001 : _v1 - _v0);
  double _toSrc(double lib) => widget.srcAt + (lib - _seg.libStart);
  double _toLib(double src) => _seg.libStart + (src - widget.srcAt);
  int get _index => widget.match.segments.indexWhere((s) => s.key == _seg.key);

  @override
  void initState() {
    super.initState();
    _libTime = _seg.libStart;
    _srcTime = widget.srcAt;
    _ticker.start();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cue());
  }

  @override
  void didUpdateWidget(CompareTimeline old) {
    super.didUpdateWidget(old);
    // A newly picked match: stopped, both at its start.
    if (old.segment.key != widget.segment.key) {
      _playing = false;
      _cue();
    }
  }

  void _cue() {
    widget.lib.pause();
    widget.src?.pause();
    widget.lib.seek(_seg.libStart);
    widget.src?.seek(widget.srcAt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _frame(Duration now) {
    final l = widget.lib.time();
    final s = widget.src?.time() ?? 0;
    final st = widget.src?.duration();
    final lt = widget.lib.duration();
    if (_playing && widget.src != null && now - _lastSync > const Duration(milliseconds: 400)) {
      _lastSync = now;
      final want = _toSrc(l);
      if (want >= 0 && (st == null || want <= st) && (s - want).abs() > 0.12) widget.src!.seek(want);
    }
    if (_playing && _loop && l >= _seg.libEnd) {
      widget.lib.seek(_seg.libStart);
      widget.src?.seek(widget.srcAt);
    }
    if (l != _libTime || s != _srcTime || st != _srcTotal || (lt != null && (lt - (_libMedia ?? 0)).abs() > 0.05)) {
      setState(() {
        _libTime = l;
        _srcTime = s;
        _srcTotal = st;
        if (lt != null && lt > 0) _libMedia = lt;
      });
    }
  }

  void _seekLib(double l) {
    final at = l.clamp(0, _libTotal).toDouble();
    widget.lib.seek(at);
    // Both pictures always move together, to the same moment of the match.
    final src = _toSrc(at);
    widget.src?.seek(src < 0 ? 0 : src);
  }

  void _seekSrc(double s) {
    final at = (_srcTotal == null ? s : s.clamp(0, _srcTotal!)).toDouble();
    widget.src?.seek(at < 0 ? 0 : at);
    widget.lib.seek(_toLib(at).clamp(0, _libTotal).toDouble());
  }

  void _toggle() {
    if (_playing) {
      widget.lib.pause();
      widget.src?.pause();
      setState(() => _playing = false);
      return;
    }
    // From the match when the playhead is outside it.
    final l = widget.lib.time();
    if (l < _seg.libStart || l >= _seg.libEnd - 0.05) {
      _seekLib(_seg.libStart);
    } else {
      widget.src?.seek(_toSrc(l));
    }
    widget.lib.play();
    widget.src?.play();
    setState(() => _playing = true);
  }

  void _step(double frames) {
    widget.lib.pause();
    widget.src?.pause();
    setState(() => _playing = false);
    _seekLib(widget.lib.time() + frames / widget.fps);
  }

  void _go(int i) {
    final list = widget.match.segments;
    if (list.isEmpty) return;
    widget.onSelect(list[(i % list.length + list.length) % list.length]);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      _toggle();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _step(shift ? -widget.fps : -1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _step(shift ? widget.fps : 1);
    } else if (k == LogicalKeyboardKey.bracketLeft) {
      _go(_index - 1);
    } else if (k == LogicalKeyboardKey.bracketRight) {
      _go(_index + 1);
    } else if (k == LogicalKeyboardKey.keyO) {
      setState(() => _loop = !_loop);
    } else if (k == LogicalKeyboardKey.keyZ) {
      setState(() => _zoom = !_zoom);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// A click or drag on a track scrubs it.
  Widget _track({
    required Key key,
    required String label,
    required (double, double) range,
    required ValueChanged<double> seek,
    required List<Widget> children,
  }) {
    final c = context.mam;
    return Semantics(
      slider: true,
      label: label,
      child: LayoutBuilder(
        builder: (context, box) {
          void at(double x) {
            widget.lib.pause();
            widget.src?.pause();
            if (_playing) setState(() => _playing = false);
            seek(range.$1 + (x / box.maxWidth).clamp(0, 1) * (range.$2 - range.$1));
          }

          return GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => at(d.localPosition.dx),
            onHorizontalDragStart: (d) => at(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
            child: Container(
              height: 36,
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(MamRadius.control)),
              child: Stack(clipBehavior: Clip.none, children: children),
            ),
          );
        },
      ),
    );
  }

  Widget _head(double fraction, double width) {
    final c = context.mam;
    return Positioned(
      left: fraction.clamp(0, 1) * width - 1,
      top: -3,
      bottom: -3,
      child: IgnorePointer(
        child: Opacity(
          opacity: fraction < 0 || fraction > 1 ? 0 : 1,
          child: Container(
            width: 2,
            decoration: BoxDecoration(
              color: c.danger,
              boxShadow: const [BoxShadow(color: Color(0x66000000), spreadRadius: 1)],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final fps = widget.fps;
    final segs = widget.match.segments;
    final src = widget.src;
    final offset = _srcTime - _toSrc(_libTime);
    Widget btn(IconData icon, String tip, VoidCallback? onTap) =>
        MamButton.icon(icon: icon, tooltip: tip, variant: MamButtonVariant.ghost, onPressed: onTap);
    Widget toggle(IconData icon, String label, String tip, bool on, VoidCallback onTap) => Tooltip(
      message: tip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: on ? c.accent.withValues(alpha: 0.15) : null,
            borderRadius: BorderRadius.circular(MamRadius.control),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: on ? c.accent : c.fgMuted),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(fontSize: MamType.xs, color: on ? c.accent : c.fgMuted),
              ),
            ],
          ),
        ),
      ),
    );
    Widget readout(String label, String value, {bool strong = true}) => Text.rich(
      TextSpan(
        text: '$label ',
        style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
        children: [
          TextSpan(
            text: value,
            style: MamType.mono(size: MamType.xs, color: c.fg, weight: strong ? FontWeight.w600 : null),
          ),
        ],
      ),
    );
    final label = MamType.label(context);

    return Focus(
      focusNode: _focus,
      onKeyEvent: _key,
      child: Semantics(
        label: l10n.searchCompareTimeline,
        child: GestureDetector(
          onTap: _focus.requestFocus,
          child: Container(
            key: const ValueKey('compare-timeline'),
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.surface1,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Transport and readouts.
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    btn(
                      LucideIcons.chevronFirst,
                      l10n.searchPrevMatchTip,
                      segs.length < 2 ? null : () => _go(_index - 1),
                    ),
                    btn(LucideIcons.stepBack, l10n.searchPrevFrameTip, () => _step(-1)),
                    Tooltip(
                      message: _playing ? l10n.searchPauseBothTip : l10n.searchPlayBothTip,
                      child: GestureDetector(
                        onTap: _toggle,
                        child: Container(
                          height: 28,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: c.accent,
                            borderRadius: BorderRadius.circular(MamRadius.control),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_playing ? LucideIcons.pause : LucideIcons.play, size: 16, color: Colors.white),
                              const SizedBox(width: 6),
                              Text(
                                _playing ? l10n.searchPause : l10n.searchPlayBoth,
                                style: TextStyle(
                                  fontSize: MamType.xs,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    btn(LucideIcons.stepForward, l10n.searchNextFrameTip, () => _step(1)),
                    btn(
                      LucideIcons.chevronLast,
                      l10n.searchNextMatchTip,
                      segs.length < 2 ? null : () => _go(_index + 1),
                    ),
                    Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 4), color: c.line),
                    toggle(
                      LucideIcons.repeat,
                      l10n.searchLoop,
                      l10n.searchLoopTip,
                      _loop,
                      () => setState(() => _loop = !_loop),
                    ),
                    toggle(
                      LucideIcons.zoomIn,
                      l10n.searchZoom,
                      _zoom ? l10n.searchZoomOutTip : l10n.searchZoomTip,
                      _zoom,
                      () => setState(() => _zoom = !_zoom),
                    ),
                    const SizedBox(width: 12),
                    readout(l10n.searchLibrary, timecode(_libTime, fps)),
                    if (src != null) ...[
                      const SizedBox(width: 12),
                      readout(l10n.searchSource, timecode(_srcTime, fps)),
                      const SizedBox(width: 12),
                      readout(
                        l10n.searchOffset,
                        offset.abs() < 0.5 / fps
                            ? l10n.searchInSync
                            : '${offset > 0 ? '+' : '−'}${offset.abs().toStringAsFixed(2)} s',
                        strong: false,
                      ),
                    ],
                    const SizedBox(width: 12),
                    Text(
                      l10n.searchMatchIOfN(_index + 1, segs.length),
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Library track: ruler, every match, the playhead.
                LayoutBuilder(
                  builder: (context, box) {
                    const gutter = 72.0 + 8;
                    final w = box.maxWidth - gutter;
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: gutter),
                          child: SizedBox(
                            height: 16,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                for (final d in compareTicks(_v1 - _v0))
                                  Positioned(
                                    left: _pos(_v0 + d) * w,
                                    top: 0,
                                    child: FractionalTranslation(
                                      translation: const Offset(-0.5, 0),
                                      child: Container(
                                        padding: const EdgeInsets.only(left: 2),
                                        decoration: BoxDecoration(
                                          border: Border(left: BorderSide(color: c.line)),
                                        ),
                                        child: Text(
                                          timecode(_v0 + d, fps).substring(3, 8),
                                          style: MamType.mono(size: 10, color: c.fgFaint),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            SizedBox(
                              width: 72,
                              child: Text(l10n.searchLibrary, style: label, overflow: TextOverflow.ellipsis),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _track(
                                key: const ValueKey('library-track'),
                                label: l10n.searchLibraryPosition,
                                range: (_v0, _v1),
                                seek: _seekLib,
                                children: [
                                  for (final s in segs)
                                    Positioned(
                                      left: _pos(s.libStart) * w,
                                      width: ((_pos(s.libEnd) - _pos(s.libStart)) * w).clamp(6, double.infinity),
                                      top: s.key == _seg.key ? 2 : 4,
                                      bottom: s.key == _seg.key ? 2 : 4,
                                      child: Tooltip(
                                        message:
                                            '${s.score}% · ${timecode(s.libStart, fps)} – ${timecode(s.libEnd, fps)}',
                                        child: GestureDetector(
                                          onTap: () => widget.onSelect(s),
                                          child: Container(
                                            alignment: Alignment.centerLeft,
                                            padding: const EdgeInsets.symmetric(horizontal: 4),
                                            decoration: BoxDecoration(
                                              color: qualityColor(context, s.score).withValues(alpha: 0.35),
                                              borderRadius: BorderRadius.circular(3),
                                              border: Border.all(color: qualityColor(context, s.score)),
                                              boxShadow: s.key == _seg.key
                                                  ? [
                                                      BoxShadow(
                                                        color: Colors.white.withValues(alpha: 0.8),
                                                        spreadRadius: 2,
                                                      ),
                                                    ]
                                                  : null,
                                            ),
                                            child: s.key == _seg.key
                                                ? Text(
                                                    '${s.score}%',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.clip,
                                                    style: MamType.mono(size: 10, color: c.fg, weight: FontWeight.w600),
                                                  )
                                                : null,
                                          ),
                                        ),
                                      ),
                                    ),
                                  _head(_pos(_libTime), w),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (src != null) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              SizedBox(
                                width: 72,
                                child: Text(l10n.searchSource, style: label, overflow: TextOverflow.ellipsis),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _track(
                                  key: const ValueKey('source-track'),
                                  label: l10n.searchSourcePosition,
                                  range: (0, _srcTotal ?? 0),
                                  seek: (x) => _srcTotal == null ? null : _seekSrc(x),
                                  children: [
                                    if (_srcTotal case final total? when total > 0) ...[
                                      Positioned(
                                        left: widget.srcAt / total * w,
                                        width:
                                            ((_seg.duration < total - widget.srcAt
                                                        ? _seg.duration
                                                        : total - widget.srcAt) /
                                                    total *
                                                    w)
                                                .clamp(6, double.infinity),
                                        top: 4,
                                        bottom: 4,
                                        child: IgnorePointer(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: c.accent.withValues(alpha: 0.3),
                                              borderRadius: BorderRadius.circular(3),
                                              border: Border.all(color: c.accent),
                                            ),
                                          ),
                                        ),
                                      ),
                                      _head(_srcTime / total, w),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(l10n.searchCompareHelp, style: TextStyle(fontSize: 11, color: c.fgFaint)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
