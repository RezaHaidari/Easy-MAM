import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/metadata_scope.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/results/labels.dart';
import '../../../shared/ui/ui.dart';
import '../../search/widgets/search_filters.dart';
import '../cloud_account.dart';
import '../cloud_search.dart';
import 'chips.dart';
import 'filter_layout.dart';

/// Which built-in filters make sense for each media tab (photos have no duration …).
/// Metadata applies everywhere.
const filterSectionsByTab = <MediaTab, List<String>>{
  MediaTab.all: [
    'faces',
    'rating',
    'label',
    'created',
    'people',
    'updated',
    'duration',
    'size',
    'resolution',
    'tags',
    'state',
    'text',
  ],
  MediaTab.video: [
    'faces',
    'rating',
    'label',
    'created',
    'people',
    'updated',
    'duration',
    'size',
    'resolution',
    'fps',
    'tags',
    'aspect',
    'audio',
    'state',
    'text',
  ],
  MediaTab.image: [
    'faces',
    'rating',
    'label',
    'created',
    'people',
    'updated',
    'size',
    'resolution',
    'minw',
    'tags',
    'aspect',
    'state',
    'text',
  ],
  MediaTab.audio: ['rating', 'label', 'created', 'people', 'updated', 'duration', 'size', 'audio', 'tags', 'state', 'text'],
  MediaTab.document: ['rating', 'label', 'created', 'people', 'updated', 'size', 'tags', 'state', 'text'],
  MediaTab.graphics: ['rating', 'label', 'created', 'people', 'updated', 'size', 'resolution', 'tags', 'state', 'text'],
  MediaTab.caption: ['rating', 'label', 'created', 'people', 'updated', 'size', 'tags', 'state', 'text'],
};

typedef SearchChange = void Function(SearchState Function(SearchState s) change);

/// The facet panel (the web's `FilterPanel`): every filter is one click and shows its current
/// value. It can be arranged: sections dragged into any order (or Alt+↑ / ↓), hidden and added
/// back from Add filter; metadata groups of the schema are sections like any other. The API has
/// no facet counts, so none are shown rather than guessed.
class CloudFilterPanel extends ConsumerStatefulWidget {
  const CloudFilterPanel({super.key, required this.search, required this.onChange, this.footer, this.compact = false});
  final SearchState search;
  final SearchChange onChange;

  /// The phone sheet: every section folded with its value in the header, choices as chips,
  /// labels inside the fields, no header of its own (the sheet has the title and Reset).
  final bool compact;

  /// Under the sections (the sheet's "Show results" on phones).
  final Widget? footer;

  @override
  ConsumerState<CloudFilterPanel> createState() => _CloudFilterPanelState();
}

class _Drag {
  _Drag(this.id, this.at);
  final String id;
  Offset at;
  int over = 0;
}

class _CloudFilterPanelState extends ConsumerState<CloudFilterPanel> {
  var _editing = false;
  _Drag? _drag;

  /// Sections opened in the phone sheet (folded when it opens).
  final _phoneOpen = <String, bool>{};

  /// The phone's Duration: "Custom" picked, before a range is applied.
  var _customDur = false;
  final _keys = <String, GlobalKey>{};
  OverlayEntry? _ghost;

  FilterLayoutStore get _layout => ref.read(filterLayoutProvider.notifier);

  @override
  void dispose() {
    _ghost?.remove();
    super.dispose();
  }

  void _set(SearchState Function(SearchState s) change) => widget.onChange(change);

  // ---- reordering ---------------------------------------------------------------------------

  void _moveBy(List<String> list, String id, int delta) {
    final i = list.indexOf(id);
    final j = (i + delta).clamp(0, list.length - 1);
    if (i == j) return;
    _layout.move(id, delta < 0 ? list[j] : (j + 1 < list.length ? list[j + 1] : null));
  }

