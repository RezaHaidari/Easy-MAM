import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/activity.dart';
import '../activity_text.dart';

/// Monospace style for log text, with fallbacks per platform.
const logFont = TextStyle(
  fontFamily: 'Menlo',
  fontFamilyFallback: ['SF Mono', 'Consolas', 'DejaVu Sans Mono', 'monospace'],
  fontSize: 12,
  height: 1.45,
);

/// One log line: time, level tag and message (selectable). Warnings and errors are tinted.
class LogLine extends StatelessWidget {
  const LogLine({super.key, required this.entry});

  final ActivityEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = levelColor(context, entry.level);
    final problem = entry.level.index >= LogLevel.warn.index;
    return Container(
      color: problem ? color.withValues(alpha: 0.06) : null,
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 102,
            child: Text(
              formatTimeOfDay(entry.time, millis: true),
              style: logFont.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              entry.level.name.toUpperCase(),
              style: logFont.copyWith(color: color, fontWeight: FontWeight.w700, fontSize: 11),
            ),
          ),
          Expanded(
            child: SelectableText(
              entry.message,
              style: logFont.copyWith(
                color: entry.level == LogLevel.debug ? scheme.onSurfaceVariant : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
