import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'lucide_icons.dart';

/// Looks of [MamButton], as on the web (`components/ui/button.tsx`).
enum MamButtonVariant {
  /// The grey push button.
  standard,

  /// The accent push button: one per view, for the main action.
  primary,

  /// Red text that fills red on hover (delete, remove).
  danger,

  /// Red fill (the confirming button of a destructive dialog).
  solidDanger,

  /// No fill until hovered.
  ghost,

  /// A toolbar button: like [ghost], filled while [MamButton.active].
  toolbar,
}

enum MamButtonSize { xs, sm, md, lg }

/// A push button of the v4 design: compact on desktops, touch-sized on phones and tablets.
class MamButton extends StatefulWidget {
  const MamButton({
    super.key,
    this.label,
    this.icon,
    this.trailingIcon,
    required this.onPressed,
    this.variant = MamButtonVariant.standard,
    this.size = MamButtonSize.md,
    this.tooltip,
    this.active = false,
    this.expand = false,
  }) : assert(label != null || icon != null);

  const MamButton.primary({
    super.key,
    this.label,
    this.icon,
    this.trailingIcon,
    required this.onPressed,
    this.size = MamButtonSize.md,
    this.tooltip,
    this.expand = false,
  }) : variant = MamButtonVariant.primary,
       active = false;

  /// A square icon-only button (toolbar style unless [variant] says otherwise).
  const MamButton.icon({
    super.key,
    required IconData this.icon,
    required this.onPressed,
    required String this.tooltip,
    this.variant = MamButtonVariant.toolbar,
    this.size = MamButtonSize.md,
    this.active = false,
  }) : label = null,
       trailingIcon = null,
       expand = false;

  final String? label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onPressed;
  final MamButtonVariant variant;
  final MamButtonSize size;
  final String? tooltip;

  /// Toolbar buttons: shown pressed (a panel that is open, a mode that is on).
  final bool active;

  /// Fills the available width.
  final bool expand;

  @override
  State<MamButton> createState() => _MamButtonState();
}

class _MamButtonState extends State<MamButton> {
  bool _hover = false;
  bool _down = false;