  /// The gap nearest [y]: before the first row whose middle is below it.
  int _overAt(List<String> list, double y) {
    for (final (i, id) in list.indexed) {
      final box = _keys[id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (y < top + box.size.height / 2) return i;
    }
    return list.length;
  }

  void _startDrag(List<String> list, String id, String title, Offset at) {
    final drag = _Drag(id, at)..over = _overAt(list, at.dy);
    setState(() => _drag = drag);
    _ghost?.remove();
    _ghost = OverlayEntry(
      builder: (context) {
        final c = context.mam;
        final d = _drag;
        if (d == null) return const SizedBox.shrink();
        return Positioned(
          left: d.at.dx + 12,
          top: d.at.dy - 16,
          child: IgnorePointer(
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(MamRadius.control),
                  border: Border.all(color: c.accent),
                  boxShadow: c.shadowPop,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.gripVertical, size: 14, color: c.fgFaint),
                    const SizedBox(width: 6),
                    Text(
                      title,
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    Overlay.of(context).insert(_ghost!);
  }

  void _updateDrag(List<String> list, Offset at) {
    final d = _drag;
    if (d == null) return;
    setState(() {
      d
        ..at = at
        ..over = _overAt(list, at.dy);
    });
    _ghost?.markNeedsBuild();
  }

  void _endDrag(List<String> list) {
    final d = _drag;
    _ghost?.remove();
    _ghost = null;
    setState(() => _drag = null);
    if (d == null) return;
    final target = d.over < list.length ? list[d.over] : null;
    if (target != d.id && (d.over == 0 || list[d.over - 1] != d.id)) _layout.move(d.id, target);
  }

  // ---- menus --------------------------------------------------------------------------------

  List<PopupMenuEntry<VoidCallback>> _menu(List<String> list, String id) {
    final l10n = context.l10n;
    final i = list.indexOf(id);
    return [
      NativeMenuItem(
        value: () => _layout.move(id, list.first),
        enabled: i > 0,
        icon: LucideIcons.arrowUpToLine,
        label: l10n.searchMoveToTop,
      ),
      NativeMenuItem(
        value: () => _moveBy(list, id, -1),
        enabled: i > 0,
        icon: LucideIcons.arrowUp,
        label: l10n.searchMoveUp,
        shortcut: '⌥↑',
      ),
      NativeMenuItem(
        value: () => _moveBy(list, id, 1),
        enabled: i < list.length - 1,
        icon: LucideIcons.arrowDown,
        label: l10n.searchMoveDown,
        shortcut: '⌥↓',
      ),
      NativeMenu.divider,
      NativeMenuItem(value: () => _layout.setHidden(id, true), icon: LucideIcons.eyeOff, label: l10n.searchHideFilter),
      NativeMenuItem(
        value: () => setState(() => _editing = true),
        icon: LucideIcons.slidersHorizontal,
        label: l10n.searchCustomizeFilters,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final layout = ref.watch(filterLayoutProvider);
    final defs = _sections(context);
    final byId = {for (final d in defs) d.id: d};
    final ids = arrangeSections([
      ...filterSectionsByTab[widget.search.type]!,
      for (final d in defs)
        if (d.id.startsWith('meta')) d.id,
    ], layout.order).where(byId.containsKey).toList();
    // An active filter is never hidden from view, even if its section is.
    final shown = ids.where((id) => !layout.hidden.contains(id) || byId[id]!.active).toList();
    final hiddenIds = ids.where((id) => !shown.contains(id)).toList();
    final list = _editing ? ids : shown;
    final drag = _drag;
    final compact = widget.compact;
    final summaries = compact ? _summaries(context, defs) : const <String, String>{};
    Widget line() => Container(height: 2, color: c.accent);

    final rows = <Widget>[
      for (final (i, id) in list.indexed)
        KeyedSubtree(
          key: _keys.putIfAbsent(id, GlobalKey.new),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (_editing)
                _EditRow(
                  title: byId[id]!.title,
                  hidden: layout.hidden.contains(id),
                  dragging: drag?.id == id,
                  onToggle: () => _layout.setHidden(id, !layout.hidden.contains(id)),
                  onMove: (delta) => _moveBy(list, id, delta),
                  onDragStart: (at) => _startDrag(list, id, byId[id]!.title, at),
                  onDragUpdate: (at) => _updateDrag(list, at),
                  onDragEnd: () => _endDrag(list),
                )
              else
                FilterSectionView(
                  section: byId[id]!,
                  open: compact
                      ? _phoneOpen[id] ?? false
                      : byId[id]!.active || (layout.open[id] ?? !byId[id]!.collapsed),
                  onToggle: (open) => compact ? setState(() => _phoneOpen[id] = open) : _layout.setOpen(id, open),
                  menu: () => _menu(list, id),
                  summary: summaries[id],
                  menuButton: !compact,
                  dragging: drag?.id == id,
                  // A touch on a header scrolls the sheet; Customize filters reorders.
                  onDragStart: compact ? null : (at) => _startDrag(list, id, byId[id]!.title, at),
                  onDragUpdate: compact ? null : (at) => _updateDrag(list, at),
                  onDragEnd: compact ? null : () => _endDrag(list),
                ),
              if (drag != null && drag.over == i) Positioned(left: 0, right: 0, top: -1, child: line()),
            ],
          ),
        ),
      if (drag != null && drag.over == list.length) line(),
      if (!_editing && hiddenIds.isNotEmpty)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Builder(
            builder: (anchor) => _AddFilterButton(
              hidden: hiddenIds.length,
              onTap: () async {
                final pick = await NativeMenu.showAt<String>(
                  anchor,
                  title: l10n.searchHiddenFilters,
                  entries: [
                    PopupMenuItem<String>(
                      enabled: false,
                      height: 24,
                      child: Text(l10n.searchHiddenFilters, style: MamType.label(context)),
                    ),
                    for (final id in hiddenIds)
                      NativeMenuItem(value: id, icon: LucideIcons.eye, label: byId[id]!.title),
                  ],
                );
                if (pick != null) _layout.setHidden(pick, false);
              },
            ),
          ),
        ),
    ];

    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: MamType.sm, color: c.fg),
      child: Column(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact || _editing)
            FilterPanelHeader(
              title: _editing ? l10n.searchCustomizeFilters : l10n.searchFilters,
              children: _editing
                  ? [
                      MamButton(
                        label: l10n.searchResetLayout,
                        variant: MamButtonVariant.ghost,
                        size: MamButtonSize.sm,
                        onPressed: _layout.reset,
                      ),
                      MamButton.primary(
                        label: l10n.done,
                        size: MamButtonSize.sm,
                        onPressed: () => setState(() => _editing = false),
                      ),
                    ]
                  : [
                      MamButton.icon(
                        icon: LucideIcons.slidersHorizontal,
                        tooltip: l10n.searchReorderFiltersTip,
                        variant: MamButtonVariant.ghost,
                        onPressed: () => setState(() => _editing = true),
                      ),
                      MamButton(
                        icon: LucideIcons.rotateCcw,
                        label: l10n.searchFiltersReset,
                        variant: MamButtonVariant.ghost,
                        size: MamButtonSize.sm,
                        onPressed: () => _set((s) => s.clearFilters()),
                      ),
                    ],
            ),
          if (_editing)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Text(
                l10n.searchCustomizeHint,
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ),
          Flexible(
            fit: compact ? FlexFit.loose : FlexFit.tight,
            child: Semantics(
              label: l10n.searchFilters,
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
              ),
            ),
          ),
          ?widget.footer,
        ],
      ),
    );
  }

  /// What each active section filters by, for its folded header: "2 – 10 min", "HD, mxf".
  Map<String, String> _summaries(BuildContext context, List<FilterSection> defs) {
    final l10n = context.l10n;
    final schema = ref.watch(searchSchemaProvider).value;
    final chips = ref.watchSearchChips(l10n, widget.search);
    String? metaGroup(String field) {
      for (final page in schema?.pages ?? const <MetadataPage>[]) {
        if (page.fields.any((f) => '${f.relationId}' == field)) {
          return 'meta:${page.title.isEmpty ? l10n.searchMetadata : page.title}';
        }
      }
      return null;
    }

    final out = <String, List<String>>{};
    for (final chip in chips) {
      final id = chip.id;
      final section = switch (id) {
        'dur' => 'duration',
        'size' => 'size',
        'res' => 'resolution',
        'minw' => 'minw',
        'fps' => 'fps',
        'aspect' => 'aspect',
        'ach' => 'audio',
        'created' => 'created',
        'updated' => 'updated',
        'by' => 'people',
        'name' || 'desc' || 'format' => 'text',
        'tag' || 'marker' => 'tags',
        'rating' => 'rating',
        'label' => 'label',
        _ when id.startsWith('face:') => 'faces',
        _ when id.startsWith('has:') => 'state',
        _ when id.startsWith('m.') => metaGroup(id.substring(2)),
        _ => null,
      };
      if (section != null) out.putIfAbsent(section, () => []).add(chip.value);
    }
    return {for (final MapEntry(:key, :value) in out.entries) key: value.join(', ')};
  }

  /// Every filter section that can appear, with its current state and controls.
  List<FilterSection> _sections(BuildContext context) {
    final l10n = context.l10n;
    final s = widget.search;
    final labs = ref.watch(searchLabsProvider);
    final schema = ref.watch(searchSchemaProvider);
    final groups = <String, List<MetadataField>>{};
    final ratingField = [
      for (final page in schema.value?.pages ?? const <MetadataPage>[]) ...page.fields,
    ].where((f) => f.name.trim().toLowerCase() == 'rating').firstOrNull;
    // On a media tab, only the groups made for that type (an active filter always shows).
    final tabType = s.type.apiType;
    for (final page in schema.value?.pages ?? const <MetadataPage>[]) {
      for (final f in page.fields) {
        // Static text and components are not values to filter by.
        if (f.type == MetaType.staticText || f.type < 0 || f.type > MetaType.relationalList) continue;
        if (tabType != null && !groupApplies(page.mediaTypes, tabType) && !s.meta.containsKey('${f.relationId}')) {
          continue;
        }
        // The Rating field has its own section with stars.
        if (identical(f, ratingField)) continue;
        groups.putIfAbsent(page.title.isEmpty ? l10n.searchMetadata : page.title, () => []).add(f);
      }
    }
    // Bookmarks are kept on this device here, not by the server: the filter shows only while
    // a search has it.
    const bookmarksOnServer = false;
    // Colour labels: only the ones in use, and nothing at all until an asset has one.
    final labelsUsed = labelsInUse(ref.watch(labelStoreProvider)).split(',');
    final labelIds = [
      for (final l in ColorLabel.values)
        if (labelsUsed.contains(l.name) || l == s.label) l,
    ];
    final compact = widget.compact;
    final bucket = durationBuckets.any((b) => b.id == s.dur);
    final customDur = !bucket && (s.dur != null || _customDur);
    void setMeta(String id, String? value) => _set((x) {
      final meta = {...x.meta}..remove(id);
      if (value != null && value.isNotEmpty) meta[id] = value;
      return x.copyWith(meta: meta);
    });

    return [
      // People: where the server has face recognition (a person search stands on its own).
      if (labs.faces)
        FilterSection(
          'faces',
          l10n.searchPeopleOnScreen,
          s.face != null,
          _PeopleOnScreen(
            value: s.face,
            onChanged: (face) => _set((x) => x.copyWith(face: face)),
          ),
        ),
      if (ratingField != null)
        FilterSection(
          'rating',
          l10n.searchChipRating,
          s.rating != null,
          FilterChoices(
            value: s.rating?.toString(),
            options: [for (final n in const [5, 4, 3, 2, 1]) ('$n', n == 5 ? '★★★★★' : '${'★' * n}+')],
            hints: {for (final n in const [5, 4, 3, 2, 1]) '$n': n == 5 ? l10n.ratingOf5(5) : l10n.searchRatedOrMore(n)},
            onChanged: (v) => _set((x) => x.copyWith(rating: v == null ? null : int.parse(v))),
          ),
        ),
      if (labelIds.isNotEmpty)
        FilterSection(
          'label',
          l10n.searchColourLabel,
          s.label != null,
          _LabelChoices(
            value: s.label,
            options: labelIds,
            onChanged: (v) => _set((x) => x.copyWith(label: v)),
          ),
        ),
      FilterSection(
        'created',
        l10n.filterDateCreated,
        s.created != null,
        _DateFilter(
          value: s.created,
          onChanged: (v) => _set((x) => x.copyWith(created: v)),
        ),
      ),
      FilterSection(
        'people',
        l10n.searchCreatedBy,
        s.by != null,
        _CreatedBy(
          value: s.by,
          onChanged: (v) => _set((x) => x.copyWith(by: v)),
        ),
        collapsed: true,
      ),
      FilterSection(
        'updated',
        l10n.searchLastUpdated,
        s.updated != null,
        _DateFilter(
          value: s.updated,
          onChanged: (v) => _set((x) => x.copyWith(updated: v)),
        ),
        collapsed: true,
      ),
      FilterSection(
        'duration',
        l10n.filterDuration,
        s.dur != null,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact)
              FilterChoices(
                value: customDur ? 'custom' : s.dur,
                options: [for (final b in durationBuckets) (b.id, b.label(l10n)), ('custom', l10n.searchDurCustom)],
                onChanged: (v) {
                  setState(() => _customDur = v == 'custom');
                  if (v == 'custom' ? bucket : v != s.dur) _set((x) => x.copyWith(dur: v == 'custom' ? null : v));
                },
              )
            else
              FilterOptions<String>(
                value: s.dur,
                options: [for (final b in durationBuckets) (b.id, b.label(l10n))],
                onChanged: (v) => _set((x) => x.copyWith(dur: v)),
              ),
            if (!compact || customDur)
              FilterDurationRange(
                key: ValueKey(s.dur ?? ''),
                min: durationBuckets.any((b) => b.id == s.dur) ? null : durationRange(s.dur)?.min,
                max: durationBuckets.any((b) => b.id == s.dur) ? null : durationRange(s.dur)?.max,
                onChanged: (min, max) => _set(
                  (x) => x.copyWith(
                    dur: min == null && max == null
                        ? null
                        : '${min == null ? '' : min.round()}-${max == null ? '' : max.round()}',
                  ),
                ),
              ),
          ],
        ),
      ),
      FilterSection(
        'size',
        l10n.libFileSize,
        s.size != null,
        compact
            ? FilterChoices(
                value: s.size,
                options: [for (final b in sizeBuckets) (b.value, b.label(l10n))],
                onChanged: (v) => _set((x) => x.copyWith(size: v)),
              )
            : FilterOptions<String>(
                value: s.size,
                options: [for (final b in sizeBuckets) (b.value, b.label(l10n))],
                onChanged: (v) => _set((x) => x.copyWith(size: v)),
              ),
        collapsed: true,
      ),
      FilterSection(
        'resolution',
        l10n.filterResolution,
        s.res != null,
        FilterChoices(
          value: s.res,
          options: [for (final r in resolutions) (r.id, r.label)],
          hints: {for (final r in resolutions) r.id: r.hint(l10n)},
          onChanged: (v) => _set((x) => x.copyWith(res: v)),
        ),
      ),
      FilterSection(
        'minw',
        l10n.searchMinimumWidth,
        s.minw != null,
        FilterChoices(
          value: s.minw?.toString(),
          options: [for (final w in minWidths) ('$w', '${w}px')],
          onChanged: (v) => _set((x) => x.copyWith(minw: v == null ? null : int.parse(v))),
        ),
      ),
      FilterSection(
        'fps',
        l10n.searchFrameRate,
        s.fps != null,
        FilterChoices(
          value: s.fps,
          mono: true,
          options: [for (final f in frameRates) (f, f)],
          onChanged: (v) => _set((x) => x.copyWith(fps: v)),
        ),
      ),
      FilterSection(
        'tags',
        l10n.searchTagsAndMarkers,
        s.tag != null || s.marker != null,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilterTextField(
              inlineLabel: compact,
              label: l10n.filterTag,
              value: s.tag,
              onChanged: (v) => _set((x) => x.copyWith(tag: v)),
            ),
            const SizedBox(height: 8),
            FilterTextField(
              inlineLabel: compact,
              label: l10n.searchMarkerOrTrimName,
              value: s.marker,
              onChanged: (v) => _set((x) => x.copyWith(marker: v)),
            ),
          ],
        ),
      ),
      FilterSection(
        'aspect',
        l10n.searchAspectRatio,
        s.aspect != null,
        FilterChoices(
          value: s.aspect,
          mono: true,
          options: [for (final a in aspects) (a, a)],
          onChanged: (v) => _set((x) => x.copyWith(aspect: v)),
        ),
        collapsed: true,
      ),
      FilterSection(
        'audio',
        l10n.searchAudioChannels,
        s.ach != null,
        FilterChoices(
          value: s.ach?.toString(),
          mono: true,
          options: [for (final ch in audioChannels) ('$ch', '≥ $ch')],
          onChanged: (v) => _set((x) => x.copyWith(ach: v == null ? null : int.parse(v))),
        ),
        collapsed: true,
      ),
      FilterSection(
        'state',
        l10n.filterMediaState,
        s.has.isNotEmpty,
        Column(
          children: [
            for (final (i, flag) in hasFlags
                .where((f) => f != 'bookmarked' || bookmarksOnServer || s.has.any((h) => h.endsWith('bookmarked')))
                .indexed) ...[
              if (i > 0) const SizedBox(height: 4),
              FilterTriState(
                label: hasFlagLabel(l10n, flag),
                value: s.has.contains(flag)
                    ? true
                    : s.has.contains('no-$flag')
                    ? false
                    : null,
                onChanged: (v) => _set((x) {
                  final rest = x.has.where((h) => h != flag && h != 'no-$flag').toList();
                  return x.copyWith(has: [...rest, if (v == true) flag, if (v == false) 'no-$flag']);
                }),
              ),
            ],
          ],
        ),
      ),
      FilterSection(
        'text',
        l10n.searchNameDescriptionFormat,
        s.desc != null || s.name != null || s.format != null,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilterTextField(
              inlineLabel: compact,
              label: l10n.searchAssetName,
              value: s.name,
              onChanged: (v) => _set((x) => x.copyWith(name: v)),
            ),
            const SizedBox(height: 8),
            FilterTextField(
              inlineLabel: compact,
              label: l10n.filterDescription,
              value: s.desc,
              onChanged: (v) => _set((x) => x.copyWith(desc: v)),
            ),
            const SizedBox(height: 8),
            FilterTextField(
              inlineLabel: compact,
              label: l10n.searchFileFormat,
              value: s.format,
              placeholder: 'mxf, mov, jpg',
              onChanged: (v) => _set((x) => x.copyWith(format: v)),
            ),
          ],
        ),
      ),
      if (groups.isNotEmpty)
        for (final MapEntry(key: group, value: fields) in groups.entries)
          FilterSection(
            'meta:$group',
            group,
            fields.any((f) => s.meta.containsKey('${f.relationId}')),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, f) in fields.indexed) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _MetadataFilter(
                    field: f,
                    value: s.meta['${f.relationId}'],
                    onChanged: (v) => setMeta('${f.relationId}', v),
                  ),
                ],
              ],
            ),
            collapsed: true,
          )
      else
        // Without any metadata group the slot says why, instead of silently showing nothing.
        FilterSection('metadata', l10n.searchMetadata, false, _MetadataSlot(schema: schema), collapsed: true),
    ];
  }
}

