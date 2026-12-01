import 'dart:async';
import 'dart:io';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/layout/breakpoints.dart';
import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../domain/entities/video_item.dart';
import '../../shared/layout/app_frame.dart';
import '../../shared/widgets/page_header.dart';
import '../../data/db/item_store.dart';
import '../library/library_controller.dart';
import '../library/widgets/item_menu.dart';
import 'search_controller.dart';
import 'search_tokens.dart';
import 'widgets/search_field.dart';
import 'widgets/search_filters.dart';
import '../settings/settings_controller.dart';
import '../../shared/ui/ui.dart';

/// Search every video at once: scene descriptions, speech, tags, safety flags
/// and visual similarity, ranked together.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  late final TextEditingController _text;
  final _focus = FocusNode(debugLabel: 'search page');

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: ref.read(librarySearchProvider).query);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit([String? q]) {
    if (q != null) _text.text = q;
    final search = ref.read(librarySearchProvider.notifier)..remember(_text.text);
    unawaited(search.search(_text.text));
  }

  /// Runs [query] (from a chip, a filter change …), keeping this page's field in step.
  void _run(String query) {
    _text.text = query;
    unawaited(ref.read(librarySearchProvider.notifier).search(query));
  }

  /// The query with its `type:` filter set to [type] (null: all media).
  static String _withType(String query, String? type) => withToken(query, const {'type', 'kind'}, 'type', type);

  /// The docked filter panel (Macs, iPads), shown or hidden while the app runs.
  static var _panelOpen = true;

  /// The filter panel for [state]'s query.
  Widget _panel(LibrarySearchState state, {Widget? footer}) => SearchFilterPanel(
    query: state.query,
    scope: state.scope,
    onQuery: _run,
    onScope: (sc) => ref.read(librarySearchProvider.notifier).setScope(sc),
    footer: footer,
  );

  /// Phones: the filters in a sheet, with the way back to the results.
  void _openSheet() {
    final l10n = context.l10n;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheet) => SizedBox(
          height: MediaQuery.sizeOf(sheet).height * 0.8,
          child: Consumer(
            builder: (context, ref, _) {
              final state = ref.watch(librarySearchProvider);
              return _panel(
                state,
                footer: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.md),
                    child: MamButton.primary(
                      label: l10n.searchShowResults(state.hits.length),
                      size: MamButtonSize.lg,
                      onPressed: () => Navigator.pop(sheet),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(librarySearchProvider);
    // Macs and iPads: the filters docked beside the results (as on the web); phones: a sheet.
    final wide = WindowSize.of(context) == WindowSize.expanded;
    final docked = wide && _panelOpen;
    // Not the whole library state: it changes many times a second while files are analysed.
    final (total, _) = ref.watch(libraryProvider.select((l) => (l.total, l.queued)));
    final store = ref.read(libraryProvider).store;
    final analyzed = store.countWhere('analyzed = 1');
    final results = _results(state, store);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(title: l10n.navSearch, subtitle: l10n.searchSubtitle(total, analyzed)),
        // On Macs and iPads the search field is in the window's toolbar.
        if (!ShellChrome.hasToolbar(context))
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.gutter),
            child: LibrarySearchField(
              controller: _text,
              focusNode: _focus,
              autofocus: true,
              hint: l10n.librarySearchHint,
              height: 44,
              onChanged: (q) => ref.read(librarySearchProvider.notifier).type(q),
              onSubmitted: (_) => _submit(),
              trailing: state.running
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
            ),
          ),
        _MediaTabs(query: state.query, onType: (t) => _run(_withType(state.query, t))),
        _FilterBar(
          query: state.query,
          scope: state.scope,
          docked: docked,
          onFilters: () => wide ? setState(() => _panelOpen = !_panelOpen) : _openSheet(),
          onScope: (sc) => ref.read(librarySearchProvider.notifier).setScope(sc),
          onQuery: _run,
          onClear: () {
            _run(withToken(ParsedQuery.parse(state.query).text, const {'in', 'said', 'tag'}, '', null));
            ref.read(librarySearchProvider.notifier).setScope(SearchScope.everything);
          },
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (docked) ...[
                SizedBox(
                  width: 264,
                  child: ColoredBox(color: context.mam.surface1, child: _panel(state)),
                ),
                VerticalDivider(width: 1, color: context.mam.line),
              ],
              Expanded(child: results),
            ],
          ),
        ),
      ],
    );
  }

  Widget _results(LibrarySearchState state, ItemStore store) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return state.error != null
        ? Center(
            child: Text(state.error!, style: TextStyle(color: theme.colorScheme.error)),
          )
        : !state.searched
        ? _Suggestions(onPick: _submit, onRun: _run)
        : state.hits.isEmpty
        ? Center(
            child: Text(l10n.noSearchResults(state.query), style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
          )
        : ListView.separated(
            padding: EdgeInsets.fromLTRB(context.gutter, Gap.sm, context.gutter, Gap.xl),
            itemCount: state.hits.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Text(
                  l10n.searchResultCount(state.hits.length),
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                );
              }
              final hit = state.hits[i - 1];
              final video = (hit.key.isEmpty ? null : store.byKey(hit.key)) ?? store.byPath(hit.video);
              final VoidCallback? open = video == null
                  ? null
                  : video.isImage
                  ? () {
                      // Open with the matched object selected (its mask lit up).
                      final object = hit.matches.where((m) => m.kind == 'object').firstOrNull;
                      context.push(
                        Uri(
                          path: '/local/image/${video.id}',
                          queryParameters: {
                            if (object != null && object.annotation.isNotEmpty) 'select': object.annotation,
                          },
                        ).toString(),
                      );
                    }
                  : () => unawaited(context.push('/local/video/${video.id}?t=${hit.start.toStringAsFixed(2)}'));
              return ItemContextMenu(
                item: video,
                onOpen: open,
                child: SearchHitTile(hit: hit, video: video, onOpen: open),
              );
            },
          );
  }

  static String _scopeLabel(BuildContext context, SearchScope s) {
    final l10n = context.l10n;
    return switch (s) {
      SearchScope.everything => l10n.scopeEverything,
      SearchScope.scenes => l10n.kindScenes,
      SearchScope.speech => l10n.kindSpeech,
      SearchScope.tags => l10n.kindTags,
      SearchScope.safety => l10n.kindSafety,
      SearchScope.visual => l10n.kindVisual,
    };
  }
}

