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

/// Search every video at once: scene descriptions, speech, tags, safety flags
/// and visual similarity, ranked together.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: ref.read(librarySearchProvider).query);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit([String? q]) {
    if (q != null) _text.text = q;
    unawaited(ref.read(librarySearchProvider.notifier).search(_text.text));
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
            child: TextField(
              controller: _text,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: (q) => ref.read(librarySearchProvider.notifier).type(q),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: l10n.librarySearchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: state.running
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : IconButton(
                        tooltip: l10n.search,
                        icon: const Icon(Icons.arrow_forward_rounded),
                        onPressed: _submit,
                      ),
              ),
            ),
          ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: context.gutter, vertical: Gap.sm),
            children: [
              for (final s in SearchScope.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(_scopeLabel(context, s)),
                    selected: state.scope == s,
                    onSelected: (_) => ref.read(librarySearchProvider.notifier).setScope(s),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: state.error != null
              ? Center(
                  child: Text(state.error!, style: TextStyle(color: theme.colorScheme.error)),
                )
              : !state.searched
              ? _Suggestions(onPick: _submit)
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
      SearchScope.everything => l10n.filterAll,
      SearchScope.scenes => l10n.kindScenes,
      SearchScope.speech => l10n.kindSpeech,
      SearchScope.tags => l10n.kindTags,
      SearchScope.safety => l10n.kindSafety,
      SearchScope.visual => l10n.kindVisual,
    };
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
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
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(context.gutter, Gap.md, context.gutter, Gap.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.librarySearchIntro,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final e in examples) ActionChip(label: Text(e), onPressed: () => onPick(e))],
            ),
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