/// A row of the customise mode: the grip (drag, or Alt+↑ / ↓), the name, the eye.
class _EditRow extends StatelessWidget {
  const _EditRow({
    required this.title,
    required this.hidden,
    required this.dragging,
    required this.onToggle,
    required this.onMove,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });
  final String title;
  final bool hidden;
  final bool dragging;
  final VoidCallback onToggle;
  final ValueChanged<int> onMove;
  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return Opacity(
      opacity: dragging ? 0.6 : 1,
      child: Container(
        height: isDesktopPlatform ? 36 : 44,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: dragging ? c.surfaceSel : null,
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            Focus(
              onKeyEvent: (node, e) {
                if (e is! KeyDownEvent || !HardwareKeyboard.instance.isAltPressed) return KeyEventResult.ignored;
                if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
                  onMove(-1);
                  return KeyEventResult.handled;
                }
                if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
                  onMove(1);
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: Builder(
                builder: (context) => MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: GestureDetector(
                    onPanStart: (d) {
                      Focus.of(context).requestFocus();
                      onDragStart(d.globalPosition);
                    },
                    onPanUpdate: (d) => onDragUpdate(d.globalPosition),
                    onPanEnd: (_) => onDragEnd(),
                    onPanCancel: onDragEnd,
                    child: FilterIconButton(
                      icon: LucideIcons.gripVertical,
                      tooltip: l10n.searchDragOrAltArrows,
                      onTap: () => Focus.of(context).requestFocus(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: hidden
                    ? TextStyle(
                        fontSize: MamType.sm,
                        color: c.fgFaint,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: c.fgFaint.withValues(alpha: 0.6),
                      )
                    : TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
              ),
            ),
            const SizedBox(width: 6),
            FilterIconButton(
              icon: hidden ? LucideIcons.eyeOff : LucideIcons.eye,
              color: hidden ? c.fgFaint : c.accent,
              tooltip: hidden ? l10n.searchShowFilter(title) : l10n.searchHideFilterNamed(title),
              onTap: onToggle,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddFilterButton extends StatefulWidget {
  const _AddFilterButton({required this.hidden, required this.onTap});
  final int hidden;
  final VoidCallback onTap;

  @override
  State<_AddFilterButton> createState() => _AddFilterButtonState();
}

class _AddFilterButtonState extends State<_AddFilterButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return Semantics(
      button: true,
      label: l10n.searchAddFilter,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: MamSize.buttonSm,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _hover ? c.surface4 : null,
              borderRadius: BorderRadius.circular(MamRadius.button),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.plus, size: 14, color: _hover ? c.fg : c.fgMuted),
                const SizedBox(width: 6),
                Text(
                  l10n.searchAddFilter,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _hover ? c.fg : c.fgMuted),
                ),
                const Spacer(),
                Text(l10n.searchHiddenCount(widget.hidden), style: TextStyle(fontSize: 12, color: c.fgFaint)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Date presets, then a From / To pair of days.
class _DateFilter extends StatelessWidget {
  const _DateFilter({required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final preset = datePresets.any((p) => p.id == value);
    final parts = value == null || preset ? const ['', ''] : value!.split('..');
    final from = parts.first;
    final to = parts.length > 1 ? parts[1] : '';
    void range(String f, String t) => onChanged(f.isNotEmpty || t.isNotEmpty ? '$f..$t' : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterOptions<String>(
          value: preset ? value : null,
          options: [for (final p in datePresets) (p.id, p.label(l10n))],
          onChanged: onChanged,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilterLabelled(
                label: l10n.filterFrom,
                child: FilterDateField(value: from, last: to, label: l10n.filterFrom, onChanged: (d) => range(d, to)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FilterLabelled(
                label: l10n.filterTo,
                child: FilterDateField(value: to, first: from, label: l10n.filterTo, onChanged: (d) => range(from, d)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The project's users to pick from; a typed user name where listing them is not allowed.
class _CreatedBy extends ConsumerWidget {
  const _CreatedBy({required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final users = ref.watch(searchUsersProvider).value ?? const [];
    if (users.isEmpty) return FilterTextField(label: l10n.searchUserName, value: value, onChanged: onChanged);
    return FilterSelect(
      label: l10n.searchCreatedBy,
      value: value ?? '',
      options: [
        (value: '', label: l10n.searchAnyone, hint: null),
        for (final u in users)
          (
            value: u.username,
            label: [u.name, u.lastName].where((x) => x.trim().isNotEmpty).join(' ').trim().isEmpty
                ? u.username
                : [u.name, u.lastName].where((x) => x.trim().isNotEmpty).join(' '),
            hint: u.username,
          ),
      ],
      onChanged: (v) => onChanged(v.isEmpty ? null : v),
    );
  }
}

/// One metadata field as a filter: yes/no, a list's choices, or words.
class _MetadataFilter extends ConsumerStatefulWidget {
  const _MetadataFilter({required this.field, required this.value, required this.onChanged});
  final MetadataField field;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  ConsumerState<_MetadataFilter> createState() => _MetadataFilterState();
}

class _MetadataFilterState extends ConsumerState<_MetadataFilter> {
  late List<String> _options = widget.field.options;

  @override
  void initState() {
    super.initState();
    // A list's choices: from the schema, or loaded when it has none.
    if (widget.field.isList && _options.isEmpty) {
      unawaited(
        ref
            .read(cloudApiProvider)
            .metadataOptions(widget.field.metadataId)
            .then((o) {
              if (mounted) setState(() => _options = o);
            })
            .catchError((Object _) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final f = widget.field;
    if (f.type == MetaType.check) {
      return Row(
        children: [
          Expanded(
            child: Text(
              f.name,
              style: TextStyle(fontSize: MamType.xs, color: context.mam.fgFaint),
            ),
          ),
          FilterSelect(
            label: f.name,
            width: 96,
            value: widget.value ?? '',
            options: [
              (value: '', label: l10n.filterAny, hint: null),
              (value: 'true', label: l10n.filterYes, hint: null),
              (value: 'false', label: l10n.filterNo, hint: null),
            ],
            onChanged: (v) => widget.onChanged(v.isEmpty ? null : v),
          ),
        ],
      );
    }
    if (f.isList && _options.isNotEmpty) {
      return FilterLabelled(
        label: f.name,
        child: FilterSelect(
          label: f.name,
          value: widget.value ?? '',
          options: [
            (value: '', label: l10n.filterAny, hint: null),
            for (final o in _options) (value: o, label: o, hint: null),
          ],
          onChanged: (v) => widget.onChanged(v.isEmpty ? null : v),
        ),
      );
    }
    return FilterTextField(label: f.name, value: widget.value, onChanged: widget.onChanged);
  }
}

class _MetadataSlot extends ConsumerWidget {
  const _MetadataSlot({required this.schema});
  final AsyncValue<SearchSchema> schema;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final style = TextStyle(fontSize: MamType.xs, color: c.fgFaint);
    if (schema.isLoading) {
      return Row(
        children: [
          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
          const SizedBox(width: 8),
          Text(l10n.searchLoadingMetadata, style: style),
        ],
      );
    }
    if (schema.hasError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.searchMetadataFailed('${schema.error}'), style: style),
          const SizedBox(height: 6),
          MamButton(label: l10n.retry, size: MamButtonSize.xs, onPressed: () => ref.invalidate(searchSchemaProvider)),
        ],
      );
    }
    return Text(l10n.searchNoMetadataYet, style: style);
  }
}

/// People recognised on screen: one person at a time; a person search shows every clip they
/// appear in, on its own.
class _PeopleOnScreen extends ConsumerStatefulWidget {
  const _PeopleOnScreen({required this.value, required this.onChanged});
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  ConsumerState<_PeopleOnScreen> createState() => _PeopleOnScreenState();
}

class _PeopleOnScreenState extends ConsumerState<_PeopleOnScreen> {
  final _find = TextEditingController();

  @override
  void initState() {
    super.initState();
    _find.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final people = ref.watch(searchPeopleProvider);
    final style = TextStyle(fontSize: MamType.xs, color: c.fgFaint);
    final typed = _find.text.trim();
    if (people.isLoading && typed.isEmpty) {
      return Row(
        children: [
          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
          const SizedBox(width: 8),
          Text(l10n.searchLoadingPeople, style: style),
        ],
      );
    }
    final everyone = people.value ?? const [];
    if (everyone.isEmpty && typed.isEmpty) return Text(l10n.searchNobodyFoundYet, style: style);
    final q = typed.toLowerCase();
    // Named people first (the server's order); one person at a time.
    final list = [
      for (final p in everyone)
        if (q.isEmpty || (p.name ?? l10n.searchUnknownPerson).toLowerCase().contains(q)) p,
    ].take(q.isEmpty ? 8 : 20).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterInput(controller: _find, placeholder: l10n.searchFindPerson, semanticLabel: l10n.searchFindPerson),
        const SizedBox(height: 6),
        Semantics(
          label: l10n.searchPeopleOnScreen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final p in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: widget.value == p.id,
                    button: true,
                    child: Material(
                      color: widget.value == p.id ? c.accent.withValues(alpha: 0.15) : Colors.transparent,
                      borderRadius: BorderRadius.circular(MamRadius.control),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(MamRadius.control),
                        hoverColor: c.surface3,
                        onTap: () => widget.onChanged(widget.value == p.id ? null : p.id),
                        child: SizedBox(
                          height: 32,
                          child: Row(
                            children: [
                              const SizedBox(width: 6),
                              CircleAvatar(
                                radius: 11,
                                backgroundColor: c.surface4,
                                backgroundImage: p.avatarUrl == null
                                    ? null
                                    : NetworkImage(ref.read(cloudClientProvider).absolute(p.avatarUrl!)),
                                child: p.avatarUrl == null
                                    ? Text(
                                        (p.name ?? '?').characters.first.toUpperCase(),
                                        style: TextStyle(fontSize: 10, color: c.fgMuted),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  p.name ?? l10n.searchUnknownPerson,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: MamType.sm,
                                    fontStyle: p.name == null ? FontStyle.italic : null,
                                    color: widget.value == p.id ? c.fg : c.fgMuted,
                                  ),
                                ),
                              ),
                              Text('${p.assets}', style: style),
                              const SizedBox(width: 6),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (q.isNotEmpty && list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(people.isLoading ? l10n.libLoading : l10n.searchNobodyMatches(typed), style: style),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(l10n.searchPersonOnItsOwn, style: style),
      ],
    );
  }
}

/// The colour labels in use, as capsules with their colour; the chosen one again clears it.
class _LabelChoices extends StatelessWidget {
  const _LabelChoices({required this.value, required this.options, required this.onChanged});
  final ColorLabel? value;
  final List<ColorLabel> options;
  final ValueChanged<ColorLabel?> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (final l in options)
        _LabelCapsule(label: l, on: l == value, onTap: () => onChanged(l == value ? null : l)),
    ],
  );
}

class _LabelCapsule extends StatefulWidget {
  const _LabelCapsule({required this.label, required this.on, required this.onTap});
  final ColorLabel label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_LabelCapsule> createState() => _LabelCapsuleState();
}

class _LabelCapsuleState extends State<_LabelCapsule> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    final fg = on ? Colors.white : (_hover ? c.fg : c.fgMuted);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      button: true,
      child: MouseRegion(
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: widget.label.of(context),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                  ),
                ),
                const SizedBox(width: 6),
                Text(widget.label.label(context), style: TextStyle(fontSize: MamType.sm, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