/// The media type, the first and biggest filter: underlined tabs above the filters.
class _MediaTabs extends StatelessWidget {
  const _MediaTabs({required this.query, required this.onType});
  final String query;
  final ValueChanged<String?> onType;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final type = tokenValue(query, const {'type', 'kind'})?.toLowerCase();
    final selected = type == null ? null : (type.startsWith('im') || type.startsWith('photo') ? 'image' : 'video');
    return Container(
      height: 38,
      padding: EdgeInsets.symmetric(horizontal: context.gutter - Gap.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (value, label) in [
            (null, l10n.filterAll),
            ('video', l10n.searchTypeVideos),
            ('image', l10n.searchTypeImages),
          ])
            Semantics(
              selected: value == selected,
              button: true,
              child: InkWell(
                onTap: () => onType(value),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: value == selected ? c.accent : Colors.transparent, width: 2),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: MamType.md,
                      fontWeight: FontWeight.w500,
                      color: value == selected ? c.fg : c.fgFaint,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The web's filter bar: Filters (shows or hides the panel, with how many apply), each
/// active filter as a chip that removes it, Clear all, and Save search.
class _FilterBar extends ConsumerWidget {
  const _FilterBar({
    required this.query,
    required this.scope,
    required this.docked,
    required this.onFilters,
    required this.onScope,
    required this.onQuery,
    required this.onClear,
  });

  final String query;
  final SearchScope scope;
  final bool docked;
  final VoidCallback onFilters;
  final ValueChanged<SearchScope> onScope;
  final ValueChanged<String> onQuery;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final parsed = ParsedQuery.parse(query);
    final saved = ref.watch(settingsProvider.select((s) => s.savedSearches)).contains(query.trim());
    String labelOf(FilterKind k) => switch (k) {
      FilterKind.type => l10n.filterLabelType,
      FilterKind.duration => l10n.filterDuration,
      FilterKind.resolution => l10n.filterResolution,
      FilterKind.aspect => l10n.filterAspect,
      FilterKind.name => l10n.filterFileName,
      FilterKind.has || FilterKind.no => l10n.filterMediaState,
      FilterKind.favorite => l10n.filterCollection,
      FilterKind.added => l10n.filterDateAdded,
    };

    /// What a filter asks for, in words (`has:script` → "Script (described): Yes").
    String valueOf(SearchFilter f) {
      final v = f.token.substring(f.token.indexOf(':') + 1).replaceAll('"', '');
      return switch (f.kind) {
        FilterKind.has || FilterKind.no =>
          '${switch (v.toLowerCase()) {
            'script' || 'description' => l10n.filterHasScript,
            'proxy' => l10n.filterHasProxy,
            _ => l10n.filterHasPoster,
          }}: ${f.kind == FilterKind.has ? l10n.filterYes : l10n.filterNo}',
        FilterKind.added => switch (v.toLowerCase()) {
          'today' => l10n.filterToday,
          'week' => l10n.filterThisWeek,
          'month' => l10n.filterThisMonth,
          _ => l10n.filterThisYear,
        },
        FilterKind.favorite => l10n.filterFavoritesOnly,
        FilterKind.resolution => RegExp(r'^\d+$').hasMatch(v) ? '${v}p' : v.toUpperCase(),
        _ => v,
      };
    }

    // (The media type has its tabs.)
    final chips = <(String label, String value, VoidCallback remove)>[
      for (final f in parsed.filters)
        if (f.kind != FilterKind.type)
          (
            labelOf(f.kind),
            valueOf(f),
            () => onQuery(query.replaceFirst(f.token, '').replaceAll(RegExp(r'\s+'), ' ').trim()),
          ),
      if ((parsed.scope ?? scope) != SearchScope.everything)
        (
          l10n.filterSearchIn,
          _SearchPageState._scopeLabel(context, parsed.scope ?? scope),
          () {
            onQuery(withToken(query, const {'in'}, '', null));
            onScope(SearchScope.everything);
          },
        ),
    ];
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: EdgeInsets.fromLTRB(context.gutter - Gap.xs, 6, context.gutter - Gap.xs, 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MamButton(
                  icon: LucideIcons.slidersHorizontal,
                  label: chips.isEmpty ? l10n.searchFilters : '${l10n.searchFilters} · ${chips.length}',
                  tooltip: l10n.searchFiltersShowHide,
                  size: MamButtonSize.sm,
                  active: docked,
                  variant: docked
                      ? MamButtonVariant.toolbar
                      : (chips.isNotEmpty ? MamButtonVariant.standard : MamButtonVariant.ghost),
                  onPressed: onFilters,
                ),
                for (final (label, value, remove) in chips)
                  Container(
                    height: isDesktopPlatform ? 24 : 32,
                    padding: const EdgeInsets.only(left: 8, right: 2),
                    decoration: BoxDecoration(
                      color: c.surface3,
                      borderRadius: BorderRadius.circular(MamRadius.control),
                      border: Border.all(color: c.lineStrong),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.fgFaint, fontSize: MamType.sm),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 220),
                            child: Text(
                              value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: MamType.sm, color: c.fg, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ),
                        InkResponse(
                          radius: 12,
                          onTap: remove,
                          child: Tooltip(
                            message: l10n.removeFilter,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(LucideIcons.x, size: 12, color: c.fgFaint),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (chips.isNotEmpty)
                  MamButton(
                    label: l10n.clearFilters,
                    variant: MamButtonVariant.ghost,
                    size: MamButtonSize.sm,
                    onPressed: onClear,
                  ),
              ],
            ),
          ),
          if (query.trim().isNotEmpty)
            MamButton(
              icon: saved ? LucideIcons.bookmarkMinus : LucideIcons.bookmark,
              label: saved ? l10n.unsaveSearch : l10n.saveSearch,
              variant: MamButtonVariant.ghost,
              size: MamButtonSize.sm,
              onPressed: () => ref.read(librarySearchProvider.notifier).setSaved(query, save: !saved),
            ),
        ],
      ),
    );
  }
}

