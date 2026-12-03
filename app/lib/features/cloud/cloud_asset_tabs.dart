import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/menu_entries.dart';

/// A side tab of the asset page.
class AssetSideTab {
  const AssetSideTab({required this.value, required this.label, required this.content, this.count});
  final String value;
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
  }) {
    final count = natural.length;
    List<int> pick(int n) =>
        active >= n ? [for (var i = 0; i < n - 1; i++) i, active] : [for (var i = 0; i < n; i++) i];
    double room(int n) => width - padding - (n < count ? moreWidth : 0);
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

class _AssetSideTabsState extends State<AssetSideTabs> {
  /// Tabs opened so far (their content stays, as Radix keeps nothing but the app keeps state).
  final _opened = <String>{};

  TextStyle _style(BuildContext context, {required bool on}) =>
      TextStyle(fontSize: MamType.sm, fontWeight: on ? FontWeight.w600 : FontWeight.w500, height: 1.2);

  /// A tab's natural width: its label (and count) at the active weight, its padding, and the gap.
  double _natural(BuildContext context, AssetSideTab tab) {
    final style = _style(context, on: true);
    final painter = TextPainter(
      text: TextSpan(text: tab.count != null && tab.count! > 0 ? '${tab.label} ${tab.count}' : tab.label, style: style),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return (w + 20).ceilToDouble() + 3;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final tabs = widget.tabs;
    final active = math.max(0, tabs.indexWhere((t) => t.value == widget.value));
    _opened.add(tabs[active].value);
    final desktop = usesDesktopSizes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: desktop ? 28 : 44,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final natural = [for (final t in tabs) _natural(context, t)];
              final fit = AssetSideTabs.fit(natural: natural, active: active, width: box.maxWidth + 12);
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
                      width: AssetSideTabs.moreWidth - 4,
                      child: Builder(
                        builder: (anchor) => _Pill(
                          label: context.l10n.tabMore,
                          on: false,
                          trailing: LucideIcons.chevronDown,
                          onTap: () => unawaited(
                            showMenuEntriesAt(anchor, [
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
                    child: TickerMode(enabled: t.value == tabs[active].value, child: t.content),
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
    final style = TextStyle(
      fontSize: MamType.sm,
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
            height: usesDesktopSizes ? 22 : 32,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            padding: EdgeInsets.symmetric(horizontal: widget.trailing != null ? 4 : 10),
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
                if (widget.trailing != null) ...[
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
