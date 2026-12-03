import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';

/// Colour labels for assets, like Finder's (the web's `lib/labels.ts`): a quick way to mark and
/// find things by colour. Kept per project on this device until the server has a field for them;
/// a colour the server sends for an asset wins.
enum ColorLabel {
  red(Color(0xFFE5484D), Color(0xFFD13438)),
  orange(Color(0xFFF2A516), Color(0xFFC77700)),
  yellow(Color(0xFFE8D44D), Color(0xFFA68B00)),
  green(Color(0xFF2FB35A), Color(0xFF19803C)),
  blue(Color(0xFF4C8DFF), Color(0xFF1F62D6)),
  purple(Color(0xFF8E6CF0), Color(0xFF6A45C9)),
  grey(Color(0xFF8B95A3), Color(0xFF6B7280));

  const ColorLabel(this.dark, this.light);

  /// The label's colour in the dark and the light theme (`lib/ui-colors.ts`).
  final Color dark;
  final Color light;

  /// The colours chosen in Settings → Preferences → Colours (null: the default).
  static Color? Function(BuildContext context, ColorLabel label)? override;

  Color of(BuildContext context) => override?.call(context, this) ?? (context.mam.isDark ? dark : light);

  String label(BuildContext context) {
    final l10n = context.l10n;
    return switch (this) {
      red => l10n.labelRed,
      orange => l10n.labelOrange,
      yellow => l10n.labelYellow,
      green => l10n.labelGreen,
      blue => l10n.labelBlue,
      purple => l10n.labelPurple,
      grey => l10n.labelGrey,
    };
  }

  /// The label named [id] ("red"), or null.
  static ColorLabel? tryParse(Object? id) => values.where((l) => l.name == id).firstOrNull;
}

/// A label's dot (cards, menus, the filter panel).
class ColorLabelDot extends StatelessWidget {
  const ColorLabelDot(this.label, {super.key, this.size = 10});

  final ColorLabel label;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: label.of(context), shape: BoxShape.circle),
  );
}
