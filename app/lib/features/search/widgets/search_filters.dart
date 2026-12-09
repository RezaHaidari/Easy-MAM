import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/ui/ui.dart';
import '../search_controller.dart' show SearchScope;
import '../search_tokens.dart';

/// The web's filter panel for the library search: one section per filter, each showing its
/// current value and changed in one click; sections fold away (an active one stays open).
/// Every change rewrites the query's typed filters (`dur:`, `res:` …), so the search field,
/// the chips and the panel always agree.
class SearchFilterPanel extends StatefulWidget {
  const SearchFilterPanel({
    super.key,
    required this.query,
    required this.scope,
    required this.onQuery,
    required this.onScope,
    this.footer,
  });

  final String query;
  final SearchScope scope;

  /// The query with the change made.
  final ValueChanged<String> onQuery;
  final ValueChanged<SearchScope> onScope;

  /// Under the sections (the sheet's "Show results" on phones).
  final Widget? footer;

  @override
  State<SearchFilterPanel> createState() => _SearchFilterPanelState();
}

/// One section of a filter panel: what it is called, whether it filters now, its controls.
class FilterSection {
  const FilterSection(this.id, this.title, this.active, this.body, {this.collapsed = false});
  final String id;
  final String title;
  final bool active;
  final Widget body;

  /// Folded unless opened (or active).
  final bool collapsed;
}

class _SearchFilterPanelState extends State<SearchFilterPanel> {
  String get q => widget.query;

  void _set(Set<String> keys, String key, String? value) => widget.onQuery(withToken(q, keys, key, value));

  /// The scope the query asks for, or the chosen one.
  SearchScope get _scope => ParsedQuery.parse(q).scope ?? widget.scope;

  void _reset() {
    final parsed = ParsedQuery.parse(q);
    // Only the words stay (said:/tag: words go with their tokens).
    widget.onQuery(withToken(parsed.text, const {'in', 'said', 'tag'}, '', null));
    widget.onScope(SearchScope.everything);
  }

