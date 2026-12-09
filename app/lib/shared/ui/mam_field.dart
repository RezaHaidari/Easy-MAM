import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../layout/breakpoints.dart';

/// A labelled form row (the web's `Field`): the label in a 150-pt right-aligned column beside
/// the control on wide desktops, above it when [stacked], on phones and in narrow panes; a
/// hint or an error under the control.
class MamField extends StatelessWidget {
  const MamField({
    super.key,
    required this.label,
    required this.child,
    this.hint,
    this.error,
    this.labelWidth = 150,
    this.stacked = false,
    this.required = false,
  });

  final String label;
  final Widget child;
  final String? hint;
  final String? error;
  final double labelWidth;
  final bool stacked;

  /// A red asterisk after the label.
  final bool required;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = usesDesktopSizes ? MamType.sm : 14.0;
    final labelText = Text.rich(
      TextSpan(
        text: label,
        children: [
          if (required)
            TextSpan(
              text: ' *',
              style: TextStyle(color: c.danger),
            ),
        ],
      ),
      style: TextStyle(fontSize: size, color: c.fgMuted),
    );
    final note = error ?? hint;
    final below = [
      if (note != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            note,
            style: TextStyle(fontSize: MamType.xs, color: error != null ? c.danger : c.fgFaint, height: 1.35),
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        if (stacked || !usesDesktopSizes || box.maxWidth < labelWidth + 220) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [labelText, const SizedBox(height: 4), child, ...below],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: labelWidth,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Align(alignment: Alignment.centerRight, child: labelText),
              ),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [child, ...below],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// An on/off switch: the iOS switch on iPhone and iPad (at [phoneScale] in phone-narrow
/// windows), the smaller macOS capsule elsewhere.
class MamSwitch extends StatelessWidget {
  const MamSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// The iOS switch's size in phone-narrow windows, where full-size switches crowd the rows.
  static const phoneScale = 0.8;

  @override
  Widget build(BuildContext context) {
    if (!usesDesktopSizes) {
      final ios = CupertinoSwitch(value: value, onChanged: onChanged, activeTrackColor: const Color(0xFF34C759));
      if (!isNarrowPhone(context)) return ios;
      // The switch with its margins is 59 × 39; scaled, it keeps its proportions and taps.
      return SizedBox(
        width: 59 * phoneScale,
        height: 39 * phoneScale,
        child: FittedBox(child: ios),
      );
    }
    final c = context.mam;
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: AnimatedContainer(
            duration: MamMotion.of(context, MamMotion.toggle),
            curve: MamMotion.toggleCurve,
            width: 32,
            height: 19,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? c.accent : c.fg.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(MamRadius.capsule),
            ),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 15,
              height: 15,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 1.5, offset: Offset(0, 0.5))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Renames in place, as Finder does: the field opens with the whole name selected (the
/// extension left out), Enter or leaving the field commits, Esc cancels.
class InlineName extends StatefulWidget {
  const InlineName({super.key, required this.initial, required this.onDone, this.style, this.keepExtension = true});

  final String initial;

  /// Called with the new name, or null when cancelled or unchanged.
  final ValueChanged<String?> onDone;
  final TextStyle? style;

  /// Leaves a file extension out of the first selection.
  final bool keepExtension;

  @override
  State<InlineName> createState() => _InlineNameState();
}

class _InlineNameState extends State<InlineName> {
  late final _controller = TextEditingController(text: widget.initial);
  final _focus = FocusNode();
  bool _done = false;

  @override
  void initState() {
    super.initState();
    final dot = widget.keepExtension ? widget.initial.lastIndexOf('.') : -1;
    _controller.selection = TextSelection(baseOffset: 0, extentOffset: dot > 0 ? dot : widget.initial.length);
    _focus.addListener(() {
      if (!_focus.hasFocus) _finish(commit: true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _finish({required bool commit}) {
    if (_done) return;
    _done = true;
    final name = _controller.text.trim();
    widget.onDone(commit && name.isNotEmpty && name != widget.initial ? name : null);
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => _finish(commit: false)},
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        style: widget.style ?? Theme.of(context).textTheme.bodyMedium,
        onSubmitted: (_) => _finish(commit: true),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: c.surface0,
          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(MamRadius.checkbox),
            borderSide: BorderSide(color: c.accent),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(MamRadius.checkbox),
            borderSide: BorderSide(color: c.accent, width: 1.5),
          ),
        ),
      ),
    );
  }
}
