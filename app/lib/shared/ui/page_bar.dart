import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../layout/compact_panel.dart';
import 'mam_button.dart';
import 'mam_menu.dart';

/// One line of page controls in a tray or narrow desktop pane.
class CompactToolbar extends StatelessWidget {
  const CompactToolbar({super.key, required this.leading, this.actions = const []});
  final Widget leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.mam.line)),
    ),
    child: Row(
      spacing: 4,
      children: [
        Expanded(child: leading),
        ...actions,
      ],
    ),
  );
}

class ToolbarMenuButton extends StatelessWidget {
  const ToolbarMenuButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.entries,
    this.label,
    this.active = false,
  });
  final IconData icon;
  final String tooltip;
  final String? label;
  final bool active;
  final List<MamMenuEntry> Function() entries;

  @override
  Widget build(BuildContext context) => MamButton(
    icon: icon,
    label: label,
    tooltip: tooltip,
    active: active,
    size: MamButtonSize.sm,
    variant: MamButtonVariant.toolbar,
    onPressed: () => showMamMenuAt(context, entries: entries()),
  );
}

/// The title strip at the top of a web page (Uploads, Activity, Recycle bin, Saved): at least
/// 44 pt, a hairline under it, the page's icon and name (13 pt semibold), its buttons at the
/// end. [middle] sits between the title and the buttons (a progress meter).
class MamPageBar extends StatelessWidget {
  const MamPageBar({
    super.key,
    required this.title,
    required this.icon,
    this.iconColor,
    this.actions = const [],
    this.middle,
  });

  final String title;
  final IconData icon;

  /// The icon's colour (faint when null; the accent on Uploads and Saved).
  final Color? iconColor;
  final List<Widget> actions;
  final Widget? middle;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 6,
        children: [
          Semantics(
            header: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: iconColor ?? c.fgFaint),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                ),
              ],
            ),
          ),
          if (CompactPanelHost.active(context)) ...[
            ?middle,
            ...actions,
          ] else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (middle != null) ...[middle!, const SizedBox(width: 8)],
                for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 8), a],
              ],
            ),
        ],
      ),
    );
  }
}

/// The web's `Tabs` strip in the Apple skin: 28 pt, a hairline under it, compact pill tabs
/// (22 pt, the open one filled), each as wide as its label.
class MamTabStrip extends StatelessWidget {
  const MamTabStrip({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.height = 28,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (i, label) in labels.indexed) ...[
              if (i > 0) const SizedBox(width: 2),
              _StripTab(label: label, on: i == selected, onTap: () => onSelected(i)),
            ],
          ],
        ),
      ),
    );
  }
}

class _StripTab extends StatefulWidget {
  const _StripTab({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_StripTab> createState() => _StripTabState();
}

class _StripTabState extends State<_StripTab> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    return Semantics(
      button: true,
      selected: on,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: usesDesktopSizes ? 22 : 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? c.fg.withValues(alpha: 0.11) : (_hover ? c.fg.withValues(alpha: 0.06) : Colors.transparent),
              borderRadius: BorderRadius.circular(MamRadius.tab),
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: MamType.sm,
                color: on || _hover ? c.fg : c.fgMuted,
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