  List<FilterSection> _sections(BuildContext context) {
    final l10n = context.l10n;
    final type = tokenValue(q, const {'type', 'kind'})?.toLowerCase();
    final images = type != null && (type.startsWith('im') || type.startsWith('photo'));
    final videos = type != null && type.startsWith('vid');
    final scope = _scope;
    final added = tokenValue(q, const {'added', 'created'});
    final dur = tokenValue(q, const {'dur', 'duration', 'length'});
    final res = tokenValue(q, const {'res', 'resolution'})?.toLowerCase();
    final aspect = tokenValue(q, const {'aspect'})?.toLowerCase();
    final name = tokenValue(q, const {'name'});
    final said = tokenValue(q, const {'said'});
    final tag = tokenValue(q, const {'tag'});
    final favorite = tokenValue(q, const {'is'}) != null;
    final flags = [
      ('script', l10n.filterHasScript),
      if (!images) ('proxy', l10n.filterHasProxy),
      ('poster', l10n.filterHasPoster),
    ];
    String scopeLabel(SearchScope s) => switch (s) {
      SearchScope.everything => l10n.scopeEverything,
      SearchScope.scenes => l10n.kindScenes,
      SearchScope.speech => l10n.kindSpeech,
      SearchScope.tags => l10n.kindTags,
      SearchScope.safety => l10n.kindSafety,
      SearchScope.visual => l10n.kindVisual,
    };
    // The library's own lengths ("<30", "30-120", ">600") as a range in seconds.
    (double?, double?) range(String? v) {
      if (v == null) return (null, null);
      if (v.startsWith('>')) return (double.tryParse(v.substring(1)), null);
      if (v.startsWith('<')) return (null, double.tryParse(v.substring(1)));
      final i = v.indexOf('-');
      return i < 0 ? (null, null) : (double.tryParse(v.substring(0, i)), double.tryParse(v.substring(i + 1)));
    }

    const buckets = {'<30', '30-120', '120-600', '>600'};
    return [
      FilterSection(
        'scope',
        l10n.filterSearchIn,
        scope != SearchScope.everything,
        FilterOptions<SearchScope>(
          value: scope,
          options: [for (final s in SearchScope.values) (s, scopeLabel(s))],
          onChanged: (s) {
            // A scope typed into the query (in:, said:, tag:) gives way to the one picked.
            widget.onQuery(withToken(q, const {'in'}, '', null));
            widget.onScope(s ?? SearchScope.everything);
          },
        ),
      ),
      FilterSection(
        'added',
        l10n.filterDateAdded,
        added != null,
        FilterOptions<String>(
          value: added,
          options: [
            ('today', l10n.filterToday),
            ('week', l10n.filterThisWeek),
            ('month', l10n.filterThisMonth),
            ('year', l10n.filterThisYear),
          ],
          onChanged: (v) => _set(const {'added', 'created'}, 'added', v),
        ),
      ),
      if (!images)
        FilterSection(
          'duration',
          l10n.filterDuration,
          dur != null,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilterOptions<String>(
                value: dur,
                options: [
                  ('<30', l10n.filterUnder30s),
                  ('30-120', l10n.filter30sTo2m),
                  ('120-600', l10n.filter2mTo10m),
                  ('>600', l10n.filterOver10m),
                ],
                onChanged: (v) => _set(const {'dur', 'duration', 'length'}, 'dur', v),
              ),
              FilterDurationRange(
                key: ValueKey(dur),
                min: buckets.contains(dur) ? null : range(dur).$1,
                max: buckets.contains(dur) ? null : range(dur).$2,
                onChanged: (min, max) => _set(
                  const {'dur', 'duration', 'length'},
                  'dur',
                  switch ((min, max)) {
                    (null, null) => null,
                    (final a?, null) => '>${a.round()}',
                    (null, final b?) => '<${b.round()}',
                    (final a?, final b?) => '${a.round()}-${b.round()}',
                  },
                ),
              ),
            ],
          ),
        ),
      FilterSection(
        'resolution',
        l10n.filterResolution,
        res != null,
        FilterChoices(
          value: res,
          options: const [
            ('8k', '8K'),
            ('4k', '4K'),
            ('1440', '1440p'),
            ('1080', '1080p'),
            ('720', '720p'),
            ('sd', 'SD'),
          ],
          onChanged: (v) => _set(const {'res', 'resolution'}, 'res', v),
        ),
      ),
      FilterSection(
        'aspect',
        l10n.filterAspect,
        aspect != null,
        FilterChoices(
          value: aspect,
          options: [
            ('landscape', l10n.filterLandscape),
            ('portrait', l10n.filterPortrait),
            ('square', l10n.filterSquare),
            ('16:9', '16:9'),
            ('4:3', '4:3'),
          ],
          onChanged: (v) => _set(const {'aspect'}, 'aspect', v),
        ),
        collapsed: !videos && !images,
      ),
      FilterSection(
        'state',
        l10n.filterMediaState,
        flags.any((f) => hasFlag(q, f.$1) != null),
        Column(
          children: [
            for (final (i, (flag, label)) in flags.indexed) ...[
              if (i > 0) const SizedBox(height: 4),
              FilterTriState(
                label: label,
                value: hasFlag(q, flag),
                onChanged: (v) => widget.onQuery(withHasFlag(q, flag, v)),
              ),
            ],
          ],
        ),
      ),
      FilterSection(
        'collection',
        l10n.filterCollection,
        favorite,
        Row(
          children: [
            Expanded(
              child: Text(l10n.filterFavoritesOnly, style: TextStyle(color: context.mam.fgMuted)),
            ),
            MamSwitch(value: favorite, onChanged: (on) => _set(const {'is'}, 'is', on ? 'favorite' : null)),
          ],
        ),
      ),
      FilterSection(
        'words',
        l10n.filterWords,
        name != null || said != null || tag != null,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilterTextField(label: l10n.filterFileName, value: name, onChanged: (v) => _set(const {'name'}, 'name', v)),
            const SizedBox(height: Gap.sm),
            if (!images) ...[
              FilterTextField(label: l10n.filterSpoken, value: said, onChanged: (v) => _set(const {'said'}, 'said', v)),
              const SizedBox(height: Gap.sm),
            ],
            FilterTextField(label: l10n.filterTag, value: tag, onChanged: (v) => _set(const {'tag'}, 'tag', v)),
            const SizedBox(height: 4),
            Text(
              l10n.filterWordsHint,
              style: TextStyle(color: context.mam.fgFaint, fontSize: MamType.xs),
            ),
          ],
        ),
        collapsed: true,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      FilterPanelFrame(sections: _sections(context), onReset: _reset, footer: widget.footer);
}

