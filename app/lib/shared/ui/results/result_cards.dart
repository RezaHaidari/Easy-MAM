import 'package:flutter/material.dart';

import '../../../shared/ui/strings.dart';

import '../../../app/theme.dart';
import '../../layout/compact_panel.dart';
import '../lucide_glyph.dart';
import '../lucide_icons.dart';
import 'asset_card.dart' show MediaChip;
import 'highlight.dart';
import 'library_options.dart';
import 'result_asset.dart';
import 'workspace.dart';

/// Fixed height under the picture of a card (`LABEL_H`), so grids place rows unmeasured.
const cardLabelHeight = 54.0;

/// The name alone, without the facts line (Library options → file facts off; `LABEL_H_SHORT`).
const cardLabelHeightShort = 34.0;

/// The height under a folder card's picture: its name and "Folder" (larger type on touch).
double get folderLabelHeight => 6 + MamType.sm * 1.35 + 2 + MamType.xs * 1.35 + 8 + 0.5;

/// A folder card's height for its width.
double folderCardHeight(double width) => (width - 2) * 9 / 16 + 2 + folderLabelHeight;

/// A card's height for its width: 1-pt border each side, 16:9 picture, the label ([details]:
/// with the facts line).
double resultCardHeight(double width, {required bool label, bool details = true}) =>
    (width - 2) * 9 / 16 + 2 + (label ? (details ? cardLabelHeight : cardLabelHeightShort) : 0);

/// The pointer is over it.
mixin _Hover<T extends StatefulWidget> on State<T> {
  var hover = false;
  Widget hoverable(Widget child) => MouseRegion(
    onEnter: (_) => setState(() => hover = true),
    onExit: (_) => setState(() => hover = false),
    child: child,
  );
}

/// The card frame of the Apple skin: 10-pt corners, a hairline edge, a soft shadow under
/// the pointer; selected: the accent edge with a 1.5-pt ring on the selection fill; the
/// keyboard cursor: a 1-pt accent ring.
BoxDecoration cardDecoration(
  MamColors c, {
  required bool selected,
  required bool hover,
  bool focused = false,
  bool over = false,
  Color? tint,
  TypeTint tinting = TypeTint.subtle,
}) {
  // Colour by media type (`[data-type-tint]`): a light mix of the type's colour, not on a
  // selected card or a folder taking a drop.
  final tinted = tint != null && tinting != TypeTint.off && !selected && !over;
  final strong = tinting == TypeTint.strong;
  final base = hover ? c.cardHover : c.cardBg;
  final edge = hover ? c.lineStrong : c.line;
  return BoxDecoration(
    color: selected
        ? c.surfaceSel
        : tinted
        ? Color.lerp(base, tint, hover ? (strong ? 0.21 : 0.12) : (strong ? 0.15 : 0.07))
        : base,
    borderRadius: BorderRadius.circular(MamRadius.card),
    border: Border.all(
      color: selected || over
          ? c.accent
          : tinted
          ? Color.lerp(edge, tint, hover ? (strong ? 0.7 : 0.45) : (strong ? 0.55 : 0.3))!
          : c.hairline,
      width: over ? 2 : 1,
    ),
  boxShadow: [
    if (selected)
      BoxShadow(color: c.accent, spreadRadius: 1.5)
    else if (hover)
      const BoxShadow(color: Color(0x29000000), blurRadius: 10, offset: Offset(0, 2))
    else if (focused)
      BoxShadow(color: c.accent, spreadRadius: 1)
    else if (!c.isDark)
      const BoxShadow(color: Color(0x14000000), blurRadius: 1.5, offset: Offset(0, 0.5)),
    ],
  );
}

/// How strongly the cards below are tinted by media type (Settings → Appearance).
class TypeTintScope extends InheritedWidget {
  const TypeTintScope({super.key, required this.tint, required super.child});

  final TypeTint tint;

  static TypeTint of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TypeTintScope>()?.tint ?? TypeTint.subtle;

  @override
  bool updateShouldNotify(TypeTintScope old) => old.tint != tint;
}

