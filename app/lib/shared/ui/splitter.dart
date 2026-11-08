import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';

/// Two panes side by side with a draggable divider between them (the web's resizable
/// panels). The [side] pane keeps its width as a fraction of the whole, between [min] and
/// [max]; it is remembered by [id] while the app runs.
class Splitter extends StatefulWidget {
  const Splitter({
    super.key,
    required this.id,
    required this.main,
    required this.side,
    this.sideAtEnd = true,
    this.initial = 0.32,
    this.min = 0.2,
    this.max = 0.55,
    this.minSideWidth = 300,
    this.minMainWidth = 360,
  });

  final String id;
  final Widget main;
  final Widget side;

  /// The side pane on the right (true) or the left.
  final bool sideAtEnd;
  final double initial;
  final double min;
  final double max;
  final double minSideWidth;
  final double minMainWidth;

  static final _fractions = <String, double>{};

  @override
  State<Splitter> createState() => _SplitterState();
}

class _SplitterState extends State<Splitter> {
  late double _fraction = Splitter._fractions[widget.id] ?? widget.initial;
  bool _hover = false;
  bool _drag = false;

  void _set(double f) {
    setState(() => _fraction = f.clamp(widget.min, widget.max));
    Splitter._fractions[widget.id] = _fraction;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return LayoutBuilder(
      builder: (context, box) {
        final total = box.maxWidth;
        final sideWidth = (total * _fraction).clamp(
          widget.minSideWidth.clamp(0.0, total),
          (total - widget.minMainWidth).clamp(widget.minSideWidth.clamp(0.0, total), total),
        );
        final lit = _hover || _drag;
        final divider = MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => setState(() => _drag = true),
            onHorizontalDragEnd: (_) => setState(() => _drag = false),
            onHorizontalDragUpdate: (d) {
              final delta = widget.sideAtEnd ? -d.delta.dx : d.delta.dx;
              _set((sideWidth + delta) / total);
            },
            onDoubleTap: () => _set(widget.initial),
            child: SizedBox(
              width: 5,
              child: Center(
                child: AnimatedContainer(
                  duration: MamMotion.fast,
                  width: lit ? 3 : 1,
                  color: lit ? c.accent : c.line,
                ),
              ),
            ),
          ),
        );
        final side = SizedBox(width: sideWidth, child: widget.side);
        final main = Expanded(child: widget.main);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.sideAtEnd ? [main, divider, side] : [side, divider, main],
        );
      },
    );
  }
}

/// Keyboard shortcut helper: [LogicalKeyboardKey.meta] on Apple platforms, control elsewhere.
SingleActivator primaryShortcut(LogicalKeyboardKey key, {bool shift = false, bool alt = false}) => SingleActivator(
  key,
  meta: isApplePlatform,
  control: !isApplePlatform,
  shift: shift,
  alt: alt,
);