/// A filter panel: its heading with Reset, then its sections.
class FilterPanelFrame extends StatefulWidget {
  const FilterPanelFrame({super.key, required this.sections, required this.onReset, this.footer});
  final List<FilterSection> sections;
  final VoidCallback onReset;
  final Widget? footer;

  @override
  State<FilterPanelFrame> createState() => _FilterPanelFrameState();
}

class _FilterPanelFrameState extends State<FilterPanelFrame> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sections = widget.sections;
    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: MamType.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilterPanelHeader(
            title: l10n.searchFilters,
            children: [
              MamButton(
                icon: LucideIcons.rotateCcw,
                label: l10n.searchFiltersReset,
                variant: MamButtonVariant.ghost,
                size: MamButtonSize.sm,
                onPressed: sections.any((s) => s.active) ? widget.onReset : null,
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final s in sections)
                  FilterSectionView(
                    section: s,
                    open: s.active || (FilterSectionView.remembered[s.id] ?? !s.collapsed),
                    onToggle: (open) => setState(() => FilterSectionView.remembered[s.id] = open),
                  ),
              ],
            ),
          ),
          ?widget.footer,
        ],
      ),
    );
  }
}

/// The panel's heading row (h-9): its label, then its buttons.
class FilterPanelHeader extends StatelessWidget {
  const FilterPanelHeader({super.key, required this.title, this.children = const []});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: isDesktopPlatform ? 36 : 44,
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(title, style: MamType.label(context))),
          for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(width: 4), w],
        ],
      ),
    );
  }
}

/// A foldable section: a header that opens and closes it (the grip and its ⋯ show on hover),
/// a dot while it filters, its controls under it.
class FilterSectionView extends StatefulWidget {
  const FilterSectionView({
    super.key,
    required this.section,
    required this.open,
    required this.onToggle,
    this.menu,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
    this.dragging = false,
    this.summary,
    this.menuButton = true,
  });

  /// Which sections the user folded or opened (by id), kept while the app runs (the library
  /// search's panel; the cloud's keeps them in its layout).
  static final remembered = <String, bool>{};
  final FilterSection section;
  final bool open;
  final ValueChanged<bool> onToggle;

  /// The ⋯ and right-click menu of the section.
  final List<PopupMenuEntry<VoidCallback>> Function()? menu;

  /// Dragging the header moves the section (global positions).
  final ValueChanged<Offset>? onDragStart;
  final ValueChanged<Offset>? onDragUpdate;
  final VoidCallback? onDragEnd;
  final bool dragging;

  /// The current value, shown in the header while the section is folded (phones).
  final String? summary;

  /// The ⋯ in the header (without it a long press or right-click still opens the menu).
  final bool menuButton;

  @override
  State<FilterSectionView> createState() => _FilterSectionViewState();
}

class _FilterSectionViewState extends State<FilterSectionView> {
  var _hover = false;

