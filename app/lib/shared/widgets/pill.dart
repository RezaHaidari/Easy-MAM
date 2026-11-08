import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Small capsule label (status, size, license ...), as the web's Apple pills: tinted fill,
/// no border, 11-pt semibold. [filled] gives a stronger tint.
class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, this.color, this.icon, this.filled = false, this.dot = false});

  final String label;
  final Color? color;
  final IconData? icon;
  final bool filled;

  /// A 6-pt dot before the label (live states).
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final m = context.mam;
    final c = color ?? m.fgMuted;
    final background = color == null ? m.fg.withValues(alpha: 0.09) : c.withValues(alpha: filled ? 0.18 : 0.12);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7, vertical: isDesktopPlatform ? 2 : 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(MamRadius.capsule)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
          ],
          if (icon != null) ...[Icon(icon, size: 11, color: c), const SizedBox(width: 3)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}
