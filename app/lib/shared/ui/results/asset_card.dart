import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../widgets/file_layout.dart' show FileFlag;

/// The state of an asset's media as a coloured dot, in broadcast tally terms.
enum AssetTone { ready, cued, danger, info, neutral }

/// UHD, FHD, HD or SD from a frame size ('' when unknown), as the web labels it.
String resolutionClass(int width, int height) {
  final h = math.min(width, height);
  if (h <= 0) return '';
  if (h >= 2160) return width >= 7680 || height >= 7680 ? '8K' : 'UHD';
  if (h >= 1080) return 'FHD';
  if (h >= 720) return 'HD';
  return 'SD';
}

/// A small label over a picture (black on dark themes, frosted white on light ones).
class MediaChip extends StatelessWidget {
  const MediaChip({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
  });

  final Widget child;
  final EdgeInsets padding;

  static Color foreground(BuildContext context) =>
      context.mam.isDark ? const Color(0xFFF1F3F6) : const Color(0xFF15181D);

  @override
  Widget build(BuildContext context) {
    final dark = context.mam.isDark;
    final fg = foreground(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? Colors.black.withValues(alpha: 0.78) : Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(MamRadius.mediaChip),
        boxShadow: dark ? null : const [BoxShadow(color: Color(0x1A101828), spreadRadius: 1)],
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: fg, size: 12),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: fg, fontSize: MamType.xs2, fontWeight: FontWeight.w600, height: 1.3),
          child: child,
        ),
      ),
    );
  }
}