  Future<void> _menu(Offset at) async {
    final items = widget.menu?.call();
    if (items == null) return;
    final pick = await NativeMenu.show<VoidCallback>(
      context,
      position: at,
      entries: items,
      title: widget.section.title,
    );
    pick?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final s = widget.section;
    final desktop = isDesktopPlatform;
    final draggable = widget.onDragStart != null;
    Widget header = Container(
      height: desktop ? 36 : 44,
      color: _hover ? c.surface4 : null,
      child: Row(
        children: [
          if (draggable)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Opacity(
                opacity: _hover ? 1 : 0,
                child: Icon(LucideIcons.gripVertical, size: 14, color: c.fgFaint),
              ),
            ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: draggable ? 4 : 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                    ),
                  ),
                  if (s.active && widget.summary != null && !widget.open) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 170),
                      child: Text(
                        widget.summary!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.accent),
                      ),
                    ),
                  ] else if (s.active) ...[
                    const SizedBox(width: 8),
                    Semantics(
                      label: context.l10n.searchActive,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (widget.menu != null && widget.menuButton)
            Opacity(
              opacity: _hover || !desktop ? 1 : 0,
              child: Builder(
                builder: (anchor) => _IconBox(
                  icon: LucideIcons.moreVertical,
                  size: 14,
                  tooltip: context.l10n.searchSectionOptions(s.title),
                  onTap: () {
                    final box = anchor.findRenderObject()! as RenderBox;
                    unawaited(_menu(box.localToGlobal(Offset(box.size.width, box.size.height + 2))));
                  },
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 12),
            child: AnimatedRotation(
              turns: widget.open ? 0 : -0.25,
              duration: MamMotion.of(context, MamMotion.fast),
              child: Icon(LucideIcons.chevronDown, size: 14, color: c.fgFaint),
            ),
          ),
        ],
      ),
    );
    header = Semantics(
      button: true,
      expanded: widget.open,
      label: s.title,
      child: MouseRegion(
        cursor: draggable ? SystemMouseCursors.grab : MouseCursor.defer,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onToggle(!widget.open),
          onSecondaryTapUp: widget.menu == null ? null : (d) => unawaited(_menu(d.globalPosition)),
          onLongPressStart: widget.menu == null || desktop ? null : (d) => unawaited(_menu(d.globalPosition)),
          // A drag of a few pixels moves the section; a plain click still opens or closes it.
          onVerticalDragStart: draggable ? (d) => widget.onDragStart!(d.globalPosition) : null,
          onVerticalDragUpdate: draggable ? (d) => widget.onDragUpdate?.call(d.globalPosition) : null,
          onVerticalDragEnd: draggable ? (_) => widget.onDragEnd?.call() : null,
          child: header,
        ),
      ),
    );
    return Opacity(
      opacity: widget.dragging ? 0.4 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (widget.open)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontSize: MamType.sm),
                  child: s.body,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A small square icon button (28 px) that fills on hover, as the web's `size-7` buttons.
class _IconBox extends StatefulWidget {
  const _IconBox({required this.icon, required this.onTap, this.tooltip, this.size = 16, this.color});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  final Color? color;

  @override
  State<_IconBox> createState() => _IconBoxState();
}

class _IconBoxState extends State<_IconBox> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    Widget box = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: isDesktopPlatform ? 28 : 36,
          height: isDesktopPlatform ? 28 : 36,
          decoration: BoxDecoration(
            color: _hover ? c.surface3 : null,
            borderRadius: BorderRadius.circular(MamRadius.control),
          ),
          child: Icon(widget.icon, size: widget.size, color: widget.color ?? (_hover ? c.fg : c.fgFaint)),
        ),
      ),
    );
    if (widget.tooltip != null) box = Tooltip(message: widget.tooltip!, child: box);
    return Semantics(button: true, label: widget.tooltip, child: box);
  }
}

/// A small square icon button (the panel's grip, eye and ⋯ buttons).
class FilterIconButton extends StatelessWidget {
  const FilterIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color,
    this.size = 16,
  });
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => _IconBox(icon: icon, onTap: onTap, tooltip: tooltip, color: color, size: size);
}

/// A single choice where picking the chosen one again clears it (radio rows, h-7).
class FilterOptions<T> extends StatelessWidget {
  const FilterOptions({super.key, required this.value, required this.options, required this.onChanged});
  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (v, label) in options)
        _OptionRow(label: label, on: v == value, onTap: () => onChanged(v == value ? null : v)),
    ],
  );
}

