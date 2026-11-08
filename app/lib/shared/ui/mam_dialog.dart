import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'mam_button.dart';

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
  });

  final String title;
  final IconData? icon;
  final String? description;
  final Widget body;
  final List<Widget> actions;
  final MamDialogSize size;

  /// Pads the body by 16 pt (off for lists that reach the edges).
  final bool padBody;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final theme = Theme.of(context);
    final sheet = !isDesktopPlatform;
    final header = Container(
      height: sheet ? 52 : 40,
      padding: EdgeInsets.only(left: Gap.lg, right: sheet ? Gap.xs : 6),
      decoration: BoxDecoration(
        color: c.surface1,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: sheet ? 18 : 14, color: c.fgMuted), const SizedBox(width: Gap.sm)],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontSize: sheet ? 17 : 13),
            ),
          ),
          if (sheet)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              onPressed: () => Navigator.maybePop(context),
              child: Text(MaterialLocalizations.of(context).closeButtonLabel),
            )
          else
            _CloseButton(onPressed: () => Navigator.maybePop(context)),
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
            color: c.surface2,
            child: Text(description!, style: theme.textTheme.bodySmall?.copyWith(color: c.fgMuted)),
          ),
        Flexible(
          child: SingleChildScrollView(padding: padBody ? const EdgeInsets.all(Gap.lg) : EdgeInsets.zero, child: body),
        ),
        if (actions.isNotEmpty)
          Container(
            padding: EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, sheet ? Gap.md : Gap.sm),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(top: BorderSide(color: c.line)),
            ),
            child: SafeArea(
              top: false,
              child: Wrap(alignment: WrapAlignment.end, spacing: Gap.sm, runSpacing: Gap.sm, children: actions),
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
            child: Icon(Icons.close_rounded, size: 14, color: _hover ? Colors.white : c.fgMuted),
          ),
        ),
      ),
    );
  }
}

/// Shows [dialog]: centred over the window on desktops, as a sheet from the bottom on iOS.
Future<T?> showMamDialog<T>(BuildContext context, {required WidgetBuilder builder}) {
  if (!isDesktopPlatform) {
    return showModalBottomSheet<T>(
      context: context,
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

/// Asks to confirm an action: the native alert on iOS, the v4 dialog elsewhere. True when
/// confirmed. [destructive] colours the confirming button red.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  bool destructive = false,
  String? cancelLabel,
}) async {
  final cancel = cancelLabel ?? MaterialLocalizations.of(context).cancelButtonLabel;
  if (_cupertino) {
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
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => MamDialog(
      title: title,
      icon: destructive ? Icons.warning_amber_rounded : null,
      body: message == null ? const SizedBox.shrink() : Text(message),
      actions: [
        MamButton(label: cancel, onPressed: () => Navigator.pop(dialog, false)),
        MamButton(
          label: confirmLabel,
          variant: destructive ? MamButtonVariant.solidDanger : MamButtonVariant.primary,
          onPressed: () => Navigator.pop(dialog, true),
        ),
      ],
    ),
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
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.sm),
                child: Text(message),
              ),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(hintText: hint),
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