/// A colour label: a 3-pt stripe down the card's leading edge (`[data-label]::before`).
Widget labelStripe(Color color) => PositionedDirectional(
  top: 0,
  bottom: 0,
  start: 0,
  width: 3,
  child: IgnorePointer(child: ColoredBox(color: color)),
);

/// The rating on a card's picture: a filled star and the number (`CardRating`).
Widget ratingChip(MamColors c, int rating) => Tooltip(
  message: tr.browseRatedNOf5(rating),
  waitDuration: MamMotion.tooltip,
  child: MediaChip(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 12, color: c.warn),
        const SizedBox(width: 2),
        Text('$rating', style: TextStyle(fontSize: MamType.xs2, fontWeight: FontWeight.w600, height: 1.2)),
      ],
    ),
  ),
);

/// The select box over a picture's top-left corner: shown under the pointer, filled with
/// the accent colour when selected (`AssetCard`'s check button).
class SelectCheck extends StatelessWidget {
  const SelectCheck({super.key, required this.selected, required this.visible, required this.onTap, this.label});

  final bool selected;
  final bool visible;
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedOpacity(
          opacity: selected || visible ? 1 : 0,
          duration: MamMotion.of(context, MamMotion.fast),
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: selected ? c.accent : Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: selected ? c.accent : Colors.white.withValues(alpha: 0.6)),
            ),
            child: selected ? const Icon(LucideIcons.check, size: 14, color: Colors.white) : null,
          ),
        ),
      ),
    );
  }
}

/// A chip of text over a picture (2xs, mono for numbers).
Widget _chipText(String text, {bool mono = true, FontWeight? weight}) => MediaChip(
  child: Text(
    text,
    style: mono
        ? MamType.mono(size: 10, weight: weight).copyWith(height: 1.3)
        : TextStyle(fontSize: 10, fontWeight: weight ?? FontWeight.w400, height: 1.3),
  ),
);

