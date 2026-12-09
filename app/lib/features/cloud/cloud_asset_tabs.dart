import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../shared/layout/compact_panel.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/menu_entries.dart';

/// Phones (a window under 600 pt wide, not the tray panel): the asset page's compact layout, with
/// one header row, a larger picture, smaller tabs and tab tools as one row of icons.
bool assetPhone(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 600 && !CompactPanelHost.active(context);

/// A side tab of the asset page.
class AssetSideTab {
  const AssetSideTab({
    required this.value,
    required this.label,
    required this.content,
    this.count,
    this.hasTools = true,
  });
  final String value;
  final bool hasTools;
  final String label;

  /// Shown faint after the label (people found, lines of text).
  final int? count;
  final Widget content;
}

/// The web's `Tabs equal` as the asset page uses it (components/ui/layout.tsx): every tab the
/// same width when that fits, otherwise sized to its label so more fit; tabs that still do not
/// fit go into a "More" menu at the end, and the open tab always stays in the row. Only the open
/// tab's content is built (kept alive once opened).
class AssetSideTabs extends StatefulWidget {
  const AssetSideTabs({super.key, required this.tabs, required this.value, required this.onChanged});
  final List<AssetSideTab> tabs;
  final String value;
  final ValueChanged<String> onChanged;

  /// The More button's width and the smallest tab before it is measured (the web's MORE_W, TAB_MIN).
  static const moreWidth = 64.0;

  /// Which tabs show in a strip [width] wide, given each tab's natural width, and whether they
  /// all get the same width (the web's algorithm, pure for tests).
  static ({List<int> shown, List<int> more, bool same}) fit({
    required List<double> natural,
    required int active,
    required double width,
    double padding = 12,
    double moreButton = moreWidth,
  }) {
    final count = natural.length;
    List<int> pick(int n) =>
        active >= n ? [for (var i = 0; i < n - 1; i++) i, active] : [for (var i = 0; i < n; i++) i];
    double room(int n) => width - padding - (n < count ? moreButton : 0);
    double sum(List<int> l) => l.fold(0, (s, i) => s + natural[i]);
    var n = count;
    while (n > 1 && sum(pick(n)) > room(n)) {
      n--;
    }
    final shown = n < count ? pick(n) : [for (var i = 0; i < count; i++) i];
    final more = [
      for (var i = 0; i < count; i++)
        if (!shown.contains(i)) i,
    ];
    final widest = shown.map((i) => natural[i]).fold(0.0, math.max);
    return (shown: shown, more: more, same: shown.length * widest <= room(n));
  }

  @override
  State<AssetSideTabs> createState() => _AssetSideTabsState();
}

/// Controls can be disclosed from the tab strip in the native tray panel.
class AssetTabTools extends InheritedWidget {
  const AssetTabTools({super.key, required this.visible, required super.child});
  final bool visible;
  static bool visibleOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AssetTabTools>()?.visible ?? true;

  @override
  bool updateShouldNotify(AssetTabTools old) => visible != old.visible;
}

class _AssetSideTabsState extends State<AssetSideTabs> {
  bool _toolsOpen = false;

  @override
  void didUpdateWidget(AssetSideTabs old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) _toolsOpen = false;
  }

  /// Tabs opened so far (their content stays, as Radix keeps nothing but the app keeps state).
  final _opened = <String>{};

  TextStyle _style(BuildContext context, {required bool on}) => TextStyle(
    fontSize: CompactPanelHost.active(context)
        ? 11
        : assetPhone(context)
        ? 13
        : MamType.sm,
    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
    height: 1.2,
  );

  /// A tab's natural width: its label (and count) at the active weight, its padding, and the gap.
  /// On phones it is measured in the font the tab is drawn in, so a tab that fits is never cut.
  double _natural(BuildContext context, AssetSideTab tab) {
    final phone = assetPhone(context);
    final own = _style(context, on: true);
    final style = phone ? DefaultTextStyle.of(context).style.merge(own) : own;
    final painter = TextPainter(
      text: TextSpan(text: tab.count != null && tab.count! > 0 ? '${tab.label} ${tab.count}' : tab.label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return (w + (CompactPanelHost.active(context) || phone ? 12 : 20)).ceilToDouble() + 3;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final tabs = widget.tabs;
    final active = math.max(0, tabs.indexWhere((t) => t.value == widget.value));
    final tray = CompactPanelHost.active(context);
    final showToggle = tray && tabs[active].hasTools;
    _opened.add(tabs[active].value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final natural = [for (final t in tabs) _natural(context, t)];
              // Phones size More to its name (it has no chevron there) so it is never cut.
              final moreWidth = assetPhone(context)
                  ? _natural(context, AssetSideTab(value: '', label: context.l10n.tabMore, content: const SizedBox()))
                  : AssetSideTabs.moreWidth;
              final fit = AssetSideTabs.fit(
                natural: natural,
                active: active,
                width: box.maxWidth + 12 - (showToggle ? 28 : 0),
                moreButton: moreWidth,
              );
              return Row(
                children: [
                  for (final i in fit.shown)
                    _flex(
                      same: fit.same,
                      natural: natural[i],
                      child: _Pill(
                        label: tabs[i].label,
                        count: tabs[i].count,
                        on: i == active,
                        onTap: () => widget.onChanged(tabs[i].value),
                      ),
                    ),
                  if (fit.more.isNotEmpty)
                    SizedBox(
                      width: moreWidth - 4,
                      child: Builder(
                        builder: (anchor) => _Pill(
                          label: context.l10n.tabMore,
                          on: false,
                          trailing: LucideIcons.chevronDown,
                          onTap: () => unawaited(
                            CompactPanelHost.active(context)
                                ? showMamMenuAt(
                                    anchor,
                                    entries: [
                                      for (final i in fit.more)
                                        MamMenuItem(
                                          label: tabs[i].label,
                                          onSelect: () => widget.onChanged(tabs[i].value),
                                        ),
                                    ],
                                  )
                                : showMenuEntriesAt(anchor, [
                                    for (final i in fit.more)
                                      MenuItem(
                                        label: tabs[i].label,
                                        icon: LucideIcons.panelTop,
                                        onSelect: () => widget.onChanged(tabs[i].value),
                                      ),
                                  ]),
                          ),
                        ),
                      ),
                    ),
                  if (showToggle)
                    SizedBox.square(
                      dimension: 28,
                      child: MamButton.icon(
                        icon: LucideIcons.slidersHorizontal,
                        active: _toolsOpen,
                        size: MamButtonSize.xs,
                        tooltip: context.l10n.searchSectionOptions(tabs[active].label),
                        onPressed: () => setState(() => _toolsOpen = !_toolsOpen),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (final t in tabs)
                if (_opened.contains(t.value))
                  Offstage(
                    key: ValueKey(t.value),
                    offstage: t.value != tabs[active].value,
                    child: AssetTabTools(
                      visible: !tray || (_toolsOpen && t.value == tabs[active].value),
                      child: TickerMode(enabled: t.value == tabs[active].value, child: t.content),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  /// Equal tabs share the row; label-sized ones take their width and share what is left.
  Widget _flex({required bool same, required double natural, required Widget child}) => same
      ? Expanded(child: child)
      : Flexible(
          flex: natural.round(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: math.min(natural, 40)),
            child: child,
          ),
        );
}

class _Pill extends StatefulWidget {
  const _Pill({required this.label, required this.on, required this.onTap, this.count, this.trailing});
  final String label;
  final int? count;
  final bool on;
  final VoidCallback onTap;
  final IconData? trailing;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    final color = on || _hover ? c.fg : c.fgMuted;
    final phone = assetPhone(context);
    final style = TextStyle(
      fontSize: CompactPanelHost.active(context)
          ? 11
          : phone
          ? 13
          : MamType.sm,
      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
      color: color,
      height: 1.2,
    );
    return Semantics(
      button: true,
      selected: on,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: usesDesktopSizes ? 22 : 24,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            padding: EdgeInsets.symmetric(
              horizontal: widget.trailing != null
                  ? 4
                  : CompactPanelHost.active(context) || phone
                  ? 6
                  : 10,
            ),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on
                  ? c.fg.withValues(alpha: 0.11)
                  : _hover
                  ? c.fg.withValues(alpha: 0.06)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      text: widget.label,
                      children: [
                        if (widget.count != null && widget.count! > 0)
                          TextSpan(
                            text: ' ${widget.count}',
                            style: TextStyle(color: c.fgFaint),
                          ),
                      ],
                    ),
                    style: style,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.trailing != null && usesDesktopSizes) ...[
                  const SizedBox(width: 4),
                  Icon(widget.trailing, size: 14, color: color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
