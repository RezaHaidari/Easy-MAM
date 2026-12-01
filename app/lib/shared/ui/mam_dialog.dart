import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'lucide_icons.dart';
import 'mam_button.dart';
import 'mam_field.dart';
import 'mam_form.dart';

enum MamDialogSize {
  sm(420),
  md(600),
  lg(860),
  xl(1120);

  const MamDialogSize(this.width);
  final double width;
}

bool get _cupertino => defaultTargetPlatform == TargetPlatform.iOS;

/// The v4 dialog: a header band (icon, title, close button), a scrolling body and a footer
/// of right-aligned buttons. Shown with [showMamDialog].
class MamDialog extends StatelessWidget {
  const MamDialog({
    super.key,
    required this.title,
    this.icon,
    this.description,
    required this.body,
    this.actions = const [],
    this.size = MamDialogSize.sm,
    this.padBody = true,
    this.iconColor,
    this.footerLeading,
    this.headerActions = const [],
    this.scrollable = true,
    this.onClose,
  });

  final String title;
  final IconData? icon;
  final String? description;
  final Widget body;
  final List<Widget> actions;
  final MamDialogSize size;

  /// Pads the body by 16 pt (off for lists that reach the edges).
  final bool padBody;

  /// The icon's colour (muted when null).
  final Color? iconColor;

  /// At the start of the footer, before the buttons (a summary line).
  final Widget? footerLeading;

  /// Small controls in the title bar, before the close button.
  final List<Widget> headerActions;

  /// The body scrolls (off when it lays out its own scrolling parts).
  final bool scrollable;

  /// Instead of closing the route (e.g. refuse while busy).
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final theme = Theme.of(context);
    final sheet = !usesDesktopSizes;
    final close = onClose ?? () => Navigator.maybePop(context);
    final header = Container(
      height: sheet ? 52 : 40,
      padding: EdgeInsets.only(left: sheet ? Gap.lg : Gap.md, right: sheet ? Gap.xs : 4),
      decoration: BoxDecoration(
        color: c.surface1,
        border: Border(bottom: BorderSide(color: c.hairline)),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: sheet ? 18 : 14, color: iconColor ?? c.fgMuted),
            const SizedBox(width: Gap.sm),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontSize: sheet ? 17 : 12, fontWeight: FontWeight.w600),
            ),
          ),
          ...headerActions,
          if (sheet)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              onPressed: close,
              child: Text(MaterialLocalizations.of(context).closeButtonLabel),
            )
          else
            _CloseButton(onPressed: close),
        ],
      ),
    );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (description != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Text(
              description!,
              style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
            ),
          ),
        Flexible(
          child: scrollable
              ? SingleChildScrollView(padding: padBody ? const EdgeInsets.all(Gap.lg) : EdgeInsets.zero, child: body)
              : Padding(padding: padBody ? const EdgeInsets.all(Gap.lg) : EdgeInsets.zero, child: body),
        ),
        if (actions.isNotEmpty || footerLeading != null)
          Container(
            padding: EdgeInsets.fromLTRB(Gap.md, 10, Gap.md, sheet ? Gap.md : 10),
            decoration: BoxDecoration(
              color: c.surface1,
              border: Border(top: BorderSide(color: c.hairline)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  if (footerLeading != null) Expanded(child: footerLeading!) else const Spacer(),
                  const SizedBox(width: Gap.sm),
                  Flexible(
                    flex: 0,
                    child: Wrap(alignment: WrapAlignment.end, spacing: Gap.sm, runSpacing: Gap.sm, children: actions),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    if (sheet) return content;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: size.width),
        child: content,
      ),
    );
  }
}

class _CloseButton extends StatefulWidget {
  const _CloseButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  State<_CloseButton> createState() => _CloseButtonState();
}

class _CloseButtonState extends State<_CloseButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: MaterialLocalizations.of(context).closeButtonTooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: _hover ? c.danger : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.button),
            ),
            child: Icon(Icons.close_rounded, size: 14, color: _hover ? Colors.white : c.fgFaint),
          ),
        ),
      ),
    );
  }
}

/// Shows [dialog]: centred over the window on desktops, as a sheet from the bottom on iOS.
Future<T?> showMamDialog<T>(BuildContext context, {required WidgetBuilder builder}) {
  // The web's phone layout (under 768 px) shows every dialog full-screen: here an iOS sheet.
  if (MamLayout.phone) {
    return showModalBottomSheet<T>(
      context: context,
      // Over everything, the tab bar and the upload tray included.
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: builder(sheet),
      ),
    );
  }
  return showDialog<T>(context: context, builder: builder);
}

