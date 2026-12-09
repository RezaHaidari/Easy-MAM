import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/ui/lucide_glyph.dart';
import '../../../shared/ui/results/library_options.dart';
import '../../../shared/ui/results/result_asset.dart' show ResultKind, kindMeta;
import '../../../shared/ui/results/results_view.dart' show sortLabel;
import '../../../shared/ui/results/type_groups.dart';
import '../../../shared/ui/results/workspace.dart';
import '../../../shared/ui/ui.dart';
import '../../settings/widgets/preference_cards.dart' show Paging, WorkspacePrefs;

/// The library's options window, the toolbar's quick "View options" and the Alt+O shortcut (the
/// web's `components/library/library-options.tsx`). Browse (search results) shows only what it
/// shares with the library: cards and opening files.

/// Alt+O opens the options while the library (or Browse) is on screen.
const libraryOptionsShortcut = 'Alt+O';
const libraryOptionsKey = SingleActivator(LogicalKeyboardKey.keyO, alt: true);

/// The options window is on screen (Alt+O does not open a second one).
var _dialogOpen = false;

/// Shows the options window on [tab] (`general`, `view` or `show`); [bin] is the open folder.
Future<void> showLibraryOptions(
  BuildContext context, {
  int? bin,
  String? folderName,
  OptionsScope scope = OptionsScope.library,
  String tab = 'general',
}) async {
  if (_dialogOpen) return;
  _dialogOpen = true;
  try {
    await showMamDialog<void>(
      context,
      builder: (_) => _LibraryOptionsDialog(bin: bin, folderName: folderName, scope: scope, tab: tab),
    );
  } finally {
    _dialogOpen = false;
  }
}

/// "Library options" (or "View options" in Browse) at the end of a right-click on empty space.
MamMenuItem libraryOptionsEntry(
  BuildContext context, {
  int? bin,
  String? folderName,
  OptionsScope scope = OptionsScope.library,
  bool quick = false,
}) => MamMenuItem(
  label: scope == OptionsScope.library ? context.l10n.libOptLibraryOptions : context.l10n.libOptViewOptions,
  icon: LucideIcons.settings2,
  shortcut: libraryOptionsShortcut,
  onSelect: () => unawaited(
    quick
        ? showQuickLibraryOptions(context, bin: bin, folderName: folderName, scope: scope)
        : showLibraryOptions(context, bin: bin, folderName: folderName, scope: scope),
  ),
);

/// The short list of options (a popover at [anchor], a sheet on phones), with "All options"
/// opening the full dialog.
Future<void> showQuickLibraryOptions(
  BuildContext anchor, {
  int? bin,
  String? folderName,
  OptionsScope scope = OptionsScope.library,
}) => showMamPopover<void>(
  anchor,
  width: 340,
  maxHeight: math.min(640, MediaQuery.sizeOf(anchor).height * 0.8),
  builder: (popover) => _QuickOptions(
    bin: bin,
    scope: scope,
    onAll: () {
      Navigator.maybePop(popover);
      unawaited(showLibraryOptions(anchor, bin: bin, folderName: folderName, scope: scope));
    },
  ),
);

/// The type of each of [typeGroups], for its icon and colour.
const _groupKinds = [
  ResultKind.video,
  ResultKind.image,
  ResultKind.audio,
  ResultKind.document,
  ResultKind.graphics,
  ResultKind.captions,
  ResultKind.file,
];

// ---------------------------------------------------------------- toolbar

/// The toolbar's "View options" button: the options people change most, one click away, and a
/// way into the full window. A dot shows when something differs from the defaults.
class LibraryOptionsButton extends ConsumerWidget {
  const LibraryOptionsButton({super.key, this.bin, this.folderName, this.scope = OptionsScope.library});

