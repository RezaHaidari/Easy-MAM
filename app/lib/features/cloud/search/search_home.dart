import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/ui/ui.dart';
import '../../library/library_controller.dart';
import '../cloud_account.dart';
import '../../library/media_import.dart' show pickMedia;
import '../cloud_actions.dart' show uploadPickToCloud;
import '../cloud_favorites.dart';
import '../cloud_search.dart';
import '../cloud_search_page.dart' show CloudAssetCard, CloudTextSearch, searchFiltersOpenProvider;
import '../widgets/cloud_widgets.dart';
import 'omnibox.dart';
import 'search_library.dart';

/// The start page's layouts (Settings and the switcher on the page).
enum HomeLayout { search, classic, desk, focus, newsroom }

String homeLayoutLabel(AppLocalizations l, HomeLayout h) => switch (h) {
  HomeLayout.search => l.searchHomeAdvanced,
  HomeLayout.classic => l.searchHomeClassic,
  HomeLayout.desk => l.searchHomeDesk,
  HomeLayout.focus => l.searchHomeFocus,
  HomeLayout.newsroom => l.searchHomeNewsroom,
};

String homeLayoutHint(AppLocalizations l, HomeLayout h) => switch (h) {
  HomeLayout.search => l.searchHomeAdvancedHint,
  HomeLayout.classic => l.searchHomeClassicHint,
  HomeLayout.desk => l.searchHomeDeskHint,
  HomeLayout.focus => l.searchHomeFocusHint,
  HomeLayout.newsroom => l.searchHomeNewsroomHint,
};

final homeLayoutProvider = NotifierProvider<HomeLayoutStore, HomeLayout>(HomeLayoutStore.new);

class HomeLayoutStore extends Notifier<HomeLayout> {
  static const key = 'home.layout';

  @override
  HomeLayout build() {
    final saved = ref.read(libraryProvider).store.readPref(key);
    // As the web: straight on the search page until another start page is chosen.
    return HomeLayout.values.where((h) => h.name == saved).firstOrNull ?? HomeLayout.search;
  }

  void set(HomeLayout layout) {
    state = layout;
    ref.read(libraryProvider).store.writePref(key, layout.name);
  }
}

/// Folders pinned to the start page (per project).
final pinnedFoldersProvider = NotifierProvider<PinnedFolders, List<(int, String)>>(PinnedFolders.new);

class PinnedFolders extends Notifier<List<(int, String)>> {
  String? get _key {
    final project = ref.read(cloudAccountProvider).project;
    return project == null ? null : 'folders.pinned@${ref.read(cloudClientProvider).server}#${project.id}';
  }

  @override
  List<(int, String)> build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    final key = _key;
    if (key == null) return const [];
    final raw = ref.read(libraryProvider).store.readPref(key);
    return [
      if (raw is List)
        for (final f in raw)
          if (f is Map && f['id_bin'] is int) (f['id_bin'] as int, '${f['name'] ?? ''}'),
    ];
  }

  bool has(int id) => state.any((f) => f.$1 == id);

  void toggle(int id, String name) {
    state = has(id) ? state.where((f) => f.$1 != id).toList() : [...state, (id, name)];
    final key = _key;
    if (key != null) {
      ref.read(libraryProvider).store.writePref(key, [
        for (final (id, name) in state) {'id_bin': id, 'name': name},
      ]);
    }
  }
}

final _rootFoldersProvider = FutureProvider<List<CloudBin>>((ref) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  return ref.read(cloudApiProvider).bins();
});

/// A search of a few fields.
SearchState quickSearch({
  MediaTab type = MediaTab.all,
  String? created,
  SortKey sort = SortKey.relevance,
  List<String> has = const [],
  ViewMode? view,
}) => SearchState(type: type, created: created, sort: sort, has: has, view: view);

/// How many a search finds (null: not known yet).
int? _count(WidgetRef ref, SearchState s) => ref.watch(searchCountProvider(s.requestKey)).value;
bool _countKnown(WidgetRef ref, SearchState s) => ref.watch(searchCountProvider(s.requestKey)).hasValue;

void _openSearch(BuildContext context, WidgetRef ref, SearchState s) {
  unawaited(ref.read(cloudSearchProvider.notifier).go(s));
  context.go('/search');
}

String relativeAge(AppLocalizations l, DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return l.searchJustNow;
  if (d.inHours < 1) return l.searchMinutesAgo(d.inMinutes);
  if (d.inDays < 1) return l.searchHoursAgo(d.inHours);
  if (d.inDays < 30) return l.searchDaysAgo(d.inDays);
  return ymd(at.toLocal());
}

const _typeTabs = [MediaTab.video, MediaTab.image, MediaTab.audio, MediaTab.document];

IconData typeIcon(MediaTab t) => switch (t) {
  MediaTab.video => LucideIcons.film,
  MediaTab.image => LucideIcons.image,
  MediaTab.audio => LucideIcons.music,
  MediaTab.document => LucideIcons.fileText,
  MediaTab.graphics => LucideIcons.layers,
  MediaTab.caption => LucideIcons.subtitles,
  MediaTab.all => LucideIcons.search,
};

Color typeColor(BuildContext context, MediaTab t) {
  final c = context.mam;
  return switch (t) {
    MediaTab.video => c.typeVideo,
    MediaTab.image => c.typeImage,
    MediaTab.audio => c.typeAudio,
    MediaTab.document => c.typeDoc,
    MediaTab.graphics => c.typeCg,
    MediaTab.caption => c.typeCaption,
    MediaTab.all => c.fgFaint,
  };
}

