import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'lucide_icons.dart';

/// Where a [showMamSheet] panel comes from.
enum MamSheetSide { start, end, bottom }

/// A side or bottom panel over the page (the web's `Sheet`): the library tree and the filters on
/// tablets and phones. A 40 px header with the title and a close button, the body, and an
/// optional footer; from the side `min(360, 90%)` wide, from the bottom at most 85% high.
Future<T?> showMamSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  MamSheetSide side = MamSheetSide.start,
  List<Widget> footer = const [],
}) => showGeneralDialog<T>(
  context: context,
  useRootNavigator: true,
  barrierDismissible: true,
  barrierLabel: context.l10n.close,
  barrierColor: Colors.black.withValues(alpha: 0.55),
  transitionDuration: MamMotion.of(context, MamMotion.slide),
  pageBuilder: (context, _, _) => _Sheet(title: title, side: side, footer: footer, builder: builder),
  transitionBuilder: (context, animation, _, child) => FadeTransition(
    opacity: animation,
    child: SlideTransition(
      position: Tween(
        begin: switch (side) {
          MamSheetSide.start => const Offset(-0.06, 0),
          MamSheetSide.end => const Offset(0.06, 0),
          MamSheetSide.bottom => const Offset(0, 0.06),
        },
        end: Offset.zero,
      ).chain(CurveTween(curve: Curves.easeOut)).animate(animation),
      child: child,
    ),
  ),
);

class _Sheet extends StatelessWidget {
  const _Sheet({required this.title, required this.side, required this.footer, required this.builder});

  final String title;
  final MamSheetSide side;
  final List<Widget> footer;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final bottomInset = keyboard > 0 ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final bottom = side == MamSheetSide.bottom;
    final panel = Material(
      color: c.surface1,
      clipBehavior: bottom ? Clip.antiAlias : Clip.none,
      borderRadius: bottom ? const BorderRadius.vertical(top: Radius.circular(14)) : null,
      child: Container(
        decoration: BoxDecoration(
          border: switch (side) {
            MamSheetSide.start => Border(right: BorderSide(color: c.lineStrong)),
            MamSheetSide.end => Border(left: BorderSide(color: c.lineStrong)),
            MamSheetSide.bottom => Border(top: BorderSide(color: c.lineStrong)),
          },
          boxShadow: c.shadowPop,
        ),
        // The footer's colour runs under the home indicator.
        padding: EdgeInsets.only(bottom: bottom && footer.isEmpty ? bottomInset : 0),
        child: Column(
          mainAxisSize: bottom ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 40,
              padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.close,
                    iconSize: 16,
                    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                    padding: EdgeInsets.zero,
                    color: c.fgFaint,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x),
                  ),
                ],
              ),
            ),
            if (bottom) Flexible(child: builder(context)) else Expanded(child: builder(context)),
            if (footer.isNotEmpty)
              Container(
                padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + (bottom ? bottomInset : 0)),
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (final (i, w) in footer.indexed) ...[if (i > 0) const SizedBox(width: 8), w],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    return switch (side) {
      // The keyboard lifts a bottom sheet, so the field being typed in stays in view.
      MamSheetSide.bottom => Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.min(size.height * 0.85, size.height - keyboard - MediaQuery.paddingOf(context).top - 8),
              minWidth: size.width,
            ),
            child: panel,
          ),
        ),
      ),
      _ => Align(
        alignment: side == MamSheetSide.start ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
        child: SizedBox(width: size.width * 0.9 < 360 ? size.width * 0.9 : 360, height: size.height, child: panel),
      ),
    };
  }
}