class _OptionRow extends StatefulWidget {
  const _OptionRow({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_OptionRow> createState() => _OptionRowState();
}

class _OptionRowState extends State<_OptionRow> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: isDesktopPlatform ? 28 : 40,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: on ? c.surfaceSel : (_hover ? c.surface4 : null),
              borderRadius: BorderRadius.circular(MamRadius.control),
            ),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: on ? c.accent : c.lineStrong),
                  ),
                  child: on
                      ? Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                        )
                      : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, color: on || _hover ? c.fg : c.fgMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A single choice as capsules (h-7); the chosen one is filled with the accent.
class FilterChoices extends StatelessWidget {
  const FilterChoices({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.mono = false,
    this.hints = const {},
  });
  final String? value;
  final List<(String, String)> options;
  final ValueChanged<String?> onChanged;

  /// Timecode-style figures (frame rates, ratios).
  final bool mono;

  /// A tooltip per option.
  final Map<String, String> hints;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (final (v, label) in options)
        _Capsule(
          label: label,
          on: v == value,
          mono: mono,
          hint: hints[v],
          onTap: () => onChanged(v == value ? null : v),
        ),
    ],
  );
}

class _Capsule extends StatefulWidget {
  const _Capsule({required this.label, required this.on, required this.mono, required this.onTap, this.hint});
  final String label;
  final bool on;
  final bool mono;
  final String? hint;
  final VoidCallback onTap;

  @override
  State<_Capsule> createState() => _CapsuleState();
}

class _CapsuleState extends State<_Capsule> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    final fg = on ? Colors.white : (_hover ? c.fg : c.fgMuted);
    Widget chip = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: isDesktopPlatform ? 28 : 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on ? c.accent : c.fg.withValues(alpha: _hover ? 0.12 : 0.07),
            borderRadius: BorderRadius.circular(MamRadius.capsule),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              widget.label,
              style: widget.mono
                  ? MamType.mono(size: MamType.sm, color: fg)
                  : TextStyle(fontSize: MamType.sm, color: fg),
            ),
          ),
        ),
      ),
    );
    if (widget.hint != null) chip = Tooltip(message: widget.hint!, child: chip);
    return Semantics(inMutuallyExclusiveGroup: true, checked: on, button: true, child: chip);
  }
}

/// Any / Yes / No for one property of the media.
class FilterTriState extends StatelessWidget {
  const FilterTriState({super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: context.mam.fgMuted, fontSize: MamType.sm),
          ),
        ),
        const SizedBox(width: 8),
        _TriSegments(
          labels: [l10n.filterAny, l10n.filterYes, l10n.filterNo],
          selected: switch (value) {
            null => 0,
            true => 1,
            false => 2,
          },
          label: label,
          onChanged: (i) => onChanged(switch (i) {
            1 => true,
            2 => false,
            _ => null,
          }),
        ),
      ],
    );
  }
}

/// The Apple segmented control at the web's small size (h-22 segments, text-xs).
class _TriSegments extends StatelessWidget {
  const _TriSegments({required this.labels, required this.selected, required this.onChanged, required this.label});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final desktop = isDesktopPlatform;
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: c.seg, borderRadius: BorderRadius.circular(MamRadius.segment)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, text) in labels.indexed) ...[
              if (i > 0) const SizedBox(width: 2),
              Semantics(
                inMutuallyExclusiveGroup: true,
                checked: i == selected,
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Container(
                    height: desktop ? 22 : 28,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected ? c.segOn : null,
                      borderRadius: BorderRadius.circular(MamRadius.segmentInner),
                      boxShadow: i == selected
                          ? const [
                              BoxShadow(color: Color(0x14000000), spreadRadius: 0.5),
                              BoxShadow(color: Color(0x2E000000), offset: Offset(0, 1), blurRadius: 2.5),
                            ]
                          : null,
                    ),
                    child: Text(
                      text,
                      style: TextStyle(fontSize: MamType.xs, color: i == selected ? c.fg : c.fgFaint),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The look of the web's text controls (`data-slot="control"`): h-7, surface-3, a strong
/// line that turns accent while focused.
class FilterControl extends StatelessWidget {
  const FilterControl({super.key, required this.child, this.focused = false, this.padding});
  final Widget child;
  final bool focused;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: isDesktopPlatform ? 28 : 38,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: c.surface3,
        borderRadius: BorderRadius.circular(MamRadius.control),
        border: Border.all(color: focused ? c.accent : c.lineStrong),
        boxShadow: focused ? [BoxShadow(color: c.accent.withValues(alpha: 0.38), spreadRadius: 3.5)] : null,
      ),
      child: child,
    );
  }
}