  final int? bin;
  final String? folderName;
  final OptionsScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final changed = ref.watch(libraryOptionsProvider).changedCount(scope) > 0;
    return Builder(
      builder: (anchor) => SizedBox.square(
        dimension: isDesktopPlatform ? 28 : 36,
        child: Stack(
          children: [
            Positioned.fill(
              child: MamButton.icon(
                icon: LucideIcons.slidersHorizontal,
                tooltip: '${context.l10n.libOptViewOptions} (${platformShortcut(libraryOptionsShortcut)})',
                onPressed: () => unawaited(
                  showQuickLibraryOptions(anchor, bin: bin, folderName: folderName, scope: scope),
                ),
              ),
            ),
            if (changed)
              PositionedDirectional(
                top: 4,
                end: 4,
                child: IgnorePointer(
                  child: Container(
                    key: const ValueKey('library-options-changed'),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The quick popover under the toolbar button.
class _QuickOptions extends ConsumerWidget {
  const _QuickOptions({required this.bin, required this.scope, required this.onAll});

  final int? bin;
  final OptionsScope scope;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final o = ref.watch(libraryOptionsProvider);
    final ws = ref.watch(workspaceProvider);
    final library = scope == OptionsScope.library;
    final look = o.lookOf(bin);
    // A touch phone: short names, tighter rows, and nothing about double-clicks or hovering.
    final phone = isTouchPlatform(context) && isNarrowPhone(context);
    final section = phone ? 8.0 : 12.0;
    void set(LibraryOptions Function(LibraryOptions o) change) => unawaited(ref.setLibraryOptions(change));
    Widget caps(String text) => Padding(
      padding: EdgeInsets.only(bottom: phone ? 2 : 4),
      child: Text(text.toUpperCase(), style: MamType.label(context)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.slidersHorizontal, size: 14, color: c.fgMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.libOptViewOptions,
                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                ),
              ),
              if (o.changedCount(scope) > 0)
                MamButton(
                  icon: LucideIcons.rotateCcw,
                  label: l10n.libOptReset,
                  size: MamButtonSize.xs,
                  variant: MamButtonVariant.ghost,
                  onPressed: () => set((o) => o.resetScope(scope)),
                ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: phone ? const EdgeInsets.fromLTRB(16, 8, 16, 12) : const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (library) ...[
                  Row(
                    children: [
                      Expanded(child: caps(l10n.libOptLayout)),
                      if (o.ownLook(bin))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            l10n.libOptThisFolderOnly,
                            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                          ),
                        ),
                    ],
                  ),
                  _ViewTiles(value: look.view, onChanged: (view) => set((o) => o.withLook(bin, view: view))),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: MamSelect<ResultsSort>(
                          value: look.sort,
                          tooltip: l10n.libSortBy,
                          options: [for (final s in ResultsSort.values) (s, sortLabel(s, ranked: false))],
                          onChanged: (sort) => set((o) => o.withLook(bin, sort: sort)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _SizeSegmented(
                        dense: true,
                        value: ws.cardSize,
                        onChanged: (s) => unawaited(ref.setThumbnailSize(s, panel: false)),
                      ),
                    ],
                  ),
                  SizedBox(height: section),
                  caps(l10n.libOptShow),
                  const _TypeTiles(compact: true),
                  SizedBox(height: section),
                ],
                caps(l10n.libOptOnCards),
                _QuickSwitch(
                  label: l10n.libOptNames,
                  value: ws.cardLabels,
                  onChanged: (v) => unawaited(ref.setWorkspace({'card_labels': v})),
                ),
                _QuickSwitch(
                  label: phone ? l10n.phoneOptFacts : l10n.libOptFactsAndAge,
                  value: o.details,
                  onChanged: (v) => set((o) => o.copyWith(details: v)),
                ),
                _QuickSwitch(
                  label: phone ? l10n.phoneOptBadges : l10n.libOptStatusBadges,
                  value: o.badges,
                  onChanged: (v) => set((o) => o.copyWith(badges: v)),
                ),
                _QuickSwitch(
                  label: phone ? l10n.phoneOptExtensions : l10n.libOptFileExtensions,
                  value: o.extensions,
                  onChanged: (v) => set((o) => o.copyWith(extensions: v)),
                ),
                _QuickSwitch(
                  label: l10n.libOptFillThumbnails,
                  value: o.thumbFit == ThumbFit.fill,
                  onChanged: (v) => set((o) => o.copyWith(thumbFit: v ? ThumbFit.fill : ThumbFit.fit)),
                ),
                // Double-clicks and hovering: not on a touch phone.
                if (!phone) ...[
                  const SizedBox(height: 12),
                  caps(l10n.libOptFiles),
                  _QuickSwitch(
                    label: l10n.libOptDoubleClickQuickLook,
                    value: o.assetOpen == AssetOpen.quickLook,
                    onChanged: (v) => set((o) => o.copyWith(assetOpen: v ? AssetOpen.quickLook : AssetOpen.page)),
                  ),
                  if (!library)
                    _QuickSwitch(
                      label: l10n.libOptHoverPlay,
                      value: ws.hoverPreview,
                      onChanged: (v) => unawaited(ref.setWorkspace({'hover_preview': v})),
                    ),
                ],
                if (library) ...[
                  SizedBox(height: section),
                  caps(l10n.libOptFolders),
                  _QuickSwitch(
                    label: phone ? l10n.phoneOptSubfolders : l10n.libOptSubfoldersWithFiles,
                    value: o.showFolders,
                    onChanged: (v) => set((o) => o.copyWith(showFolders: v)),
                  ),
                  if (!phone)
                    _QuickSwitch(
                      label: l10n.libOptOpenWithDoubleClick,
                      value: o.folderOpen == FolderOpen.doubleClick,
                      onChanged: (v) =>
                          set((o) => o.copyWith(folderOpen: v ? FolderOpen.doubleClick : FolderOpen.single)),
                    ),
                  _QuickSwitch(
                    label: phone ? l10n.phoneOptPerFolder : l10n.libOptPerFolder,
                    value: o.perFolder,
                    onChanged: (v) => set((o) => o.copyWith(perFolder: v)),
                  ),
                ],
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: c.surface1,
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: MamButton(
                    icon: LucideIcons.settings2,
                    label: phone
                        ? l10n.phoneOptAll
                        : (library ? l10n.libOptAllLibraryOptions : l10n.libOptAllViewOptions),
                    size: MamButtonSize.sm,
                    variant: MamButtonVariant.ghost,
                    onPressed: onAll,
                  ),
                ),
              ),
              // No keyboard shortcut to show on a touch phone.
              if (!phone) ...[
                Text(platformShortcut(libraryOptionsShortcut), style: MamType.mono(size: 10, color: c.fgFaint)),
                const SizedBox(width: 4),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A switch with its name, in the quick popover; the name toggles it too.
class _QuickSwitch extends StatelessWidget {
  const _QuickSwitch({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    // Phones: room for the smaller iOS switch and a little air.
    height: isNarrowPhone(context) && !usesDesktopSizes ? 36 : 28,
    child: Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(!value),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: isNarrowPhone(context) && !usesDesktopSizes ? 15 : MamType.sm, color: context.mam.fg),
            ),
          ),
        ),
        MamSwitch(value: value, onChanged: onChanged),
      ],
    ),
  );
}

// ---------------------------------------------------------------- shared pieces

/// Big, obvious layout choices with their number key.
class _ViewTiles extends StatelessWidget {
  const _ViewTiles({required this.value, required this.onChanged});

  final ResultsMode value;
  final ValueChanged<ResultsMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final views = [
      (ResultsMode.grid, l10n.libGrid, '1', LucideIcon(LucideGlyph.grid2x2, size: 20, color: c.fgMuted)),
      (ResultsMode.justified, l10n.libPhotoWall, '2', LucideIcon(LucideGlyph.images, size: 20, color: c.fgMuted)),
      (ResultsMode.list, l10n.libList, '3', Icon(LucideIcons.layoutList, size: 20, color: c.fgMuted)),
      (ResultsMode.filmstrip, l10n.libFilmstripMenu, '4', LucideIcon(LucideGlyph.rows3, size: 20, color: c.fgMuted)),
    ];
    return Semantics(
      label: context.l10n.libOptLayout,
      child: Row(
        children: [
          for (final (i, (mode, label, key, icon)) in views.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Semantics(
                button: true,
                inMutuallyExclusiveGroup: true,
                checked: value == mode,
                label: label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(mode),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                    decoration: BoxDecoration(
                      color: value == mode ? c.surfaceSel : c.surface2,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: value == mode ? c.accent : c.line),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(child: icon),
                            const SizedBox(height: 4),
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: MamType.xs, color: value == mode ? c.fg : c.fgMuted),
                            ),
                          ],
                        ),
                        PositionedDirectional(
                          top: -5,
                          end: 0,
                          child: Text(key, style: MamType.mono(size: 10, color: c.fgFaint)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// File type tiles: a click shows or hides a type, "Only" shows just that one.
class _TypeTiles extends ConsumerWidget {
  const _TypeTiles({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(libraryOptionsProvider.select((o) => o.hiddenTypes));
    return Semantics(
      label: context.l10n.libOptShowTypes,
      child: LayoutBuilder(
        builder: (context, box) {
          final cols = compact || box.maxWidth < 480 ? 2 : 3;
          final w = (box.maxWidth - 6 * (cols - 1)) / cols;
          return Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (i, g) in typeGroups.indexed)
                SizedBox(
                  width: w,
                  child: _TypeTile(
                    group: g,
                    kind: _groupKinds[i],
                    on: !hidden.contains(g.id),
                    compact: compact,
                    onToggle: () => ref.setLibraryOptions((o) => o.toggleType(g.id)),
                    onOnly: () => ref.setLibraryOptions((o) => o.onlyType(g.id)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TypeTile extends StatefulWidget {
  const _TypeTile({
    required this.group,
    required this.kind,
    required this.on,
    required this.compact,
    required this.onToggle,
    required this.onOnly,
  });

  final TypeGroup group;
  final ResultKind kind;
  final bool on;
  final bool compact;
  final VoidCallback onToggle;
  final VoidCallback onOnly;

  @override
  State<_TypeTile> createState() => _TypeTileState();
}

class _TypeTileState extends State<_TypeTile> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final meta = kindMeta(widget.kind);
    final label = widget.group.label(l10n);
    final on = widget.on;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Opacity(
        opacity: on || _hover ? 1 : 0.6,
        child: Container(
          height: 30,
          decoration: BoxDecoration(
            color: on ? c.surface3 : null,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: on ? c.lineStrong : c.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  checked: on,
                  label: label,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onToggle,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: on ? c.accent : null,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(color: on ? c.accent : c.lineStrong),
                            ),
                            child: on ? const Icon(LucideIcons.check, size: 10, color: Colors.white) : null,
                          ),
                          const SizedBox(width: 8),
                          Icon(meta.icon, size: 14, color: meta.color(c)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: MamType.sm, color: c.fg),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (!widget.compact)
                AnimatedOpacity(
                  opacity: _hover || !isDesktopPlatform ? 1 : 0,
                  duration: MamMotion.of(context, MamMotion.fast),
                  child: Semantics(
                    button: true,
                    label: l10n.libOptShowOnly(label),
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onOnly,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
                        child: Text(l10n.libOptOnly, style: TextStyle(fontSize: MamType.xs2, color: c.fgFaint)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// S, M, L, XL.
class _SizeSegmented extends StatelessWidget {
  const _SizeSegmented({required this.value, required this.onChanged, this.dense = false});

  final CardSize value;
  final ValueChanged<CardSize> onChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) => MamSegmented<CardSize>(
    dense: dense,
    selected: value,
    onChanged: onChanged,
    segments: [for (final s in CardSize.values) MamSegment(value: s, label: s.name.toUpperCase())],
  );
}

// ---------------------------------------------------------------- the window

class _LibraryOptionsDialog extends ConsumerStatefulWidget {
  const _LibraryOptionsDialog({required this.bin, required this.folderName, required this.scope, required this.tab});

  final int? bin;
  final String? folderName;
  final OptionsScope scope;
  final String tab;

  @override
  ConsumerState<_LibraryOptionsDialog> createState() => _LibraryOptionsDialogState();
}

class _LibraryOptionsDialogState extends ConsumerState<_LibraryOptionsDialog> {
  late int _tab;

  bool get _library => widget.scope == OptionsScope.library;

  @override
  void initState() {
    super.initState();
    // Browse has no Show tab.
    _tab = switch (widget.tab) {
      'view' => 1,
      'show' when _library => 2,
      _ => 0,
    };
  }

  /// Everything back to the defaults, the shared workspace preferences included.
  Future<void> _reset() async {
    await ref.setWorkspace({
      'card_size': CardSize.m.name,
      'card_labels': true,
      'hover_preview': true,
      'paging': Paging.scroll.name,
      'group_by_type': false,
    });
    await ref.setLibraryOptions((o) => o.resetScope(widget.scope));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final tabs = [
      MamTab(label: l10n.libOptGeneral, icon: LucideIcons.mousePointerClick),
      MamTab(label: l10n.libOptView, icon: LucideIcons.layoutGrid),
      if (_library) MamTab(label: l10n.libOptShow, icon: LucideIcons.listFilter),
    ];
    final body = switch (_tab) {
      1 => _ViewTab(bin: widget.bin, folderName: widget.folderName, library: _library),
      2 => const _ShowTab(),
      _ => _GeneralTab(library: _library),
    };
    return MamDialog(
      title: _library ? l10n.libOptLibraryOptions : l10n.libOptViewOptions,
      description: _library ? null : l10n.libOptViewOptionsDescription,
      icon: LucideIcons.settings2,
      size: MamDialogSize.lg,
      padBody: false,
      scrollable: false,
      body: SizedBox(
        height: math.min(600, MediaQuery.sizeOf(context).height * 0.72),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MamTabs(tabs: tabs, selected: _tab, onSelected: (i) => setState(() => _tab = i)),
            Expanded(
              child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: body),
            ),
          ],
        ),
      ),
      footerLeading: Row(
        children: [
          MamButton(
            icon: LucideIcons.rotateCcw,
            label: l10n.libOptRestoreDefaults,
            variant: MamButtonVariant.ghost,
            onPressed: () => unawaited(_reset()),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.libOptChangesApply,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            ),
          ),
        ],
      ),
      actions: [MamButton.primary(label: l10n.done, onPressed: () => Navigator.maybePop(context))],
    );
  }
}

/// A titled group of option rows.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.actions});

  final String title;
  final List<Widget> children;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(child: Text(title.toUpperCase(), style: MamType.label(context))),
                ?actions,
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, row) in children.indexed) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
                  row,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One option: icon, name and a line of explanation, its control at the end (under them on a
/// narrow window). [onTap] on the name toggles a switch.
class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.icon, required this.label, required this.control, this.hint, this.onTap});

  final Widget icon;
  final String label;
  final String? hint;
  final Widget control;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final text = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: MamType.sm, color: c.fg)),
          if (hint != null) Text(hint!, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
        ],
      ),
    );
    final badge = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(4)),
      alignment: Alignment.center,
      child: IconTheme(data: IconThemeData(size: 14, color: c.fgMuted), child: icon),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 440
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      badge,
                      const SizedBox(width: 12),
                      Expanded(child: text),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Align(alignment: AlignmentDirectional.centerEnd, child: control),
                ],
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(
                  children: [
                    badge,
                    const SizedBox(width: 12),
                    Expanded(child: text),
                    const SizedBox(width: 12),
                    control,
                  ],
                ),
              ),
      ),
    );
  }
}

