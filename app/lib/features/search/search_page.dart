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
import '../../shared/layout/desktop_shell.dart';
import '../../shared/widgets/page_header.dart';
import '../library/library_controller.dart';
import '../library/widgets/item_menu.dart';
import 'search_controller.dart';
import 'search_tokens.dart';
import 'widgets/search_field.dart';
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
  static String _withType(String query, String? type) {
    final rest = query.replaceAll(RegExp(r'\b(type|kind):\S*'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return type == null ? rest : '$rest type:$type'.trim();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final state = ref.watch(librarySearchProvider);
    // Not the whole library state: it changes many times a second while files are analysed.
    final (total, _) = ref.watch(libraryProvider.select((l) => (l.total, l.queued)));
    final store = ref.read(libraryProvider).store;
    final analyzed = store.countWhere('analyzed = 1');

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
        _FilterBar(
          query: state.query,
          scope: state.scope,
          onType: (t) => _run(_withType(state.query, t)),
          onScope: (sc) => ref.read(librarySearchProvider.notifier).setScope(sc),
          onRemove: (token) => _run(state.query.replaceFirst(token, '').replaceAll(RegExp(r'\s+'), ' ').trim()),
          onClear: () => _run(ParsedQuery.parse(state.query).text),
        ),
        Expanded(
          child: state.error != null
              ? Center(
                  child: Text(state.error!, style: TextStyle(color: theme.colorScheme.error)),
                )
              : !state.searched
              ? _Suggestions(onPick: _submit, onRun: _run)
              : state.hits.isEmpty
              ? Center(
                  child: Text(
                    l10n.noSearchResults(state.query),
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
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
                                path: '/image/${video.id}',
                                queryParameters: {
                                  if (object != null && object.annotation.isNotEmpty) 'select': object.annotation,
                                },
                              ).toString(),
                            );
                          }
                        : () => unawaited(context.push('/video/${video.id}?t=${hit.start.toStringAsFixed(2)}'));
                    return ItemContextMenu(
                      item: video,
                      onOpen: open,
                      child: SearchHitTile(hit: hit, video: video, onOpen: open),
                    );
                  },
                ),
        ),
      ],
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

/// Media type, the evidence searched, and the typed filters as removable chips; Save
/// search keeps the query.
class _FilterBar extends ConsumerWidget {
  const _FilterBar({
    required this.query,
    required this.scope,
    required this.onType,
    required this.onScope,
    required this.onRemove,
    required this.onClear,
  });

  final String query;
  final SearchScope scope;
  final ValueChanged<String?> onType;
  final ValueChanged<SearchScope> onScope;
  final ValueChanged<String> onRemove;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final parsed = ParsedQuery.parse(query);
    final type = parsed.filters.where((f) => f.kind == FilterKind.type).firstOrNull?.token.split(':').last;
    final mediaType = type == null ? null : (type.startsWith('im') || type.startsWith('photo') ? 'image' : 'video');
    final saved = ref.watch(settingsProvider.select((s) => s.savedSearches)).contains(query.trim());
    final chips = parsed.filters.where((f) => f.kind != FilterKind.type).toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(context.gutter, Gap.sm, context.gutter, Gap.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                MamSegmented<String?>(
                  segments: [
                    MamSegment(value: null, label: l10n.filterAll),
                    MamSegment(value: 'video', icon: LucideIcons.film, label: l10n.searchTypeVideos),
                    MamSegment(value: 'image', icon: LucideIcons.image, label: l10n.searchTypeImages),
                  ],
                  selected: mediaType,
                  onChanged: onType,
                ),
                const SizedBox(width: Gap.md),
                for (final sc in SearchScope.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(_SearchPageState._scopeLabel(context, sc)),
                      selected: (parsed.scope ?? scope) == sc,
                      onSelected: (_) => onScope(sc),
                    ),
                  ),
              ],
            ),
          ),
          if (chips.isNotEmpty || query.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Gap.sm),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final f in chips)
                    InputChip(
                      label: Text(f.token, style: MamType.mono(size: 12, color: c.fg)),
                      deleteIcon: const Icon(Icons.close_rounded, size: 14),
                      deleteButtonTooltipMessage: l10n.removeFilter,
                      onDeleted: () => onRemove(f.token),
                    ),
                  if (chips.isNotEmpty)
                    MamButton(
                      label: l10n.clearFilters,
                      variant: MamButtonVariant.ghost,
                      size: MamButtonSize.sm,
                      onPressed: onClear,
                    ),
                  if (query.trim().isNotEmpty)
                    MamButton(
                      icon: saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      label: saved ? l10n.unsaveSearch : l10n.saveSearch,
                      variant: MamButtonVariant.ghost,
                      size: MamButtonSize.sm,
                      onPressed: () => ref.read(librarySearchProvider.notifier).setSaved(query, save: !saved),
                    ),
                ],
              ),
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
