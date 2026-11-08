import 'package:flutter/material.dart';

import '../../app/theme.dart';

enum NoticeTone { info, warning, error }

/// Inline banner for important states (missing model, engine unavailable ...).
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key, required this.message, this.tone = NoticeTone.info, this.action, this.icon});

  final String message;
  final NoticeTone tone;
  final Widget? action;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (tone) {
      NoticeTone.info => scheme.primary,
      NoticeTone.warning => context.mam.warn,
      NoticeTone.error => scheme.error,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(MamRadius.card),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(
            icon ?? (tone == NoticeTone.info ? Icons.info_outline : Icons.warning_amber_rounded),
            color: color,
            size: 20,
          ),
          const SizedBox(width: Gap.md),
          Expanded(child: Text(message, style: Theme.of(context).textTheme.bodyMedium)),
          if (action != null) ...[const SizedBox(width: Gap.md), action!],
        ],
      ),
    );
  }
}
