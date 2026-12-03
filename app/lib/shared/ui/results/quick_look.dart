import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/ui/strings.dart';

import '../../../app/theme.dart';
import '../lucide_icons.dart';
import '../mam_button.dart';
import '../rating_stars.dart';
import '../swipe.dart';
import 'result_asset.dart';
import 'result_cards.dart' show formatBytesWeb;
import 'results_view.dart';

/// A full-window look at one result (`preview/quick-look.tsx`, Space as in a desktop file
/// browser): play or zoom it, step through the results with ← / →, Enter opens it, Esc
/// returns to the list with the selection kept. [onIndex] follows the steps.
Future<void> showQuickLook<T>(
  BuildContext context, {
  required List<T> items,
  required int index,
  required ResultAsset Function(T) asset,
  required ResultMedia<T> media,
  required void Function(T item, {double? seconds}) onOpen,
  required ValueChanged<int> onIndex,
  Future<void> Function(T item, int? rating)? onRate,
}) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: false,
    transitionDuration: MamMotion.of(context, MamMotion.fade),
    reverseTransitionDuration: MamMotion.of(context, MamMotion.fade),
    pageBuilder: (context, _, _) =>
        QuickLook<T>(
          items: items,
          index: index,
          asset: asset,
          media: media,
          onOpen: onOpen,
          onIndex: onIndex,
          onRate: onRate,
        ),
    transitionsBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  ),
);

class QuickLook<T> extends StatefulWidget {
  const QuickLook({
    super.key,
    required this.items,
    required this.index,
    required this.asset,
    required this.media,
    required this.onOpen,
    required this.onIndex,
    this.onRate,
  });

  /// Rates what is on screen (null: ratings are off here).
  final Future<void> Function(T item, int? rating)? onRate;
  final List<T> items;
  final int index;
  final ResultAsset Function(T) asset;
  final ResultMedia<T> media;
  final void Function(T item, {double? seconds}) onOpen;
  final ValueChanged<int> onIndex;

  @override
  State<QuickLook<T>> createState() => _QuickLookState<T>();
}

class _QuickLookState<T> extends State<QuickLook<T>> {
  late int _i = widget.index;

  /// Ratings given here, shown at once (by item key).
  final _rated = <String, int?>{};

  void _rate(int? n) {
    final rate = widget.onRate;
    if (rate == null) return;
    setState(() => _rated[widget.asset(_item).key] = n);
    unawaited(rate(_item, n));
  }

  static final _digits = {
    LogicalKeyboardKey.digit0: 0,
    LogicalKeyboardKey.digit1: 1,
    LogicalKeyboardKey.digit2: 2,
    LogicalKeyboardKey.digit3: 3,
    LogicalKeyboardKey.digit4: 4,
    LogicalKeyboardKey.digit5: 5,
  };

  T get _item => widget.items[_i];

