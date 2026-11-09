import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_search.dart' show RecognisedPerson;
import '../../data/cloud/cloud_models.dart';
import '../../domain/entities/app_settings.dart' show FileLayout;
import '../../l10n/app_localizations.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/layout/desktop_shell.dart' show ShellChrome;
import '../../shared/ui/results/asset_card.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/file_layout.dart';
import 'cloud_account.dart';
import 'cloud_favorites.dart';
import 'cloud_search.dart';
import 'search/filter_panel.dart';
import 'search/match_results.dart';
import 'search/omnibox.dart';
import 'search/search_home.dart';
import 'search/search_library.dart';
import 'widgets/cloud_sign_in_view.dart';
import 'widgets/cloud_widgets.dart';

export 'search/filter_panel.dart' show CloudFilterPanel;

/// The docked filter panel is open (the web's `filtersOpen`, kept while the app runs).
final searchFiltersOpenProvider = NotifierProvider<SearchFiltersOpen, bool>(SearchFiltersOpen.new);

class SearchFiltersOpen extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool open) => state = open;
}

/// Search, fully in the cloud, as the web's search page: the media type as tabs, the active
/// filters as chips, the filter panel docked on the left (a sheet on iPhones), the results.
/// Nothing searched yet: the start page. `?fp=1`: the matches of a find by media.
class CloudSearchPage extends ConsumerWidget {
  const CloudSearchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(cloudAccountProvider.select((s) => s.signedIn))) return const CloudSignInView();
    if (GoRouterState.of(context).uri.queryParameters['fp'] == '1') return const MatchResults();
    final home = ref.watch(cloudSearchProvider.select((s) => s.search.isEmpty && s.plan is NoPlan));
    if (home && ref.watch(homeLayoutProvider) != HomeLayout.search) return const SearchHome();
    return const CloudTextSearch();
  }
}

class CloudTextSearch extends ConsumerWidget {
  const CloudTextSearch({super.key});