/// Asks to confirm an action (the web's `confirm`): the native alert on iOS, the v4 dialog
/// elsewhere (a question mark, or a red warning when [destructive]). True when confirmed.
/// [typeToConfirm]: a word to type before the button works (large deletions).
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  bool destructive = false,
  String? cancelLabel,
  String? typeToConfirm,
}) async {
  final cancel = cancelLabel ?? MaterialLocalizations.of(context).cancelButtonLabel;
  if (_cupertino && typeToConfirm == null) {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(dialog, false), child: Text(cancel)),
          CupertinoDialogAction(
            isDestructiveAction: destructive,
            isDefaultAction: !destructive,
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return ok ?? false;
  }
  if (!context.mounted) return false;
  final typed = ValueNotifier('');
  final ok = await showMamDialog<bool>(
    context,
    builder: (dialog) {
      final c = dialog.mam;
      return MamDialog(
        title: title,
        icon: destructive ? LucideIcons.alertTriangle : LucideIcons.helpCircle,
        iconColor: destructive ? c.danger : null,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null)
              Text(
                message,
                style: TextStyle(fontSize: MamType.sm, color: c.fgMuted, height: 1.6),
              ),
            if (typeToConfirm != null) ...[
              const SizedBox(height: Gap.md),
              Text.rich(
                TextSpan(
                  children: [
                    for (final (i, part) in dialog.l10n.pgTypeToConfirm('\u0000').split('\u0000').indexed) ...[
                      if (i > 0)
                        TextSpan(
                          text: typeToConfirm,
                          style: MamType.mono(size: MamType.sm, color: c.fg, weight: FontWeight.w700),
                        ),
                      TextSpan(text: part),
                    ],
                  ],
                ),
                style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
              ),
              const SizedBox(height: 4),
              MamInput(autofocus: true, onChanged: (v) => typed.value = v),
            ],
          ],
        ),
        actions: [
          MamButton(label: cancel, onPressed: () => Navigator.pop(dialog, false)),
          ValueListenableBuilder(
            valueListenable: typed,
            builder: (_, value, _) => MamButton(
              label: confirmLabel,
              variant: destructive ? MamButtonVariant.solidDanger : MamButtonVariant.primary,
              onPressed: typeToConfirm != null && value != typeToConfirm ? null : () => Navigator.pop(dialog, true),
            ),
          ),
        ],
      );
    },
  );
  return ok ?? false;
}

/// Asks for a line of text (a new name): null when cancelled, otherwise the trimmed text.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? message,
  String? hint,
  String initial = '',
  required String confirmLabel,
  String? label,
}) async {
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  final cancel = MaterialLocalizations.of(context).cancelButtonLabel;
  // Not disposed here: the closing dialog still shows the field for a moment.
  String? result;
  if (_cupertino) {
    result = await showCupertinoDialog<String>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(title),
        content: Column(
          children: [
            if (message != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(message)),
            CupertinoTextField(
              controller: controller,
              autofocus: true,
              placeholder: hint,
              onSubmitted: (v) => Navigator.pop(dialog, v),
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(dialog), child: Text(cancel)),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  } else {
    result = await showDialog<String>(
      context: context,
      builder: (dialog) => MamDialog(
        title: title,
        icon: LucideIcons.helpCircle,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.md),
                child: Text(
                  message,
                  style: TextStyle(fontSize: MamType.sm, color: dialog.mam.fgMuted, height: 1.6),
                ),
              ),
            if (label != null)
              MamField(
                label: label,
                stacked: true,
                required: true,
                child: MamInput(
                  controller: controller,
                  autofocus: true,
                  placeholder: hint,
                  onSubmitted: (v) => Navigator.pop(dialog, v),
                ),
              )
            else
              MamInput(
                controller: controller,
                autofocus: true,
                placeholder: hint,
                onSubmitted: (v) => Navigator.pop(dialog, v),
              ),
          ],
        ),
        actions: [
          MamButton(label: cancel, onPressed: () => Navigator.pop(dialog)),
          MamButton.primary(label: confirmLabel, onPressed: () => Navigator.pop(dialog, controller.text)),
        ],
      ),
    );
  }
  return result?.trim();
}