String _photosLabel(AppLocalizations l, MediaTab t) => switch (t) {
  MediaTab.image => l.searchPhotos,
  _ => t.label(l),
};

/// The start page in the layout chosen (classic by default).
class SearchHome extends ConsumerWidget {
  const SearchHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(homeLayoutProvider)) {
    HomeLayout.search => const CloudTextSearch(),
    HomeLayout.desk => const _DeskHome(),
    HomeLayout.focus => const _FocusHome(),
    HomeLayout.newsroom => const _NewsroomHome(),
    HomeLayout.classic => const _ClassicHome(),
  };
}

/// Classic: one large search box with the media types, a way into the advanced search and the
/// last searches; then folders and saved searches, recent work and the newest media.
class _ClassicHome extends StatelessWidget {
  const _ClassicHome();

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final width = MediaQuery.sizeOf(context).width;
    final pad = width >= 1024 ? 32.0 : (width >= 768 ? 24.0 : 16.0);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: c.surface1,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Stack(
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1152),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(width >= 768 ? 24 : 16, 48, width >= 768 ? 24 : 16, 28),
                      child: const HeroSearch(autofocus: true),
                    ),
                  ),
                ),
                const Positioned(right: 12, top: 8, child: HomeLayoutSwitch()),
              ],
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1920),
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 32, pad, 56),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (width >= 1280)
                      const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _FoldersSection()),
                          SizedBox(width: 40),
                          Expanded(child: _SavedSearchesSection()),
                        ],
                      )
                    else ...const [_FoldersSection(), SizedBox(height: 40), _SavedSearchesSection()],
                    const SizedBox(height: 40),
                    const _YourMediaSection(),
                    const SizedBox(height: 40),
                    const _NewArrivalsSection(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The start page's search: the large box, the media type, the way into the advanced search
/// (the search page with its filter panel), and the recent searches as chips. While it is on
/// screen the toolbar's search box steps aside.
class HeroSearch extends ConsumerStatefulWidget {
  const HeroSearch({super.key, this.autofocus = false, this.showRecent = true});
  final bool autofocus;
  final bool showRecent;

  @override
  ConsumerState<HeroSearch> createState() => _HeroSearchState();
}

class _HeroSearchState extends ConsumerState<HeroSearch> {
  final _text = TextEditingController();
  var _type = MediaTab.all;
  late final HeroSearchShown _shown = ref.read(heroSearchShownProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _shown.set(true));
  }

  @override
  void dispose() {
    _text.dispose();
    // (After this frame: providers cannot change while the tree is torn down.)
    final shown = _shown;
    unawaited(Future.microtask(() => shown.set(false)));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    // A media type the library has nothing of is not offered (shown until its count is known).
    final types = [
      MediaTab.all,
      for (final t in _typeTabs)
        if (_count(ref, quickSearch(type: t)) != 0) t,
    ];
    final type = types.contains(_type) ? _type : MediaTab.all;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Omnibox(
          hero: true,
          controller: _text,
          autofocus: widget.autofocus,
          base: () => SearchState(type: type),
          placeholder: l10n.searchHeroPlaceholder,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Semantics(
              label: l10n.searchMediaType,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in types)
                    _TypePill(
                      label: t == MediaTab.all ? l10n.searchEverything : _photosLabel(l10n, t),
                      icon: t == MediaTab.all ? null : typeIcon(t),
                      color: typeColor(context, t),
                      on: type == t,
                      onTap: () => setState(() => _type = t),
                    ),
                ],
              ),
            ),
            _OutlineButton(
              onTap: () {
                ref.read(searchFiltersOpenProvider.notifier).set(true);
                _openSearch(context, ref, applyTokens(SearchState(type: type), _text.text));
              },
              children: [
                Icon(LucideIcons.slidersHorizontal, size: 14, color: c.accent),
                const SizedBox(width: 6),
                Text(
                  l10n.searchAdvancedSearch,
                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                ),
                const SizedBox(width: 6),
                Icon(LucideIcons.arrowRight, size: 14, color: c.fgFaint),
              ],
            ),
          ],
        ),
        if (widget.showRecent) const _RecentSearches(),
      ],
    );
  }
}

class _TypePill extends StatefulWidget {
  const _TypePill({
    required this.label,
    required this.icon,
    required this.color,
    required this.on,
    required this.onTap,
  });
  final String label;
  final IconData? icon;
  final Color color;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_TypePill> createState() => _TypePillState();
}

class _TypePillState extends State<_TypePill> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      button: true,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: on ? c.accent.withValues(alpha: 0.15) : null,
              borderRadius: BorderRadius.circular(MamRadius.capsule),
              border: Border.all(color: on ? c.accent : (_hover ? c.fgFaint : c.lineStrong)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 14, color: on ? widget.color : c.fgFaint),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: MamType.sm,
                    fontWeight: on ? FontWeight.w500 : FontWeight.w400,
                    color: on || _hover ? c.fg : c.fgMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OutlineButton extends StatefulWidget {
  const _OutlineButton({required this.onTap, required this.children});
  final VoidCallback onTap;
  final List<Widget> children;

  @override
  State<_OutlineButton> createState() => _OutlineButtonState();
}

class _OutlineButtonState extends State<_OutlineButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _hover ? c.surface4 : c.surface2,
            borderRadius: BorderRadius.circular(MamRadius.control),
            border: Border.all(color: _hover ? c.fgFaint : c.lineStrong),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: widget.children),
        ),
      ),
    );
  }
}

