import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/ui/ui.dart';
import '../../settings/settings_controller.dart';
import '../search_tokens.dart';

/// One row of the suggestions under the search field.
class _Suggestion {
  const _Suggestion(this.icon, this.text, this.hint, this.apply);
  final IconData icon;
  final String text;
  final String? hint;

  /// The field's new text; [run] when picking it searches at once.
  final ({String text, bool run}) apply;
}

/// The library search field with the web's omnibox suggestions: completions of typed
/// filters (`type:`, `dur:` …), saved searches and recent searches. ↑/↓ move through
/// them, Enter picks one (or searches), Tab accepts a filter, Esc closes.
class LibrarySearchField extends ConsumerStatefulWidget {
  const LibrarySearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    this.hint,
    this.height,
    this.autofocus = false,
    this.trailing,
    this.typedFilters = true,
  });

  /// Offers the library's typed filters (`type:`, `dur:` …); off for the cloud's search.
  final bool typedFilters;

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final String? hint;
  final double? height;
  final bool autofocus;
  final Widget? trailing;

  @override
  ConsumerState<LibrarySearchField> createState() => _LibrarySearchFieldState();
}

class _LibrarySearchFieldState extends ConsumerState<LibrarySearchField> {
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  int _active = -1;
  List<_Suggestion> _items = const [];

  @override
  void initState() {
    super.initState();
    widget.focusNode
      ..addListener(_focusChanged)
      // First to see the keys (before the field moves its caret with the arrows).
      ..onKeyEvent = _key;
  }

  @override
  void dispose() {
    widget.focusNode
      ..removeListener(_focusChanged)
      ..onKeyEvent = null;
    super.dispose();
  }

  void _focusChanged() {
    if (widget.focusNode.hasFocus) {
      _refresh();
    } else {
      // (Later than the tap on a suggestion, which needs the list still there.)
      Future<void>.delayed(const Duration(milliseconds: 150), () {
        if (mounted && !widget.focusNode.hasFocus) _portal.hide();
      });
    }
  }

  List<_Suggestion> _build(String text) {
    final settings = ref.read(settingsProvider);
    final q = text.trim().toLowerCase();
    final tokens = widget.typedFilters ? tokenSuggestions(text) : const <TokenSuggestion>[];
    if (tokens.isNotEmpty) {
      return [
        for (final t in tokens.take(8))
          _Suggestion(LucideIcons.listFilter, t.insert, t.hint, (text: applySuggestion(text, t.insert), run: false)),
      ];
    }
    bool fits(String s) => q.isEmpty || (s.toLowerCase().contains(q) && s.toLowerCase() != q);
    return [
      for (final s in settings.savedSearches.where(fits).take(5))
        _Suggestion(LucideIcons.bookmark, s, null, (text: s, run: true)),
      for (final s in settings.recentSearches.where((r) => fits(r) && !settings.savedSearches.contains(r)).take(6))
        _Suggestion(LucideIcons.clock, s, null, (text: s, run: true)),
    ];
  }

  void _refresh() {
    final items = _build(widget.controller.text);
    setState(() {
      _items = items;
      _active = -1;
    });
    if (items.isEmpty || !widget.focusNode.hasFocus) {
      _portal.hide();
    } else {
      _portal.show();
    }
  }

  void _pick(_Suggestion s) {
    final (:text, :run) = s.apply;
    widget.controller
      ..text = text
      ..selection = TextSelection.collapsed(offset: text.length);
    if (run) {
      _portal.hide();
      widget.onSubmitted(text);
    } else {
      widget.onChanged(text);
      _refresh();
    }
    widget.focusNode.requestFocus();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (!_portal.isShowing || _items.isEmpty) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        setState(() => _active = (_active + 1) % _items.length);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
        setState(() => _active = _active <= 0 ? _items.length - 1 : _active - 1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.tab:
        final token = _items.firstWhere((s) => !s.apply.run, orElse: () => _items.first);
        if (token.apply.run) return KeyEventResult.ignored;
        _pick(token);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        if (_active < 0) return KeyEventResult.ignored; // the field searches
        _pick(_items[_active]);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        _portal.hide();
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final field = TextField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onChanged: (v) {
        widget.onChanged(v);
        _refresh();
      },
      onSubmitted: (v) {
        _portal.hide();
        widget.onSubmitted(v);
      },
      textInputAction: TextInputAction.search,
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        hintText: widget.hint ?? l10n.toolbarSearchHint,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        prefixIcon: Icon(LucideIcons.search, size: 15, color: c.fgFaint),
        prefixIconConstraints: const BoxConstraints(minWidth: 30),
        suffixIcon:
            widget.trailing ??
            ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) => widget.controller.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: l10n.clear,
                      icon: Icon(Icons.cancel_rounded, size: 15, color: c.fgFaint),
                      onPressed: () {
                        widget.controller.clear();
                        widget.onChanged('');
                        _refresh();
                      },
                    ),
            ),
        suffixIconConstraints: const BoxConstraints(minWidth: 28, maxHeight: 36),
      ),
    );
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => _dropdown(context),
        child: widget.height == null ? field : SizedBox(height: widget.height, child: field),
      ),
    );
  }

  Widget _dropdown(BuildContext context) {
    final c = context.mam;
    final theme = Theme.of(context);
    final width = (_link.leaderSize?.width ?? 400).clamp(280.0, 640.0);
    return Positioned(
      width: width,
      child: CompositedTransformFollower(
        link: _link,
        targetAnchor: Alignment.bottomLeft,
        offset: const Offset(0, 4),
        child: TapRegion(
          groupId: widget.focusNode,
          child: Material(
            color: c.surface2,
            elevation: 12,
            shadowColor: Colors.black54,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MamRadius.popover),
              side: BorderSide(color: c.hairline, width: 0.5),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, s) in _items.indexed)
                    InkWell(
                      borderRadius: BorderRadius.circular(MamRadius.menuItem),
                      onTap: () => _pick(s),
                      child: Container(
                        height: isDesktopPlatform ? 30 : 44,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: i == _active ? c.accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(MamRadius.menuItem),
                        ),
                        child: Row(
                          children: [
                            Icon(s.icon, size: 14, color: i == _active ? Colors.white : c.fgFaint),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                s.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: (s.apply.run ? theme.textTheme.bodyMedium : MamType.mono(size: 12))?.copyWith(
                                  color: i == _active ? Colors.white : c.fg,
                                ),
                              ),
                            ),
                            if (s.hint != null) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  s.hint!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: i == _active ? Colors.white70 : c.fgFaint,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