/// Before searching: examples, the saved and recent searches, and the filter tips.
class _Suggestions extends ConsumerWidget {
  const _Suggestions({required this.onPick, required this.onRun});
  final ValueChanged<String> onPick;
  final ValueChanged<String> onRun;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final c = context.mam;
    final settings = ref.watch(settingsProvider);
    const examples = [
      'horse running',
      'Manchester United',
      'final score',
      'someone drinking',
      'skateboarding',
      'tennis match',
      'woman speaking to the camera',
      'revealing clothing',
    ];
    const tips = ['type:image', 'dur:>60', 'res:4k', 'aspect:portrait', 'said:goal', 'has:script', 'added:week'];
    Widget section(String title, List<Widget> chips, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(top: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: MamType.label(context)),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: Gap.sm),
          Wrap(spacing: 6, runSpacing: 6, children: chips),
        ],
      ),
    );
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(context.gutter, Gap.md, context.gutter, Gap.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.librarySearchIntro, style: theme.textTheme.bodyMedium?.copyWith(color: c.fgMuted)),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final e in examples) ActionChip(label: Text(e), onPressed: () => onPick(e))],
            ),
            if (settings.savedSearches.isNotEmpty)
              section(l10n.savedSearches, [
                for (final q in settings.savedSearches)
                  InputChip(
                    avatar: const Icon(LucideIcons.bookmark, size: 14),
                    label: Text(q),
                    onPressed: () => onRun(q),
                    deleteIcon: const Icon(Icons.close_rounded, size: 14),
                    onDeleted: () => ref.read(librarySearchProvider.notifier).setSaved(q, save: false),
                  ),
              ]),
            if (settings.recentSearches.isNotEmpty)
              section(
                l10n.recentSearches,
                [
                  for (final q in settings.recentSearches)
                    ActionChip(
                      avatar: const Icon(LucideIcons.clock, size: 14),
                      label: Text(q),
                      onPressed: () => onRun(q),
                    ),
                ],
                trailing: MamButton(
                  label: l10n.clearRecentSearches,
                  variant: MamButtonVariant.ghost,
                  size: MamButtonSize.xs,
                  onPressed: ref.read(librarySearchProvider.notifier).clearRecent,
                ),
              ),
            section(l10n.searchTips, [
              for (final t in tips)
                ActionChip(
                  label: Text(t, style: MamType.mono(size: 12, color: c.fg)),
                  onPressed: () => onRun(t),
                ),
            ]),
            const SizedBox(height: Gap.sm),
            Text(l10n.searchTipsBody, style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint)),
          ],
        ),
      ),
    );
  }
}

