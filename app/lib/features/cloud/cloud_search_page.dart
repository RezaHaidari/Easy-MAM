import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_models.dart';
import '../../domain/entities/app_settings.dart' show FileLayout;
import '../../shared/layout/breakpoints.dart';
import '../../shared/layout/desktop_shell.dart' show ShellChrome;
import '../../shared/ui/results/asset_card.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/file_layout.dart';
import '../search/widgets/search_filters.dart';
import 'cloud_account.dart';
import 'cloud_favorites.dart';
import 'cloud_search.dart';
import 'widgets/cloud_sign_in_view.dart';
import 'widgets/cloud_widgets.dart';

/// Search, fully in the cloud (the default, as on the web): the media type as tabs, the
/// filters as chips and in a panel docked on the left (a sheet on iPhones), the files found
/// as cards. Words come from the toolbar's search field (on iPhones, the page's own).
class CloudSearchPage extends ConsumerStatefulWidget {
  const CloudSearchPage({super.key});

  @override
  ConsumerState<CloudSearchPage> createState() => _CloudSearchPageState();
}

class _CloudSearchPageState extends ConsumerState<CloudSearchPage> {
  late final _text = TextEditingController(text: ref.read(cloudSearchProvider.notifier).words);

  /// The docked panel, shown or hidden while the app runs.
  static var _panelOpen = true;

  CloudSearch get _search => ref.read(cloudSearchProvider.notifier);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _filters(Map<String, String> f) => unawaited(_search.run(filters: f));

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
              final state = ref.watch(cloudSearchProvider);
              return CloudFilterPanel(
                filters: ref.read(cloudSearchProvider.notifier).chosenFilters,
                onChanged: _filters,
                footer: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.md),
                    child: MamButton.primary(
                      label: l10n.searchShowResults(state.total),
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
    final c = context.mam;
    if (!ref.watch(cloudAccountProvider.select((s) => s.signedIn))) return const CloudSignInView();
    final state = ref.watch(cloudSearchProvider);
    final filters = _search.chosenFilters;
    final words = _search.words;
    ref.listen(cloudSearchProvider, (_, _) {
      final w = ref.read(cloudSearchProvider.notifier).words;
      if (w != _text.text) _text.text = w;
    });
    final wide = WindowSize.of(context) == WindowSize.expanded;
    final docked = wide && _panelOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // On Macs and iPads the search field is in the window's toolbar.
        if (!ShellChrome.hasToolbar(context))
          Padding(
            padding: EdgeInsets.fromLTRB(context.gutter, Gap.sm, context.gutter, Gap.sm),
            child: TextField(
              controller: _text,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l10n.cloudSearchHint,
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                isDense: true,
                filled: true,
                fillColor: c.field,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(MamRadius.field),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (q) => unawaited(_search.run(text: q)),
            ),
          ),
        _TypeTabs(
          type: filters['type'],
          onChanged: (t) => _filters(
            {...filters}
              ..remove('type')
              ..addAll({'type': ?t}),
          ),
        ),
        _CloudFilterBar(
          filters: filters,
          words: words,
          docked: docked,
          onFilters: () => wide ? setState(() => _panelOpen = !_panelOpen) : _openSheet(),
          onChanged: _filters,
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (docked) ...[
                SizedBox(
                  width: 264,
                  child: ColoredBox(
                    color: c.surface1,
                    child: CloudFilterPanel(filters: filters, onChanged: _filters),
                  ),
                ),
                VerticalDivider(width: 1, color: c.line),
              ],
              Expanded(child: _results(state)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _results(CloudSearchState state) {
    final l10n = context.l10n;
    final c = context.mam;
    Widget message(IconData icon, String title, [String? text]) => Center(
      child: Padding(
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: c.fgFaint),
            const SizedBox(height: Gap.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: c.fgMuted),
            ),
            if (text != null) ...[
              const SizedBox(height: Gap.xs),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.fgFaint),
              ),
            ],
          ],
        ),
      ),
    );
    if (!state.active) return message(LucideIcons.search, l10n.cloudSearchStartTitle, l10n.cloudSearchStartText);
    if (state.loading && state.results.isEmpty) return const Center(child: CircularProgressIndicator());
    if (state.error != null && state.results.isEmpty) return message(LucideIcons.searchX, state.error!);
    if (state.results.isEmpty) return message(LucideIcons.searchX, l10n.cloudNoResults);
    return LayoutBuilder(
      builder: (context, box) {
        final pad = context.gutter;
        final grid = FileGridMetrics(
          FileLayout.large,
          box.maxWidth - 2 * pad,
          compact: WindowSize.of(context).isCompact,
        );
        return NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 600 && !state.loadingMore && state.results.length < state.total) {
              unawaited(_search.loadMore());
            }
            return false;
          },
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, Gap.md, pad, Gap.sm),
                sliver: SliverToBoxAdapter(
                  child: Text(l10n.cloudResultCount(state.total), style: TextStyle(color: c.fgFaint)),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
                sliver: SliverGrid.builder(
                  gridDelegate: grid.delegate,
                  itemCount: state.results.length,
                  itemBuilder: (context, i) => CloudAssetCard(asset: state.results[i]),
                ),
              ),
              if (state.loadingMore)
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
      onTap: () => unawaited(context.push('/cloud/asset/${asset.id}', extra: asset)),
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