Widget _switchRow({
  required IconData icon,
  required String label,
  String? hint,
  required bool value,
  required ValueChanged<bool> onChanged,
}) => _OptionRow(
  icon: Icon(icon),
  label: label,
  hint: hint,
  onTap: () => onChanged(!value),
  control: MamSwitch(value: value, onChanged: onChanged),
);

class _GeneralTab extends ConsumerWidget {
  const _GeneralTab({required this.library});

  final bool library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final o = ref.watch(libraryOptionsProvider);
    final ws = ref.watch(workspaceProvider);
    void set(LibraryOptions Function(LibraryOptions o) change) => unawaited(ref.setLibraryOptions(change));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: l10n.libOptClickItems,
          children: [
            if (library)
              _OptionRow(
                icon: const Icon(LucideIcons.folder),
                label: l10n.libOptOpenFolder,
                hint: o.folderOpen == FolderOpen.single
                    ? l10n.libOptOpenFolderSingleHint
                    : l10n.libOptOpenFolderDoubleHint,
                control: MamSegmented<FolderOpen>(
                  selected: o.folderOpen,
                  onChanged: (v) => set((o) => o.copyWith(folderOpen: v)),
                  segments: [
                    MamSegment(value: FolderOpen.single, label: l10n.libOptSingleClick),
                    MamSegment(value: FolderOpen.doubleClick, label: l10n.libOptDoubleClick),
                  ],
                ),
              ),
            _OptionRow(
              icon: const Icon(LucideIcons.play),
              label: l10n.libOptOpenFile,
              hint: l10n.libOptOpenFileHint,
              control: MamSegmented<AssetOpen>(
                selected: o.assetOpen,
                onChanged: (v) => set((o) => o.copyWith(assetOpen: v)),
                segments: [
                  MamSegment(value: AssetOpen.page, label: l10n.libOptAssetPage),
                  MamSegment(value: AssetOpen.quickLook, label: l10n.libOptQuickLook),
                ],
              ),
            ),
          ],
        ),
        if (library)
          _Section(
            title: l10n.libOptNavigation,
            children: [
              _OptionRow(
                icon: const Icon(LucideIcons.folderTree),
                label: l10n.libOptWhenOpens,
                hint: l10n.libOptWhenOpensHint,
                control: MamSelect<LibraryStart>(
                  width: 192,
                  value: o.start,
                  tooltip: l10n.libOptWhenOpens,
                  options: [
                    (LibraryStart.first, l10n.libOptStartFirst),
                    (LibraryStart.last, l10n.libOptStartLast),
                    (LibraryStart.top, l10n.libOptStartTop),
                  ],
                  onChanged: (v) => set((o) => o.copyWith(start: v)),
                ),
              ),
              _switchRow(
                icon: LucideIcons.panelLeft,
                label: l10n.libOptShowTree,
                hint: l10n.libOptShowTreeHint,
                value: o.tree,
                onChanged: (v) => set((o) => o.copyWith(tree: v)),
              ),
            ],
          ),
        _Section(
          title: l10n.libOptBrowsing,
          children: [
            _OptionRow(
              icon: const Icon(LucideIcons.rows),
              label: l10n.libOptLoadMore,
              hint: l10n.libOptAlsoInSearch,
              control: MamSegmented<Paging>(
                selected: ws.paging,
                onChanged: (v) => unawaited(ref.setWorkspace({'paging': v.name})),
                segments: [
                  MamSegment(value: Paging.scroll, label: l10n.libOptWhileScrolling),
                  MamSegment(value: Paging.pages, label: l10n.libOptWithButton),
                ],
              ),
            ),
            _switchRow(
              icon: LucideIcons.film,
              label: l10n.libOptHoverPlay,
              hint: l10n.libOptHoverPlayHint,
              value: ws.hoverPreview,
              onChanged: (v) => unawaited(ref.setWorkspace({'hover_preview': v})),
            ),
          ],
        ),
      ],
    );
  }
}