/// P / T / F letters in one chip: green when ready, red when missing (`MediaFlags`).
class ResultFlags extends StatelessWidget {
  const ResultFlags({super.key, required this.flags});
  final List<({String letter, String label, bool ok})> flags;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return MediaChip(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, f) in flags.indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Tooltip(
              message: tr.libFlagState(f.label, f.ok ? tr.libFlagReady : tr.libFlagMissing),
              waitDuration: MamMotion.tooltip,
              child: Text(
                f.letter,
                style: MamType.mono(
                  size: 10,
                  weight: FontWeight.w700,
                  color: f.ok ? c.ready : c.danger,
                ).copyWith(height: 1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The web's asset card (`results/asset-card.tsx`): the picture letterboxed 16:9 with its
/// chips, then a status dot and the name over the facts and the age.
class ResultCard extends StatefulWidget {
  const ResultCard({
    super.key,
    required this.asset,
    required this.selected,
    this.focused = false,
    this.showLabel = true,
    this.onToggle,
    this.extra,
  });

  final ResultAsset asset;
  final bool selected;
  final bool focused;
  final bool showLabel;

  /// The select box (null hides it).
  final VoidCallback? onToggle;

  /// Laid over the picture (an inline preview while hovered).
  final Widget? extra;

  @override
  State<ResultCard> createState() => _ResultCardState();
}

class _ResultCardState extends State<ResultCard> with _Hover {
  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final a = widget.asset;
    final meta = kindMeta(a.kind);
    final facts = a.facts.join(' · ');
    final tinting = TypeTintScope.of(context);
    final display = CardDisplayScope.of(context);
    final tint = meta.color(c);
    return hoverable(
      AnimatedContainer(
        duration: MamMotion.of(context, MamMotion.card),
        decoration: cardDecoration(
          c,
          selected: widget.selected,
          hover: hover,
          focused: widget.focused,
          tint: tint,
          tinting: tinting,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(MamRadius.card - 1),
          child: Stack(
            children: [
              Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: c.mediaBg,
                      child: LayoutBuilder(
                        builder: (context, box) =>
                            a.picture(display.fill ? BoxFit.cover : BoxFit.contain, box.maxWidth),
                      ),
                    ),
                    ?widget.extra,
                    if (widget.onToggle != null)
                      PositionedDirectional(
                        top: 6,
                        start: 6,
                        child: SelectCheck(
                          selected: widget.selected,
                          visible: hover,
                          onTap: widget.onToggle!,
                          label: widget.selected ? tr.libDeselect : tr.libSelect,
                        ),
                      ),
                    if (display.badges)
                      PositionedDirectional(
                        top: 6,
                        end: 6,
                        child: IgnorePointer(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (a.rating != null && a.rating! > 0) ...[
                                ratingChip(c, a.rating!),
                                const SizedBox(width: 4),
                              ],
                              if (a.favorite) ...[
                                Tooltip(
                                  message: tr.browseBookmarked,
                                  child: MediaChip(child: Icon(LucideIcons.bookmark, size: 12, color: c.accent)),
                                ),
                                const SizedBox(width: 4),
                              ],
                              if (a.shortcut) ...[
                                const MediaChip(child: Icon(LucideIcons.cornerUpRight, size: 12)),
                                const SizedBox(width: 4),
                              ],
                              if (a.resolution.isNotEmpty) _chipText(a.resolution, weight: FontWeight.w600),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      left: 6,
                      right: 6,
                      bottom: 6,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  MediaChip(child: Icon(meta.icon, size: 12, color: meta.color(c))),
                                  if (display.flags && a.flags.isNotEmpty) ...[
                                    const SizedBox(width: 4),
                                    ResultFlags(flags: a.flags),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (a.playable && a.durationSec > 0)
                            Tooltip(
                              message: smpte(a.durationSec, a.fps),
                              waitDuration: MamMotion.tooltip,
                              child: _chipText(shortDuration(a.durationSec)),
                            ),
                        ],
                      ),
                    ),
                    // The picture sits on a band of the type's colour.
                    if (tinting != TypeTint.off)
                      Positioned(left: 0, right: 0, bottom: 0, height: 2, child: ColoredBox(color: tint)),
                    if (a.progress != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: a.progress!.isNaN ? null : a.progress,
                          minHeight: 3,
                          color: c.accent,
                          backgroundColor: Colors.black26,
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.showLabel)
                SizedBox(
                  height: display.details ? cardLabelHeight : cardLabelHeightShort,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Tooltip(
                              message: a.toneLabel,
                              waitDuration: MamMotion.tooltip,
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(color: toneColor(c, a.tone), shape: BoxShape.circle),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Tooltip(
                                message: a.name,
                                waitDuration: MamMotion.tooltip,
                                child: HighlightText(
                                  display.name(a.name),
                                  style: TextStyle(
                                    fontSize: MamType.sm,
                                    fontWeight: FontWeight.w500,
                                    color: c.fg,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (display.details) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  facts,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MamType.mono(size: MamType.xs, color: c.fgFaint).copyWith(height: 1.35),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsetsDirectional.only(start: 4),
                                child: Text(
                                  relativeAge(a.created),
                                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
              if (a.label != null) labelStripe(a.label!.of(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A photo on the justified wall (`JustifiedView`): the picture filling its box; the select
/// box and the name with the frame size show under the pointer.
class ResultPhoto extends StatefulWidget {
  const ResultPhoto({
    super.key,
    required this.asset,
    required this.selected,
    this.focused = false,
    this.showLabel = true,
    this.onToggle,
  });

  final ResultAsset asset;
  final bool selected;
  final bool focused;
  final bool showLabel;
  final VoidCallback? onToggle;

  @override
  State<ResultPhoto> createState() => _ResultPhotoState();
}

class _ResultPhotoState extends State<ResultPhoto> with _Hover {
  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final a = widget.asset;
    return hoverable(
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: c.mediaBg,
              child: AnimatedScale(
                scale: hover ? 1.02 : 1,
                duration: MamMotion.of(context, const Duration(milliseconds: 300)),
                child: LayoutBuilder(builder: (context, box) => a.picture(BoxFit.cover, box.maxWidth)),
              ),
            ),
            if (widget.showLabel)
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
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text(
                              CardDisplayScope.of(context).name(a.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white, fontSize: MamType.xs, fontWeight: FontWeight.w500),
                            ),
                          ),
                          if (a.dimensions.isNotEmpty) ...[
                            const SizedBox(width: 4),
                            Text(
                              a.dimensions,
                              style: MamType.mono(size: 10, color: Colors.white.withValues(alpha: 0.75)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.onToggle != null)
              PositionedDirectional(
                top: 6,
                start: 6,
                child: SelectCheck(selected: widget.selected, visible: hover, onTap: widget.onToggle!),
              ),
            if (widget.selected || widget.focused)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: c.accent, width: widget.selected ? 2 : 1),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A chip of the filmstrip (a marker or a match): click plays from there.
class FilmChip {
  const FilmChip({required this.label, this.time, this.marker = false, this.hit = false});
  final String label;
  final String? time;
  final bool marker;
  final bool hit;
}

/// One row of the filmstrip (`FilmstripView`): the picture with its length, then the name,
/// the media ID, the technical facts, the description and chips.
class ResultFilmRow extends StatefulWidget {
  const ResultFilmRow({
    super.key,
    required this.asset,
    required this.selected,
    this.focused = false,
    this.chips = const [],
    this.onChip,
  });

  final ResultAsset asset;
  final bool selected;
  final bool focused;
  final List<FilmChip> chips;
  final ValueChanged<int>? onChip;

  /// The space of a row (`ROW`); the row itself is 8 pt shorter.
  static const extent = 128.0;

  @override
  State<ResultFilmRow> createState() => _ResultFilmRowState();
}

class _ResultFilmRowState extends State<ResultFilmRow> with _Hover {
  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final a = widget.asset;
    final meta = kindMeta(a.kind);
    final display = CardDisplayScope.of(context);
    final facts = [
      if (a.dimensions.isNotEmpty) '${a.dimensions} ${a.resolution}'.trim(),
      if (a.fps > 0) '${fpsLabel(a.fps)} fps',
      if (a.format.isNotEmpty) a.format,
      if (a.channels > 0) '${a.channels} ch',
      formatBytesWeb(a.size),
      formatDateTime(a.created),
      if (a.createdBy.isNotEmpty) a.createdBy,
    ];
    return hoverable(
      Stack(
        children: [
          Container(
        padding: const EdgeInsets.all(8),
        decoration: () {
          final tinting = TypeTintScope.of(context);
          final tinted = tinting != TypeTint.off && !widget.selected;
          final strong = tinting == TypeTint.strong;
          final tint = meta.color(c);
          final base = hover ? c.cardHover : c.cardBg;
          final edge = hover ? c.lineStrong : c.line;
          return BoxDecoration(
            color: widget.selected
                ? c.surfaceSel
                : tinted
                ? Color.lerp(base, tint, hover ? (strong ? 0.21 : 0.12) : (strong ? 0.15 : 0.07))
                : base,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: widget.selected
                  ? c.accent
                  : tinted
                  ? Color.lerp(edge, tint, hover ? (strong ? 0.7 : 0.45) : (strong ? 0.55 : 0.3))!
                  : c.line,
            ),
            boxShadow: [if (widget.focused) BoxShadow(color: c.accent, spreadRadius: 1)],
          );
        }(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: c.mediaBg,
                      child: LayoutBuilder(
                        builder: (context, box) =>
                            a.picture(display.fill ? BoxFit.cover : BoxFit.contain, box.maxWidth),
                      ),
                    ),
                    if (a.playable && a.durationSec > 0)
                      PositionedDirectional(end: 4, bottom: 4, child: _chipText(smpte(a.durationSec, a.fps))),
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
                      Icon(meta.icon, size: 14, color: meta.color(c)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: HighlightText(
                          display.name(a.name),
                          style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w500, color: c.fg),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        a.mediaId,
                        style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    children: [
                      for (final f in facts)
                        Text(
                          f,
                          style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                        ),
                    ],
                  ),
                  if (a.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Flexible(
                      child: Text(
                        a.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (widget.chips.isNotEmpty)
                    ClipRect(
                      child: SizedBox(
                        height: 20,
                        child: Row(
                          children: [
                            for (final (i, chip) in widget.chips.indexed) ...[
                              if (i > 0) const SizedBox(width: 4),
                              Flexible(
                                child: _FilmChipView(chip: chip, onTap: () => widget.onChip?.call(i)),
                              ),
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
          if (a.label != null) labelStripe(a.label!.of(context)),
        ],
      ),
    );
  }
}

class _FilmChipView extends StatelessWidget {
  const _FilmChipView({required this.chip, required this.onTap});
  final FilmChip chip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: tr.libPlayFromHere,
      waitDuration: MamMotion.tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 20,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: chip.hit ? c.hit : c.surface3, borderRadius: BorderRadius.circular(6)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (chip.marker) ...[Icon(LucideIcons.bookmark, size: 12, color: c.warn), const SizedBox(width: 4)],
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    chip.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: chip.hit ? c.hitFg : c.fgMuted),
                  ),
                ),
              ),
              if (chip.time != null) ...[
                const SizedBox(width: 4),
                Text(chip.time!, style: MamType.mono(size: 10, color: c.fgFaint)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "12.5 MB" with the web's rounding ('—' for none).
String formatBytesWeb(int bytes) {
  if (bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1000 && i < units.length - 1) {
    v /= 1000;
    i++;
  }
  return '${v.toStringAsFixed(v >= 100 || i == 0 ? 0 : 1)} ${units[i]}';
}

/// A folder as a card among the results (`FolderCard`): a large folder in its colour where
/// an asset has its picture, the name and "Folder" under it; [compact] is a 36-pt chip
/// (list and filmstrip views).
class FolderCardView extends StatefulWidget {
  const FolderCardView({
    super.key,
    required this.name,
    required this.selected,
    this.color,
    this.compact = false,
    this.locked = false,
    this.watching = false,
    this.over = false,
    this.nameField,
    this.badge,
    this.subtitle,
  });

  final String name;
  final bool selected;
  final Color? color;
  final bool compact;
  final bool locked;
  final bool watching;

  /// Something is dragged over it that it accepts.
  final bool over;

  /// The name field while it is named in place.
  final Widget? nameField;

  /// Over the picture's bottom (uploads into it).
  final Widget? badge;
  final String? subtitle;

  @override
  State<FolderCardView> createState() => _FolderCardViewState();
}

class _FolderCardViewState extends State<FolderCardView> with _Hover {
  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final color = widget.color ?? c.warn;
    // A folder with a colour of its own tints its card with it, as assets do with their type's.
    final deco = cardDecoration(
      c,
      selected: widget.selected,
      hover: hover,
      over: widget.over,
      tint: widget.color,
      tinting: TypeTintScope.of(context),
    );
    if (widget.compact) {
      return hoverable(
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: deco,
          child: Row(
            children: [
              LucideIcon(LucideGlyph.folder, size: 16, color: color, fillOpacity: 0.18),
              const SizedBox(width: 8),
              Expanded(
                child:
                    widget.nameField ??
                    Text(
                      widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                    ),
              ),
            ],
          ),
        ),
      );
    }
    return hoverable(
      AnimatedContainer(
        duration: MamMotion.of(context, MamMotion.card),
        decoration: deco,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(MamRadius.card - 1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: c.surface2,
                  child: Stack(
                    children: [
                      Center(
                        child: AnimatedScale(
                          scale: hover ? 1.05 : 1,
                          duration: MamMotion.of(context, MamMotion.fast),
                          child: LucideIcon(
                            LucideGlyph.folder,
                            size: CompactPanelHost.active(context) ? 36 : 64,
                            color: color,
                            strokeWidth: 1.4,
                            fillOpacity: 0.18,
                          ),
                        ),
                      ),
                      ?widget.badge,
                      PositionedDirectional(
                        start: 6,
                        bottom: 6,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.locked) Icon(LucideIcons.lock, size: 14, color: c.fgFaint),
                            if (widget.locked && widget.watching) const SizedBox(width: 4),
                            if (widget.watching) Icon(LucideIcons.eye, size: 14, color: c.fgFaint),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    widget.nameField ??
                        Text(
                          widget.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: MamType.sm,
                            fontWeight: FontWeight.w500,
                            color: c.fg,
                            height: 1.35,
                          ),
                        ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle ?? tr.libFolder,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1.35),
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