/// The T / P / D letters of a file in one media chip: green when ready, red when missing.
class MediaFlagsChip extends StatelessWidget {
  const MediaFlagsChip({super.key, required this.flags});
  final List<FileFlag> flags;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return MediaChip(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, f) in flags.indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Tooltip(
              message: f.tooltip,
              waitDuration: MamMotion.tooltip,
              child: Text(
                f.letter,
                style: TextStyle(color: f.ok ? c.ready : c.danger, fontWeight: FontWeight.w800, fontSize: 10),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Color _toneColor(MamColors c, AssetTone tone) => switch (tone) {
  AssetTone.ready => c.ready,
  AssetTone.cued => c.cued,
  AssetTone.danger => c.danger,
  AssetTone.info => c.info,
  AssetTone.neutral => c.fgFaint,
};

/// Mouse-over state for the cards below.
mixin _Hover<T extends StatefulWidget> on State<T> {
  var hover = false;
  Widget hoverable(Widget child) => MouseRegion(
    onEnter: (_) => setState(() => hover = true),
    onExit: (_) => setState(() => hover = false),
    child: child,
  );
}

/// The web's asset card: the picture letterboxed 16:9 on the media backdrop with its chips
/// (type, flags, length; favourite, cloud, resolution), then a status dot with the name and
/// a monospaced line of facts.
class AssetCard extends StatefulWidget {
  const AssetCard({
    super.key,
    required this.picture,
    required this.name,
    required this.onTap,
    this.typeIcon,
    this.typeColor,
    this.facts = '',
    this.trailing,
    this.tone = AssetTone.neutral,
    this.toneLabel,
    this.flags = const [],
    this.duration,
    this.resolution = '',
    this.badges = const [],
    this.progress,
    this.menu,
  });

  /// The thumbnail, drawn with [BoxFit.contain] (letterboxed).
  final Widget picture;
  final String name;
  final VoidCallback onTap;
  final IconData? typeIcon;
  final Color? typeColor;

  /// Frame size · format … (monospaced, faint).
  final String facts;

  /// At the end of the facts line: the age, or what the app is doing with the file.
  final Widget? trailing;
  final AssetTone tone;
  final String? toneLabel;
  final List<FileFlag> flags;

  /// The length, bottom right.
  final String? duration;
  final String resolution;

  /// Top right, before the resolution (favourite star, cloud badge).
  final List<Widget> badges;

  /// The bar of the file being worked on (null: none; NaN: unknown how far).
  final double? progress;

  /// The "…" button at the end of the name (touch screens have no right click).
  final Widget? menu;

  /// The height under the picture, so grids can place rows without measuring them.
  static const labelHeight = 54.0;

  /// The card height for a width (1-pt border each side, 16:9 picture).
  static double heightFor(double width) => (width - 2) * 9 / 16 + 2 + labelHeight;

  @override
  State<AssetCard> createState() => _AssetCardState();
}

class _AssetCardState extends State<AssetCard> with _Hover {
  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final w = widget;
    final radius = BorderRadius.circular(MamRadius.card);
    return hoverable(
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: w.onTap,
        child: AnimatedContainer(
          duration: MamMotion.of(context, MamMotion.fast),
          decoration: BoxDecoration(
            color: hover ? c.cardHover : c.cardBg,
            borderRadius: radius,
            border: Border.all(color: hover ? c.lineStrong : c.line),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(MamRadius.card - 1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: c.mediaBg, child: w.picture),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final b in w.badges) ...[b, const SizedBox(width: 4)],
                            if (w.resolution.isNotEmpty)
                              MediaChip(
                                child: Text(w.resolution, style: MamType.mono(size: MamType.xs2)),
                              ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 6,
                        right: 6,
                        bottom: 6,
                        child: Row(
                          children: [
                            if (w.typeIcon != null) MediaChip(child: Icon(w.typeIcon, size: 12, color: w.typeColor)),
                            if (w.flags.isNotEmpty) ...[const SizedBox(width: 4), MediaFlagsChip(flags: w.flags)],
                            const Spacer(),
                            if (w.duration != null)
                              MediaChip(
                                child: Text(w.duration!, style: MamType.mono(size: MamType.xs2)),
                              ),
                          ],
                        ),
                      ),
                      if (w.progress != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: w.progress!.isNaN ? null : w.progress,
                            minHeight: 3,
                            color: c.accent,
                            backgroundColor: Colors.black26,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  height: AssetCard.labelHeight,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(8, 6, w.menu == null ? 8 : 0, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Tooltip(
                                    message: w.toneLabel ?? '',
                                    child: Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(color: _toneColor(c, w.tone), shape: BoxShape.circle),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      w.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: MamType.base,
                                        fontWeight: FontWeight.w500,
                                        color: c.fg,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      w.facts,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: MamType.mono(color: c.fgFaint),
                                    ),
                                  ),
                                  if (w.trailing != null) ...[
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: DefaultTextStyle.merge(
                                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        child: w.trailing!,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        ?w.menu,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A photo on the justified wall: the picture filling its box at its own aspect ratio; the
/// name and size show on a gradient while the pointer is over it.
class PhotoWallTile extends StatefulWidget {
  const PhotoWallTile({
    super.key,
    required this.picture,
    required this.name,
    required this.onTap,
    this.caption = '',
    this.badges = const [],
    this.duration,
    this.progress,
  });

  /// The thumbnail, drawn with [BoxFit.cover].
  final Widget picture;
  final String name;
  final String caption;
  final VoidCallback onTap;
  final List<Widget> badges;
  final String? duration;
  final double? progress;

  @override
  State<PhotoWallTile> createState() => _PhotoWallTileState();
}

class _PhotoWallTileState extends State<PhotoWallTile> with _Hover {
  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final w = widget;
    return hoverable(
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: w.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(MamRadius.mediaChip),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: c.mediaBg,
                child: AnimatedScale(
                  scale: hover ? 1.02 : 1,
                  duration: MamMotion.of(context, const Duration(milliseconds: 300)),
                  child: w.picture,
                ),
              ),
              if (w.badges.isNotEmpty)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, b) in w.badges.indexed) ...[if (i > 0) const SizedBox(width: 4), b],
                    ],
                  ),
                ),
              if (w.duration != null && !hover)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: MediaChip(
                    child: Text(w.duration!, style: MamType.mono(size: MamType.xs2)),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: hover ? 1 : 0,
                    duration: MamMotion.of(context, MamMotion.fade),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 24, 8, 6),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0xBF000000), Color(0x00000000)],
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              w.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white, fontSize: MamType.xs, fontWeight: FontWeight.w500),
                            ),
                          ),
                          if (w.caption.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              w.caption,
                              style: MamType.mono(size: MamType.xs2, color: Colors.white70),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (w.progress != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LinearProgressIndicator(
                    value: w.progress!.isNaN ? null : w.progress,
                    minHeight: 3,
                    color: c.accent,
                    backgroundColor: Colors.black26,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of the filmstrip: a 16:9 picture with its length, then the name, the technical
/// facts, a description and chips (what the app knows about the file).
class FilmstripRow extends StatefulWidget {
  const FilmstripRow({
    super.key,
    required this.picture,
    required this.name,
    required this.onTap,
    this.typeIcon,
    this.typeColor,
    this.facts = const [],
    this.description,
    this.chips = const [],
    this.duration,
    this.badges = const [],
    this.progress,
    this.menu,
  });

  /// The thumbnail, drawn with [BoxFit.contain] (letterboxed).
  final Widget picture;
  final String name;
  final VoidCallback onTap;
  final IconData? typeIcon;
  final Color? typeColor;
  final List<String> facts;
  final String? description;
  final List<Widget> chips;
  final String? duration;
  final List<Widget> badges;
  final double? progress;
  final Widget? menu;

  /// The space each row takes (its box and the gap under it).
  static const extent = 128.0;

  @override
  State<FilmstripRow> createState() => _FilmstripRowState();
}

class _FilmstripRowState extends State<FilmstripRow> with _Hover {
  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final w = widget;
    return hoverable(
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: w.onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: hover ? c.cardHover : c.cardBg,
            borderRadius: BorderRadius.circular(MamRadius.card),
            border: Border.all(color: c.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(MamRadius.mediaChip),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: c.mediaBg, child: w.picture),
                      if (w.badges.isNotEmpty)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final (i, b) in w.badges.indexed) ...[if (i > 0) const SizedBox(width: 4), b],
                            ],
                          ),
                        ),
                      if (w.duration != null)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: MediaChip(
                            child: Text(w.duration!, style: MamType.mono(size: MamType.xs2)),
                          ),
                        ),
                      if (w.progress != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: w.progress!.isNaN ? null : w.progress,
                            minHeight: 3,
                            color: c.accent,
                            backgroundColor: Colors.black26,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (w.typeIcon != null) ...[
                          Icon(w.typeIcon, size: 14, color: w.typeColor ?? c.fgMuted),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            w.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w500, color: c.fg),
                          ),
                        ),
                        ?w.menu,
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      w.facts.join('   '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MamType.mono(color: c.fgMuted),
                    ),
                    if (w.description?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 4),
                      Flexible(
                        child: Text(
                          w.description!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (w.chips.isNotEmpty)
                      ClipRect(
                        child: SizedBox(
                          height: 20,
                          child: Row(
                            children: [
                              for (final (i, chip) in w.chips.indexed) ...[
                                if (i > 0) const SizedBox(width: 4),
                                Flexible(child: chip),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of the justified photo wall: which items it holds, how wide each is, how tall.
class JustifiedRow {
  const JustifiedRow(this.start, this.widths, this.height);

  /// The index of its first item.
  final int start;
  final List<double> widths;
  final double height;

  int get length => widths.length;
  int get end => start + widths.length;
}

/// Lays photos out in rows at their own aspect ratios ([ratioAt] width ÷ height, null past
/// the last), each row scaled to fill [width] exactly (the last one keeps [target] at most).
/// Rows are made as they are asked for, so a library of any size lays out lazily.
class JustifiedLayout {
  JustifiedLayout({required this.width, required this.target, required this.ratioAt, this.gap = 6});

  final double width;
  final double target;
  final double gap;
  final double? Function(int index) ratioAt;

  final _rows = <JustifiedRow>[];
  var _done = false;

  /// Width ÷ height kept between these, so panoramas and slivers do not take a row alone.
  static double clampRatio(double r) => r.clamp(0.45, 3.2).toDouble();

  /// Row [i], or null when the items end before it.
  JustifiedRow? row(int i) {
    while (_rows.length <= i && !_done) {
      _next();
    }
    return i < _rows.length ? _rows[i] : null;
  }

  /// The row holding item [index] (laying out up to it).
  int? rowOf(int index) {
    for (var i = 0; ; i++) {
      final r = row(i);
      if (r == null) return null;
      if (index < r.end) return i;
    }
  }

  void _next() {
    if (width <= 0) {
      _done = true;
      return;
    }
    final start = _rows.isEmpty ? 0 : _rows.last.end;
    final ratios = <double>[];
    var sum = 0.0;
    while (true) {
      final r = ratioAt(start + ratios.length);
      if (r == null) {
        _done = true;
        break;
      }
      ratios.add(clampRatio(r));
      sum += ratios.last;
      if (sum * target + gap * (ratios.length - 1) >= width) break;
    }
    if (ratios.isEmpty) return;
    final avail = width - gap * (ratios.length - 1);
    final height = _done ? math.min(target, avail / sum) : avail / sum;
    _rows.add(JustifiedRow(start, [for (final r in ratios) r * height], height));
  }
}