  @override
  void initState() {
    super.initState();
    // Before the player's own keys, which use ← / → for frame steps.
    HardwareKeyboard.instance.addHandler(_key);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  void _go(int i) {
    final to = i.clamp(0, widget.items.length - 1);
    if (to == _i) return;
    setState(() => _i = to);
    widget.onIndex(to);
  }

  void _close() => Navigator.of(context).pop();

  void _open() {
    _close();
    widget.onOpen(_item);
  }

  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final keys = HardwareKeyboard.instance;
    final playable = widget.asset(_item).playable;
    final step = keys.isAltPressed || keys.isShiftPressed || !playable;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.escape:
        _close();
      case LogicalKeyboardKey.space when !playable:
        _close();
      case LogicalKeyboardKey.arrowRight when step:
        _go(_i + 1);
      case LogicalKeyboardKey.arrowLeft when step:
        _go(_i - 1);
      case LogicalKeyboardKey.pageDown:
        _go(_i + 1);
      case LogicalKeyboardKey.pageUp:
        _go(_i - 1);
      case LogicalKeyboardKey.enter:
        _open();
      // 1–5 rate what is on screen, 0 clears (Shift+number works too, as in the results).
      case final k
          when widget.onRate != null && _digits.containsKey(k) && !keys.isControlPressed && !keys.isMetaPressed &&
              !keys.isAltPressed:
        final n = _digits[k]!;
        _rate(n == 0 ? null : n);
      default:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.asset(_item);
    final c = context.mam;
    final meta = kindMeta(a.kind);
    final wide = MediaQuery.sizeOf(context).width >= 768;
    final white60 = Colors.white.withValues(alpha: 0.6);
    final facts = [
      a.mediaId,
      if (a.playable) smpte(a.durationSec, a.fps),
      if (a.dimensions.isNotEmpty) a.dimensions,
      if (a.fps > 0) '${fpsLabel(a.fps)} fps',
      formatBytesWeb(a.size),
      formatDateTime(a.created),
    ];
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: tr.libQuickLookN(a.name),
      child: Material(
        color: Colors.black.withValues(alpha: 0.95),
        child: SafeArea(
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Icon(meta.icon, size: 16, color: meta.color(c)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            a.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: Colors.white),
                          ),
                        ),
                        if (widget.onRate != null) ...[
                          const SizedBox(width: 12),
                          RatingStars(
                            value: _rated.containsKey(a.key) ? _rated[a.key] : a.rating,
                            small: true,
                            onChanged: _rate,
                          ),
                        ],
                        if (wide) ...[
                          const SizedBox(width: 12),
                          for (final (i, f) in facts.indexed) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Text(
                              f,
                              style: MamType.mono(size: MamType.xs, color: white60),
                            ),
                          ],
                        ],
                        const SizedBox(width: 12),
                        Text(
                          '${_i + 1} / ${widget.items.length}',
                          style: MamType.mono(size: MamType.xs, color: white60),
                        ),
                        const SizedBox(width: 12),
                        MamButton.primary(
                          label: tr.libOpen,
                          icon: LucideIcons.externalLink,
                          size: MamButtonSize.sm,
                          onPressed: _open,
                        ),
                        const SizedBox(width: 12),
                        _RoundButton(icon: LucideIcons.x, label: tr.libClose, size: 32, round: false, onTap: _close),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  // Touch screens: swipe left or right through the results.
                  child: SwipePager(
                    onSwipe: (step) => _go(_i + step),
                    child: Stack(
                    fit: StackFit.expand,
                    children: [
                      KeyedSubtree(key: ValueKey(a.key), child: widget.media.media(context, _item, quickLook: true)),
                      if (_i > 0)
                        PositionedDirectional(
                          start: 8,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _RoundButton(
                              icon: LucideIcons.chevronLeft,
                              label: tr.libPrevious,
                              onTap: () => _go(_i - 1),
                            ),
                          ),
                        ),
                      if (_i < widget.items.length - 1)
                        PositionedDirectional(
                          end: 8,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _RoundButton(
                              icon: LucideIcons.chevronRight,
                              label: tr.libNext,
                              onTap: () => _go(_i + 1),
                            ),
                          ),
                        ),
                    ],
                  ),
                  ),
                ),
                SizedBox(
                  height: 28,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final (i, hint) in [
                        a.playable ? tr.libAltOrPageUpDownPrevious : tr.libPreviousNext,
                        tr.libEnterOpen,
                        if (widget.onRate != null) tr.browseRateKeys,
                        tr.libEscClose,
                      ].indexed) ...[
                        if (i > 0) const SizedBox(width: 16),
                        Text(
                          hint,
                          style: TextStyle(fontSize: MamType.xs, color: Colors.white.withValues(alpha: 0.5)),
                        ),
                      ],
                    ],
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

/// The 40-pt round arrows at the sides (or the 32-pt close button).
class _RoundButton extends StatefulWidget {
  const _RoundButton({required this.icon, required this.label, required this.onTap, this.size = 40, this.round = true});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final bool round;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    child: MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: _hover
                ? Colors.white.withValues(alpha: widget.round ? 0.15 : 0.10)
                : (widget.round ? Colors.black.withValues(alpha: 0.5) : Colors.transparent),
            shape: widget.round ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.round ? null : BorderRadius.circular(6),
          ),
          child: Icon(widget.icon, size: widget.round ? 20 : 16, color: Colors.white),
        ),
      ),
    ),
  );
}