class _ViewTab extends ConsumerWidget {
  const _ViewTab({required this.bin, required this.folderName, required this.library});

  final int? bin;
  final String? folderName;
  final bool library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final o = ref.watch(libraryOptionsProvider);
    final ws = ref.watch(workspaceProvider);
    final look = o.lookOf(bin);
    final own = o.folderLooks.length;
    void set(LibraryOptions Function(LibraryOptions o) change) => unawaited(ref.setLibraryOptions(change));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: o.ownLook(bin) ? l10n.libOptLayoutOf(folderName ?? '') : l10n.libOptLayout,
          children: [
            if (library) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: _ViewTiles(value: look.view, onChanged: (v) => set((o) => o.withLook(bin, view: v))),
              ),
              _OptionRow(
                icon: const Icon(LucideIcons.arrowDownAZ),
                label: l10n.libSortBy,
                control: MamSelect<ResultsSort>(
                  width: 192,
                  value: look.sort,
                  tooltip: l10n.libSortBy,
                  options: [for (final s in ResultsSort.values) (s, sortLabel(s, ranked: false))],
                  onChanged: (v) => set((o) => o.withLook(bin, sort: v)),
                ),
              ),
            ],
            _OptionRow(
              icon: const Icon(LucideIcons.image),
              label: l10n.libThumbnailSize,
              hint: l10n.libOptThumbSizeHint,
              control: _SizeSegmented(
                value: ws.cardSize,
                onChanged: (s) => unawaited(ref.setThumbnailSize(s, panel: false)),
              ),
            ),
            _switchRow(
              icon: LucideIcons.layers,
              label: l10n.browseGroupByMediaType,
              hint: library ? l10n.libOptGroupHintLibrary : l10n.libOptGroupHintBrowse,
              value: ws.groupByType,
              onChanged: (v) => unawaited(ref.setWorkspace({'group_by_type': v})),
            ),
          ],
        ),
        if (library)
          _Section(
            title: l10n.libOptFolderViews,
            actions: o.perFolder && own > 0
                ? Text(l10n.libOptNFoldersOwnView(own), style: TextStyle(fontSize: MamType.xs, color: c.fgFaint))
                : null,
            children: [
              _switchRow(
                icon: LucideIcons.folder,
                label: l10n.libOptPerFolder,
                hint: l10n.libOptPerFolderHint,
                value: o.perFolder,
                onChanged: (v) => set((o) => o.copyWith(perFolder: v)),
              ),
              if (o.perFolder)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      MamButton(
                        icon: LucideIcons.check,
                        label: l10n.libOptApplyToAll,
                        tooltip: l10n.libOptApplyToAllTip,
                        size: MamButtonSize.sm,
                        onPressed: bin == null ? null : () => set((o) => o.applyToAll(bin)),
                      ),
                      MamButton(
                        icon: LucideIcons.rotateCcw,
                        label: l10n.libOptResetAllFolders,
                        size: MamButtonSize.sm,
                        variant: MamButtonVariant.ghost,
                        onPressed: own == 0 ? null : () => set((o) => o.resetFolders()),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        _Section(
          title: l10n.libOptCards,
          children: [
            _switchRow(
              icon: LucideIcons.type,
              label: l10n.libShowNamesUnderThumbnails,
              hint: library ? l10n.libOptAlsoInSearch : l10n.libOptAlsoInLibrary,
              value: ws.cardLabels,
              onChanged: (v) => unawaited(ref.setWorkspace({'card_labels': v})),
            ),
            _switchRow(
              icon: LucideIcons.contact,
              label: l10n.libOptShowFacts,
              hint: l10n.libOptShowFactsHint,
              value: o.details,
              onChanged: (v) => set((o) => o.copyWith(details: v)),
            ),
            _switchRow(
              icon: LucideIcons.badgeCheck,
              label: l10n.libOptShowBadges,
              hint: l10n.libOptShowBadgesHint,
              value: o.badges,
              onChanged: (v) => set((o) => o.copyWith(badges: v)),
            ),
            _switchRow(
              icon: LucideIcons.tags,
              label: l10n.libOptShowFlags,
              hint: l10n.libOptShowFlagsHint,
              value: o.flags,
              onChanged: (v) => set((o) => o.copyWith(flags: v)),
            ),
            _switchRow(
              icon: LucideIcons.fileType2,
              label: l10n.libOptShowExtensions,
              hint: l10n.libOptShowExtensionsHint,
              value: o.extensions,
              onChanged: (v) => set((o) => o.copyWith(extensions: v)),
            ),
            _OptionRow(
              icon: const Icon(LucideIcons.scan),
              label: l10n.libOptThumbnails,
              hint: o.thumbFit == ThumbFit.fit ? l10n.libOptFitHint : l10n.libOptFillHint,
              control: MamSegmented<ThumbFit>(
                selected: o.thumbFit,
                onChanged: (v) => set((o) => o.copyWith(thumbFit: v)),
                segments: [
                  MamSegment(value: ThumbFit.fit, label: l10n.libOptFit),
                  MamSegment(value: ThumbFit.fill, label: l10n.libOptFill),
                ],
              ),
            ),
          ],
        ),
        if (library)
          _Section(
            title: l10n.libOptFolders,
            children: [
              _switchRow(
                icon: LucideIcons.mousePointer2,
                label: l10n.libOptShowSubfolders,
                hint: l10n.libOptShowSubfoldersHint,
                value: o.showFolders,
                onChanged: (v) => set((o) => o.copyWith(showFolders: v)),
              ),
            ],
          ),
      ],
    );
  }
}

