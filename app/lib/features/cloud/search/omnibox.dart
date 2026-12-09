import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/ui/ui.dart';
import '../../../shared/layout/breakpoints.dart';
import '../cloud_search.dart';
import '../cloud_search_page.dart' show searchFilterHostProvider, searchFilterSheetProvider, searchFiltersOpenProvider;
import 'chips.dart';
import 'media_search.dart';
import 'search_library.dart';

/// The hero search box is on screen: the toolbar's box steps aside (as the web's top bar).
final heroSearchShownProvider = NotifierProvider<HeroSearchShown, bool>(HeroSearchShown.new);

class HeroSearchShown extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool shown) {
    // (The app may be gone by the time a page that left says so.)
    if (ref.mounted) state = shown;
  }
}

enum _Icon { token, recent, saved }

/// The search boxes on screen (the toolbar's, a page's): "Start typing" and / go to the last.
final _boxes = <FocusNode>[];

/// Puts the cursor in the search box.
void focusOmnibox() => _boxes.lastOrNull?.requestFocus();

class _Suggestion {
  const _Suggestion(this.id, this.icon, this.label, this.run, {this.hint});
  final String id;
  final _Icon icon;
  final String label;
  final String? hint;
  final VoidCallback run;
}

/// Opens the file picker for find by media and shows the matches (`/search?fp=1`).
Future<void> findByMedia(BuildContext context, WidgetRef ref) async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Media',
        extensions: ['jpg', 'jpeg', 'png', 'heic', 'webp', 'mp4', 'mov', 'm4v', 'mxf', 'mkv', 'wav', 'mp3'],
        uniformTypeIdentifiers: ['public.image', 'public.movie', 'public.audio'],
      ),
    ],
  );
  if (file == null || !context.mounted) return;
  unawaited(ref.read(mediaSearchProvider.notifier).byFile(File(file.path)));
  context.go('/search?fp=1');
}

/// The search box (the web's `Omnibox`): free text, typed filters (`type:video dur:>2m`), recent
/// and saved searches, a folder scope, visual search and find by media. [hero] is the start
/// page's large box: taller, with a Search button, its suggestions waiting until one types, and
/// a starting point ([base]: the media type chosen around it).
class Omnibox extends ConsumerStatefulWidget {
  const Omnibox({
    super.key,
    this.hero = false,
    this.controller,
    this.focusNode,
    this.base,
    this.autofocus = false,
    this.placeholder,
    this.height,
  });

  final bool hero;
  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// Filters the search starts from (read when it runs); the hero's media type.
  final SearchState Function()? base;
  final bool autofocus;
  final String? placeholder;

  /// The bar's height (the toolbar's own).
  final double? height;

  @override
  ConsumerState<Omnibox> createState() => _OmniboxState();
}

class _OmniboxState extends ConsumerState<Omnibox> {
  late final TextEditingController _text = widget.controller ?? TextEditingController(text: _current);
  late final FocusNode _focus = widget.focusNode ?? FocusNode(debugLabel: 'omnibox');
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  var _active = 0;

  /// Enter runs a suggestion only after moving to it with the arrows.
  var _navigated = false;
  bool? _visualPick;
  var _useScope = true;
  int? _scopeBin;

  String get _current => widget.hero ? '' : ref.read(cloudSearchProvider).search.q;

