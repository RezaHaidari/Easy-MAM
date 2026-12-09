import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../layout/breakpoints.dart';
import '../widgets/native_menu.dart';
import 'lucide_icons.dart';

/// The focus ring of the Apple skin (`--apple-focus`: 3.5 pt of the accent at 38 %).
List<BoxShadow> mamFocusRing(MamColors c) => [BoxShadow(color: c.accent.withValues(alpha: 0.38), spreadRadius: 3.5)];

/// Decoration of a form control (the web's `controlClass` in the Apple skin): a rounded,
/// filled box with a strong hairline that turns accent with the focus ring.
BoxDecoration mamControlDecoration(MamColors c, {bool focused = false, bool invalid = false}) => BoxDecoration(
  color: c.surface3,
  borderRadius: BorderRadius.circular(MamRadius.control),
  border: Border.all(color: invalid ? c.danger : (focused ? c.accent : c.lineStrong)),
  boxShadow: focused ? mamFocusRing(c) : null,
);

/// A one-line text field (the web's `Input`): 24 pt on desktops, 36 pt on touch screens.
class MamInput extends StatefulWidget {
  const MamInput({
    super.key,
    this.controller,
    this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.icon,
    this.obscure = false,
    this.keyboardType,
    this.inputFormatters,
    this.autofocus = false,
    this.readOnly = false,
    this.enabled = true,
    this.mono = false,
    this.textAlign = TextAlign.start,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.invalid = false,
    this.clearable = false,
    this.focusNode,
    this.autofillHints,
    this.semanticLabel,
    this.height,
    this.fontSize,
    this.letterSpacing,
  });

  final TextEditingController? controller;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// A small icon at the start (a magnifier for filters).
  final IconData? icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;
  final bool readOnly;
  final bool enabled;

  /// Monospaced, tabular figures (links, codes).
  final bool mono;
  final TextAlign textAlign;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final bool invalid;

  /// A small ✕ at the end while there is text.
  final bool clearable;
  final FocusNode? focusNode;
  final Iterable<String>? autofillHints;
  final String? semanticLabel;
  final double? height;
  final double? fontSize;
  final double? letterSpacing;

  @override
  State<MamInput> createState() => _MamInputState();
}

