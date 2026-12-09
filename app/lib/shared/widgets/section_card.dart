import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../ui/mam_field.dart' show MamSwitch;

/// The text a settings page is filtered by; sections and rows that do not match hide.
class SettingsQuery extends InheritedWidget {
  const SettingsQuery({super.key, required this.query, required super.child});

  final String query;

  static String of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsQuery>()?.query.trim().toLowerCase() ?? '';

  /// Whether any of [texts] contains every word of [query] (lowercase).
  static bool matches(String query, Iterable<String?> texts) {
    if (query.isEmpty) return true;
    final haystack = texts.whereType<String>().join(' ').toLowerCase();
    return query.split(RegExp(r'\s+')).every(haystack.contains);
  }

  @override
  bool updateShouldNotify(SettingsQuery oldWidget) => query != oldWidget.query;
}

/// Titled group of rows inside a bordered card (settings, models). Under a
/// [SettingsQuery] only matching rows show (all of them when the title matches), and
/// the card hides when nothing matches.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, this.description, required this.children, this.trailing});

  final String title;
  final String? description;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = SettingsQuery.of(context);
    final children = SettingsQuery.matches(query, [title, description])
        ? this.children
        : [
            for (final c in this.children)
              if (c is SettingRow && SettingsQuery.matches(query, [c.title, c.description, ...c.keywords])) c,
          ];
    if (children.isEmpty) return const SizedBox.shrink();
    final c = context.mam;
    final rows = [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) Divider(indent: Gap.lg, endIndent: usesDesktopSizes ? Gap.lg : 0, color: c.line),
        children[i],
      ],
    ];
    if (!usesDesktopSizes) {
      // iOS: an inset grouped list, the heading above it and the explanation under it.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.sm, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint, fontSize: 13, letterSpacing: 0.2),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          Material(
            color: c.surface1,
            borderRadius: BorderRadius.circular(MamRadius.card),
            clipBehavior: Clip.antiAlias,
            child: Column(children: rows),
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, 6, Gap.lg, 0),
              child: Text(description!, style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint, fontSize: 13)),
            ),
        ],
      );
    }
    // Desktop: the web's settings card, a titled band over the rows.
    return Material(
      color: c.surface1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MamRadius.card),
        side: BorderSide(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 7),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 12)),
                      if (description != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            description!,
                            style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint, fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          ...rows,
        ],
      ),
    );
  }
}

/// A label/description on the left and a control on the right.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.title, this.description, required this.control, this.keywords = const []});

  final String title;
  final String? description;
  final Widget control;

  /// More words the settings search finds this row by.
  final List<String> keywords;

  /// Below this width the control moves under the text instead of beside it.
  static const stackBelow = 440.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: usesDesktopSizes ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
        if (description != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(description!, style: theme.textTheme.bodySmall?.copyWith(color: context.mam.fgFaint)),
          ),
      ],
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: Gap.lg, vertical: usesDesktopSizes ? 10 : Gap.md),
      child: LayoutBuilder(
        // A switch stays beside its text however narrow the row.
        builder: (context, c) => c.maxWidth < stackBelow && control is! MamSwitch
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  text,
                  const SizedBox(height: Gap.sm),
                  Align(alignment: Alignment.centerRight, child: control),
                ],
              )
            : Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: Gap.lg),
                  control,
                ],
              ),
      ),
    );
  }
}
