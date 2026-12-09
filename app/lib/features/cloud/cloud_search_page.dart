import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_models.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/ui/results/asset_card.dart';
import '../../shared/ui/results/library_options.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/file_layout.dart';
import 'cloud_account.dart';
import '../../shared/ui/results/results_view.dart';
import '../../shared/ui/results/workspace.dart' show ResultsMode, ResultsSort;
import 'cloud_favorites.dart';
import 'cloud_results.dart';
import 'cloud_search.dart';
import 'search/chips.dart';
import 'search/filter_panel.dart';
import 'search/match_results.dart';
import 'search/omnibox.dart';
import 'search/search_home.dart';
import 'search/search_library.dart';
import 'widgets/cloud_sign_in_view.dart';
import 'widgets/cloud_widgets.dart';
import 'widgets/library_options.dart';

export 'search/filter_panel.dart' show CloudFilterPanel;

/// The docked filter panel is open (the web's `filtersOpen`, kept while the app runs).
final searchFiltersOpenProvider = NotifierProvider<SearchFiltersOpen, bool>(SearchFiltersOpen.new);

class SearchFiltersOpen extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool open) => state = open;
}

/// Browse, fully in the cloud: `/start` is the start page in its chosen layout
/// (`search/search-home.tsx`); `/search` the search page (`search/search-page.tsx`) with the
/// search in its address, as the web keeps it (`/search?q=…&type=…`); `?fp=1` the matches of a
/// find by media.
class CloudSearchPage extends ConsumerStatefulWidget {
  const CloudSearchPage({super.key});

  @override
  ConsumerState<CloudSearchPage> createState() => _CloudSearchPageState();
}

class _CloudSearchPageState extends ConsumerState<CloudSearchPage> {
  /// The query last taken from, or written to, the address.
  String? _synced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uri = GoRouterState.of(context).uri;
    if (uri.path != '/search' || uri.queryParameters['fp'] == '1') return;
    // A bare `/search` (the search box, a link to the page) shows the search running here.
    if (uri.query.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _mirror(ref.read(cloudSearchProvider).search.serialize()));
      return;
    }
    final next = SearchState.parse(uri.query);
    final query = next.serialize();
    if (query == _synced) return;
    _synced = query;
    if (ref.read(cloudSearchProvider).search.serialize() != query) {
      Future.microtask(() => ref.read(cloudSearchProvider.notifier).go(next));
    }
  }

  /// Writes the search into the address (no page change).
  void _mirror(String query) {
    if (!mounted || query == _synced) return;
    final uri = GoRouterState.of(context).uri;
    if (uri.path != '/search' || uri.queryParameters['fp'] == '1') return;
    _synced = query;
    context.go(query.isEmpty ? '/search' : '/search?$query');
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(cloudAccountProvider.select((s) => s.signedIn))) return const CloudSignInView();
    final uri = GoRouterState.of(context).uri;
    if (uri.path == '/start') return const SearchHome();
    if (uri.queryParameters['fp'] == '1') return const MatchResults();
    ref.listen(cloudSearchProvider.select((s) => s.search.serialize()), (_, q) => _mirror(q));
    return const CloudTextSearch();
  }
}

/// Phones: Filters in the results bar, filled with the number of filters while any are on;
/// it opens the filter sheet.
class _PhoneFiltersButton extends ConsumerWidget {
  const _PhoneFiltersButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final n = ref.watchSearchChips(l10n, ref.watch(cloudSearchProvider.select((s) => s.search))).length;
    return MamButton(
      label: n == 0 ? l10n.searchFilters : '${l10n.searchFilters} · $n',
      icon: LucideIcons.slidersHorizontal,
      size: MamButtonSize.sm,
      variant: n == 0 ? MamButtonVariant.standard : MamButtonVariant.primary,
      onPressed: () => ref.read(searchFilterSheetProvider.notifier).set(true),
    );
  }
}

/// The filter sheet is open (tablets and phones): the search box's Filters button opens it
/// (the web's `filterSheet`).
final searchFilterSheetProvider = NotifierProvider<SearchFilterSheet, bool>(SearchFilterSheet.new);

class SearchFilterSheet extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool open) {
    if (ref.mounted) state = open;
  }
}

/// The search page is on screen, so the search box shows its filters as pills and its Filters
/// button opens the panel here (the web's `filterHost`).
final searchFilterHostProvider = NotifierProvider<SearchFilterHost, bool>(SearchFilterHost.new);

class SearchFilterHost extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) {
    if (ref.mounted) state = on;
  }
}

/// The search page (`search/search-page.tsx` TextSearch): the media type as tabs, the filter
/// panel docked on desktops (a sheet below), and the shared results view.
class CloudTextSearch extends ConsumerStatefulWidget {
  const CloudTextSearch({super.key});

  @override
  ConsumerState<CloudTextSearch> createState() => _CloudTextSearchState();
}

class _CloudTextSearchState extends ConsumerState<CloudTextSearch> {
  late final SearchFilterHost _host;
  late final SearchFilterSheet _sheetState;
  var _sheetShown = false;

  @override
  void initState() {
    super.initState();
    // Kept for dispose, where the ref may no longer be used.
    _host = ref.read(searchFilterHostProvider.notifier);
    _sheetState = ref.read(searchFilterSheetProvider.notifier);
    Future.microtask(() => _host.set(true));
  }

  @override
  void dispose() {
    // Leaving the page closes the sheet.
    Future.microtask(() {
      _host.set(false);
      _sheetState.set(false);
    });
    super.dispose();
  }