  Future<void> _save(BuildContext context, WidgetRef ref, SearchState s) async {
    final l10n = context.l10n;
    final name = await promptText(
      context,
      title: l10n.searchSaveSearch,
      hint: l10n.searchSaveSearchExample,
      initial: s.q,
      confirmLabel: l10n.save,
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    ref.read(searchLibraryProvider.notifier).save(name, s.copyWith(view: null).serialize());
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text('${l10n.searchSaved} ${l10n.searchSavedText}')));
  }

  void _sheet(BuildContext context) {
    final l10n = context.l10n;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheet) => SizedBox(
          height: MediaQuery.sizeOf(sheet).height * 0.85,
          child: Consumer(
            builder: (context, ref, _) {
              final state = ref.watch(cloudSearchProvider);
              return CloudFilterPanel(
                search: state.search,
                onChange: (f) => unawaited(ref.read(cloudSearchProvider.notifier).update(f)),
                footer: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.md),
                    child: MamButton.primary(
                      label: l10n.searchShowResults(state.total),
                      size: MamButtonSize.lg,
                      expand: true,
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
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final state = ref.watch(cloudSearchProvider);
    final s = state.search;
    final search = ref.read(cloudSearchProvider.notifier);
    // Nothing asked yet: everything is listed, newest first (as the web's search page).
    if (state.plan is NoPlan && !state.loading && state.error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ref.read(cloudSearchProvider).plan is NoPlan) unawaited(search.refresh());
      });
    }
    final labs = ref.watch(searchLabsProvider);
    final schema = ref.watch(searchSchemaProvider).value;
    final folder = s.bin == null ? null : ref.watch(searchFolderNameProvider(s.bin!)).value;
    final people = (s.faces?.isNotEmpty ?? false) ? ref.watch(searchPeopleProvider).value : null;
    // Filters of preview features that are off are not applied, so not shown either.
    final chips = activeChips(
      l10n,
      s.withLabs(labs),
      metaNames: schema?.names ?? const {},
      folderName: folder,
      personNames: {for (final p in people ?? const <RecognisedPerson>[]) p.id: p.name ?? l10n.searchUnknownPerson},
    );
    final desktop = WindowSize.of(context) == WindowSize.expanded;
    final panelOpen = ref.watch(searchFiltersOpenProvider);
    final docked = desktop && panelOpen;
    final gutter = MediaQuery.sizeOf(context).width >= 768 ? 16.0 : 12.0;
    void change(SearchState Function(SearchState) f) => unawaited(search.update(f));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // On Macs and iPads the search box is in the window's toolbar.
        if (!ShellChrome.hasToolbar(context))
          Padding(padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 8), child: const Omnibox()),
        _MediaTabs(
          value: s.type,
          onChanged: (type) => change((x) => x.copyWith(type: type)),
          gutter: gutter,
        ),
        Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _FiltersButton(
                      count: chips.length,
                      filled: docked || chips.isNotEmpty,
                      onTap: () =>
                          desktop ? ref.read(searchFiltersOpenProvider.notifier).set(!panelOpen) : _sheet(context),
                    ),
                    for (final chip in chips) _Chip(chip: chip, onRemove: () => unawaited(search.go(chip.remove(s)))),
                    if (chips.isNotEmpty)
                      MamButton(
                        label: l10n.clearFilters,
                        variant: MamButtonVariant.ghost,
                        size: MamButtonSize.sm,
                        onPressed: () => unawaited(search.go(s.clearFilters())),
                      ),
                    if (s.q.trim().isNotEmpty && s.hasFilters)
                      Tooltip(
                        message: l10n.searchTextMatchesNamesTip,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.info, size: 14, color: c.fgFaint),
                            const SizedBox(width: 4),
                            Text(
                              l10n.cloudSearchTextNames,
                              style: TextStyle(color: c.fgFaint, fontSize: MamType.xs),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (!s.isEmpty) ...[
                const SizedBox(width: 6),
                MamButton(
                  icon: LucideIcons.bookmark,
                  label: l10n.searchSaveSearch,
                  variant: MamButtonVariant.ghost,
                  size: MamButtonSize.sm,
                  onPressed: () => unawaited(_save(context, ref, s)),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (docked)
                Container(
                  width: MediaQuery.sizeOf(context).width >= 1280 ? 288 : 256,
                  decoration: BoxDecoration(
                    color: c.surface1,
                    border: Border(right: BorderSide(color: c.line)),
                  ),
                  child: CloudFilterPanel(search: s, onChange: change),
                ),
              Expanded(
                child: state.error != null && state.results.isEmpty
                    ? _ErrorState(error: state.error!, onRetry: () => unawaited(search.refresh()))
                    : _results(context, ref, state),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The results: the one place the shared results view goes.
  Widget _results(BuildContext context, WidgetRef ref, CloudSearchState state) {
    final s = state.search;
    final search = ref.read(cloudSearchProvider.notifier);
    return SearchResultsView(
      matchText: s.marker ?? s.q,
      items: sortResults(state.results, s.sort),
      total: state.total,
      loading: state.loading,
      fetchingMore: state.loadingMore,
      hasMore: state.hasMore,
      loadMore: () => unawaited(search.loadMore()),
      view: s.effectiveView,
      onView: (v) => unawaited(search.update((x) => x.copyWith(view: v), replace: true)),
      sort: s.sort,
      onSort: (sort) => unawaited(search.update((x) => x.copyWith(sort: sort), replace: true)),
      ranked: state.plan is TextPlan,
      empty: s.isEmpty
          ? const _StartSearching()
          : _NoResults(search: s, onClear: () => unawaited(search.go(s.clearFilters()))),
    );
  }
}

/// Media type is the first and biggest filter: photo and video search are the main jobs.
class _MediaTabs extends StatelessWidget {
  const _MediaTabs({required this.value, required this.onChanged, required this.gutter});
  final MediaTab value;
  final ValueChanged<MediaTab> onChanged;
  final double gutter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return Container(
      height: 40,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Semantics(
        label: l10n.searchMediaType,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, tab) in MediaTab.values.indexed) ...[
                if (i > 0) const SizedBox(width: 4),
                _Tab(label: tab.label(l10n), on: tab == value, onTap: () => onChanged(tab)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatefulWidget {
  const _Tab({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      selected: widget.on,
      button: true,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: SizedBox(
            height: 36,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: MamType.md,
                        fontWeight: FontWeight.w500,
                        color: widget.on || _hover ? c.fg : c.fgFaint,
                      ),
                    ),
                  ),
                ),
                if (widget.on) Positioned(left: 8, right: 8, bottom: 0, child: Container(height: 2, color: c.accent)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Filters, with how many apply: opens the panel (docked) or the sheet (phones).
class _FiltersButton extends StatefulWidget {
  const _FiltersButton({required this.count, required this.filled, required this.onTap});
  final int count;
  final bool filled;
  final VoidCallback onTap;

  @override
  State<_FiltersButton> createState() => _FiltersButtonState();
}

class _FiltersButtonState extends State<_FiltersButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final filled = widget.filled;
    final fg = filled ? c.controlFg : (_hover ? c.fg : c.fgMuted);
    return Tooltip(
      message: l10n.searchFiltersShowHide,
      child: Semantics(
        button: true,
        label: l10n.searchFilters,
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
                color: filled ? (_hover ? c.controlHover : c.controlBg) : (_hover ? c.surface4 : null),
                borderRadius: BorderRadius.circular(MamRadius.button),
                boxShadow: filled ? c.controlEdge : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.slidersHorizontal, size: MamSize.iconInButton, color: fg),
                  const SizedBox(width: 6),
                  Text(
                    l10n.searchFilters,
                    style: TextStyle(
                      fontSize: isDesktopPlatform ? 12 : MamType.base,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                  if (widget.count > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius: BorderRadius.circular(MamRadius.capsule),
                      ),
                      child: Text('${widget.count}', style: MamType.mono(size: 10, color: Colors.white)),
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

/// One active filter: its name, its value, and × to remove it.
class _Chip extends StatefulWidget {
  const _Chip({required this.chip, required this.onRemove});
  final FilterChipData chip;
  final VoidCallback onRemove;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return Container(
      height: isDesktopPlatform ? 24 : 32,
      constraints: const BoxConstraints(maxWidth: 288),
      padding: const EdgeInsets.only(left: 8, right: 2),
      decoration: BoxDecoration(
        color: c.surface3,
        borderRadius: BorderRadius.circular(MamRadius.control),
        border: Border.all(color: c.lineStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.chip.label,
            style: TextStyle(color: c.fgFaint, fontSize: MamType.sm),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              widget.chip.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: MamType.sm, color: c.fg),
            ),
          ),
          Tooltip(
            message: l10n.removeFilter,
            child: Semantics(
              button: true,
              label: l10n.searchRemoveFilterNamed(widget.chip.label),
              child: MouseRegion(
                onEnter: (_) => setState(() => _hover = true),
                onExit: (_) => setState(() => _hover = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onRemove,
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: Icon(LucideIcons.x, size: 12, color: _hover ? c.danger : c.fgFaint),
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

class _StartSearching extends StatelessWidget {
  const _StartSearching();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.searchWhatLookingFor,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: c.fgMuted),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: Text(
                l10n.searchStartTypingText,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
              ),
            ),
            const SizedBox(height: 12),
            MamButton(label: l10n.searchStartTyping, onPressed: focusOmnibox),
          ],
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.search, required this.onClear});
  final SearchState search;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    Widget bullet(String text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
      ),
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.searchX, size: 32, color: c.fgFaint),
            const SizedBox(height: 12),
            Text(
              l10n.searchNothingMatches,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fgMuted),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: Column(
                children: [
                  if (search.hasFilters) bullet(l10n.searchRemoveAFilter),
                  if (search.q.isNotEmpty) bullet(l10n.searchCheckSpelling),
                  bullet(l10n.searchHaveAClip),
                ],
              ),
            ),
            if (search.hasFilters) ...[
              const SizedBox(height: 12),
              MamButton(label: l10n.searchClearFilters, onPressed: onClear),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});
  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.alertTriangle, size: 32, color: c.danger),
            const SizedBox(height: 12),
            Text(
              l10n.searchCouldNotLoad,
              style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
            ),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: Text(
                error,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
              ),
            ),
            const SizedBox(height: 12),
            MamButton(label: l10n.retry, onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}

/// The search results, as the web's `ResultsView` is called (one call site; the shared results
/// view takes its place): a header with the count, Save search and the sort, then the cards.
class SearchResultsView extends StatelessWidget {
  const SearchResultsView({
    super.key,
    required this.matchText,
    required this.items,
    required this.total,
    required this.loading,
    required this.fetchingMore,
    required this.hasMore,
    required this.loadMore,
    required this.view,
    required this.onView,
    required this.sort,
    required this.onSort,
    required this.ranked,
    required this.empty,
  });

  final String matchText;
  final List<CloudAsset> items;
  final int total;
  final bool loading;
  final bool fetchingMore;
  final bool hasMore;
  final VoidCallback loadMore;
  final ViewMode view;
  final ValueChanged<ViewMode> onView;
  final SortKey sort;
  final ValueChanged<SortKey> onSort;

  /// The server's order is a ranking (best match first).
  final bool ranked;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    if (loading && items.isEmpty) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return empty;
    return LayoutBuilder(
      builder: (context, box) {
        final pad = box.maxWidth >= 768 ? 16.0 : 12.0;
        final grid = FileGridMetrics(
          FileLayout.large,
          box.maxWidth - 2 * pad,
          compact: WindowSize.of(context).isCompact,
        );
        return NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 600 && !fetchingMore && hasMore) loadMore();
            return false;
          },
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 8, pad - 4, 8),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.cloudResultCount(total),
                          style: TextStyle(color: c.fgFaint, fontSize: MamType.sm),
                        ),
                      ),
                      MamMenuButton<SortKey>(
                        tooltip: l10n.searchSort,
                        onSelected: onSort,
                        itemBuilder: (context) => [
                          for (final k in SortKey.values)
                            NativeMenuItem(value: k, checked: k == sort, label: sortLabel(l10n, k)),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Text(sortLabel(l10n, sort), style: TextStyle(color: c.fgMuted, fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
                sliver: SliverGrid.builder(
                  gridDelegate: grid.delegate,
                  itemCount: items.length,
                  itemBuilder: (context, i) => CloudAssetCard(asset: items[i]),
                ),
              ),
              if (fetchingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(Gap.lg),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

String sortLabel(AppLocalizations l10n, SortKey k) => switch (k) {
  SortKey.relevance => l10n.searchSortBestMatch,
  SortKey.newest => l10n.searchSortNewest,
  SortKey.oldest => l10n.searchSortOldest,
  SortKey.name => l10n.searchSortNameAz,
  SortKey.nameDesc => l10n.searchSortNameZa,
  SortKey.longest => l10n.searchSortLongest,
  SortKey.shortest => l10n.searchSortShortest,
  SortKey.largest => l10n.searchSortLargest,
};

/// A cloud file as the web's card (search results, favourites); a tap opens it.
class CloudAssetCard extends ConsumerWidget {
  const CloudAssetCard({super.key, required this.asset});
  final CloudAsset asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final favorite = ref.watch(cloudFavoritesProvider.select((f) => f.any((a) => a.id == asset.id)));
    return AssetCard(
      picture: CloudThumbnail(asset: asset, fit: BoxFit.contain),
      name: asset.name,
      onTap: () {
        ref.read(searchLibraryProvider.notifier).opened(asset);
        unawaited(context.push('/cloud/asset/${asset.id}', extra: asset));
      },
      typeIcon: switch (asset.kind) {
        CloudMediaKind.video => LucideIcons.film,
        CloudMediaKind.image => LucideIcons.image,
        CloudMediaKind.audio => LucideIcons.music,
        CloudMediaKind.other => LucideIcons.fileText,
      },
      typeColor: c.ofType(asset.kind == CloudMediaKind.other ? 'doc' : asset.kind.name),
      facts: [
        if (asset.width > 0) '${asset.width}×${asset.height}',
        if (asset.format.isNotEmpty) asset.format,
        if (asset.size > 0 && !asset.isVideo) formatBytes(asset.size),
      ].join(' · '),
      trailing: asset.created == null
          ? null
          : Text(MaterialLocalizations.of(context).formatShortMonthDay(asset.created!.toLocal())),
      tone: asset.ready ? AssetTone.ready : AssetTone.cued,
      toneLabel: asset.ready ? l10n.statusReady : l10n.cloudProcessing,
      duration: asset.durationSec > 0 ? formatClock(asset.durationSec) : null,
      resolution: resolutionClass(asset.width, asset.height),
      badges: [if (favorite) const FavoriteStar()],
    );
  }
}
