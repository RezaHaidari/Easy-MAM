import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../mam_button.dart';

/// One action of a [SelectionBar].
class SelectionAction {
  const SelectionAction({required this.icon, required this.label, required this.onPressed, this.danger = false});

  final IconData icon;
  final String label;

  /// Gets the button's context (to open a menu at it); null when the action does not fit
  /// the selection.
  final void Function(BuildContext button)? onPressed;
  final bool danger;
}

/// What can be done with the selected items. Desktops: a band over the results (the web's
/// batch bar); iPhone: a toolbar at the bottom.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.count, required this.onClear, required this.actions, this.onSelectAll});

  final int count;
  final VoidCallback onClear;
  final VoidCallback? onSelectAll;
  final List<SelectionAction> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    if (!isDesktopPlatform) {
      return Container(
        decoration: BoxDecoration(
          color: c.material,
          border: Border(top: BorderSide(color: c.hairline, width: 0.5)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final a in actions)
                  Builder(
                    builder: (button) => IconButton(
                      tooltip: a.label,
                      color: a.danger ? c.danger : c.accent,
                      onPressed: a.onPressed == null ? null : () => a.onPressed!(button),
                      icon: Icon(a.icon),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
      decoration: BoxDecoration(
        color: c.surfaceSel,
        border: Border(bottom: BorderSide(color: c.accent.withValues(alpha: 0.4))),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Labelled buttons when there is room for them, icons (with tooltips) otherwise.
          final labels = box.maxWidth > 300 + actions.length * 140;
          return Row(
            children: [
              MamButton.icon(icon: Icons.close_rounded, tooltip: l10n.selectionClear, onPressed: onClear),
              const SizedBox(width: 4),
              Text(l10n.selectedCount(count), style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              if (onSelectAll != null) ...[
                const SizedBox(width: Gap.sm),
                MamButton(
                  label: l10n.selectAll,
                  variant: MamButtonVariant.ghost,
                  size: MamButtonSize.sm,
                  onPressed: onSelectAll,
                ),
              ],
              const SizedBox(width: Gap.md),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Row(
                    children: [
                      for (final a in actions) ...[
                        const SizedBox(width: 6),
                        Builder(
                          builder: (button) => MamButton(
                            icon: a.icon,
                            label: labels ? a.label : null,
                            tooltip: labels ? null : a.label,
                            size: MamButtonSize.sm,
                            variant: a.danger ? MamButtonVariant.danger : MamButtonVariant.standard,
                            onPressed: a.onPressed == null ? null : () => a.onPressed!(button),
                          ),
                        ),
                      ],
                    ],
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