  double get _height => switch (widget.size) {
    MamButtonSize.xs => MamSize.buttonXs,
    MamButtonSize.sm => MamSize.buttonSm,
    MamButtonSize.md => MamSize.buttonMd,
    MamButtonSize.lg => MamSize.buttonLg,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final enabled = widget.onPressed != null;
    final iconOnly = widget.label == null;
    final desktop = isDesktopPlatform;
    final hover = enabled && _hover;

    late Color bg;
    late Color fg;
    var shadow = const <BoxShadow>[];
    Gradient? gloss;
    switch (widget.variant) {
      case MamButtonVariant.standard:
        bg = hover ? c.controlHover : c.controlBg;
        fg = c.controlFg;
        shadow = c.controlEdge;
      case MamButtonVariant.primary:
        bg = _down
            ? Color.lerp(c.primary, Colors.black, 0.08)!
            : (hover ? Color.lerp(c.primary, Colors.white, 0.1)! : c.primary);
        fg = c.primaryFg;
        shadow = c.controlEdge;
        // (A gradient replaces the fill: the gloss is blended onto it.)
        gloss = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.alphaBlend(Colors.white.withValues(alpha: 0.14), bg), bg],
        );
      case MamButtonVariant.danger:
        bg = hover ? c.danger : c.controlBg;
        fg = hover ? Colors.white : c.danger;
        shadow = c.controlEdge;
      case MamButtonVariant.solidDanger:
        bg = hover ? Color.lerp(c.danger, Colors.white, 0.1)! : c.danger;
        fg = Colors.white;
        shadow = c.controlEdge;
      case MamButtonVariant.ghost:
        bg = hover ? c.surface4 : Colors.transparent;
        fg = hover ? c.fg : c.fgMuted;
      case MamButtonVariant.toolbar:
        bg = widget.active
            ? c.fg.withValues(alpha: 0.10)
            : hover
            ? c.fg.withValues(alpha: 0.06)
            : Colors.transparent;
        fg = widget.active ? c.accent : (desktop ? c.fgMuted : c.accent);
    }

    final iconSize = iconOnly ? (desktop ? 16.0 : 20.0) : MamSize.iconInButton;
    final textStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: fg,
      fontSize: switch (widget.size) {
        MamButtonSize.xs => MamType.xs,
        MamButtonSize.lg => MamType.base,
        _ => desktop ? 12 : MamType.base,
      },
      fontWeight: FontWeight.w500,
      height: 1.1,
    );
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) Icon(widget.icon, size: iconSize, color: fg),
        if (widget.icon != null && widget.label != null) SizedBox(width: desktop ? 5 : 6),
        if (widget.label != null)
          Flexible(
            child: Text(widget.label!, maxLines: 1, overflow: TextOverflow.ellipsis, style: textStyle),
          ),
        if (widget.trailingIcon != null) ...[
          const SizedBox(width: 4),
          Icon(widget.trailingIcon, size: iconSize - 2, color: fg.withValues(alpha: 0.8)),
        ],
      ],
    );
    final height = iconOnly && !desktop ? 44.0 : _height;
    final padding = iconOnly
        ? EdgeInsets.zero
        : EdgeInsets.symmetric(
            horizontal: switch (widget.size) {
              MamButtonSize.xs => 6.0,
              MamButtonSize.sm => 8.0,
              MamButtonSize.md => desktop ? 12.0 : 14.0,
              MamButtonSize.lg => 16.0,
            },
          );

    Widget button = AnimatedContainer(
      duration: MamMotion.of(context, MamMotion.fast),
      height: height,
      width: iconOnly ? height : null,
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(MamRadius.button),
        boxShadow: enabled ? shadow : const [],
      ),
      // (Over the fill: a decoration's gradient would replace its colour.)
      foregroundDecoration: gloss == null
          ? null
          : BoxDecoration(gradient: gloss, borderRadius: BorderRadius.circular(MamRadius.button)),
      child: content,
    );
    button = Opacity(opacity: enabled ? 1 : 0.4, child: button);
    button = Semantics(
      button: true,
      enabled: enabled,
      label: widget.label ?? widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.basic : MouseCursor.defer,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = _down = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => _down = true) : null,
          onTapCancel: () => setState(() => _down = false),
          onTapUp: enabled ? (_) => setState(() => _down = false) : null,
          onTap: widget.onPressed,
          child: FocusableActionDetector(
            enabled: enabled,
            actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed?.call())},
            child: button,
          ),
        ),
      ),
    );
    if (widget.tooltip != null) button = Tooltip(message: widget.tooltip!, child: button);
    return button;
  }
}

/// The primary button with a menu chevron joined to it (Upload ▾ on the web): [onPressed]
/// runs the main action, [onMenu] opens the other choices at the chevron.
class MamSplitButton extends StatelessWidget {
  const MamSplitButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    required this.onMenu,
    this.menuTooltip,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final void Function(BuildContext chevron) onMenu;
  final String? menuTooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final r = Radius.circular(MamRadius.button);
    return Container(
      height: MamSize.buttonMd,
      decoration: BoxDecoration(borderRadius: BorderRadius.all(r), boxShadow: c.controlEdge),
      child: ClipRRect(
        borderRadius: BorderRadius.all(r),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SplitHalf(onTap: onPressed, child: _label(context)),
            Container(width: 1, height: MamSize.buttonMd, color: Colors.white.withValues(alpha: 0.25)),
            Builder(
              builder: (chevron) => _SplitHalf(
                tooltip: menuTooltip,
                onTap: onPressed == null ? null : () => onMenu(chevron),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(LucideIcons.chevronDown, size: 14, color: c.primaryFg),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(BuildContext context) {
    final c = context.mam;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: isDesktopPlatform ? 10 : 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: MamSize.iconInButton, color: c.primaryFg), const SizedBox(width: 5)],
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: c.primaryFg,
              fontSize: isDesktopPlatform ? 12 : MamType.base,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SplitHalf extends StatefulWidget {
  const _SplitHalf({required this.onTap, required this.child, this.tooltip});

  final VoidCallback? onTap;
  final Widget child;
  final String? tooltip;

  @override
  State<_SplitHalf> createState() => _SplitHalfState();
}

class _SplitHalfState extends State<_SplitHalf> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    Widget w = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          alignment: Alignment.center,
          color: _hover && widget.onTap != null ? Color.lerp(c.primary, Colors.white, 0.1) : c.primary,
          child: Opacity(opacity: widget.onTap == null ? 0.5 : 1, child: widget.child),
        ),
      ),
    );
    if (widget.tooltip != null) w = Tooltip(message: widget.tooltip!, child: w);
    return w;
  }
}