class _MamInputState extends State<MamInput> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  late final TextEditingController _controller = widget.controller ?? TextEditingController();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    _controller.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    _controller.removeListener(_changed);
    if (widget.focusNode == null) _focus.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final desktop = usesDesktopSizes;
    final multiline = widget.maxLines != 1;
    final size = widget.fontSize ?? (desktop ? MamType.sm : 16);
    final style = (widget.mono ? MamType.mono(size: size) : TextStyle(fontSize: size)).copyWith(
      color: c.fg,
      height: 1.3,
      letterSpacing: widget.letterSpacing,
    );
    final field = TextField(
      controller: _controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      readOnly: widget.readOnly,
      enabled: widget.enabled,
      obscureText: widget.obscure,
      keyboardType: widget.keyboardType ?? (multiline ? TextInputType.multiline : null),
      inputFormatters: widget.inputFormatters,
      maxLines: widget.obscure ? 1 : widget.maxLines,
      minLines: widget.minLines,
      maxLength: widget.maxLength,
      textAlign: widget.textAlign,
      autofillHints: widget.autofillHints,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      style: style,
      cursorWidth: 1.5,
      cursorHeight: size + 2,
      decoration: InputDecoration.collapsed(
        hintText: widget.placeholder,
        hintStyle: style.copyWith(color: c.fgFaint),
      ).copyWith(counterText: ''),
    );
    final height = widget.height ?? (desktop ? MamSize.control : 36);
    return Semantics(
      textField: true,
      label: widget.semanticLabel,
      child: Opacity(
        opacity: widget.enabled ? 1 : 0.5,
        child: AnimatedContainer(
          duration: MamMotion.of(context, MamMotion.fast),
          height: multiline ? null : height,
          constraints: multiline ? BoxConstraints(minHeight: desktop ? 64 : 88) : null,
          padding: EdgeInsets.symmetric(horizontal: desktop ? 6 : 10, vertical: multiline ? 4 : 0),
          decoration: mamControlDecoration(c, focused: _focus.hasFocus && !widget.readOnly, invalid: widget.invalid),
          child: Row(
            crossAxisAlignment: multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: desktop ? 12 : 16, color: c.fgFaint),
                const SizedBox(width: 5),
              ],
              Expanded(child: field),
              if (widget.clearable && _controller.text.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _controller.clear();
                    widget.onChanged?.call('');
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(LucideIcons.x, size: desktop ? 12 : 16, color: c.fgFaint),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The filter field above a list (the web's `FilterInput`: a magnifier, 224 pt wide).
class MamFilterInput extends StatelessWidget {
  const MamFilterInput({
    super.key,
    required this.placeholder,
    required this.onChanged,
    this.controller,
    this.width = 224,
  });

  final String placeholder;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: MamInput(
      controller: controller,
      icon: LucideIcons.search,
      placeholder: placeholder,
      onChanged: onChanged,
      clearable: true,
      semanticLabel: placeholder,
    ),
  );
}

/// One choice of a [MamFormSelect].
class MamOption<T> {
  const MamOption(this.value, this.label, {this.hint, this.enabled = true});

  final T value;
  final String label;
  final String? hint;
  final bool enabled;
}

/// A pop-up button (the web's `Select`): the chosen label and a chevron in a control box;
/// the choices open in a menu with a check mark at the chosen one.
class MamFormSelect<T> extends StatelessWidget {
  const MamFormSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Select',
    this.width,
    this.enabled = true,
    this.semanticLabel,
  });

  final T? value;
  final List<MamOption<T>> options;
  final ValueChanged<T> onChanged;
  final String placeholder;
  final double? width;
  final bool enabled;
  final String? semanticLabel;

  Future<void> _open(BuildContext anchor) async {
    final picked = await NativeMenu.showAt<int>(
      anchor,
      title: semanticLabel,
      entries: [
        for (final (i, o) in options.indexed)
          NativeMenuItem(value: i, enabled: o.enabled, label: o.label, shortcut: o.hint, checked: o.value == value),
      ],
    );
    if (picked != null) onChanged(options[picked].value);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final desktop = usesDesktopSizes;
    final current = options.where((o) => o.value == value).firstOrNull;
    final usable = enabled && options.any((o) => o.enabled);
    return Semantics(
      button: true,
      label: semanticLabel,
      value: current?.label,
      child: Builder(
        builder: (anchor) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: usable ? () => _open(anchor) : null,
          child: Opacity(
            opacity: usable ? 1 : 0.5,
            child: Container(
              width: width,
              height: desktop ? MamSize.control : 36,
              padding: EdgeInsets.symmetric(horizontal: desktop ? 6 : 10),
              decoration: mamControlDecoration(c),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      current?.label ?? placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: desktop ? MamType.sm : 16, color: current == null ? c.fgFaint : c.fg),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(LucideIcons.chevronDown, size: desktop ? 12 : 16, color: c.fgFaint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A check box with an optional label (the web's `Checkbox`: 14 pt, rounded 4, accent when on).
class MamCheckbox extends StatelessWidget {
  const MamCheckbox({super.key, required this.value, required this.onChanged, this.label, this.labelWidget});

  /// null: mixed.
  final bool? value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final Widget? labelWidget;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = value != false;
    final enabled = onChanged != null;
    final size = usesDesktopSizes ? 14.0 : 20.0;
    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: on ? c.accent : c.surface3,
        borderRadius: BorderRadius.circular(MamRadius.checkbox),
        boxShadow: on ? null : c.controlEdge,
      ),
      child: value == null
          ? Center(
              child: Container(width: size * 0.55, height: 2, color: Colors.white),
            )
          : on
          ? Icon(Icons.check_rounded, size: size * 0.78, color: Colors.white)
          : null,
    );
    final text =
        labelWidget ??
        (label == null
            ? null
            : Text(
                label!,
                style: TextStyle(fontSize: MamType.sm, color: c.fg),
              ));
    return Semantics(
      checked: value == true,
      mixed: value == null,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(value != true) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              box,
              if (text != null) ...[const SizedBox(width: 6), Flexible(child: text)],
            ],
          ),
        ),
      ),
    );
  }
}

/// A settings card (the web's settings `Card`): a 36-pt title band with an icon over a padded
/// column of fields.
class MamCard extends StatelessWidget {
  const MamCard({super.key, required this.title, this.icon, required this.children, this.trailing, this.padding});

  final String title;
  final IconData? icon;
  final List<Widget> children;
  final Widget? trailing;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    // Phone-narrow windows: tighter padding and rows.
    final narrow = isNarrowPhone(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(MamRadius.card),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 14, color: c.fgFaint), const SizedBox(width: 8)],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          Padding(
            padding: padding ?? EdgeInsets.all(narrow ? 12 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, w) in children.indexed) ...[if (i > 0) SizedBox(height: narrow ? 14 : 12), w],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A read-only list of labels and values (the web's `PropertyList`).
class PropertyList extends StatelessWidget {
  const PropertyList({super.key, required this.items, this.labelWidth = 130});

  final List<(String, Widget)> items;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final narrow = isNarrowPhone(context);
    final label = TextStyle(fontSize: MamType.sm, color: c.fgMuted);
    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: MamType.sm, color: c.fg, fontFeatures: const [FontFeature.tabularFigures()]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (k, v)) in items.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    // Phone-narrow windows: about a third of the row, the label on two lines.
                    width: narrow ? (MediaQuery.sizeOf(context).width * 0.32).clamp(0.0, labelWidth) : labelWidth,
                    child: Text(k, maxLines: narrow ? 2 : 1, overflow: TextOverflow.ellipsis, style: label),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: v),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A small text helper: `Text` with the type scale's size and the given colour.
Text mamText(String text, BuildContext context, {double? size, Color? color, FontWeight? weight, int? maxLines = 1}) =>
    Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(fontSize: size ?? MamType.sm, color: color ?? context.mam.fg, fontWeight: weight),
    );
