import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Shortest sideways travel (px) that counts as a swipe (the web's `lib/swipe.ts`).
const double swipeMin = 60;

/// Which way a finger stroke turns the page: 1 = next, -1 = previous, 0 = not a swipe. Mostly
/// vertical strokes are scrolls; right-to-left pages turn the other way.
int swipeStep(double dx, double dy, {bool rtl = false}) {
  if (dx.abs() < swipeMin || dx.abs() < dy.abs() * 1.5) return 0;
  return (dx < 0) != rtl ? 1 : -1;
}

/// Touch screens: swipe left or right for the next or previous item (preview, Quick Look).
/// Sliders and other horizontal drags inside keep their own gesture (they win the arena).
class SwipePager extends StatefulWidget {
  const SwipePager({super.key, required this.onSwipe, required this.child});

  final ValueChanged<int> onSwipe;
  final Widget child;

  @override
  State<SwipePager> createState() => _SwipePagerState();
}

class _SwipePagerState extends State<SwipePager> {
  Offset? _from;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      _from = e.kind == PointerDeviceKind.touch ? e.position : null;
    },
    onPointerCancel: (_) => _from = null,
    onPointerUp: (e) {
      final from = _from;
      _from = null;
      if (from == null) return;
      final d = e.position - from;
      final step = swipeStep(d.dx, d.dy, rtl: Directionality.of(context) == TextDirection.rtl);
      if (step != 0) widget.onSwipe(step);
    },
    child: widget.child,
  );
}