/// A one-line text box in the web's control style.
class FilterInput extends StatefulWidget {
  const FilterInput({
    super.key,
    required this.controller,
    this.placeholder,
    this.onSubmitted,
    this.onBlur,
    this.semanticLabel,
    this.mono = false,
    this.textAlign = TextAlign.start,
    this.inputFormatters,
    this.keyboardType,
    this.suffix,
    this.focusNode,
  });
  final TextEditingController controller;
  final String? placeholder;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onBlur;
  final String? semanticLabel;
  final bool mono;
  final TextAlign textAlign;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputType? keyboardType;
  final Widget? suffix;
  final FocusNode? focusNode;

  @override
  State<FilterInput> createState() => _FilterInputState();
}

class _FilterInputState extends State<FilterInput> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  void _changed() {
    if (!_focus.hasFocus) widget.onBlur?.call();
    setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final style = widget.mono
        ? MamType.mono(size: MamType.sm, color: c.fg)
        : TextStyle(fontSize: isDesktopPlatform ? MamType.sm : 16, color: c.fg);
    return FilterControl(
      focused: _focus.hasFocus,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              textField: true,
              label: widget.semanticLabel,
              child: CupertinoTextField.borderless(
                controller: widget.controller,
                focusNode: _focus,
                padding: EdgeInsets.zero,
                style: style,
                textAlign: widget.textAlign,
                placeholder: widget.placeholder,
                placeholderStyle: style.copyWith(color: c.fgFaint),
                cursorColor: c.accent,
                cursorHeight: 14,
                inputFormatters: widget.inputFormatters,
                keyboardType: widget.keyboardType,
                onSubmitted: widget.onSubmitted,
              ),
            ),
          ),
          ?widget.suffix,
        ],
      ),
    );
  }
}

/// A label (text-xs, faint) over its control, as the web's filter fields.
class FilterLabelled extends StatelessWidget {
  const FilterLabelled({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: TextStyle(fontSize: MamType.xs, color: context.mam.fgFaint),
      ),
      const SizedBox(height: 2),
      child,
    ],
  );
}

/// A word filter: applied on Enter or when the field is left (each change is a new search).
class FilterTextField extends StatefulWidget {
  const FilterTextField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.inlineLabel = false,
  });
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String? placeholder;

  /// The label as the placeholder instead of above the field (phones).
  final bool inlineLabel;

  @override
  State<FilterTextField> createState() => _FilterTextFieldState();
}

class _FilterTextFieldState extends State<FilterTextField> {
  late final _text = TextEditingController(text: widget.value ?? '');

  @override
  void didUpdateWidget(FilterTextField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && (widget.value ?? '') != _text.text) _text.text = widget.value ?? '';
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _commit() {
    final v = _text.text.trim().isEmpty ? null : _text.text.trim();
    if (v != widget.value) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final input = FilterInput(
      controller: _text,
      placeholder: widget.inlineLabel
          ? (widget.placeholder == null ? widget.label : '${widget.label} · ${widget.placeholder}')
          : widget.placeholder,
      semanticLabel: widget.label,
      onSubmitted: (_) => _commit(),
      onBlur: _commit,
    );
    return widget.inlineLabel ? input : FilterLabelled(label: widget.label, child: input);
  }
}

