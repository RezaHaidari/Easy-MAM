import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/ui.dart';
import '../settings/settings_controller.dart';
import 'cloud_favorites.dart';
import 'cloud_search.dart';
import 'widgets/cloud_widgets.dart' show CloudThumbnail;

/// Saved searches, favourite assets and recent searches (the web's Saved page), each a tab
/// with its count.
class SavedPage extends ConsumerStatefulWidget {
  const SavedPage({super.key, this.tab = 0});

  final int tab;

  @override
  ConsumerState<SavedPage> createState() => _SavedPageState();
}

class _SavedPageState extends ConsumerState<SavedPage> {
  late var _tab = widget.tab;

  void _run(String query) {
    unawaited(ref.read(cloudSearchProvider.notifier).go(SearchState.parse(query)));
    context.go('/search');
  }

  Future<void> _removeSaved(List<String> list) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: list.length == 1 ? l10n.pgDeleteNamed(list.single) : l10n.pgDeleteNSearches(list.length),
      confirmLabel: l10n.pgRsDelete,
      destructive: true,
    );
    if (!ok) return;
    await ref
        .read(settingsProvider.notifier)
        .update(
          (s) => s.copyWith(
            savedSearches: [
              for (final q in s.savedSearches)
                if (!list.contains(q)) q,
            ],
          ),
        );
  }

  Future<void> _save(String query) async {
    final l10n = context.l10n;
    final name = await promptText(
      context,
      title: l10n.pgSaveSearch,
      label: l10n.pgFieldName,
      initial: query,
      confirmLabel: l10n.save,
    );
    if (name == null || name.isEmpty) return;
    await ref
        .read(settingsProvider.notifier)
        .update(
          (s) => s.copyWith(
            savedSearches: [
              name,
              for (final q in s.savedSearches)
                if (q != name) q,
            ],
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final settings = ref.watch(settingsProvider);
    final favorites = ref.watch(cloudFavoritesProvider);
    final saved = settings.savedSearches;
    final recent = settings.recentSearches;

    final savedGrid = MamPageGrid<String>(
      storageKey: 'saved.searches',
      exportName: 'saved-searches',
      data: saved,
      rowHeight: 32,
      rowId: (q) => q,
      onActivate: _run,
      onDeleteKey: (list) => unawaited(_removeSaved(list)),
      columns: [
        MamGridColumn(
          id: 'name',
          header: l10n.pgColName,
          width: 260,
          value: (q) => q,
          cell: (context, q) => Row(
            children: [
              Icon(LucideIcons.bookmark, size: 14, color: c.accent),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  q,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
        MamGridColumn(id: 'search', header: l10n.pgColSearch, width: 420, value: (q) => q),
      ],
      rowMenu: (q, sel) {
        final list = sel.length > 1 ? sel : [q];
        return [
          if (list.length == 1) ...[
            MamMenuItem(label: l10n.pgRunSearch, icon: LucideIcons.search, shortcut: '↩', onSelect: () => _run(q)),
            MamMenuItem(
              label: l10n.pgCopySearch,
              icon: LucideIcons.link2,
              onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: q))),
            ),
            const MamMenuSeparator(),
          ],
          MamMenuItem(
            label: list.length > 1 ? l10n.pgDeleteNSearchesItem(list.length) : l10n.pgRsDelete,
            icon: LucideIcons.trash2,
            danger: true,
            shortcut: '⌫',
            onSelect: () => unawaited(_removeSaved(list)),
          ),
        ];
      },
      empty: MamEmpty(
        title: l10n.pgNoSavedTitle,
        body: l10n.pgNoSavedBody,
        action: MamButton(label: l10n.pgStartSearch, icon: LucideIcons.search, onPressed: () => context.go('/search')),
      ),
    );

    final favoritesGrid = MamPageGrid<CloudAsset>(
      storageKey: 'saved.favorites',
      exportName: 'favorites',
      data: favorites,
      rowHeight: 38,
      rowId: (a) => '${a.id}',
      onActivate: (a) => unawaited(context.push('/cloud/asset/${a.id}', extra: a)),
      onDeleteKey: (list) => ref.read(cloudFavoritesProvider.notifier).set(list, false),
      columns: [
        MamGridColumn(
          id: 'thumb',
          header: '',
          label: l10n.pgThumbnail,
          width: 72,
          sortable: false,
          resizable: false,
          cell: (context, a) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(MamRadius.button),
              child: SizedBox(
                width: 60,
                height: 34,
                child: ColoredBox(
                  color: c.mediaBg,
                  child: CloudThumbnail(asset: a, width: 160, fit: BoxFit.contain),
                ),
              ),
            ),
          ),
        ),
        MamGridColumn(
          id: 'name',
          header: l10n.pgColName,
          width: 320,
          value: (a) => a.name,
          cell: (context, a) => Row(
            children: [
              Icon(Icons.star_rounded, size: 14, color: c.warn),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
        MamGridColumn(id: 'id', header: l10n.pgColMediaId, width: 140, mono: true, value: (a) => '${a.id}'),
        MamGridColumn(id: 'type', header: l10n.pgColType, width: 110, value: (a) => a.format),
      ],
      rowMenu: (a, sel) {
        final list = sel.length > 1 ? sel : [a];
        return [
          if (list.length == 1) ...[
            MamMenuItem(
              label: l10n.pgOpen,
              icon: LucideIcons.externalLink,
              shortcut: '↩',
              onSelect: () => unawaited(context.push('/cloud/asset/${a.id}', extra: a)),
            ),
            MamMenuItem(
              label: l10n.pgCopyMediaId,
              onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: '${a.id}'))),
            ),
            const MamMenuSeparator(),
          ],
          MamMenuItem(
            label: list.length > 1 ? l10n.pgRemoveNFav(list.length) : l10n.pgRemoveFav,
            icon: LucideIcons.starOff,
            shortcut: '⌫',
            onSelect: () => ref.read(cloudFavoritesProvider.notifier).set(list, false),
          ),
        ];
      },
      empty: MamEmpty(title: l10n.pgNoFavTitle, body: l10n.pgNoFavBody),
    );

    final rows = [for (final (i, q) in recent.indexed) (order: i + 1, query: q)];
    final recentGrid = MamPageGrid<({int order, String query})>(
      storageKey: 'saved.history',
      exportName: 'recent-searches',
      data: rows,
      rowHeight: 30,
      rowId: (r) => r.query,
      onActivate: (r) => _run(r.query),
      toolbarStart: MamButton(
        label: l10n.pgClearHistory,
        icon: LucideIcons.trash2,
        size: MamButtonSize.xs,
        variant: MamButtonVariant.ghost,
        onPressed: rows.isEmpty
            ? null
            : () => unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(recentSearches: const []))),
      ),
      columns: [
        MamGridColumn(id: 'order', header: '#', width: 50, mono: true, align: TextAlign.right, value: (r) => r.order),
        MamGridColumn(
          id: 'search',
          header: l10n.pgColSearch,
          width: 560,
          value: (r) => r.query,
          cell: (context, r) => Row(
            children: [
              Icon(LucideIcons.clock, size: 14, color: c.fgFaint),
              const SizedBox(width: 6),
              Flexible(child: Text(r.query, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ],
      rowMenu: (r, _) => [
        MamMenuItem(label: l10n.pgRunSearch, icon: LucideIcons.search, shortcut: '↩', onSelect: () => _run(r.query)),
        MamMenuItem(label: l10n.pgSaveSearch, icon: LucideIcons.bookmark, onSelect: () => unawaited(_save(r.query))),
      ],
      empty: MamEmpty(title: l10n.pgNoRecent),
    );

    return ColoredBox(
      color: c.surface0,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
              labels: [
                '${l10n.pgSavedSearches} · ${saved.length}',
                '${l10n.pgFavorites} · ${favorites.length}',
                '${l10n.pgRecentSearches} · ${recent.length}',
              ],
              selected: _tab,
              onSelected: (i) => setState(() => _tab = i),
            ),
            Expanded(child: [savedGrid, favoritesGrid, recentGrid][_tab]),
          ],
        ),
      ),
    );
  }
}
