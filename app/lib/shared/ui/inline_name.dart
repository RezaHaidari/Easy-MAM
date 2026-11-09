import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/ui/strings.dart';

import '../../app/theme.dart';

/// A name typed in place (`library/inline-name.tsx`): focused with the text selected; Enter
/// or a click elsewhere keeps it, Esc cancels. Keys stay inside (no shortcuts fire).
class InlineFolderName extends StatefulWidget {
  const InlineFolderName({
    super.key,
    required this.initial,
    required this.onCommit,
    required this.onCancel,
    this.height = 24,
    this.width,
    this.label,
    this.bold = false,
  });

  final String initial;
  final ValueChanged<String> onCommit;
  final VoidCallback onCancel;
  final double height;
  final double? width;
  final String? label;
  final bool bold;

  @override
  State<InlineFolderName> createState() => _InlineFolderNameState();
}

class _InlineFolderNameState extends State<InlineFolderName> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);
  final _focus = FocusNode();
  var _done = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _finish(true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _finish(bool keep) {
    if (_done) return;
    _done = true;
    keep ? widget.onCommit(_text.text.trim()) : widget.onCancel();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: widget.height,
      width: widget.width,
      decoration: BoxDecoration(
        color: c.surface0,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.accent),
        boxShadow: [BoxShadow(color: c.accent.withValues(alpha: 0.3), spreadRadius: 2)],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.centerLeft,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => _finish(false)},
        child: TextField(
          controller: _text,
          focusNode: _focus,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _finish(true),
          onTapOutside: (_) => _focus.unfocus(),
          style: TextStyle(
            fontSize: MamType.sm,
            color: c.fg,
            fontWeight: widget.bold ? FontWeight.w600 : FontWeight.w400,
          ),
          cursorHeight: MamType.sm + 2,
          decoration: InputDecoration.collapsed(hintText: widget.label ?? tr.libFolderName).copyWith(
            filled: false,
            isDense: true,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }
}
