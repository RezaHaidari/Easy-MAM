import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../widgets/native_menu.dart';

class MamTab {
  const MamTab({required this.label, this.icon, this.count});

  final String label;
  final IconData? icon;

  /// A number after the label (items in that tab).
  final int? count;
}

/// The v4 tab strip: equal-width pill tabs on a toolbar band. Tabs that do not fit at
/// [minTabWidth] go into a "More" menu at the end; the selected tab always stays visible.
class MamTabs extends StatelessWidget {
  const MamTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    this.moreLabel = 'More',
    this.minTabWidth = 80,
    this.band = true,
  });

  final List<MamTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;
  final String moreLabel;
  final double minTabWidth;

  /// Draws the strip on the toolbar colour with a hairline under it.
  final bool band;

  static const _moreWidth = 64.0;

  /// The tabs shown in the strip for [width]: all of them when they fit, otherwise as many
  /// as fit beside the More button, with [selected] taking the last place when it would
  /// otherwise be hidden.
  static List<int> visibleTabs({required int count, required int selected, required double width, double min = 80}) {
    if (count * min <= width) return List.generate(count, (i) => i);
    final n = math.max(1, ((width - _moreWidth) / min).floor());
    final shown = List.generate(math.min(n, count), (i) => i);
    if (!shown.contains(selected)) shown[shown.length - 1] = selected;
    return shown;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final desktop = isDesktopPlatform;
    return Container(
      height: desktop ? MamSize.tabStrip + 4 : 44,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: band
          ? BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            )
          : null,
      child: LayoutBuilder(
        builder: (context, box) {
          final shown = visibleTabs(count: tabs.length, selected: selected, width: box.maxWidth, min: minTabWidth);
          final hidden = [
            for (var i = 0; i < tabs.length; i++)
              if (!shown.contains(i)) i,
          ];
          return Row(
            children: [
              for (final i in shown)
                Expanded(
                  child: _TabPill(tab: tabs[i], on: i == selected, onTap: () => onSelected(i)),
                ),
              if (hidden.isNotEmpty)
                SizedBox(
                  width: _moreWidth - 4,
                  child: Builder(
                    builder: (anchor) => _TabPill(
                      tab: MamTab(label: moreLabel),
                      on: false,
                      trailing: Icons.keyboard_arrow_down_rounded,
                      onTap: () async {
                        final box = anchor.findRenderObject()! as RenderBox;
                        final overlay = Overlay.of(anchor).context.findRenderObject()! as RenderBox;
                        final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
                        final picked = await showMenu<int>(
                          context: anchor,
                          position: RelativeRect.fromRect(
                            Rect.fromLTWH(rect.right, rect.bottom + 2, 0, 0),
                            Offset.zero & overlay.size,
                          ),
                          items: [
                            for (final i in hidden) NativeMenuItem(value: i, label: tabs[i].label, icon: tabs[i].icon),
                          ],
                        );
                        if (picked != null) onSelected(picked);
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TabPill extends StatefulWidget {
  const _TabPill({required this.tab, required this.on, required this.onTap, this.trailing});

  final MamTab tab;
  final bool on;
  final VoidCallback onTap;
  final IconData? trailing;

  @override
  State<_TabPill> createState() => _TabPillState();
}

class _TabPillState extends State<_TabPill> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    final color = on ? c.fg : c.fgMuted;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: color,
      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
      fontSize: isDesktopPlatform ? 12 : 14,
    );
    return Semantics(
      button: true,
      selected: on,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: MamMotion.of(context, MamMotion.fast),
            margin: const EdgeInsets.symmetric(horizontal: 1),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on
                  ? c.fg.withValues(alpha: 0.11)
                  : _hover
                  ? c.fg.withValues(alpha: 0.06)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.tab),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.tab.icon != null) ...[
                  Icon(widget.tab.icon, size: 14, color: color),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(widget.tab.label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                if (widget.tab.count != null) ...[
                  const SizedBox(width: 5),
                  Text('${widget.tab.count}', style: MamType.mono(size: 11, color: c.fgFaint)),
                ],
                if (widget.trailing != null) Icon(widget.trailing, size: 14, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