class _ShowTab extends ConsumerWidget {
  const _ShowTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final o = ref.watch(libraryOptionsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: l10n.libOptShowTypes,
          actions: o.hiddenTypes.isEmpty
              ? null
              : MamButton(
                  icon: LucideIcons.eye,
                  label: l10n.libOptShowAll,
                  size: MamButtonSize.xs,
                  variant: MamButtonVariant.ghost,
                  onPressed: () => unawaited(ref.setLibraryOptions((o) => o.copyWith(hiddenTypes: const []))),
                ),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _TypeTiles(),
                  const SizedBox(height: 8),
                  Text(l10n.libOptTypesNote, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
                ],
              ),
            ),
          ],
        ),
        _Section(
          title: l10n.libOptOtherItems,
          children: [
            _switchRow(
              icon: LucideIcons.link2,
              label: l10n.libOptShowShortcuts,
              hint: l10n.libOptShowShortcutsHint,
              value: o.shortcuts,
              onChanged: (v) => unawaited(ref.setLibraryOptions((o) => o.copyWith(shortcuts: v))),
            ),
          ],
        ),
      ],
    );
  }
}

/// The library's options for the cards below, as [CardDisplayScope] (the library and Browse
/// share them).
class LibraryCardDisplay extends ConsumerWidget {
  const LibraryCardDisplay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      CardDisplayScope(display: CardDisplay.of(ref.watch(libraryOptionsProvider)), child: child);
}