  Future<void> _sheet() async {
    if (_sheetShown) return;
    _sheetShown = true;
    final l10n = context.l10n;
    // Phones: a sheet from the bottom, folded sections, Reset beside the results button.
    final phone = isNarrowPhone(context);
    await showMamSheet<void>(
      context,
      title: l10n.searchFilters,
      side: phone ? MamSheetSide.bottom : MamSheetSide.start,
      builder: (sheet) => Consumer(
        builder: (context, ref, _) {
          final state = ref.watch(cloudSearchProvider);
          return CloudFilterPanel(
            search: state.search,
            compact: phone,
            onChange: (f) => unawaited(ref.read(cloudSearchProvider.notifier).update(f)),
          );
        },
      ),
      footer: [
        if (phone) ...[
          Consumer(
            builder: (context, ref, _) {
              final search = ref.watch(cloudSearchProvider.select((s) => s.search));
              return MamButton(
                icon: LucideIcons.rotateCcw,
                label: l10n.searchFiltersReset,
                variant: MamButtonVariant.ghost,
                size: MamButtonSize.sm,
                onPressed: ref.watchSearchChips(l10n, search).isEmpty
                    ? null
                    : () => unawaited(ref.read(cloudSearchProvider.notifier).update((x) => x.clearFilters())),
              );
            },
          ),
          const Spacer(),
        ],
        Consumer(
          builder: (context, ref, _) => MamButton.primary(
            label: l10n.searchShowResults(ref.watch(cloudSearchProvider.select((s) => s.total))),
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
      ],
    );
    _sheetShown = false;
    if (mounted) _sheetState.set(false);
  }

  @override
  Widget build(BuildContext context) {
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
    final desktop = context.breakpoint == Breakpoint.desktop;
    ref.listen(searchFilterSheetProvider, (_, open) {
      if (open && !desktop) unawaited(_sheet());
    });
    final docked = desktop && ref.watch(searchFiltersOpenProvider);
    void change(SearchState Function(SearchState) f) => unawaited(search.update(f));

    // Alt+O: the View options (cards and opening files, shared with the Library).
    return CallbackShortcuts(
      bindings: {
        libraryOptionsKey: () => unawaited(showLibraryOptions(context, scope: OptionsScope.browse)),
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MediaTabs(
            value: s.type,
            onChanged: (type) => change((x) => x.copyWith(type: type)),
            gutter: context.breakpoint.isPhone ? 12 : 16,
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (docked)
                  Container(
                    width: 288,
                    decoration: BoxDecoration(
                      color: c.surface1,
                      border: BorderDirectional(end: BorderSide(color: c.line)),
                    ),
                    child: CloudFilterPanel(search: s, onChange: change),
                  ),
                Expanded(
                  child: state.error != null && state.results.isEmpty
                      ? _ErrorState(error: state.error!, onRetry: () => unawaited(search.refresh()))
                      : _results(state),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The results: the one place the shared results view goes.
  Widget _results(CloudSearchState state) {
    final l10n = context.l10n;
    final c = context.mam;
    final s = state.search;
    final search = ref.read(cloudSearchProvider.notifier);
    // Cards and opening follow the View options (shared with the Library).
    return LibraryCardDisplay(
      child: ResultsView<CloudAsset>(
        page: 'search',
        items: state.results,
        asset: cloudResultsOf(ref),
        actions: CloudResultActions(context, ref),
        media: CloudResultMedia(ref),
        total: state.total,
        loading: state.loading && state.results.isEmpty,
        fetchingMore: state.loadingMore,
        hasMore: state.hasMore,
        loadMore: () => unawaited(search.loadMore()),
        ranked: state.plan is TextPlan,
        highlight: [s.q, ?s.name].where((x) => x.trim().isNotEmpty).join(' '),
        mode: ResultsMode.values[s.effectiveView.index],
        onMode: (m) => unawaited(search.update((x) => x.copyWith(view: ViewMode.values[m.index]), replace: true)),
        sort: ResultsSort.values[s.sort.index],
        onSort: (o) => unawaited(search.update((x) => x.copyWith(sort: SortKey.values[o.index]), replace: true)),
        // What the search does with the words: beside the result count.
        aside: s.q.trim().isNotEmpty && s.hasFilters
            ? Tooltip(
                message: l10n.searchTextMatchesNamesTip,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.info, size: 14, color: c.fgFaint),
                    const SizedBox(width: 4),
                    Text(l10n.cloudSearchTextNames, style: TextStyle(color: c.fgFaint, fontSize: MamType.xs)),
                  ],
                ),
              )
            : null,
        openWith: ref.watch(libraryOptionsProvider.select((o) => o.assetOpen)),
        // Phones: Filters in the results bar, where it is seen; the view options in the View
        // menu (one sliders icon, and it means filters).
        tools: isNarrowPhone(context) ? const _PhoneFiltersButton() : const LibraryOptionsButton(scope: OptionsScope.browse),
        viewOptions: isNarrowPhone(context) ? libraryOptionsEntry(context, scope: OptionsScope.browse, quick: true) : null,
        backgroundMenu: (view) => [
          ...view,
          const MamMenuSeparator(),
          libraryOptionsEntry(context, scope: OptionsScope.browse),
        ],
        empty: s.isEmpty
            ? const _StartSearching()
            : _NoResults(search: s, onClear: () => unawaited(search.go(s.clearFilters()))),
      ),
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
        unawaited(context.push('/asset?id=${asset.id}', extra: asset));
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
