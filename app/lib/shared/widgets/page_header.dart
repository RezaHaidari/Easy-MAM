import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../layout/breakpoints.dart';

/// Title row used at the top of every page.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const [], this.leading});

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = WindowSize.of(context).isCompact;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: theme.textTheme.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
    // Phones and narrow windows: the actions go under the title, so neither gets squeezed.
    if (WindowSize.of(context) != WindowSize.expanded && actions.isNotEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(context.gutter, Gap.lg, context.gutter, Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: Gap.sm)],
                Expanded(child: heading),
              ],
            ),
            const SizedBox(height: Gap.md),
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: actions),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(context.gutter, compact ? Gap.lg : Gap.xl, context.gutter, Gap.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: Gap.sm)],
          Expanded(child: heading),
          for (final a in actions) ...[const SizedBox(width: Gap.sm), a],
        ],
      ),
    );
  }
}