  @override
  void initState() {
    super.initState();
    _focus
      ..addListener(_focusChanged)
      ..onKeyEvent = _key;
    _text.addListener(_typed);
    if (!widget.hero) _boxes.add(_focus);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && FocusManager.instance.primaryFocus == null) _focus.requestFocus();
      });
    }
  }

  Timer? _closing;

  @override
  void dispose() {
    _closing?.cancel();
    _boxes.remove(_focus);
    _focus
      ..removeListener(_focusChanged)
      ..onKeyEvent = null;
    _text.removeListener(_typed);
    if (widget.controller == null) _text.dispose();
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  var _lastText = '';
  void _typed() {
    if (_text.text == _lastText) return;
    _lastText = _text.text;
    _active = 0;
    _navigated = false;
    if (_focus.hasFocus) _portal.show();
    setState(() {});
  }

  void _focusChanged() {
    if (!mounted) return;
    if (_focus.hasFocus) {
      // The start page's box has focus on arrival: its suggestions wait until one types.
      if (!widget.hero) _portal.show();
    } else {
      _closing?.cancel();
      _closing = Timer(const Duration(milliseconds: 120), () {
        if (mounted && !_focus.hasFocus) _portal.hide();
      });
    }
    setState(() {});
  }

  bool get _visual =>
      ref.read(visualSearchProvider) && (_visualPick ?? (!widget.hero && ref.read(cloudSearchProvider).search.visual));

  void _submit([String? text]) {
    final search = ref.read(cloudSearchProvider.notifier);
    final current = ref.read(cloudSearchProvider).search;
    final start = widget.hero ? (widget.base?.call() ?? SearchState.empty) : current;
    final scoped = !widget.hero && current.bin != null;
    var next = applyTokens(start.copyWith(bin: scoped && !_useScope ? null : start.bin), text ?? _text.text);
    next = next.copyWith(visual: _visual);
    _portal.hide();
    _focus.unfocus();
    unawaited(search.go(next));
    if (GoRouterState.of(context).uri.path != '/search' || GoRouterState.of(context).uri.queryParameters.isNotEmpty) {
      context.go('/search');
    }
  }

  void _open(SearchState s) {
    _portal.hide();
    _focus.unfocus();
    unawaited(ref.read(cloudSearchProvider.notifier).go(s));
    if (GoRouterState.of(context).uri.path != '/search') context.go('/search');
  }

  List<_Suggestion> _suggestions() {
    final l10n = context.l10n;
    final value = _text.text;
    final tokens = tokenSuggestions(value, labs: ref.read(searchLabsProvider));
    if (tokens.isNotEmpty) {
      return [
        for (final s in tokens.take(8))
          _Suggestion('t:${s.insert}', _Icon.token, s.label, () {
            final next = value.replaceFirst(RegExp(r'(\S*)$'), s.insert);
            _text
              ..text = next
              ..selection = TextSelection.collapsed(offset: next.length);
            _focus.requestFocus();
          }, hint: s.hint),
      ];
    }
    final lib = ref.read(searchLibraryProvider);
    final typed = value.trim().toLowerCase();
    return [
      for (final s in lib.saved.where((x) => typed.isEmpty || x.name.toLowerCase().contains(typed)).take(4))
        _Suggestion(
          's:${s.id}',
          _Icon.saved,
          s.name,
          () => _open(SearchState.parse(s.query)),
          hint: summarizeSearch(l10n, SearchState.parse(s.query)),
        ),
      for (final q in lib.recent.take(6))
        if (summarizeSearch(l10n, SearchState.parse(q)) case final label
            when typed.isEmpty || label.toLowerCase().contains(typed))
          _Suggestion('r:$q', _Icon.recent, label, () => _open(SearchState.parse(q))),
    ];
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final list = _suggestions();
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown when list.isNotEmpty:
        _portal.show();
        setState(() {
          _navigated = true;
          _active = (_active + 1) % list.length;
        });
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp when list.isNotEmpty:
        setState(() {
          _navigated = true;
          _active = (_active - 1 + list.length) % list.length;
        });
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        // Enter on a suggestion reached with the arrows runs it; otherwise it searches.
        if (_portal.isShowing && _navigated && _active < list.length) {
          list[_active].run();
        } else {
          _submit();
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.tab when _portal.isShowing && _active < list.length && list[_active].icon == _Icon.token:
        list[_active].run();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        if (_portal.isShowing) {
          _portal.hide();
        } else {
          _text.text = _current;
          _focus.unfocus();
        }
        return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final hero = widget.hero;
    final desktop = isDesktopPlatform;
    final search = ref.watch(cloudSearchProvider.select((s) => s.search));
    ref.watch(searchLibraryProvider);
    final canVisual = ref.watch(visualSearchProvider);
    final engine = ref.watch(mediaEngineProvider);
    final visual = _visual;
    // The box shows the current search's text; it follows the search when it changes.
    if (!hero && widget.controller == null) {
      ref.listen(cloudSearchProvider.select((s) => s.search.q), (_, q) {
        if (q != _text.text && !_focus.hasFocus) _text.text = q;
      });
    }
    ref.listen(cloudSearchProvider.select((s) => s.search.bin), (_, bin) {
      if (bin != _scopeBin) {
        setState(() {
          _scopeBin = bin;
          _useScope = true;
        });
      }
    });
    final scoped = !hero && search.bin != null;
    final focused = _focus.hasFocus;
    final open = _portal.isShowing;
    // On the results page the active filters are pills in front of the text, and the Filters
    // button opens the panel there (the web's `filterHost`).
    final host = !hero && ref.watch(searchFilterHostProvider);
    final chips = host ? ref.watchSearchChips(l10n, search) : const <FilterChipData>[];
    final desktopLayout = context.breakpoint == Breakpoint.desktop;
    final docked = host && desktopLayout && ref.watch(searchFiltersOpenProvider);
    void showFilters({bool toggle = false}) {
      if (desktopLayout) {
        ref.read(searchFiltersOpenProvider.notifier).set(toggle && host ? !ref.read(searchFiltersOpenProvider) : true);
      } else {
        ref.read(searchFilterSheetProvider.notifier).set(true);
      }
      // Anywhere else it opens the results page with the panel.
      if (!host) context.go('/search');
    }

    Widget iconButton(IconData icon, String tip, VoidCallback onTap, {bool on = false, double? size}) =>
        _BoxButton(icon: icon, tooltip: tip, onTap: onTap, on: on, size: size ?? (hero ? 36 : 28), hoverFill: true);

    final field = Container(
      height: widget.height ?? (hero ? 56 : (desktop ? 36 : 40)),
      padding: EdgeInsets.only(left: hero ? 16 : 8, right: hero ? 8 : 4),
      decoration: BoxDecoration(
        color: hero || focused || open ? c.surface3 : c.field,
        borderRadius: BorderRadius.circular(hero ? 12 : (desktop ? 8 : 10)),
        border: Border.all(
          color: focused || open
              ? c.accent
              : hero
              ? c.lineStrong
              : Colors.transparent,
        ),
        boxShadow: [
          if (focused) BoxShadow(color: c.accent.withValues(alpha: 0.38), spreadRadius: 3.5),
          if (hero) ...const [
            BoxShadow(color: Color(0x0F000000), offset: Offset(0, 1), blurRadius: 2),
            BoxShadow(color: Color(0x14000000), offset: Offset(0, 6), blurRadius: 18),
          ],
        ],
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final tight = !hero && box.maxWidth < 400;
          final pillWidth = box.maxWidth - (scoped && _useScope ? 150 : 0);
          void toggleVisual() {
            setState(() => _visualPick = !visual);
            _focus.requestFocus();
          }

          return Row(
            children: [
              Icon(LucideIcons.search, size: hero ? 20 : 16, color: c.fgFaint),
              SizedBox(width: hero ? 8 : 4),
              if (!tight && scoped && _useScope) ...[
                _ScopeChip(bin: search.bin!, onTap: () => setState(() => _useScope = false)),
                const SizedBox(width: 4),
              ],
              if (!tight && chips.isNotEmpty)
                _FilterPills(
                  chips: chips,
                  room: _FilterPills.roomFor(pillWidth),
                  onOpen: showFilters,
                  onRemove: (chip) => unawaited(ref.read(cloudSearchProvider.notifier).go(chip.remove(search))),
                  onClearAll: () => unawaited(ref.read(cloudSearchProvider.notifier).go(search.clearFilters())),
                ),
              Expanded(
                child: Semantics(
                  textField: true,
                  label: l10n.searchTheMediaLibrary,
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    textInputAction: TextInputAction.search,
                    autocorrect: false,
                    enableSuggestions: false,
                    cursorColor: c.accent,
                    style: TextStyle(fontSize: hero ? MamType.lg : MamType.md, color: c.fg),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      hintText: visual
                          ? l10n.searchDescribeScene
                          : (widget.placeholder ?? (tight ? l10n.pgColSearch : l10n.searchOmniboxPlaceholder)),
                      hintStyle: TextStyle(fontSize: hero ? MamType.lg : MamType.md, color: c.fgFaint),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ),
              if (_text.text.isNotEmpty)
                _BoxButton(
                  icon: LucideIcons.x,
                  tooltip: l10n.searchClear,
                  iconSize: hero ? 16 : 14,
                  size: hero ? 32 : 28,
                  hoverFill: hero,
                  onTap: () {
                    _text.clear();
                    _focus.requestFocus();
                  },
                ),
              if (!hero && !tight)
                Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 2), color: c.lineStrong),
              // A narrow box has one button: Filters first, then the other ways to search.
              if (tight)
                ToolbarMenuButton(
                  icon: LucideIcons.slidersHorizontal,
                  tooltip: l10n.searchFiltersTooltip,
                  // Lit when filters narrow the search (visual search is its usual state).
                  active: chips.isNotEmpty || docked,
                  // Short names (the long explanations are the wide box's tooltips); a check
                  // shows when visual search is on.
                  entries: () => [
                    MamMenuItem(
                      label: chips.isEmpty ? l10n.searchFilters : '${l10n.searchFilters} (${chips.length})',
                      icon: LucideIcons.slidersHorizontal,
                      onSelect: () => showFilters(toggle: true),
                    ),
                    if (canVisual || engine != null || (scoped && _useScope)) const MamMenuSeparator(),
                    if (canVisual)
                      MamMenuItem(
                        label: l10n.phoneSearchVisual,
                        icon: LucideIcons.scanFace,
                        checked: visual,
                        title: visual ? l10n.searchVisualOnTip : l10n.searchVisualTip,
                        onSelect: toggleVisual,
                      ),
                    if (engine != null)
                      MamMenuItem(
                        label: engine == MediaEngine.fingerprint ? l10n.phoneSearchByClip : l10n.phoneSearchByMedia,
                        icon: LucideIcons.paperclip,
                        title: engine == MediaEngine.fingerprint
                            ? l10n.searchFindByMediaFingerprintTip
                            : l10n.searchFindByMediaVisualTip,
                        onSelect: () => unawaited(findByMedia(context, ref)),
                      ),
                    if (scoped && _useScope)
                      MamMenuItem(
                        label: l10n.phoneSearchEverywhere,
                        icon: LucideIcons.folderSearch,
                        title: l10n.searchScopeTip,
                        onSelect: () => setState(() => _useScope = false),
                      ),
                    if (chips.isNotEmpty) ...[
                      const MamMenuSeparator(),
                      for (final chip in chips)
                        MamMenuItem(
                          label: '${chip.label} · ${chip.value}',
                          icon: LucideIcons.x,
                          title: l10n.searchRemoveFilterNamed(chip.label),
                          onSelect: () => unawaited(ref.read(cloudSearchProvider.notifier).go(chip.remove(search))),
                        ),
                      MamMenuItem(
                        label: l10n.searchClearFilters,
                        onSelect: () => unawaited(ref.read(cloudSearchProvider.notifier).go(search.clearFilters())),
                      ),
                    ],
                  ],
                ),
              if (!tight && canVisual)
                iconButton(
                  LucideIcons.scanFace,
                  visual ? l10n.searchVisualOnTip : l10n.searchVisualTip,
                  toggleVisual,
                  on: visual,
                ),
              if (!tight && engine != null)
                iconButton(
                  LucideIcons.paperclip,
                  engine == MediaEngine.fingerprint
                      ? l10n.searchFindByMediaFingerprintTip
                      : l10n.searchFindByMediaVisualTip,
                  () => unawaited(findByMedia(context, ref)),
                ),
              if (!hero && !tight)
                _FiltersButton(
                  count: chips.length,
                  docked: docked,
                  tooltip: docked ? l10n.searchHideTheFilters : l10n.searchFiltersTooltip,
                  onTap: () => showFilters(toggle: true),
                ),
              if (hero) ...[
                const SizedBox(width: 8),
                _HeroSubmit(onTap: _submit),
              ] else if (!tight && desktop && !host)
                Container(
                  margin: const EdgeInsets.only(right: 4, left: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    border: Border.all(color: c.lineStrong),
                    borderRadius: BorderRadius.circular(MamRadius.control),
                  ),
                  child: Text('/', style: MamType.mono(size: 10, color: c.fgFaint)),
                ),
            ],
          );
        },
      ),
    );

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _dropdown,
        child: TapRegion(groupId: _focus, child: field),
      ),
    );
  }

  Widget _dropdown(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final list = _suggestions();
    final value = _text.text;
    if (list.isEmpty && value.isNotEmpty) return const SizedBox.shrink();
    final width = _link.leaderSize?.width ?? 400;
    return Positioned(
      width: width,
      child: CompositedTransformFollower(
        link: _link,
        targetAnchor: Alignment.bottomLeft,
        offset: Offset(0, widget.hero ? 6 : 4),
        child: TapRegion(
          groupId: _focus,
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(widget.hero ? 10 : MamRadius.menu),
                border: Border.all(color: c.lineStrong),
                boxShadow: c.shadowPop,
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, s) in list.indexed)
                        _row(context, s, i == _active, () => setState(() => _active = i)),
                      if (value.isEmpty)
                        Container(
                          decoration: BoxDecoration(
                            border: list.isEmpty ? null : Border(top: BorderSide(color: c.line)),
                          ),
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.searchTips, style: MamType.label(context)),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  for (final h in tokenHelp.take(9))
                                    _TipChip(
                                      help: h,
                                      onTap: () {
                                        _text
                                          ..text = '${h.key}:'
                                          ..selection = TextSelection.collapsed(offset: h.key.length + 1);
                                        _focus.requestFocus();
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, _Suggestion s, bool active, VoidCallback hover) {
    final c = context.mam;
    final fg = active ? Colors.white : c.fg;
    return MouseRegion(
      onEnter: (_) => hover(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: s.run,
        child: Container(
          height: isDesktopPlatform ? 32 : 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          color: active ? c.accent : null,
          child: Row(
            children: [
              Opacity(
                opacity: 0.7,
                child: SizedBox(
                  width: 14,
                  child: switch (s.icon) {
                    _Icon.saved => Icon(LucideIcons.bookmark, size: 14, color: fg),
                    _Icon.recent => Icon(LucideIcons.clock, size: 14, color: fg),
                    _Icon.token => Text(
                      '⌁',
                      textAlign: TextAlign.center,
                      style: MamType.mono(size: 12, color: fg),
                    ),
                  },
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  s.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: s.icon == _Icon.token
                      ? MamType.mono(size: MamType.sm, color: fg)
                      : TextStyle(fontSize: MamType.sm, color: fg),
                ),
              ),
              if (s.hint != null && s.hint!.isNotEmpty) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.hint!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: MamType.xs,
                      color: active ? Colors.white.withValues(alpha: 0.8) : c.fgFaint,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TipChip extends StatefulWidget {
  const _TipChip({required this.help, required this.onTap});
  final TokenHelp help;
  final VoidCallback onTap;

  @override
  State<_TipChip> createState() => _TipChipState();
}

class _TipChipState extends State<_TipChip> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: widget.help.hint,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: c.surface3,
              borderRadius: BorderRadius.circular(MamRadius.control),
              border: Border.all(color: _hover ? c.accent : c.lineStrong),
            ),
            child: Text(
              widget.help.example,
              style: MamType.mono(size: MamType.xs, color: _hover ? c.fg : c.fgMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Searching this folder — click to search everywhere".
class _ScopeChip extends ConsumerWidget {
  const _ScopeChip({required this.bin, required this.onTap});
  final int bin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final name = ref.watch(searchFolderNameProvider(bin)).value;
    return Tooltip(
      message: l10n.searchScopeTip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: c.surface4,
            borderRadius: BorderRadius.circular(MamRadius.control),
            border: Border.all(color: c.lineStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.folderSearch, size: 12, color: c.fgMuted),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 128),
                child: Text(
                  name ?? l10n.searchThisFolder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
              ),
              const SizedBox(width: 4),
              Icon(LucideIcons.x, size: 12, color: c.fgMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroSubmit extends StatefulWidget {
  const _HeroSubmit({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_HeroSubmit> createState() => _HeroSubmitState();
}

class _HeroSubmitState extends State<_HeroSubmit> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final wide = MediaQuery.sizeOf(context).width >= 640;
    return Semantics(
      button: true,
      label: l10n.searchButton,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: _hover ? Color.lerp(c.accent, Colors.white, 0.1) : c.accent,
              borderRadius: BorderRadius.circular(MamRadius.control),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.search, size: 16, color: Colors.white),
                if (wide) ...[
                  const SizedBox(width: 8),
                  Text(
                    l10n.searchButton,
                    style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: Colors.white),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A square icon button that fills on hover (the omnibox's ×, visual and paperclip).
class _BoxButton extends StatefulWidget {
  const _BoxButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.on = false,
    this.size = 28,
    this.iconSize = 16,
    this.hoverFill = true,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool on;
  final double size;
  final double iconSize;
  final bool hoverFill;

  @override
  State<_BoxButton> createState() => _BoxButtonState();
}

class _BoxButtonState extends State<_BoxButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        toggled: widget.on ? true : null,
        label: widget.tooltip,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: widget.on ? c.accent.withValues(alpha: 0.15) : (_hover && widget.hoverFill ? c.surface4 : null),
                borderRadius: BorderRadius.circular(MamRadius.control),
              ),
              child: Icon(
                widget.icon,
                size: widget.iconSize,
                color: widget.on ? c.accent : (_hover ? c.fg : c.fgMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Filters button at the end of the box: how many filters apply; pressed while the panel is
/// docked (`omnibox-filters`).
class _FiltersButton extends StatefulWidget {
  const _FiltersButton({required this.count, required this.docked, required this.tooltip, required this.onTap});
  final int count;
  final bool docked;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_FiltersButton> createState() => _FiltersButtonState();
}

class _FiltersButtonState extends State<_FiltersButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final strong = widget.docked || widget.count > 0;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: MamMotion.tooltip,
      child: Semantics(
        button: true,
        toggled: widget.docked,
        label: l10n.searchFilters,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              height: 28,
              constraints: const BoxConstraints(minWidth: 28),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: widget.docked || _hover ? c.surface4 : Colors.transparent,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.slidersHorizontal, size: 16, color: strong || _hover ? c.fg : c.fgMuted),
                  if (widget.count > 0) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        '${widget.count}',
                        style: MamType.mono(size: MamType.xs2, color: Colors.white),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The active filters as pills in front of the text (as many as fit; the rest behind "+N").
/// A pill opens the filters; its × removes it.
class _FilterPills extends StatelessWidget {
  const _FilterPills({
    required this.chips,
    required this.room,
    required this.onOpen,
    required this.onRemove,
    required this.onClearAll,
  });
  final List<FilterChipData> chips;

  /// How many pills fit.
  final int room;
  final VoidCallback onOpen;
  final ValueChanged<FilterChipData> onRemove;
  final VoidCallback onClearAll;

  /// How many pills the box shows for its width, leaving room to type (`pillRoom`).
  static int roomFor(double width) => width >= 780 ? 3 : (width >= 600 ? 2 : (width >= 440 ? 1 : 0));

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final n = room.clamp(0, chips.length);
    final pills = chips.take(n).toList();
    final more = chips.skip(n).toList();
    final h = usesDesktopSizes ? 24.0 : 32.0;
    return Semantics(
      container: true,
      label: l10n.searchActiveFilters,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final chip in pills) ...[
              Container(
                height: h,
                constraints: const BoxConstraints(maxWidth: 144),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.accent.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Tooltip(
                        message: '${chip.label}: ${chip.value}',
                        child: GestureDetector(
                          onTap: onOpen,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(start: 8, end: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (chip.id == 'bin') ...[
                                  Icon(LucideIcons.folder, size: 12, color: c.fgFaint),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    chip.value,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: MamType.xs, color: c.fg),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: l10n.removeFilter,
                      child: Semantics(
                        button: true,
                        label: l10n.searchRemoveFilterNamed(chip.label),
                        child: GestureDetector(
                          onTap: () => onRemove(chip),
                          child: SizedBox(
                            width: usesDesktopSizes ? 20 : 36,
                            height: h,
                            child: Icon(LucideIcons.x, size: 12, color: c.fgFaint),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
            ],
            if (more.isNotEmpty)
              Builder(
                builder: (b) => Semantics(
                  button: true,
                  label: l10n.searchNMoreFilters(more.length),
                  child: GestureDetector(
                    onTap: () => unawaited(
                      showMamMenuAt(
                        b,
                        entries: [
                          for (final chip in more)
                            MamMenuItem(
                              label: '${chip.label}: ${chip.value}',
                              icon: LucideIcons.x,
                              onSelect: () => onRemove(chip),
                            ),
                          const MamMenuSeparator(),
                          MamMenuItem(label: l10n.clearFilters, onSelect: onClearAll),
                        ],
                      ),
                    ),
                    child: Container(
                      height: h,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: c.lineStrong),
                      ),
                      child: Text(
                        '+${more.length}',
                        style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
