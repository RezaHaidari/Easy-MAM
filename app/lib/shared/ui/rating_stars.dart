import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'lucide_icons.dart';

/// Five stars (the web's `RatingStars`): click a star to rate, the same star again to clear;
/// arrow keys move, 1–5 rate and 0 clears while it has focus. Without [onChanged] it is just a
/// picture of the rating.
class RatingStars extends StatefulWidget {
  const RatingStars({super.key, required this.value, this.onChanged, this.small = false, this.disabled = false});

  final int? value;
  final ValueChanged<int?>? onChanged;

  /// 14 px stars (cards, lists) instead of 18 px.
  final bool small;
  final bool disabled;

  @override
  State<RatingStars> createState() => _RatingStarsState();
}

class _RatingStarsState extends State<RatingStars> {
  int? _hover;

  bool get _readOnly => widget.onChanged == null || widget.disabled;

  void _set(int? v) {
    if (_readOnly) return;
    widget.onChanged!(v == widget.value ? null : v);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (_readOnly || e is KeyUpEvent) return KeyEventResult.ignored;
    final v = widget.value ?? 0;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowUp) {
      widget.onChanged!(v >= 5 ? 5 : v + 1);
    } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowDown) {
      widget.onChanged!(v <= 1 ? null : v - 1);
    } else if (RegExp(r'^[0-5]$').hasMatch(e.character ?? '')) {
      final n = int.parse(e.character!);
      widget.onChanged!(n == 0 ? null : n);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final shown = _hover ?? widget.value ?? 0;
    final size = widget.small ? 14.0 : 18.0;
    return Semantics(
      label: widget.value == null ? l10n.ratingNone : l10n.ratingOf5(widget.value!),
      child: Focus(
        canRequestFocus: !_readOnly,
        onKeyEvent: _key,
        child: MouseRegion(
          onExit: (_) => setState(() => _hover = null),
          child: Opacity(
            opacity: widget.disabled ? 0.6 : 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var n = 1; n <= 5; n++)
                  MouseRegion(
                    cursor: _readOnly ? MouseCursor.defer : SystemMouseCursors.click,
                    onEnter: _readOnly ? null : (_) => setState(() => _hover = n),
                    child: GestureDetector(
                      onTap: _readOnly ? null : () => _set(n),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Opacity(
                          opacity: _hover != null && n <= shown ? 0.8 : 1,
                          child: n <= shown
                              ? Icon(Icons.star_rounded, size: size + 2, color: c.warn)
                              : Icon(LucideIcons.star, size: size, color: c.lineStrong),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