/// The cloud's media types, as the web's tabs.
class _TypeTabs extends StatelessWidget {
  const _TypeTabs({required this.type, required this.onChanged});
  final String? type;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return Container(
      height: 38,
      padding: EdgeInsets.symmetric(horizontal: context.gutter - Gap.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (value, label) in [
              (null, l10n.filterAll),
              ('Video', l10n.searchTypeVideos),
              ('Image', l10n.searchTypeImages),
              ('Audio', l10n.searchTypeAudio),
              ('Document', l10n.searchTypeDocuments),
            ])
              Semantics(
                selected: value == type,
                button: true,
                child: InkWell(
                  onTap: () => onChanged(value),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: value == type ? c.accent : Colors.transparent, width: 2),
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: MamType.md,
                        fontWeight: FontWeight.w500,
                        color: value == type ? c.fg : c.fgFaint,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Presets of the date filter: the last [days] days.
const _datePresets = [1, 7, 30, 365];

String _day(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

int? _datePreset(Map<String, String> f) {
  final min = DateTime.tryParse(f['create_date_min'] ?? '');
  if (min == null) return null;
  final days = DateTime.now().difference(min).inDays + 1;
  return _datePresets.contains(days) ? days : -1;
}

Map<String, String> _withDates(Map<String, String> f, int? days) {
  final next = {...f}
    ..remove('create_date_min')
    ..remove('create_date_max');
  if (days == null) return next;
  final end = DateTime.now();
  return next
    ..['create_date_min'] = '${_day(end.subtract(Duration(days: days - 1)))}T00:00'
    ..['create_date_max'] = '${_day(end)}T23:59:59';
}

const _durations = ['-60', '60-600', '600-3600', '3600-'];

String? _durationOf(Map<String, String> f) {
  final lo = f['duration_min'], hi = f['duration_max'];
  if (lo == null && hi == null) return null;
  return '${lo ?? ''}-${hi ?? ''}';
}

Map<String, String> _withDuration(Map<String, String> f, String? range) {
  final next = {...f}
    ..remove('duration_min')
    ..remove('duration_max');
  if (range == null) return next;
  final [lo, hi] = range.split('-');
  return next..addAll({if (lo.isNotEmpty) 'duration_min': lo, if (hi.isNotEmpty) 'duration_max': hi});
}

/// Yes / no / either for a property the server keeps as a pair of flags.
bool? _flag(Map<String, String> f, String yes, String no) => f.containsKey(yes)
    ? true
    : f.containsKey(no)
    ? false
    : null;

Map<String, String> _withFlag(Map<String, String> f, String yes, String no, bool? on) {
  final next = {...f}
    ..remove(yes)
    ..remove(no);
  if (on != null) next[on ? yes : no] = 'true';
  return next;
}

/// The cloud's filters (by the server's names) as the web's panel.
class CloudFilterPanel extends StatelessWidget {
  const CloudFilterPanel({super.key, required this.filters, required this.onChanged, this.footer});

  final Map<String, String> filters;
  final ValueChanged<Map<String, String>> onChanged;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final f = filters;
    void set(String key, String? value) {
      final next = {...f}..remove(key);
      if (value != null && value.trim().isNotEmpty) next[key] = value.trim();
      onChanged(next);
    }

    final type = f['type'];
    final timed = type == null || type == 'Video' || type == 'Audio';
    final pictured = type == null || type == 'Video' || type == 'Image';
    return FilterPanelFrame(
      onReset: () => onChanged({'type': ?type}),
      footer: footer,
      sections: [
        FilterSection(
          'cloud-created',
          l10n.filterDateCreated,
          f.containsKey('create_date_min'),
          FilterOptions<int>(
            value: _datePreset(f),
            options: [
              (1, l10n.filterToday),
              (7, l10n.filterLast7Days),
              (30, l10n.filterLast30Days),
              (365, l10n.filterThisYearShort),
            ],
            onChanged: (d) => onChanged(_withDates(f, d)),
          ),
        ),
        if (timed)
          FilterSection(
            'cloud-duration',
            l10n.filterDuration,
            _durationOf(f) != null,
            FilterOptions<String>(
              value: _durationOf(f),
              options: [
                (_durations[0], l10n.filterUnder1Min),
                (_durations[1], l10n.filter1To10Min),
                (_durations[2], l10n.filter10To60Min),
                (_durations[3], l10n.filterOver1Hour),
              ],
              onChanged: (r) => onChanged(_withDuration(f, r)),
            ),
          ),
        if (pictured)
          FilterSection(
            'cloud-resolution',
            l10n.filterResolution,
            f.containsKey('width_min'),
            FilterChoices(
              value: f['width_min'],
              options: const [('3840', 'UHD'), ('1920', 'FHD'), ('1280', 'HD')],
              onChanged: (v) => set('width_min', v),
            ),
          ),
        FilterSection(
          'cloud-words',
          l10n.filterWords,
          f.containsKey('tag') || f.containsKey('description'),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilterTextField(label: l10n.filterTag, value: f['tag'], onChanged: (v) => set('tag', v)),
              const SizedBox(height: Gap.sm),
              FilterTextField(
                label: l10n.filterDescription,
                value: f['description'],
                onChanged: (v) => set('description', v),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.filterWordsHint,
                style: TextStyle(color: context.mam.fgFaint, fontSize: MamType.xs),
              ),
            ],
          ),
        ),
        FilterSection(
          'cloud-state',
          l10n.filterMediaState,
          _flag(f, 'has_proxy', 'doesnt_has_proxy') != null ||
              _flag(f, 'has_thumbnail', 'doesnt_has_thumbnail') != null,
          Column(
            children: [
              if (timed)
                FilterTriState(
                  label: l10n.filterHasProxy,
                  value: _flag(f, 'has_proxy', 'doesnt_has_proxy'),
                  onChanged: (v) => onChanged(_withFlag(f, 'has_proxy', 'doesnt_has_proxy', v)),
                ),
              FilterTriState(
                label: l10n.filterHasThumbnail,
                value: _flag(f, 'has_thumbnail', 'doesnt_has_thumbnail'),
                onChanged: (v) => onChanged(_withFlag(f, 'has_thumbnail', 'doesnt_has_thumbnail', v)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Filters, the active ones as chips that remove them, Clear all; a note when the words
/// only match names.
class _CloudFilterBar extends StatelessWidget {
  const _CloudFilterBar({
    required this.filters,
    required this.words,
    required this.docked,
    required this.onFilters,
    required this.onChanged,
  });

  final Map<String, String> filters;
  final String words;
  final bool docked;
  final VoidCallback onFilters;
  final ValueChanged<Map<String, String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final f = filters;
    String yesNo(bool on) => on ? l10n.filterYes : l10n.filterNo;
    final chips = <(String, String, Map<String, String>)>[
      if (f.containsKey('create_date_min'))
        (
          l10n.filterDateCreated,
          switch (_datePreset(f)) {
            1 => l10n.filterToday,
            7 => l10n.filterLast7Days,
            30 => l10n.filterLast30Days,
            365 => l10n.filterThisYearShort,
            _ => '${f['create_date_min']!.split('T').first} – ${(f['create_date_max'] ?? '').split('T').first}',
          },
          _withDates(f, null),
        ),
      if (_durationOf(f) case final d?)
        (
          l10n.filterDuration,
          switch (d) {
            '-60' => l10n.filterUnder1Min,
            '60-600' => l10n.filter1To10Min,
            '600-3600' => l10n.filter10To60Min,
            '3600-' => l10n.filterOver1Hour,
            _ => d,
          },
          _withDuration(f, null),
        ),
      if (f['width_min'] case final w?)
        (
          l10n.filterResolution,
          switch (w) {
            '3840' => 'UHD',
            '1920' => 'FHD',
            '1280' => 'HD',
            _ => '≥ $w px',
          },
          {...f}..remove('width_min'),
        ),
      if (f['tag'] case final t?) (l10n.filterTag, t, {...f}..remove('tag')),
      if (f['description'] case final d?) (l10n.filterDescription, d, {...f}..remove('description')),
      if (_flag(f, 'has_proxy', 'doesnt_has_proxy') case final on?)
        (l10n.filterHasProxy, yesNo(on), _withFlag(f, 'has_proxy', 'doesnt_has_proxy', null)),
      if (_flag(f, 'has_thumbnail', 'doesnt_has_thumbnail') case final on?)
        (l10n.filterHasThumbnail, yesNo(on), _withFlag(f, 'has_thumbnail', 'doesnt_has_thumbnail', null)),
      // Others (from an older filter dialog): by the server's name.
      for (final e in f.entries)
        if (!const {
          'type',
          'create_date_min',
          'create_date_max',
          'duration_min',
          'duration_max',
          'width_min',
          'tag',
          'description',
          'has_proxy',
          'doesnt_has_proxy',
          'has_thumbnail',
          'doesnt_has_thumbnail',
        }.contains(e.key))
          (e.key, e.value, {...f}..remove(e.key)),
    ];
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: EdgeInsets.fromLTRB(context.gutter - Gap.xs, 6, context.gutter - Gap.xs, 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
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
          for (final (label, value, without) in chips)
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
                    onTap: () => onChanged(without),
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
              onPressed: () => onChanged({'type': ?f['type']}),
            ),
          if (words.isNotEmpty && f.isNotEmpty)
            Tooltip(
              message: l10n.cloudSearchTextNamesTip,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.info, size: 13, color: c.fgFaint),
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
    );
  }
}
