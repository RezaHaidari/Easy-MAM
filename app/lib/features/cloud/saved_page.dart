import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_favorites.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/layout/compact_panel.dart';
import '../../shared/ui/ui.dart';
import '../activity/widgets/ops_common.dart';
import 'cloud_account.dart';
import 'cloud_favorites.dart';
import 'cloud_recycle_page.dart' show assetTypeLabel;
import 'cloud_search.dart';
import 'search/search_library.dart';
import 'widgets/cloud_widgets.dart' show CloudThumbnail;

/// Bookmarked assets and folders, and the search history, of this project (the web's
/// `saved-page.tsx`). The tab is in the address (`?tab=history`). Saved searches are no longer
/// listed here, as on the web; what was kept of them stays untouched.
class SavedPage extends ConsumerWidget {
  const SavedPage({super.key, this.tab = 0});

  /// Kept for the router; the tab is read from the address.
  final int tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final history = GoRouterState.of(context).uri.queryParameters['tab'] == 'history';
    final recent = ref.watch(searchLibraryProvider.select((s) => s.recent.length));
    final bookmarks = ref.watch(bookmarkListProvider(const FavoriteQuery(pageSize: 1)));
    final labels = [
      bookmarks.pending && bookmarks.rows.isEmpty ? l10n.pgBookmarks : '${l10n.pgBookmarks} · ${bookmarks.total}',
      '${l10n.pgRecentSearches} · $recent',
    ];
    final narrow = CompactPanelHost.compactToolbar(context);
    return ColoredBox(
      color: c.surface0,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!narrow) ...[
              MamPageBar(
                title: l10n.pgSaved,
                icon: LucideIcons.bookmark,
                iconColor: c.accent,
                actions: [
                  MamButton(
                    label: l10n.pgNewSearch,
                    icon: LucideIcons.search,
                    size: MamButtonSize.sm,
                    onPressed: () => context.go('/search'),
                  ),
                ],
              ),
              MamTabStrip(
                labels: labels,
                selected: history ? 1 : 0,
                onSelected: (i) => context.replace(i == 1 ? '/saved?tab=history' : '/saved'),
              ),
            ],
            Expanded(
              child: history ? _History(labels: narrow ? labels : null) : _Bookmarks(labels: narrow ? labels : null),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedToolbar extends StatelessWidget {
  const _SavedToolbar({
    required this.labels,
    required this.history,
    required this.input,
    required this.options,
    this.filtered = false,
  });
  final List<String> labels;
  final bool history;
  final Widget input;
  final List<MamMenuEntry> Function() options;
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return CompactToolbar(
      leading: Row(
        spacing: 6,
        children: [
          Flexible(
            child: ToolbarMenuButton(
              icon: history ? LucideIcons.clock : LucideIcons.bookmark,
              label: labels[history ? 1 : 0],
              tooltip: l.pgSaved,
              entries: () => [
                for (final (i, label) in labels.indexed)
                  MamMenuItem(
                    label: label,
                    checked: i == (history ? 1 : 0),
                    onSelect: () => context.replace(i == 1 ? '/saved?tab=history' : '/saved'),
                  ),
              ],
            ),
          ),
          Expanded(child: input),
        ],
      ),
      actions: [
        ToolbarMenuButton(
          icon: LucideIcons.slidersHorizontal,
          tooltip: l.searchFilters,
          active: filtered,
          entries: options,
        ),
        MamButton.icon(
          icon: LucideIcons.search,
          tooltip: l.pgNewSearch,
          size: MamButtonSize.sm,
          onPressed: () => context.go('/search'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- bookmarks

/// Bookmarked assets and folders, a page at a time, filtered and sorted by the server.
class _Bookmarks extends ConsumerStatefulWidget {
  const _Bookmarks({this.labels});
  final List<String>? labels;

  @override
  ConsumerState<_Bookmarks> createState() => _BookmarksState();
}

class _BookmarksState extends ConsumerState<_Bookmarks> {
  static const _page = 100;

  String? _kind;
  var _sort = 'added';
  var _searchText = '';
  var _offset = 0;
  Timer? _debounce;
  final _name = TextEditingController();

  /// Thumbnails and media IDs of server bookmarks, read once per asset.
  final _fresh = <int, CloudAsset?>{};

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    super.dispose();
  }

  void _typed(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        setState(() {
          _searchText = text.trim();
          _offset = 0;
        });
      }
    });
  }

  void _freshen(List<BookmarkRow> rows) {
    final api = ref.read(cloudApiProvider);
    for (final r in rows) {
      if (r.folder || r.thumbnailUrl.isNotEmpty || _fresh.containsKey(r.id)) continue;
      _fresh[r.id] = null;
      unawaited(
        api
            .asset(r.id)
            .then((a) {
              if (mounted) setState(() => _fresh[r.id] = a);
            })
            .catchError((Object _) {}),
      );
    }
  }

  static String? _mediaId(CloudAsset? a) => a?.raw['id'] is String ? a!.raw['id'] as String : null;

  String _href(BookmarkRow r) => r.folder ? '/library?bin=${r.id}' : '/asset?id=${r.id}';

  void _open(BookmarkRow r) {
    if (r.folder) {
      context.go(_href(r));
    } else {
      unawaited(context.push(_href(r), extra: _fresh[r.id] ?? r.asset));
    }
  }

  Future<void> _remove(List<BookmarkRow> list) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final bookmarks = ref.read(bookmarksProvider.notifier);
    try {
      await Future.wait([
        bookmarks.setAssets([
          for (final r in list)
            if (!r.folder)
              r.asset ?? CloudAsset.fromJson({'id_asset': r.id, 'name': r.name, 'type': r.type, 'is_favorite': true}),
        ], false),
        bookmarks.setFolders([
          for (final r in list)
            if (r.folder) (id: r.id, name: r.name),
        ], false),
      ]);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.pgCouldNotRemoveBookmark)));
    }
  }

  String _typeLabel(BookmarkRow r) => r.folder ? context.l10n.pgTypeFolder : assetTypeLabel(context, r.type);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final q = FavoriteQuery(
      pageIndex: _offset ~/ _page,
      pageSize: _page,
      type: _kind,
      searchText: _searchText,
      sortBy: _sort == 'name' ? 'name' : 'created_at',
      descending: _sort != 'name',
    );
    final list = ref.watch(bookmarkListProvider(q));
    _freshen(list.rows);
    final rows = [
      for (final r in list.rows)
        r.copyWith(
          mediaId: r.mediaId.isNotEmpty ? r.mediaId : _mediaId(_fresh[r.id]),
          thumbnailUrl: r.thumbnailUrl.isNotEmpty ? r.thumbnailUrl : _fresh[r.id]?.thumbnailUrl,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.labels != null)
          _SavedToolbar(
            labels: widget.labels!,
            history: false,
            input: MamFilterInput(controller: _name, placeholder: l10n.pgColName, onChanged: _typed),
            filtered: _kind != null || _sort != 'added' || _searchText.isNotEmpty,
            options: () => [
              for (final (value, label) in [(null, l10n.pgAll), ('Asset', l10n.pgAssets), ('Bin', l10n.pgFolders)])
                MamMenuItem(
                  label: label,
                  checked: _kind == value,
                  onSelect: () => setState(() {
                    _kind = value;
                    _offset = 0;
                  }),
                ),
              const MamMenuSeparator(),
              for (final (value, label) in [('added', l10n.pgNewestFirst), ('name', l10n.pgNameAZ)])
                MamMenuItem(
                  label: label,
                  checked: _sort == value,
                  onSelect: () => setState(() {
                    _sort = value;
                    _offset = 0;
                  }),
                ),
              if (list.total > _page || _offset > 0) ...[
                const MamMenuSeparator(),
                MamMenuLabel(l10n.pgPageRange(_offset + 1, (_offset + _page).clamp(0, list.total), list.total)),
                for (final (label, to) in [
                  (l10n.pgFirstPage, 0),
                  (l10n.pgPrevPage, _offset - _page),
                  (l10n.pgNextPage, _offset + _page),
                  (l10n.pgLastPage, ((list.total - 1) ~/ _page) * _page),
                ])
                  MamMenuItem(
                    label: label,
                    disabled: list.pending || to < 0 || to >= list.total || to == _offset,
                    onSelect: () => setState(() => _offset = to),
                  ),
              ],
            ],
          )
        else
          OpsToolbar(
            filters: [
              MamSegmented<String?>(
                segments: [
                  MamSegment(value: null, label: l10n.pgAll),
                  MamSegment(value: 'Asset', label: l10n.pgAssets),
                  MamSegment(value: 'Bin', label: l10n.pgFolders),
                ],
                selected: _kind,
                onChanged: (v) => setState(() {
                  _kind = v;
                  _offset = 0;
                }),
              ),
              MamFilterInput(controller: _name, placeholder: l10n.pgColName, onChanged: _typed),
              MamFormSelect<String>(
                width: 160,
                value: _sort,
                semanticLabel: l10n.pgSortBy,
                options: [MamOption('added', l10n.pgNewestFirst), MamOption('name', l10n.pgNameAZ)],
                onChanged: (v) => setState(() {
                  _sort = v;
                  _offset = 0;
                }),
              ),
            ],
            trailing: [
              MamPager(
                offset: _offset,
                limit: _page,
                total: list.total,
                busy: list.pending,
                onOffset: (o) => setState(() => _offset = o),
              ),
            ],
          ),
        Expanded(
          child: MamPageGrid<BookmarkRow>(
            storageKey: 'saved.favorites',
            exportName: 'bookmarks',
            data: rows,
            rowHeight: 38,
            toolbar: false,
            loading: list.pending && rows.isEmpty,
            rowId: (r) => r.key,
            onActivate: _open,
            onDeleteKey: (list) => unawaited(_remove(list)),
            columns: [
              MamGridColumn(
                id: 'thumb',
                header: '',
                label: l10n.pgThumbnail,
                width: 72,
                sortable: false,
                resizable: false,
                cell: (context, r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(MamRadius.menuItem),
                    child: SizedBox(
                      width: 60,
                      height: 34,
                      child: ColoredBox(
                        color: c.surface2,
                        child: r.folder
                            ? Icon(LucideIcons.folder, size: 20, color: c.warn.withValues(alpha: 0.9))
                            : CloudThumbnail(
                                asset:
                                    _fresh[r.id] ??
                                    r.asset ??
                                    CloudAsset.fromJson({
                                      'id_asset': r.id,
                                      'name': r.name,
                                      'type': r.type,
                                      if (r.thumbnailUrl.isNotEmpty) 'thumbnailUrl': r.thumbnailUrl,
                                    }),
                                width: 160,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              MamGridColumn(
                id: 'name',
                header: l10n.pgColName,
                width: 320,
                sortable: false,
                value: (r) => r.name,
                cell: (context, r) => Row(
                  children: [
                    Icon(LucideIcons.bookmark, size: 14, color: c.accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
              MamGridColumn(
                id: 'id',
                header: l10n.pgColMediaId,
                width: 140,
                mono: true,
                sortable: false,
                value: (r) => r.folder ? '' : (r.mediaId.isNotEmpty ? r.mediaId : '${r.id}'),
              ),
              MamGridColumn(id: 'type', header: l10n.pgColType, width: 110, sortable: false, value: _typeLabel),
              MamGridColumn(
                id: 'added',
                header: l10n.pgColAdded,
                width: 150,
                mono: true,
                sortable: false,
                value: (r) {
                  final at = DateTime.tryParse(r.addedAt);
                  return at == null ? '' : formatDateTime(at.toLocal(), seconds: false);
                },
              ),
            ],
            rowMenu: (r, sel) {
              final list = sel.length > 1 ? sel : [r];
              return [
                if (list.length == 1) ...[
                  MamMenuItem(
                    label: l10n.pgOpen,
                    icon: LucideIcons.externalLink,
                    shortcut: '↩',
                    onSelect: () => _open(r),
                  ),
                  if (!r.folder)
                    MamMenuItem(
                      label: l10n.pgCopyMediaId,
                      icon: LucideIcons.hash,
                      onSelect: () => unawaited(
                        Clipboard.setData(ClipboardData(text: r.mediaId.isNotEmpty ? r.mediaId : '${r.id}')),
                      ),
                    ),
                  const MamMenuSeparator(),
                ],
                MamMenuItem(
                  label: list.length > 1 ? l10n.pgRemoveNBookmarks(list.length) : l10n.pgRemoveBookmark,
                  icon: LucideIcons.bookmarkMinus,
                  shortcut: '⌫',
                  onSelect: () => unawaited(_remove(list)),
                ),
              ];
            },
            empty: list.error
                ? MamEmpty(title: l10n.pgCouldNotLoadBookmarks)
                : _searchText.isNotEmpty || _kind != null
                ? MamEmpty(title: l10n.pgNoMatchingBookmarks)
                : MamEmpty(title: l10n.pgNoBookmarksTitle, body: l10n.pgNoBookmarksBody),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- recent searches

class _History extends ConsumerWidget {
  const _History({this.labels});
  final List<String>? labels;

  void _run(BuildContext context, WidgetRef ref, String query) {
    unawaited(ref.read(cloudSearchProvider.notifier).go(SearchState.parse(query)));
    context.go('/search');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final recent = ref.watch(searchLibraryProvider.select((s) => s.recent));
    final rows = [
      for (final (i, q) in recent.indexed) (order: i + 1, query: q, label: summarizeSearch(l10n, SearchState.parse(q))),
    ];
    return MamPageGrid<({int order, String query, String label})>(
      storageKey: 'saved.history',
      exportName: 'recent-searches',
      data: rows,
      rowHeight: 30,
      rowId: (r) => r.query,
      onActivate: (r) => _run(context, ref, r.query),
      toolbarStart: MamButton(
        label: l10n.pgClearHistory,
        icon: LucideIcons.trash2,
        size: MamButtonSize.xs,
        variant: MamButtonVariant.ghost,
        onPressed: rows.isEmpty ? null : () => ref.read(searchLibraryProvider.notifier).clearRecent(),
      ),
      toolbarBuilder: labels == null
          ? null
          : (input, entries) => _SavedToolbar(
              labels: labels!,
              history: true,
              input: input,
              options: () => [
                MamMenuItem(
                  label: l10n.pgClearHistory,
                  icon: LucideIcons.trash2,
                  disabled: rows.isEmpty,
                  onSelect: () => ref.read(searchLibraryProvider.notifier).clearRecent(),
                ),
                ...entries(),
              ],
            ),
      columns: [
        MamGridColumn(id: 'order', header: '#', width: 50, mono: true, align: TextAlign.right, value: (r) => r.order),
        MamGridColumn(
          id: 'search',
          header: l10n.pgColSearch,
          width: 560,
          value: (r) => r.label,
          cell: (context, r) => Row(
            children: [
              Icon(LucideIcons.clock, size: 14, color: c.fgFaint),
              const SizedBox(width: 6),
              Flexible(child: Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ],
      rowMenu: (r, _) => [
        MamMenuItem(
          label: l10n.pgRunSearch,
          icon: LucideIcons.search,
          shortcut: '↩',
          onSelect: () => _run(context, ref, r.query),
        ),
      ],
      empty: MamEmpty(title: l10n.pgNoRecent),
    );
  }
}