/// A choice from a list in the web's select control (a menu of the options).
class FilterSelect extends StatelessWidget {
  const FilterSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
    this.width,
  });

  /// The chosen value ('' for the first option, "Any").
  final String value;
  final List<({String value, String label, String? hint})> options;
  final ValueChanged<String> onChanged;
  final String? label;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final chosen = options.where((o) => o.value == value).firstOrNull ?? options.first;
    return Builder(
      builder: (anchor) => Semantics(
        button: true,
        label: label,
        value: chosen.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final pick = await NativeMenu.showAt<String>(
              anchor,
              title: label,
              entries: [
                for (final o in options)
                  NativeMenuItem(
                    value: o.value,
                    checked: o.value == chosen.value,
                    label: o.hint == null ? o.label : null,
                    child: o.hint == null
                        ? null
                        : Row(
                            children: [
                              Expanded(child: Text(o.label, overflow: TextOverflow.ellipsis)),
                              const SizedBox(width: 12),
                              Opacity(
                                opacity: 0.6,
                                child: Text(o.hint!, style: TextStyle(fontSize: MamType.xs)),
                              ),
                            ],
                          ),
                  ),
              ],
            );
            if (pick != null) onChanged(pick);
          },
          child: SizedBox(
            width: width,
            child: FilterControl(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      chosen.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, color: c.fg),
                    ),
                  ),
                  Icon(LucideIcons.chevronDown, size: 12, color: c.fgFaint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A calendar day in the control style; empty shows the format, a tap opens the calendar.
class FilterDateField extends StatelessWidget {
  const FilterDateField({super.key, required this.value, required this.onChanged, this.first, this.last, this.label});

  /// YYYY-MM-DD or empty.
  final String value;
  final ValueChanged<String> onChanged;
  final String? first;
  final String? last;
  final String? label;

  static String _day(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final lo = DateTime.tryParse(first ?? '') ?? DateTime(1990);
    final hi = DateTime.tryParse(last ?? '') ?? DateTime(now.year + 5);
    var initial = DateTime.tryParse(value) ?? now;
    if (initial.isBefore(lo)) initial = lo;
    if (initial.isAfter(hi)) initial = hi;
    if (!isDesktopPlatform) {
      var picked = initial;
      final ok = await showCupertinoModalPopup<bool>(
        context: context,
        builder: (sheet) => Container(
          height: 300,
          color: CupertinoColors.systemBackground.resolveFrom(sheet),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: CupertinoButton(
                    onPressed: () => Navigator.pop(sheet, true),
                    child: Text(MaterialLocalizations.of(sheet).okButtonLabel),
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.date,
                    initialDateTime: initial,
                    minimumDate: lo,
                    maximumDate: hi,
                    onDateTimeChanged: (d) => picked = d,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (ok ?? false) onChanged(_day(picked));
      return;
    }
    final picked = await showDatePicker(context: context, initialDate: initial, firstDate: lo, lastDate: hi);
    if (picked != null) onChanged(_day(picked));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      label: label,
      value: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(_pick(context)),
        child: FilterControl(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value.isEmpty ? 'yyyy-mm-dd' : value,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(fontSize: MamType.sm, color: value.isEmpty ? c.fgFaint : c.fg),
                ),
              ),
              if (value.isNotEmpty)
                GestureDetector(
                  onTap: () => onChanged(''),
                  child: Icon(LucideIcons.x, size: 12, color: c.fgFaint),
                )
              else
                Icon(LucideIcons.calendar, size: 12, color: c.fgFaint),
            ],
          ),
        ),
      ),
    );
  }
}

/// Seconds → "1 h 2 min 5 s" (the summary line).
String spokenDuration(BuildContext context, double sec) {
  final l = context.l10n;
  final h = sec ~/ 3600;
  final m = (sec % 3600) ~/ 60;
  final s = (sec % 60).round();
  return [
    if (h > 0) l.searchHours('$h'),
    if (m > 0) l.searchMinutes('$m'),
    if (s > 0 || (h == 0 && m == 0)) l.searchSeconds('$s'),
  ].join(' ');
}

/// A custom length range: hours, minutes and seconds in their own labelled boxes, a summary
/// in words, applied on Enter or Apply (not while typing).
class FilterDurationRange extends StatefulWidget {
  const FilterDurationRange({super.key, required this.min, required this.max, required this.onChanged});

  /// The current custom range in seconds (null: none).
  final double? min;
  final double? max;
  final void Function(double? min, double? max) onChanged;