/// The last searches as one-click chips; each can be removed on its own.
class _RecentSearches extends ConsumerWidget {
  const _RecentSearches();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final recent = ref.watch(searchLibraryProvider.select((s) => s.recent));
    if (recent.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.history, size: 14, color: c.fgFaint),
                const SizedBox(width: 4),
                Text(
                  l10n.searchRecent,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
              ],
            ),
          ),
          for (final q in recent.take(6)) _RecentChip(query: q),
        ],
      ),
    );
  }
}

String _recentLabel(BuildContext context, WidgetRef ref, SearchState s) {
  final l10n = context.l10n;
  final words = summarizeSearch(l10n, s.copyWith(bin: null));
  if (s.bin == null) return words;
  final folder = ref.watch(searchFolderNameProvider(s.bin!)).value ?? '#${s.bin}';
  return '$words · ${l10n.searchInFolder(folder)}';
}

class _RecentChip extends ConsumerStatefulWidget {
  const _RecentChip({required this.query});
  final String query;

  @override
  ConsumerState<_RecentChip> createState() => _RecentChipState();
}

class _RecentChipState extends ConsumerState<_RecentChip> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final s = SearchState.parse(widget.query);
    final label = _recentLabel(context, ref, s);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        height: 28,
        constraints: const BoxConstraints(maxWidth: 288),
        decoration: BoxDecoration(
          color: c.surface2,
          borderRadius: BorderRadius.circular(MamRadius.capsule),
          border: Border.all(color: _hover ? c.lineStrong : c.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: GestureDetector(
                onTap: () => _openSearch(context, ref, s),
                child: Tooltip(
                  message: label,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10, right: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(typeIcon(s.type), size: 14, color: typeColor(context, s.type)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.sm, color: _hover ? c.fg : c.fgMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Opacity(
              opacity: _hover ? 1 : 0,
              child: Tooltip(
                message: l10n.searchRemoveRecent(label),
                child: GestureDetector(
                  onTap: () => ref.read(searchLibraryProvider.notifier).forget(widget.query),
                  child: Container(
                    width: 20,
                    height: 20,
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(color: c.surface4, shape: BoxShape.circle),
                    child: Icon(LucideIcons.x, size: 12, color: c.fgFaint),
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

/// A start-page section: its title (or tabs), then its action at the end, then the content.
class _Section extends StatelessWidget {
  const _Section({this.title, this.tabs, this.action, required this.child});
  final String? title;
  final Widget? tabs;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final heading = title == null
                ? null
                : Text(
                    title!,
                    style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                  );
            // Narrow: title, tabs and action wrap (the web's flex-wrap).
            if (box.maxWidth < 600) {
              return Wrap(
                spacing: 20,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [?heading, ?tabs, ?action],
              );
            }
            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Row(
                children: [
                  if (heading != null) ...[heading, const SizedBox(width: 20)],
                  if (tabs != null) Flexible(child: tabs!),
                  const Spacer(),
                  ?action,
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}

/// Underlined tabs inside a section header.
class _UnderTabs<T> extends StatelessWidget {
  const _UnderTabs({required this.value, required this.onChanged, required this.tabs});
  final T value;
  final ValueChanged<T> onChanged;
  final List<(T, String, String?)> tabs;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Wrap(
      spacing: 4,
      children: [
        for (final (id, label, count) in tabs)
          GestureDetector(
            onTap: () => onChanged(id),
            child: SizedBox(
              height: 32,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Center(
                      widthFactor: 1,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: MamType.md,
                              fontWeight: FontWeight.w500,
                              color: id == value ? c.fg : c.fgFaint,
                            ),
                          ),
                          if (count != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              count,
                              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (id == value)
                    Positioned(left: 8, right: 8, bottom: 0, child: Container(height: 2, color: c.accent)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _MoreLink extends StatelessWidget {
  const _MoreLink({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
          ),
          const SizedBox(width: 4),
          Icon(LucideIcons.arrowRight, size: 14, color: c.fgMuted),
        ],
      ),
    );
  }
}

/// A quiet one-line note where a section has nothing to show yet.
class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return CustomPaint(
      painter: _DashedBorder(color: c.line, radius: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, size: 16, color: c.fgFaint),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)).deflate(0.5));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

/// Tiles in columns of at least [min] px (auto-fill).
Widget _autoGrid(double min, double gap, List<Widget> children) => LayoutBuilder(
  builder: (context, box) {
    final cols = ((box.maxWidth + gap) / (min + gap)).floor().clamp(1, 99);
    final w = (box.maxWidth - (cols - 1) * gap) / cols;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [for (final child in children) SizedBox(width: w, child: child)],
    );
  },
);

// ---------------------------------------------------------------------------------- folders

class _FoldersSection extends ConsumerWidget {
  const _FoldersSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final pinned = ref.watch(pinnedFoldersProvider);
    final roots = ref.watch(_rootFoldersProvider);
    final pinnedIds = {for (final p in pinned) p.$1};
    final rest = (roots.value ?? const <CloudBin>[])
        .where((b) => !pinnedIds.contains(b.id))
        .take((8 - pinned.length).clamp(0, 8))
        .toList();
    if (pinned.isEmpty && (roots.hasError || (roots.hasValue && roots.value!.isEmpty))) return const SizedBox.shrink();
    Future<void> pinAnother() async {
      final picked = await pickCloudFolder(
        context,
        ref,
        title: l10n.searchPinFolderTitle,
        confirmLabel: l10n.searchPinFolder,
      );
      if (picked != null && !ref.read(pinnedFoldersProvider.notifier).has(picked.$1)) {
        ref.read(pinnedFoldersProvider.notifier).toggle(picked.$1, picked.$2);
      }
    }

    return _Section(
      title: l10n.searchFolders,
      action: _MoreLink(label: l10n.searchOpenLibrary, onTap: () => context.go('/cloud')),
      child: roots.isLoading && pinned.isEmpty
          ? const SizedBox(height: 44, child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _autoGrid(190, 8, [
                  for (final (id, name) in pinned) _FolderTile(id: id, name: name, pinned: true),
                  for (final b in rest) _FolderTile(id: b.id, name: b.name, pinned: false),
                  GestureDetector(
                    onTap: () => unawaited(pinAnother()),
                    child: CustomPaint(
                      painter: _DashedBorder(color: c.lineStrong, radius: 10),
                      child: SizedBox(
                        height: 44,
                        child: Row(
                          children: [
                            const SizedBox(width: 12),
                            Icon(LucideIcons.folderPlus, size: 16, color: c.fgMuted),
                            const SizedBox(width: 10),
                            Text(
                              l10n.searchPinAFolder,
                              style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ]),
                if (pinned.isEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.searchPinFoldersHint,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                  ),
                ],
              ],
            ),
    );
  }
}

class _FolderTile extends ConsumerStatefulWidget {
  const _FolderTile({required this.id, required this.name, required this.pinned});
  final int id;
  final String name;
  final bool pinned;

  @override
  ConsumerState<_FolderTile> createState() => _FolderTileState();
}

class _FolderTileState extends ConsumerState<_FolderTile> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => context.go('/cloud?bin=${widget.id}'),
        child: Container(
          height: 44,
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: BoxDecoration(
            color: _hover ? c.surface2 : c.surface1,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _hover ? c.lineStrong : c.line),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.folder, size: 16, color: c.warn.withValues(alpha: 0.9)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                ),
              ),
              Opacity(
                opacity: widget.pinned || _hover ? 1 : 0,
                child: Tooltip(
                  message: widget.pinned ? l10n.searchUnpin : l10n.searchPinToStart,
                  child: GestureDetector(
                    onTap: () => ref.read(pinnedFoldersProvider.notifier).toggle(widget.id, widget.name),
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: Icon(LucideIcons.pin, size: 14, color: widget.pinned ? c.accent : c.fgFaint),
                    ),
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

// --------------------------------------------------------------------------- saved searches

class _SavedSearchesSection extends ConsumerWidget {
  const _SavedSearchesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final saved = ref.watch(searchLibraryProvider.select((s) => s.saved));
    return _Section(
      title: l10n.searchSavedSearches,
      child: saved.isEmpty
          ? _Hint(icon: LucideIcons.bookmark, text: l10n.searchSavedHint)
          : _autoGrid(230, 8, [for (final s in saved.take(8)) _SavedTile(search: s)]),
    );
  }
}

class _SavedTile extends ConsumerStatefulWidget {
  const _SavedTile({required this.search});
  final SavedSearch search;

  @override
  ConsumerState<_SavedTile> createState() => _SavedTileState();
}

class _SavedTileState extends ConsumerState<_SavedTile> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final s = SearchState.parse(widget.search.query);
    final summary = summarizeSearch(l10n, s);
    return Tooltip(
      message: summary,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: () => _openSearch(context, ref, s),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _hover ? c.surface2 : c.surface1,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _hover ? c.lineStrong : c.line),
            ),
            child: Row(
              children: [
                Icon(
                  s.type == MediaTab.all ? LucideIcons.bookmark : typeIcon(s.type),
                  size: 16,
                  color: s.type == MediaTab.all ? c.accent : typeColor(context, s.type),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.search.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg, height: 1.25),
                      ),
                      Text(
                        summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1.25),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------------------- your media

final _mediaTabProvider = NotifierProvider<_MediaTab, String?>(_MediaTab.new);

class _MediaTab extends Notifier<String?> {
  @override
  String? build() => ref.read(libraryProvider).store.readPref('home.media') as String?;

  void set(String tab) {
    state = tab;
    ref.read(libraryProvider).store.writePref('home.media', tab);
  }
}

class _YourMediaSection extends ConsumerWidget {
  const _YourMediaSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final recent = ref.watch(searchLibraryProvider.select((s) => s.recentAssets));
    final favorites = ref.watch(cloudFavoritesProvider);
    if (recent.isEmpty && favorites.isEmpty) return const SizedBox.shrink();
    // Opens on the last tab used, unless that one is empty and the other is not.
    final last = ref.watch(_mediaTabProvider) ?? 'recent';
    final has = {'recent': recent.isNotEmpty, 'favorites': favorites.isNotEmpty};
    final tab = has[last]! || !has[last == 'recent' ? 'favorites' : 'recent']!
        ? last
        : (last == 'recent' ? 'favorites' : 'recent');
    final list = tab == 'recent'
        ? [for (final r in recent) (r.asset, l10n.searchOpenedWhen(relativeAge(l10n, r.openedAt)))]
        : [for (final f in favorites) (f, l10n.searchStarred)];
    return _Section(
      tabs: _UnderTabs<String>(
        value: tab,
        onChanged: ref.read(_mediaTabProvider.notifier).set,
        tabs: [
          ('recent', l10n.searchRecentlyOpened, null),
          ('favorites', l10n.searchFavoritesTab, favorites.isEmpty ? null : '${favorites.length}'),
        ],
      ),
      action: tab == 'recent'
          ? GestureDetector(
              onTap: ref.read(searchLibraryProvider.notifier).clearRecentAssets,
              child: Text(
                l10n.searchClearHistory,
                style: TextStyle(fontSize: MamType.sm, color: context.mam.fgFaint),
              ),
            )
          : _MoreLink(label: l10n.searchAllFavorites, onTap: () => context.go('/cloud/favorites')),
      child: list.isEmpty
          ? _Hint(icon: LucideIcons.star, text: tab == 'favorites' ? l10n.searchStarHint : l10n.searchOpenedHint)
          : LayoutBuilder(
              builder: (context, box) {
                const gap = 12.0;
                final cols = ((box.maxWidth + gap) / (176 + gap)).floor().clamp(1, 99);
                final w = (box.maxWidth - (cols - 1) * gap) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final (asset, age) in list.take(cols))
                      SizedBox(
                        width: w,
                        child: _MediaTile(asset: asset, when: age),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class _MediaTile extends ConsumerStatefulWidget {
  const _MediaTile({required this.asset, required this.when});
  final CloudAsset asset;
  final String when;

  @override
  ConsumerState<_MediaTile> createState() => _MediaTileState();
}

class _MediaTileState extends ConsumerState<_MediaTile> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final a = widget.asset;
    final kind = switch (a.kind) {
      CloudMediaKind.video => MediaTab.video,
      CloudMediaKind.image => MediaTab.image,
      CloudMediaKind.audio => MediaTab.audio,
      CloudMediaKind.other => MediaTab.document,
    };
    return Tooltip(
      message: a.name,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: () {
            ref.read(searchLibraryProvider.notifier).opened(a);
            unawaited(context.push('/cloud/asset/${a.id}', extra: a));
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: c.mediaBg,
                    borderRadius: BorderRadius.circular(MamRadius.control),
                    border: Border.all(color: _hover ? c.accent : c.line),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CloudThumbnail(asset: a),
                      if (a.durationSec > 0 && a.kind != CloudMediaKind.image)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(MamRadius.control),
                            ),
                            child: Text(formatClock(a.durationSec), style: MamType.mono(size: 10, color: Colors.white)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(typeIcon(kind), size: 14, color: typeColor(context, kind)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, color: c.fg),
                    ),
                  ),
                ],
              ),
              Text(
                widget.when,
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------------------ new arrivals

final _arrivalsTabProvider = NotifierProvider<_ArrivalsTab, MediaTab>(_ArrivalsTab.new);

class _ArrivalsTab extends Notifier<MediaTab> {
  @override
  MediaTab build() =>
      MediaTab.byId(ref.read(libraryProvider).store.readPref('home.arrivals') as String?) ?? MediaTab.video;

  void set(MediaTab tab) {
    state = tab;
    ref.read(libraryProvider).store.writePref('home.arrivals', tab.id);
  }
}

/// The newest media, two full rows, by type; types the library has none of are left out.
class _NewArrivalsSection extends ConsumerWidget {
  const _NewArrivalsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final available = [
      for (final t in _typeTabs)
        if (_count(ref, quickSearch(type: t)) != 0) t,
    ];
    final chosen = ref.watch(_arrivalsTabProvider);
    final tab = available.contains(chosen) ? chosen : available.firstOrNull;
    if (tab == null) {
      return _Section(
        title: l10n.searchNewArrivals,
        child: CustomPaint(
          painter: _DashedBorder(color: c.line, radius: 10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
            child: Column(
              children: [
                Text(
                  l10n.searchLibraryEmpty,
                  style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w500, color: c.fgMuted),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.searchLibraryEmptyText,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                ),
                const SizedBox(height: 12),
                MamButton.primary(
                  icon: LucideIcons.upload,
                  label: l10n.searchUploadFiles,
                  onPressed: () async {
                    final pick = await pickMedia(context);
                    if (pick.isEmpty || !context.mounted) return;
                    await uploadPickToCloud(context, ProviderScope.containerOf(context), pick);
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }
    final today = _count(ref, quickSearch(type: tab, created: 'today')) ?? 0;
    final shelf = ref.watch(searchShelfProvider(tab.apiType));
    final typeLabel = _photosLabel(l10n, tab).toLowerCase();
    final items = [...shelf.value ?? const <CloudAsset>[]]
      ..sort((a, b) => (b.created ?? DateTime(0)).compareTo(a.created ?? DateTime(0)));
    return _Section(
      title: l10n.searchNewArrivals,
      tabs: Wrap(
        spacing: 20,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (available.length > 1)
            _UnderTabs<MediaTab>(
              value: tab,
              onChanged: ref.read(_arrivalsTabProvider.notifier).set,
              tabs: [for (final t in available) (t, _photosLabel(l10n, t), null)],
            ),
          if (today > 0)
            GestureDetector(
              onTap: () => _openSearch(context, ref, quickSearch(type: tab, created: 'today', sort: SortKey.newest)),
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(MamRadius.capsule),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.searchAddedToday(today),
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      action: _MoreLink(
        label: l10n.searchSeeAllType(typeLabel),
        onTap: () => _openSearch(context, ref, quickSearch(type: tab, sort: SortKey.newest)),
      ),
      child: shelf.isLoading
          ? const SizedBox(height: 192, child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
          : shelf.hasError || items.isEmpty
          ? _Hint(icon: LucideIcons.upload, text: l10n.searchNoTypeYet(typeLabel))
          : LayoutBuilder(
              builder: (context, box) {
                const gap = 12.0;
                final cols = ((box.maxWidth + gap) / (210 + gap)).floor().clamp(1, 99);
                final w = (box.maxWidth - (cols - 1) * gap) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final a in items.take(cols * 2))
                      SizedBox(
                        width: w,
                        height: w * 9 / 16 + 62,
                        child: CloudAssetCard(asset: a),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

// ---------------------------------------------------------------------------- layout switch

/// The start page's layout picker (the same choice as in Settings).
class HomeLayoutSwitch extends ConsumerWidget {
  const HomeLayoutSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final current = ref.watch(homeLayoutProvider);
    return MamMenuButton<HomeLayout>(
      tooltip: l10n.searchStartPageLayout,
      onSelected: ref.read(homeLayoutProvider.notifier).set,
      itemBuilder: (context) => [
        PopupMenuItem<HomeLayout>(
          enabled: false,
          height: 24,
          child: Text(l10n.searchStartPageLayout, style: MamType.label(context)),
        ),
        for (final h in HomeLayout.values)
          NativeMenuItem(value: h, checked: h == current, label: homeLayoutLabel(l10n, h)),
      ],
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.layoutTemplate, size: 14, color: c.fgFaint),
            if (MediaQuery.sizeOf(context).width >= 640) ...[
              const SizedBox(width: 6),
              Text(
                homeLayoutLabel(l10n, current),
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------- other layouts

class _PaneHeader extends StatelessWidget {
  const _PaneHeader({required this.title, this.icon});
  final String title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: c.fgFaint), const SizedBox(width: 8)],
          Expanded(
            child: Text(title, style: MamType.label(context).copyWith(color: c.fgMuted)),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({required this.onTap, required this.child, this.height = 28});
  final VoidCallback onTap;
  final Widget child;
  final double height;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  var _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: Container(
        height: widget.height,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        color: _hover ? context.mam.surface4 : null,
        child: widget.child,
      ),
    ),
  );
}

class _RecentSearchRows extends ConsumerWidget {
  const _RecentSearchRows({this.limit = 8});
  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final recent = ref.watch(searchLibraryProvider.select((s) => s.recent));
    if (recent.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          l10n.searchYourSearchesHere,
          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final q in recent.take(limit))
          Builder(
            builder: (context) {
              final s = SearchState.parse(q);
              return _Row(
                onTap: () => _openSearch(context, ref, s),
                child: Row(
                  children: [
                    Icon(typeIcon(s.type), size: 14, color: typeColor(context, s.type)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _recentLabel(context, ref, s),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => ref.read(searchLibraryProvider.notifier).forget(q),
                      child: Icon(LucideIcons.x, size: 14, color: c.fgFaint),
                    ),
                  ],
                ),
              );
            },
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: GestureDetector(
            onTap: ref.read(searchLibraryProvider.notifier).clearRecent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                l10n.searchClearRecent,
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SavedSearchRows extends ConsumerWidget {
  const _SavedSearchRows({this.limit = 8});
  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final saved = ref.watch(searchLibraryProvider.select((s) => s.saved));
    if (saved.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          l10n.searchSaveFromResults,
          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in saved.take(limit))
          _Row(
            onTap: () => _openSearch(context, ref, SearchState.parse(s.query)),
            child: Row(
              children: [
                Icon(LucideIcons.bookmark, size: 14, color: c.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ContinueRows extends ConsumerWidget {
  const _ContinueRows({this.limit = 8});
  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final recent = ref.watch(searchLibraryProvider.select((s) => s.recentAssets));
    if (recent.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          l10n.searchOpenedHint,
          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in recent.take(limit))
          _Row(
            height: 54,
            onTap: () => unawaited(context.push('/cloud/asset/${r.asset.id}', extra: r.asset)),
            child: Row(
              children: [
                SizedBox(
                  width: 80,
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(MamRadius.control),
                      child: CloudThumbnail(asset: r.asset),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.asset.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, color: c.fg),
                      ),
                      Text(
                        relativeAge(l10n, r.openedAt),
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Desk: three panes like a desktop app: shortcuts and searches, the latest media, recent work.
class _DeskHome extends ConsumerStatefulWidget {
  const _DeskHome();

  @override
  ConsumerState<_DeskHome> createState() => _DeskHomeState();
}

class _DeskHomeState extends ConsumerState<_DeskHome> {
  var _tab = MediaTab.video;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final width = MediaQuery.sizeOf(context).width;
    final shelf = ref.watch(searchShelfProvider(_tab.apiType));
    final noProxy = quickSearch(type: MediaTab.video, has: const ['no-proxy']);
    final today = quickSearch(created: 'today', sort: SortKey.newest);
    Widget count(SearchState s, {bool warn = false}) {
      final n = _count(ref, s);
      return Text(
        !_countKnown(ref, s) ? '…' : (n == null ? '—' : '$n'),
        style: MamType.mono(
          size: MamType.xs,
          color: warn && (n ?? 0) > 0 ? c.warn : c.fgFaint,
          weight: warn && (n ?? 0) > 0 ? FontWeight.w600 : null,
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (width >= 768)
          Container(
            width: 256,
            decoration: BoxDecoration(
              color: c.surface1,
              border: Border(right: BorderSide(color: c.line)),
            ),
            child: ListView(
              children: [
                _PaneHeader(title: l10n.searchByType),
                const SizedBox(height: 4),
                for (final t in _typeTabs)
                  _Row(
                    height: 32,
                    onTap: () => _openSearch(context, ref, quickSearch(type: t)),
                    child: Row(
                      children: [
                        Icon(typeIcon(t), size: 16, color: typeColor(context, t)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _photosLabel(l10n, t),
                            style: TextStyle(fontSize: MamType.sm, color: c.fg),
                          ),
                        ),
                        count(quickSearch(type: t)),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                _PaneHeader(title: l10n.searchSavedSearches, icon: LucideIcons.bookmark),
                const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: _SavedSearchRows()),
                _PaneHeader(title: l10n.searchRecentSearches, icon: LucideIcons.clock),
                const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: _RecentSearchRows()),
                _PaneHeader(title: l10n.searchNeedsAttention, icon: LucideIcons.alertTriangle),
                const SizedBox(height: 4),
                _Row(
                  height: 32,
                  onTap: () => _openSearch(context, ref, noProxy),
                  child: Row(
                    children: [
                      Icon(LucideIcons.film, size: 16, color: c.warn),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.searchVideoWithoutProxy,
                          style: TextStyle(fontSize: MamType.sm, color: c.fg),
                        ),
                      ),
                      count(noProxy, warn: true),
                    ],
                  ),
                ),
                _Row(
                  height: 32,
                  onTap: () => _openSearch(context, ref, today),
                  child: Row(
                    children: [
                      Icon(LucideIcons.calendarClock, size: 16, color: c.fgFaint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.searchAddedTodayLabel,
                          style: TextStyle(fontSize: MamType.sm, color: c.fg),
                        ),
                      ),
                      count(today),
                    ],
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 44,
                padding: EdgeInsets.symmetric(horizontal: width >= 768 ? 16 : 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  children: [
                    Text(
                      l10n.searchLatestInLibrary,
                      style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                    ),
                    const SizedBox(width: 12),
                    MamSegmented<MediaTab>(
                      dense: true,
                      segments: [for (final t in _typeTabs) MamSegment(value: t, label: _photosLabel(l10n, t))],
                      selected: _tab,
                      onChanged: (t) => setState(() => _tab = t),
                    ),
                    const Spacer(),
                    _MoreLink(
                      label: l10n.searchSeeAll,
                      onTap: () => _openSearch(context, ref, quickSearch(type: _tab, sort: SortKey.newest)),
                    ),
                    const HomeLayoutSwitch(),
                  ],
                ),
              ),
              Expanded(
                child: shelf.isLoading
                    ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                    : (shelf.value ?? const []).isEmpty
                    ? Center(
                        child: Text(
                          l10n.searchNothingHereYet,
                          style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: EdgeInsets.all(width >= 768 ? 16 : 12),
                        child: LayoutBuilder(
                          builder: (context, box) {
                            const gap = 12.0;
                            final cols = ((box.maxWidth + gap) / (190 + gap)).floor().clamp(1, 99);
                            final w = (box.maxWidth - (cols - 1) * gap) / cols;
                            return Wrap(
                              spacing: gap,
                              runSpacing: gap,
                              children: [
                                for (final a in shelf.value!.take(24))
                                  SizedBox(
                                    width: w,
                                    height: w * 9 / 16 + 62,
                                    child: CloudAssetCard(asset: a),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
        if (width >= 1280)
          Container(
            width: 288,
            decoration: BoxDecoration(
              color: c.surface1,
              border: Border(left: BorderSide(color: c.line)),
            ),
            child: ListView(
              children: [
                _PaneHeader(title: l10n.searchContinue, icon: LucideIcons.clock),
                const _ContinueRows(limit: 12),
              ],
            ),
          ),
      ],
    );
  }
}

/// Focus: one large search box, then recent and saved searches and recent work. Quiet.
class _FocusHome extends ConsumerWidget {
  const _FocusHome();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final project = ref.watch(cloudAccountProvider.select((s) => s.project?.name));
    final recent = ref.watch(searchLibraryProvider.select((s) => s.recentAssets));
    final wide = MediaQuery.sizeOf(context).width >= 768;
    Widget pane(String title, IconData icon, Widget body) => Container(
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PaneHeader(title: title, icon: icon),
          Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: body),
        ],
      ),
    );
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 768),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, MediaQuery.sizeOf(context).height * 0.09, 16, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.searchWhatLookingFor,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -0.5, color: c.fg),
                ),
                const SizedBox(height: 6),
                Text(
                  project == null ? l10n.searchTheMediaLibrary : l10n.searchSearchingProject(project),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                ),
                const SizedBox(height: 32),
                const HeroSearch(autofocus: true, showRecent: false),
                const SizedBox(height: 32),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: pane(l10n.searchRecentSearches, LucideIcons.clock, const _RecentSearchRows(limit: 6)),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: pane(l10n.searchSavedSearches, LucideIcons.bookmark, const _SavedSearchRows(limit: 6)),
                      ),
                    ],
                  )
                else ...[
                  pane(l10n.searchRecentSearches, LucideIcons.clock, const _RecentSearchRows(limit: 6)),
                  const SizedBox(height: 16),
                  pane(l10n.searchSavedSearches, LucideIcons.bookmark, const _SavedSearchRows(limit: 6)),
                ],
                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Icon(LucideIcons.clock, size: 14, color: c.fgFaint),
                      const SizedBox(width: 8),
                      Text(l10n.searchContinue, style: MamType.label(context).copyWith(color: c.fgMuted)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, box) {
                      final cols = box.maxWidth >= 640 ? 6 : 3;
                      final w = (box.maxWidth - (cols - 1) * 12) / cols;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final r in recent.take(6))
                            SizedBox(
                              width: w,
                              child: _MediaTile(asset: r.asset, when: ''),
                            ),
                        ],
                      );
                    },
                  ),
                ],
                const SizedBox(height: 32),
                const Center(child: HomeLayoutSwitch()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Newsroom: today's numbers, then a dense list of this week's ingest and a side column.
class _NewsroomHome extends ConsumerStatefulWidget {
  const _NewsroomHome();

  @override
  ConsumerState<_NewsroomHome> createState() => _NewsroomHomeState();
}

final _latestProvider = FutureProvider.family<List<CloudAsset>, MediaTab>((ref, type) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  final plan = planSearch(SearchState(type: type, created: '7d'));
  final page = await runSearchPlan(ref.read(cloudApiProvider), plan, 0, 100);
  return [...page?.items ?? const <CloudAsset>[]]
    ..sort((a, b) => (b.created ?? DateTime(0)).compareTo(a.created ?? DateTime(0)));
});

class _NewsroomHomeState extends ConsumerState<_NewsroomHome> {
  var _type = MediaTab.all;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final width = MediaQuery.sizeOf(context).width;
    final latest = ref.watch(_latestProvider(_type));
    Widget tile(String label, IconData icon, SearchState s, {bool warn = false}) {
      final n = _count(ref, s);
      final hot = warn && (n ?? 0) > 0;
      return GestureDetector(
        onTap: () => _openSearch(context, ref, s),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: c.surface1,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: hot ? c.warn.withValues(alpha: 0.5) : c.line),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: hot ? c.warn : c.fgFaint),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                    ),
                    Text(
                      !_countKnown(ref, s) ? '…' : (n == null ? '—' : '$n'),
                      style: MamType.mono(size: 20, weight: FontWeight.w600, color: hot ? c.warn : c.fg),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final tiles = [
      tile(l10n.searchAddedTodayLabel, LucideIcons.calendarClock, quickSearch(created: 'today', sort: SortKey.newest)),
      tile(
        l10n.searchVideoToday,
        LucideIcons.film,
        quickSearch(type: MediaTab.video, created: 'today', sort: SortKey.newest),
      ),
      tile(
        l10n.searchPhotosToday,
        LucideIcons.image,
        quickSearch(type: MediaTab.image, created: 'today', sort: SortKey.newest),
      ),
      tile(
        l10n.searchVideoWithoutProxy,
        LucideIcons.film,
        quickSearch(type: MediaTab.video, has: const ['no-proxy']),
        warn: true,
      ),
    ];
    final cols = width >= 1024 ? 4 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: width >= 768 ? 16 : 12, vertical: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.searchTodaysDesk,
                      style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                    ),
                    Text(
                      MaterialLocalizations.of(context).formatFullDate(DateTime.now()),
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ],
                ),
              ),
              const HomeLayoutSwitch(),
            ],
          ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(width >= 768 ? 16 : 12, 12, width >= 768 ? 16 : 12, 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final w = (box.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final t in tiles) SizedBox(width: w, child: t)],
              );
            },
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 40,
                      padding: EdgeInsets.symmetric(horizontal: width >= 768 ? 16 : 12),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: c.line)),
                      ),
                      child: Row(
                        children: [
                          Text(l10n.searchLatestIngest, style: MamType.label(context).copyWith(color: c.fgMuted)),
                          const SizedBox(width: 12),
                          MamSegmented<MediaTab>(
                            dense: true,
                            segments: [
                              MamSegment(value: MediaTab.all, label: l10n.filterAll),
                              for (final t in _typeTabs) MamSegment(value: t, label: _photosLabel(l10n, t)),
                            ],
                            selected: _type,
                            onChanged: (t) => setState(() => _type = t),
                          ),
                          const Spacer(),
                          _MoreLink(
                            label: l10n.searchOpenAsSearch,
                            onTap: () => _openSearch(
                              context,
                              ref,
                              quickSearch(type: _type, created: '7d', sort: SortKey.newest, view: ViewMode.list),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: latest.isLoading
                          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                          : (latest.value ?? const []).isEmpty
                          ? Center(
                              child: Text(
                                l10n.searchNothingIngested,
                                style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                              ),
                            )
                          : ListView.builder(
                              itemCount: latest.value!.length,
                              itemBuilder: (context, i) {
                                final a = latest.value![i];
                                return _Row(
                                  height: 38,
                                  onTap: () => unawaited(context.push('/cloud/asset/${a.id}', extra: a)),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 48,
                                        child: AspectRatio(
                                          aspectRatio: 16 / 9,
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(4),
                                            child: CloudThumbnail(asset: a, width: 160),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          a.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: MamType.sm, color: c.fg),
                                        ),
                                      ),
                                      if (a.durationSec > 0)
                                        Text(formatClock(a.durationSec), style: MamType.mono(color: c.fgMuted)),
                                      const SizedBox(width: 16),
                                      SizedBox(
                                        width: 90,
                                        child: Text(
                                          a.created == null ? '' : relativeAge(l10n, a.created!),
                                          textAlign: TextAlign.end,
                                          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              if (width >= 1024)
                Container(
                  width: 288,
                  decoration: BoxDecoration(
                    color: c.surface1,
                    border: Border(left: BorderSide(color: c.line)),
                  ),
                  child: ListView(
                    children: [
                      _PaneHeader(title: l10n.searchSavedSearches, icon: LucideIcons.bookmark),
                      const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: _SavedSearchRows(limit: 6)),
                      _PaneHeader(title: l10n.searchRecentSearches, icon: LucideIcons.clock),
                      const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: _RecentSearchRows(limit: 6)),
                      _PaneHeader(title: l10n.searchContinue, icon: LucideIcons.layoutGrid),
                      const _ContinueRows(limit: 6),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
