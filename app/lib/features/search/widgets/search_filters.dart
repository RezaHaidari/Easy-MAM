import 'package:flutter/material.dart';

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
              const SizedBox(height: Gap.sm),
              FilterDurationRange(
                key: ValueKey(dur),
                value: dur,
                onChanged: (v) => _set(const {'dur', 'duration', 'length'}, 'dur', v),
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
            for (final (flag, label) in flags)
              FilterTriState(
                label: label,
                value: hasFlag(q, flag),
                onChanged: (v) => widget.onQuery(withHasFlag(q, flag, v)),
              ),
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

/// A filter panel: its heading with Reset (while something filters), then its sections.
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
    final c = context.mam;
    final sections = widget.sections;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 36,
          padding: const EdgeInsets.only(left: Gap.md, right: Gap.xs),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Expanded(child: Text(l10n.searchFilters, style: MamType.label(context))),
              MamButton(
                icon: LucideIcons.rotateCcw,
                label: l10n.searchFiltersReset,
                variant: MamButtonVariant.ghost,
                size: MamButtonSize.sm,
                onPressed: sections.any((s) => s.active) ? widget.onReset : null,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [for (final s in sections) FilterSectionView(section: s, onToggle: () => setState(() {}))],
          ),
        ),
        ?widget.footer,
      ],
    );
  }
}

/// A foldable section: its title, a dot while it filters, its controls.
class FilterSectionView extends StatelessWidget {
  const FilterSectionView({super.key, required this.section, required this.onToggle});

  /// Which sections the user folded or opened (by id), kept while the app runs.
  static final open = <String, bool>{};
  final FilterSection section;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final s = section;
    final open = s.active || (FilterSectionView.open[s.id] ?? !s.collapsed);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () {
                FilterSectionView.open[s.id] = !open;
                onToggle();
              },
              child: SizedBox(
                height: isDesktopPlatform ? 34 : 44,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.title,
                          style: TextStyle(fontSize: MamType.base, fontWeight: FontWeight.w500, color: c.fg),
                        ),
                      ),
                      if (s.active)
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: Gap.sm),
                          decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                        ),
                      AnimatedRotation(
                        turns: open ? 0 : -0.25,
                        duration: MamMotion.of(context, MamMotion.fast),
                        child: Icon(LucideIcons.chevronDown, size: 14, color: c.fgFaint),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (open) Padding(padding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.md), child: s.body),
        ],
      ),
    );
  }
}

/// A single choice where picking the chosen one again clears it (radio rows).
class FilterOptions<T> extends StatelessWidget {
  const FilterOptions({super.key, required this.value, required this.options, required this.onChanged});
  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (v, label) in options)
          Semantics(
            inMutuallyExclusiveGroup: true,
            checked: v == value,
            button: true,
            child: Material(
              color: v == value ? c.surfaceSel : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.menuItem),
              child: InkWell(
                borderRadius: BorderRadius.circular(MamRadius.menuItem),
                onTap: () => onChanged(v == value ? null : v),
                child: SizedBox(
                  height: isDesktopPlatform ? 26 : 40,
                  child: Row(
                    children: [
                      const SizedBox(width: 6),
                      Container(
                        width: 12,
                        height: 12,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: v == value ? c.accent : c.lineStrong),
                        ),
                        child: v == value
                            ? Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                              )
                            : null,
                      ),
                      const SizedBox(width: Gap.sm),
                      Expanded(
                        child: Text(label, style: TextStyle(color: v == value ? c.fg : c.fgMuted)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A single choice as small buttons; the chosen one is filled with the accent.
class FilterChoices extends StatelessWidget {
  const FilterChoices({super.key, required this.value, required this.options, required this.onChanged});
  final String? value;
  final List<(String, String)> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final (v, label) in options)
          Semantics(
            button: true,
            selected: v == value,
            child: Material(
              color: v == value ? c.accent : c.surface3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(MamRadius.control),
                side: BorderSide(color: v == value ? c.accent : c.lineStrong),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(MamRadius.control),
                onTap: () => onChanged(v == value ? null : v),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: isDesktopPlatform ? 4 : 8),
                  child: Text(
                    label,
                    style: TextStyle(fontSize: MamType.sm, color: v == value ? Colors.white : c.fgMuted),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: context.mam.fgMuted)),
          ),
          MamSegmented<int>(
            segments: [
              MamSegment(value: 0, label: l10n.filterAny),
              MamSegment(value: 1, label: l10n.filterYes),
              MamSegment(value: 2, label: l10n.filterNo),
            ],
            selected: switch (value) {
              null => 0,
              true => 1,
              false => 2,
            },
            onChanged: (i) => onChanged(switch (i) {
              1 => true,
              2 => false,
              _ => null,
            }),
          ),
        ],
      ),
    );
  }
}

/// A word filter: applied on Enter (not while typing), cleared with its ×.
class FilterTextField extends StatefulWidget {
  const FilterTextField({super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;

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

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    style: TextStyle(fontSize: MamType.base),
    decoration: InputDecoration(
      labelText: widget.label,
      isDense: true,
      border: const OutlineInputBorder(),
      suffixIcon: widget.value == null
          ? null
          : IconButton(
              tooltip: context.l10n.removeFilter,
              icon: const Icon(LucideIcons.x, size: 14),
              onPressed: () => widget.onChanged(null),
            ),
    ),
    onSubmitted: (v) => widget.onChanged(v.trim().isEmpty ? null : v.trim()),
  );
}

/// A length range of its own: from and to, in seconds or m:ss, applied on Enter.
class FilterDurationRange extends StatefulWidget {
  const FilterDurationRange({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  State<FilterDurationRange> createState() => _FilterDurationRangeState();
}

class _FilterDurationRangeState extends State<FilterDurationRange> {
  static const _buckets = {'<30', '30-120', '120-600', '>600'};
  late final TextEditingController _from;
  late final TextEditingController _to;

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    var (from, to) = ('', '');
    if (v != null && !_buckets.contains(v)) {
      if (v.startsWith('>')) {
        from = v.substring(1);
      } else if (v.startsWith('<')) {
        to = v.substring(1);
      } else if (v.contains('-')) {
        final i = v.indexOf('-');
        (from, to) = (v.substring(0, i), v.substring(i + 1));
      }
    }
    _from = TextEditingController(text: from);
    _to = TextEditingController(text: to);
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _apply() {
    final a = _from.text.trim(), b = _to.text.trim();
    widget.onChanged(switch ((a.isEmpty, b.isEmpty)) {
      (true, true) => null,
      (false, true) => '>$a',
      (true, false) => '<$b',
      (false, false) => '$a-$b',
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget field(TextEditingController c, String label) => Expanded(
      child: TextField(
        controller: c,
        keyboardType: TextInputType.datetime,
        style: MamType.mono(size: MamType.base),
        decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
        onSubmitted: (_) => _apply(),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [field(_from, l10n.filterFrom), const SizedBox(width: 6), field(_to, l10n.filterTo)]),
        const SizedBox(height: 4),
        Text(
          l10n.filterDurationHint,
          style: TextStyle(color: context.mam.fgFaint, fontSize: MamType.xs),
        ),
      ],
    );
  }
}
