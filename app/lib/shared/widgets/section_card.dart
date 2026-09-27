import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Titled group of rows inside a bordered card (settings, models).
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, this.description, required this.children, this.trailing});

  final String title;
  final String? description;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: Gap.xs, bottom: Gap.sm),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (description != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          description!,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(indent: Gap.lg, endIndent: Gap.lg),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A label/description on the left and a control on the right.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.title, this.description, required this.control});

  final String title;
  final String? description;
  final Widget control;

  /// Below this width the control moves under the text instead of beside it.
  static const stackBelow = 440.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
        if (description != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              description!,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth < stackBelow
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
