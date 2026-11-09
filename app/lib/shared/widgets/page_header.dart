import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../layout/breakpoints.dart';
import '../layout/desktop_shell.dart' show ShellChrome;

/// Title row used at the top of every page. In Mac and iPad windows (with the toolbar and
/// the sidebar, which already say where you are) only the page's buttons show, on a slim
/// row, so the content gets the room.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const [], this.leading});

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    if (ShellChrome.hasToolbar(context)) {
      // (The title stays for screen readers.)
      final named = Semantics(header: true, label: title, child: const SizedBox.shrink());
      if (actions.isEmpty && leading == null) return SizedBox(height: Gap.sm, child: named);
      return Padding(
        padding: EdgeInsets.fromLTRB(context.gutter, Gap.sm, context.gutter, Gap.sm),
        child: Row(
          children: [
            named,
            if (leading != null) ...[leading!, const SizedBox(width: Gap.sm)],
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Gap.sm,
                runSpacing: Gap.sm,
                children: actions,
              ),
            ),
          ],
        ),
      );
    }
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
    // iPhone: the actions in the navigation bar at the top, a large title under them.
    if (compact && isTouchPlatform(context)) {
      return Padding(
        padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  ?leading,
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        children: [
                          for (final a in actions) ...[const SizedBox(width: Gap.sm), a],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineMedium?.copyWith(fontSize: 34, fontWeight: FontWeight.w700, height: 1.2),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
          ],
        ),
      );
    }
    final stacked = Padding(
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
    final row = Padding(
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
    if (actions.isEmpty) return row;
    // Tablets, narrow windows and panes beside a sidebar: the actions go under the title
    // when the page is too narrow for both on one line, so neither gets squeezed.
    if (WindowSize.of(context) != WindowSize.expanded) return stacked;
    return Padding(
      padding: EdgeInsets.fromLTRB(context.gutter, Gap.xl, context.gutter, Gap.lg),
      child: LayoutBuilder(
        builder: (context, box) => Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: Gap.md,
          spacing: Gap.lg,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: Gap.sm)],
                  Flexible(child: heading),
                ],
              ),
            ),
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
          ],
        ),
      ),
    );
  }
}