  @override
  State<FilterDurationRange> createState() => _FilterDurationRangeState();
}

typedef _Hms = ({TextEditingController h, TextEditingController m, TextEditingController s});

class _FilterDurationRangeState extends State<FilterDurationRange> {
  late final _Hms _min = _split(widget.min);
  late final _Hms _max = _split(widget.max);

  static _Hms _split(double? sec) => (
    h: TextEditingController(text: sec == null || sec < 3600 ? '' : '${sec ~/ 3600}'),
    m: TextEditingController(text: sec == null || sec < 60 ? '' : '${(sec % 3600) ~/ 60}'),
    s: TextEditingController(text: sec == null ? '' : '${(sec % 60).round()}'),
  );

  @override
  void initState() {
    super.initState();
    for (final c in [_min.h, _min.m, _min.s, _max.h, _max.m, _max.s]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_min.h, _min.m, _min.s, _max.h, _max.m, _max.s]) {
      c.dispose();
    }
    super.dispose();
  }

  static double? _total(_Hms v) {
    if (v.h.text.trim().isEmpty && v.m.text.trim().isEmpty && v.s.text.trim().isEmpty) return null;
    int n(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;
    return (n(v.h) * 3600 + n(v.m) * 60 + n(v.s)).toDouble();
  }

  void _apply() {
    final a = _total(_min), b = _total(_max);
    if (a != null && b != null && b < a) return;
    widget.onChanged(a, b);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final a = _total(_min), b = _total(_max);
    final invalid = a != null && b != null && b < a;
    final summary = invalid
        ? l10n.searchDurMaxBeforeMin
        : a != null && b != null
        ? l10n.searchDurBetween(spokenDuration(context, a), spokenDuration(context, b))
        : a != null
        ? l10n.searchDurAtLeast(spokenDuration(context, a))
        : b != null
        ? l10n.searchDurAtMost(spokenDuration(context, b))
        : l10n.searchDurOwnRange;
    return Semantics(
      label: l10n.searchCustomDuration,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HmsRow(label: l10n.searchMin, value: _min, onSubmit: _apply),
            const SizedBox(height: 6),
            _HmsRow(label: l10n.searchMax, value: _max, onSubmit: _apply),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    summary,
                    style: TextStyle(fontSize: MamType.xs, color: invalid ? c.danger : c.fgFaint),
                  ),
                ),
                if (a != null || b != null) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      for (final x in [_min.h, _min.m, _min.s, _max.h, _max.m, _max.s]) {
                        x.clear();
                      }
                      widget.onChanged(null, null);
                    },
                    child: Text(
                      l10n.clear,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                MamButton(label: l10n.searchApply, size: MamButtonSize.xs, onPressed: invalid ? null : _apply),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HmsRow extends StatelessWidget {
  const _HmsRow({required this.label, required this.value, required this.onSubmit});
  final String label;
  final _Hms value;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    Widget unit(TextEditingController controller, String suffix, String name, int? max) => Expanded(
      child: FilterInput(
        controller: controller,
        placeholder: '0',
        mono: true,
        textAlign: TextAlign.end,
        semanticLabel: '$label $name',
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
          if (max != null)
            TextInputFormatter.withFunction(
              (old, next) => (int.tryParse(next.text) ?? 0) > max
                  ? TextEditingValue(text: '$max', selection: const TextSelection.collapsed(offset: 2))
                  : next,
            ),
        ],
        onSubmitted: (_) => onSubmit(),
        suffix: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            suffix,
            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
          ),
        ),
      ),
    );
    return Row(
      children: [
        SizedBox(
          width: 32,
          child: Text(
            label,
            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
          ),
        ),
        const SizedBox(width: 6),
        unit(value.h, l10n.searchUnitH, l10n.searchUnitHours, null),
        const SizedBox(width: 6),
        unit(value.m, l10n.searchUnitMin, l10n.searchUnitMinutes, 59),
        const SizedBox(width: 6),
        unit(value.s, l10n.searchUnitS, l10n.searchUnitSeconds, 59),
      ],
    );
  }
}