/// One matching moment: poster, video name, time range, why it matched.
class SearchHitTile extends StatelessWidget {
  const SearchHitTile({super.key, required this.hit, required this.video, this.onOpen});
  final SearchHit hit;
  final VideoItem? video;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final extra = hit.matches.skip(1).where((m) => m.text != hit.title).take(2).toList();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(Gap.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 128,
                  height: 72,
                  child: _Poster(video: video, time: hit.start),
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            video?.name ?? hit.video.split(RegExp(r'[\\/]')).last,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        Text(
                          hit.isImage ? context.l10n.imageHit : '${formatClock(hit.start)} – ${formatClock(hit.end)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hit.sources.length == 1 && hit.sources.single == 'visual' ? l10n.visualMatch : hit.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    for (final m in extra)
                      Text(
                        m.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 4, runSpacing: 4, children: [for (final s in hit.sources) _SourceBadge(kind: s)]),
                  ],
                ),
              ),
              const SizedBox(width: Gap.sm),
              Tooltip(
                message: l10n.relevance,
                child: SizedBox(
                  width: 36,
                  child: Column(
                    children: [
                      Text(formatPercent(hit.score), style: theme.textTheme.labelSmall),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: hit.score.clamp(0, 1), minHeight: 3),
                    ],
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

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = AnnotationPalette.of(kind);
    final label = switch (kind) {
      'scene' => l10n.kindScene,
      'speech' => l10n.kindSpeech,
      'tag' => l10n.kindTag,
      'safety' => l10n.kindSafety,
      _ => l10n.kindVisual,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Closest indexed thumbnail to [time], else the video poster.
class _Poster extends StatelessWidget {
  const _Poster({required this.video, required this.time});
  final VideoItem? video;
  final double time;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHigh,
      child: Icon(Icons.movie_outlined, color: scheme.onSurfaceVariant.withValues(alpha: 0.5)),
    );
    final v = video;
    if (v == null) return placeholder;
    String? path = v.posterPath;
    if (v.thumbnails.isNotEmpty) {
      final best = v.thumbnails.reduce((a, b) => (a.timeSec - time).abs() <= (b.timeSec - time).abs() ? a : b);
      path = best.path;
    }
    if (path == null || !File(path).existsSync()) return placeholder;
    // Decoded at tile size (2x for high-DPI), not at the file's size.
    return Image.file(File(path), fit: BoxFit.cover, cacheWidth: 256, errorBuilder: (_, _, _) => placeholder);
  }
}
