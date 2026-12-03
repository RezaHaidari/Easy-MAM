import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../layout/breakpoints.dart';

/// Shows [builder] in a popover under the widget of [anchor], as the web's Apple-skin
/// popover (`components/ui/overlay.tsx` Popover): the window material, a hairline edge,
/// 10-pt corners, 3 pt below its button, its right edge on the button's ([alignEnd]).
/// On phones it is a sheet from the bottom instead. Resolves when it closes.
Future<T?> showMamPopover<T>(
  BuildContext anchor, {
  required WidgetBuilder builder,
  double width = 320,
  double? maxHeight,
  bool alignEnd = true,
  bool sheetOnPhones = true,
}) {
  if (sheetOnPhones && isTouchPlatform(anchor) && MediaQuery.sizeOf(anchor).shortestSide < 600) {
    return showModalBottomSheet<T>(
      context: anchor,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: anchor.mam.surface1,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: builder(context),
      ),
    );
  }
  final box = anchor.findRenderObject()! as RenderBox;
  final navigator = Navigator.of(anchor, rootNavigator: true);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  return navigator.push<T>(
    _PopoverRoute<T>(
      anchor: rect,
      width: width,
      maxHeight: maxHeight,
      alignEnd: alignEnd,
      builder: builder,
      barrierLabel: MaterialLocalizations.of(anchor).modalBarrierDismissLabel,
      capturedThemes: InheritedTheme.capture(from: anchor, to: navigator.context),
    ),
  );
}

class _PopoverRoute<T> extends PopupRoute<T> {
  _PopoverRoute({
    required this.anchor,
    required this.width,
    required this.maxHeight,
    required this.alignEnd,
    required this.builder,
    required this.barrierLabel,
    required this.capturedThemes,
  });

  final Rect anchor;
  final double width;
  final double? maxHeight;
  final bool alignEnd;
  final WidgetBuilder builder;
  final CapturedThemes capturedThemes;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 120);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final screen = MediaQuery.sizeOf(context);
    final w = width.clamp(0.0, screen.width - 16);
    final left = (alignEnd ? anchor.right - w : anchor.left).clamp(8.0, screen.width - w - 8);
    final top = anchor.bottom + 3;
    final height = (maxHeight ?? double.infinity).clamp(0.0, screen.height - top - 8);
    return capturedThemes.wrap(
      Builder(
        builder: (context) {
          final c = context.mam;
          return Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                width: w,
                child: FadeTransition(
                  opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: height),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MamRadius.popover),
                        boxShadow: c.shadowPop,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(MamRadius.popover),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                          child: Material(
                            type: MaterialType.transparency,
                            child: Container(
                              decoration: BoxDecoration(
                                color: c.material,
                                borderRadius: BorderRadius.circular(MamRadius.popover),
                                border: Border.all(color: c.hairline, width: 0.5),
                              ),
                              child: builder(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
