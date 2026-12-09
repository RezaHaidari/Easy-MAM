import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_people.dart';
import '../../data/cloud/cloud_client.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/ui/results/result_asset.dart' show formatDateTime;
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_capabilities.dart';
import 'face_data.dart';
import 'face_widgets.dart';
import 'photo_search.dart';
import 'tool_icons.dart';

/// Face recognition's people (`/people`): everyone by name (unknown people too), the faces
/// still to identify, and the media to analyse (`components/face/people-page.tsx`). Shown only
/// where the server has face recognition. `/people?id=7` is one person; `?view=identify` and
/// `?view=analyse` the other views.
class PeoplePage extends ConsumerStatefulWidget {
  const PeoplePage({super.key});

  @override
  ConsumerState<PeoplePage> createState() => _PeoplePageState();
}

enum PeopleView { people, identify, analyse }

/// Person cards seen in any list (there is no single-card endpoint).
final _knownPersons = <int, FacePerson>{};

class _PeoplePageState extends ConsumerState<PeoplePage> {
  bool _checked = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // The availability probe answers once per session; give it a moment before saying "not here".
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _checked = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final available = ref.watch(faceAvailableProvider).value ?? false;
    if (!available) {
      return _checked
          ? PaneMessage(icon: LucideIcons.scanFace, title: l.pplNotAvailable, body: l.pplNotAvailableBody)
          : const MamLoading();
    }
    final params = GoRouterState.of(context).uri.queryParameters;
    final id = int.tryParse(params['id'] ?? '') ?? 0;
    if (id > 0) return PersonView(key: ValueKey(id), id: id);
    final view = switch (params['view']) {
      'identify' => PeopleView.identify,
      'analyse' => PeopleView.analyse,
      _ => PeopleView.people,
    };
    return _Directory(view: view);
  }
}

/// The page column: centred, at most 1200 wide, 16 / 32 side padding, 24 top and bottom.
class _PageColumn extends StatelessWidget {
  const _PageColumn({required this.children, this.controller});
  final List<Widget> children;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 768;
    // Phone-narrow: less air around and between the parts.
    final narrow = isNarrowPhone(context);
    return SingleChildScrollView(
      controller: controller,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16, vertical: narrow ? 14 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, c) in children.indexed) ...[if (i > 0) SizedBox(height: narrow ? 12 : 20), c],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A pane message in the page's flow (the web's `min-h-32` panes).
Widget _pane(Widget child) => SizedBox(height: 128, child: child);

/// The end of the page came into view (loads the next page of people).
class _NearEnd extends ChangeNotifier {
  void fire() => notifyListeners();
}

class _Directory extends ConsumerStatefulWidget {
  const _Directory({required this.view});
  final PeopleView view;

  @override
  ConsumerState<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends ConsumerState<_Directory> {
  final _scroll = ScrollController();
  final _nearEnd = _NearEnd();
  late final _unassigned = Fetch<Paged<FaceCard>>(_loadBadge)..addListener(_changed);
  bool _dropping = false;

  Future<Paged<FaceCard>> _loadBadge() => ref.read(cloudApiProvider).listFaces(FaceFilter.unassigned(), limit: 30);

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    unawaited(_unassigned.run());
    _scroll.addListener(() {
      final p = _scroll.position;
      if (p.pixels > p.maxScrollExtent - 400) _nearEnd.fire();
    });
  }

  @override
  void dispose() {
    _unassigned.dispose();
    _scroll.dispose();
    _nearEnd.dispose();
    super.dispose();
  }

  Future<void> _startPhoto(Future<void> Function(PhotoSearch s) start) async {
    final search = ref.read(photoSearchProvider.notifier);
    unawaited(start(search));
    if (mounted) context.go('/search?fq=1');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(faceRevisionProvider, (_, _) => unawaited(_unassigned.run()));
    final l = context.l10n;
    final c = context.mam;
    final badge = _unassigned.data?.total ?? 0;
    // Phone-narrow: a one-line title with the photo search as an icon, a short line under it,
    // and the views as three equal tabs with short names.
    final narrow = isNarrowPhone(context);
    final tabs = [
      (PeopleView.people, l.navPeople, const ToolIcon(ToolGlyph.usersRound, size: 16), 0),
      (PeopleView.identify, l.pplToIdentify, const ToolIcon(ToolGlyph.userRoundSearch, size: 16), badge),
      (PeopleView.analyse, narrow ? l.phonePeopleAnalyse : l.pplAnalyseMedia, const Icon(LucideIcons.scanFace, size: 16), 0),
    ];
    Future<void> searchWithPhoto() async {
      final search = ref.read(photoSearchProvider.notifier);
      if (await search.pick() && context.mounted) context.go('/search?fq=1');
    }

    final header = Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 12,
      runSpacing: 12,
      children: [
        LayoutBuilder(
          builder: (context, box) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ToolIcon(ToolGlyph.usersRound, size: 20, color: c.accent),
                    const SizedBox(width: 8),
                    Text(
                      l.navPeople,
                      style: TextStyle(fontSize: MamType.xl, fontWeight: FontWeight.w600, color: c.fg, height: 1.4),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  l.pplIntro,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted, height: 1.35),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    final phoneHeader = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ToolIcon(ToolGlyph.usersRound, size: 18, color: c.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l.navPeople,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: c.fg, height: 1.3),
              ),
            ),
            MamButton.icon(icon: LucideIcons.camera, tooltip: l.pplSearchWithPhoto, onPressed: searchWithPhoto),
          ],
        ),
        Text(
          l.phonePeopleIntro,
          style: TextStyle(fontSize: MamType.xs, color: c.fgMuted, height: 1.35),
        ),
      ],
    );
    final body = _PageColumn(
      controller: _scroll,
      children: [
        if (narrow)
          phoneHeader
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: header),
              const SizedBox(width: 12),
              MamButton(
                label: l.pplSearchWithPhoto,
                icon: LucideIcons.camera,
                tooltip: l.pplSearchWithPhotoHint,
                onPressed: searchWithPhoto,
              ),
            ],
          ),
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Semantics(
            label: l.pplViews,
            child: narrow
                ? Row(
                    children: [
                      for (final (id, label, _, count) in tabs)
                        Expanded(
                          child: _TabLink(
                            label: label,
                            badge: count,
                            active: widget.view == id,
                            onTap: () => context.go(id == PeopleView.people ? '/people' : '/people?view=${id.name}'),
                          ),
                        ),
                    ],
                  )
                : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (i, (id, label, icon, count)) in tabs.indexed) ...[
                    if (i > 0) const SizedBox(width: 4),
                    _TabLink(
                      label: label,
                      icon: icon,
                      badge: count,
                      active: widget.view == id,
                      onTap: () => context.go(id == PeopleView.people ? '/people' : '/people?view=${id.name}'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        switch (widget.view) {
          PeopleView.people => _PeopleGrid(nearEnd: _nearEnd),
          PeopleView.identify => const _ToIdentify(),
          PeopleView.analyse => const _AnalyseMedia(),
        },
      ],
    );
    final stack = Stack(
      children: [
        Positioned.fill(child: body),
        if (_dropping)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.1),
                  border: Border.all(color: c.accent, width: 2),
                  borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.camera, size: 20, color: c.accent),
                    const SizedBox(width: 8),
                    Text(
                      l.pplDropPhoto,
                      style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.accent),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
    if (!isDesktopPlatform) return stack;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dropping = true),
      onDragExited: (_) => setState(() => _dropping = false),
      onDragDone: (details) {
        setState(() => _dropping = false);
        final f = details.files.where((x) {
          final n = x.name.toLowerCase();
          return photoExtensions.any((e) => n.endsWith('.$e'));
        }).firstOrNull;
        if (f == null) {
          showToast(context, l.pplDropPhotoHint);
          return;
        }
        unawaited(_startPhoto((s) => s.startFile(f.path)));
      },
      child: stack,
    );
  }
}

class _TabLink extends StatefulWidget {
  const _TabLink({
    required this.label,
    this.icon,
    required this.badge,
    required this.active,
    required this.onTap,
  });

  final String label;

  /// Left out in the phone's equal tabs (the label and badge are scaled to fit, never cut).
  final Widget? icon;
  final int badge;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_TabLink> createState() => _TabLinkState();
}

class _TabLinkState extends State<_TabLink> {
  bool _hover = false;

  /// The phone's equal tabs: shrunk to fit rather than cut short.
  Widget _fit(Widget row) => widget.icon != null ? row : FittedBox(fit: BoxFit.scaleDown, child: row);

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final fg = widget.active || _hover ? c.fg : c.fgMuted;
    return Semantics(
      link: true,
      selected: widget.active,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: 36,
            padding: EdgeInsets.symmetric(horizontal: widget.icon == null ? 4 : 12),
            alignment: widget.icon == null ? Alignment.center : null,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: widget.active ? c.accent : Colors.transparent, width: 2)),
            ),
            child: IconTheme.merge(
              data: IconThemeData(color: fg, size: 16),
              child: _fit(Row(
                mainAxisSize: widget.icon == null ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  if (widget.icon != null) ...[widget.icon!, const SizedBox(width: 6)],
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: MamType.sm,
                      color: fg,
                      fontWeight: widget.active ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                  if (widget.badge > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: c.warn.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${widget.badge}',
                        style: MamType.mono(size: MamType.xs2, color: c.warn).copyWith(height: 1.5),
                      ),
                    ),
                  ],
                ],
              )),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Everyone

/// Pages of person cards for a name search (the web's `usePersons`).
class _Persons extends ChangeNotifier {
  _Persons(this.load);
  final Future<Paged<FacePerson>> Function(String q, int offset) load;

  static const page = 30;
  String q = '';
  List<FacePerson> items = const [];
  int total = 0;
  Object? error;
  bool pending = true;
  bool fetching = false;
  bool fetchingNext = false;
  bool _hasNext = false;
  int _seq = 0;
  bool _disposed = false;

  bool get hasNext => _hasNext;

  Future<void> reload([String? query]) async {
    if (query != null) q = query;
    final mine = ++_seq;
    fetching = true;
    _notify();
    try {
      final first = await load(q, 0);
      if (mine != _seq || _disposed) return;
      items = first.items;
      total = first.total;
      error = null;
      _hasNext = first.items.length >= page && items.length < first.total;
      for (final p in first.items) {
        _knownPersons[p.id] = p;
      }
    } on Object catch (e) {
      if (mine != _seq || _disposed) return;
      error = e;
    }
    pending = false;
    fetching = false;
    _notify();
  }

  Future<void> next() async {
    if (!_hasNext || fetchingNext || fetching) return;
    final mine = _seq;
    fetchingNext = true;
    _notify();
    try {
      final more = await load(q, items.length);
      if (mine != _seq || _disposed) return;
      items = [...items, ...more.items];
      _hasNext = more.items.length >= page && items.length < more.total;
      for (final p in more.items) {
        _knownPersons[p.id] = p;
      }
    } on Object catch (_) {
      _hasNext = false;
    }
    fetchingNext = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _PeopleGrid extends ConsumerStatefulWidget {
  const _PeopleGrid({required this.nearEnd});
  final _NearEnd nearEnd;

  @override
  ConsumerState<_PeopleGrid> createState() => _PeopleGridState();
}

class _PeopleGridState extends ConsumerState<_PeopleGrid> {
  final _q = TextEditingController();
  late final _persons = _Persons(
    (q, offset) => ref.read(cloudApiProvider).listPersons(q: q, offset: offset, limit: _Persons.page),
  )..addListener(_changed);
  late final _debounce = Debounced((v) => unawaited(_persons.reload(v)));

  void _changed() {
    if (mounted) setState(() {});
  }

  void _more() => unawaited(_persons.next());

  @override
  void initState() {
    super.initState();
    unawaited(_persons.reload());
    widget.nearEnd.addListener(_more);
  }

  @override
  void dispose() {
    widget.nearEnd.removeListener(_more);
    _debounce.dispose();
    _persons.dispose();
    _q.dispose();
    super.dispose();
  }

  Future<void> _name(FacePerson p) async {
    final l = context.l10n;
    final value = await promptText(
      context,
      title: p.name != null ? l.pplRenamePerson : l.pplWhoIsThis,
      message: l.pplNameShowsEverywhere,
      label: l.pplName,
      initial: p.name ?? '',
      confirmLabel: l.pplSave,
    );
    if (value == null || value.trim().isEmpty || !mounted) return;
    try {
      await FaceActions(ref).rename(p.id, value);
    } on Object catch (e) {
      if (mounted) {
        showToast(context, l.pplCouldNotSaveName, description: faceError(e, l), variant: ToastVariant.destructive);
      }
    }
  }

  List<MamMenuEntry> _menu(FacePerson p) {
    final l = context.l10n;
    return [
      MamMenuItem(label: p.name != null ? l.pplRename : l.pplName, icon: LucideIcons.pencil, onSelect: () => _name(p)),
      MamMenuItem(label: l.pplSamePersonAs, icon: LucideIcons.gitMerge, onSelect: () => _merge(p)),
      MamMenuItem(
        label: l.pplFindInArchive,
        icon: LucideIcons.search,
        onSelect: () => context.go('/search?face=${p.id}'),
      ),
    ];
  }

  Future<void> _merge(FacePerson p) async {
    final target = await showMergeDialog(context, p);
    if (target != null && mounted) context.go('/people?id=$target');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(faceRevisionProvider, (_, _) => unawaited(_persons.reload()));
    final l = context.l10n;
    final c = context.mam;
    final p = _persons;
    final q = _q.text;
    final Widget content;
    if (p.error != null && p.items.isEmpty) {
      content = _pane(MamErrorState(message: _message(p.error), what: l.pplWhatPeople, onRetry: () => p.reload()));
    } else if (p.pending) {
      content = _pane(const MamLoading());
    } else if (p.items.isEmpty) {
      content = _pane(
        MamEmpty(
          title: q.isNotEmpty ? l.pplNobodyMatches(q) : l.pplNobodyYet,
          body: q.isNotEmpty ? l.pplTryPartOfName : l.pplAnalyseToFind,
        ),
      );
    } else {
      content = AutoFillGrid(
        min: 190,
        gap: isNarrowPhone(context) ? 8 : 12,
        children: [for (final person in p.items) _PersonCard(person: person, menu: () => _menu(person))],
      );
    }
    final field = MamInput(
      controller: _q,
      placeholder: l.pplFindPerson,
      semanticLabel: l.pplFindPerson,
      onChanged: (v) {
        setState(() {});
        _debounce(v);
      },
    );
    final count = p.fetching
        ? const MamSpinner(size: 14)
        : Text(
            l.pplPeopleCount(p.total),
            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
          );
    return Semantics(
      label: l.pplEveryone,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Phone-narrow: the field takes the row, the count beside it.
          if (isNarrowPhone(context))
            Row(children: [Expanded(child: field), const SizedBox(width: 8), count])
          else
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [SizedBox(width: 256, child: field), count],
            ),
          SizedBox(height: isNarrowPhone(context) ? 8 : 12),
          content,
          const SizedBox(height: 12),
          SizedBox(height: 20, child: p.fetchingNext ? const Center(child: MamSpinner(size: 16)) : null),
        ],
      ),
    );
  }
}

String _message(Object? e) => e is CloudException ? e.message : '$e';

class _PersonCard extends StatefulWidget {
  const _PersonCard({required this.person, required this.menu});
  final FacePerson person;
  final List<MamMenuEntry> Function() menu;

  @override
  State<_PersonCard> createState() => _PersonCardState();
}

class _PersonCardState extends State<_PersonCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l = context.l10n;
    final p = widget.person;
    final sub = [l.pplMediaCount(p.media), if (p.videos > 0) l.pplVideoCount(p.videos)].join(' · ');
    // Phone-narrow: a smaller face and less padding.
    final narrow = isNarrowPhone(context);
    return MamContextMenu(
      items: widget.menu,
      child: Semantics(
        button: true,
        label: personLabel(p.name, l),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: () => context.go('/people?id=${p.id}'),
            child: Container(
              padding: EdgeInsets.all(narrow ? 8 : 12),
              decoration: BoxDecoration(
                color: _hover ? c.surface2 : c.surface1,
                border: Border.all(color: _hover ? c.lineStrong : c.line),
                borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
              ),
              child: Row(
                children: [
                  PersonAvatar.of(p, size: narrow ? 42 : 52),
                  SizedBox(width: narrow ? 10 : 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          personLabel(p.name, l),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: MamType.sm,
                            fontWeight: FontWeight.w500,
                            color: p.name == null ? c.fgMuted : c.fg,
                            fontStyle: p.name == null ? FontStyle.italic : null,
                            height: 1.35,
                          ),
                        ),
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1.4),
                        ),
                        if (!p.labelled)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              l.pplNotNamedYet,
                              style: TextStyle(fontSize: MamType.xs2, color: c.warn, height: 1.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Faces to identify

/// Faces per page in To identify.
const _pool = 60;

class _ToIdentify extends ConsumerStatefulWidget {
  const _ToIdentify();

  @override
  ConsumerState<_ToIdentify> createState() => _ToIdentifyState();
}

class _ToIdentifyState extends ConsumerState<_ToIdentify> {
  int _offset = 0;
  List<int> _picked = [];
  FaceThreshold _strictness = FaceThreshold.balanced;

  /// "Show similar": the grid shows faces like one face, to gather one person in a few clicks.
  FaceCard? _like;
  final _media = TextEditingController();
  String _mediaQuery = '';
  late final _debounce = Debounced((v) {
    if (!mounted || v.trim() == _mediaQuery) return;
    setState(() {
      _mediaQuery = v.trim();
      _offset = 0;
      _picked = [];
    });
    _loadPool();
  });
  late final _poolFetch = Fetch<Paged<FaceCard>>(_fetchPool)..addListener(_changed);
  late final _similar = Fetch<SimilarFaces>(() async => const SimilarFaces(faces: [], persons: []))
    ..addListener(_changed);

  Future<Paged<FaceCard>> _fetchPool() => ref
      .read(cloudApiProvider)
      .listFaces(FaceFilter.unassigned(), offset: _offset, limit: _pool, assetName: _mediaQuery);

  void _changed() {
    if (mounted) setState(() {});
  }

  void _loadPool() => unawaited(_poolFetch.run());

  void _loadSimilar() {
    final like = _like;
    if (like == null) return;
    final threshold = _strictness.value;
    unawaited(_similar.run(fetch: () => ref.read(cloudApiProvider).similarFaces(like.id, threshold), clear: true));
  }

  @override
  void initState() {
    super.initState();
    _loadPool();
  }

  @override
  void dispose() {
    _debounce.dispose();
    _poolFetch.dispose();
    _similar.dispose();
    _media.dispose();
    super.dispose();
  }

  List<FaceCard> get _faces {
    final like = _like;
    if (like == null) return _poolFetch.data?.items ?? const [];
    // The face itself first, then the ones like it that nobody named yet.
    final rest = (_similar.data?.faces ?? const <FaceCard>[]).where((f) => f.id != like.id && f.personId == null);
    return [like, ...rest];
  }

  void _open(FaceCard f) {
    final href = faceAssetHref(f.assetId, f.start);
    if (href != null) context.go(href);
  }

  void _reset() => setState(() {
    _picked = [];
    _like = null;
  });

  @override
  Widget build(BuildContext context) {
    ref.listen(faceRevisionProvider, (_, _) {
      _loadPool();
      if (_like != null) _loadSimilar();
    });
    final l = context.l10n;
    final c = context.mam;
    final pool = _poolFetch;
    if (pool.error != null && pool.data == null) {
      return _pane(MamErrorState(message: _message(pool.error), what: l.pplWhatFacesToIdentify, onRetry: _loadPool));
    }
    if (pool.pending) return _pane(const MamLoading());
    final total = pool.data?.total ?? 0;
    final like = _like;
    if (total == 0 && like == null && _mediaQuery.isEmpty) {
      return _pane(MamEmpty(title: l.pplEveryoneIdentified, body: l.pplNewFacesAppear));
    }
    final faces = _faces;
    final wide = MediaQuery.sizeOf(context).width >= 1024;

    final toolbar = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        if (like != null) ...[
          MamButton(
            label: l.pplAllFaces,
            icon: LucideIcons.arrowLeft,
            size: MamButtonSize.sm,
            variant: MamButtonVariant.ghost,
            onPressed: _reset,
          ),
          Text(
            l.pplFacesLikeThis,
            style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
          ),
          StrictnessControl(
            value: _strictness,
            onChanged: (v) {
              setState(() => _strictness = v);
              _loadSimilar();
            },
          ),
          if (_similar.fetching) const MamSpinner(size: 14),
        ] else ...[
          SizedBox(
            width: 288,
            child: MamInput(
              controller: _media,
              icon: LucideIcons.search,
              clearable: true,
              height: usesDesktopSizes ? 32 : null,
              placeholder: l.pplFilterByMedia,
              semanticLabel: l.pplFilterByMedia,
              onChanged: _debounce.call,
            ),
          ),
          if (pool.fetching) const MamSpinner(size: 14),
          if (wide)
            Text(
              l.pplPickThenSay,
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            ),
        ],
      ],
    );
    final paging = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MamButton(
          label: _picked.isNotEmpty && _picked.length == faces.length ? l.pplClear : l.pplSelectAllShown,
          icon: LucideIcons.checkSquare,
          size: MamButtonSize.sm,
          variant: MamButtonVariant.ghost,
          onPressed: () => setState(() {
            _picked = _picked.length == faces.length ? [] : [for (final f in faces.take(200)) f.id];
          }),
        ),
        if (like == null && total > _pool) ...[
          const SizedBox(width: 4),
          MamButton.icon(
            icon: LucideIcons.chevronLeft,
            tooltip: l.pplPreviousPage,
            size: MamButtonSize.xs,
            variant: MamButtonVariant.ghost,
            onPressed: _offset == 0
                ? null
                : () {
                    setState(() {
                      _offset = (_offset - _pool).clamp(0, total);
                      _picked = [];
                    });
                    _loadPool();
                  },
          ),
          const SizedBox(width: 4),
          Text(
            '${_offset + 1}–${(_offset + _pool).clamp(0, total)} / $total',
            style: MamType.mono(size: MamType.xs, color: c.fgFaint),
          ),
          const SizedBox(width: 4),
          MamButton.icon(
            icon: LucideIcons.chevronRight,
            tooltip: l.pplNextPage,
            size: MamButtonSize.xs,
            variant: MamButtonVariant.ghost,
            onPressed: _offset + _pool >= total
                ? null
                : () {
                    setState(() {
                      _offset += _pool;
                      _picked = [];
                    });
                    _loadPool();
                  },
          ),
        ],
      ],
    );

    final Widget grid;
    if (faces.isEmpty && _mediaQuery.isNotEmpty) {
      grid = _pane(MamEmpty(title: l.pplNoFacesInMedia(_mediaQuery), body: l.pplTryAnotherName));
    } else if (like != null) {
      grid = FaceGrid(
        faces: faces,
        selected: _picked,
        onSelect: (v) => setState(() => _picked = v),
        onOpen: _open,
        label: l.pplFacesToIdentify,
      );
    } else {
      grid = Semantics(
        label: l.pplFacesToIdentify,
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, g) in _groups(faces).indexed) ...[
              if (i > 0) const SizedBox(height: 16),
              _IdentifyGroup(group: g, picked: _picked, onPicked: (v) => setState(() => _picked = v), onOpen: _open),
            ],
          ],
        ),
      );
    }

    final candidates = like == null ? const <PersonCandidate>[] : _similar.data?.persons ?? const [];
    return Semantics(
      label: l.pplFacesToIdentify,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            // One row; on a narrow window the paging wraps under the filter (the web's flex-wrap).
            builder: (context, box) => box.maxWidth >= 720
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: toolbar),
                      const SizedBox(width: 8),
                      paging,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      toolbar,
                      const SizedBox(height: 8),
                      Align(alignment: AlignmentDirectional.centerEnd, child: paging),
                    ],
                  ),
          ),
          if (candidates.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: c.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Icon(LucideIcons.userCheck, size: 16, color: c.accent),
                  Text(
                    l.pplLooksLike,
                    style: TextStyle(fontSize: MamType.xs, color: c.fg),
                  ),
                  for (final p in candidates)
                    _LooksLike(candidate: p, faceIds: _picked.isNotEmpty ? _picked : [like!.id], onDone: _reset),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          grid,
          const SizedBox(height: 12),
          // The bar stays at the bottom of the page.
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border.all(color: c.lineStrong),
              borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
              boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    l.pplSelected(_picked.length),
                    style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                  ),
                ),
                LayoutBuilder(
                  builder: (context, box) => SizedBox(
                    width: (box.maxWidth - 200).clamp(240.0, 2000.0),
                    child: WhoIsThis(
                      key: ValueKey(_picked.join(',')),
                      target: NameTarget.faces(_picked),
                      placeholder: _picked.isNotEmpty ? l.pplWhoIsThis : l.pplSelectFacesFirst,
                      compact: true,
                      above: true,
                      onDone: (_, _) => _reset(),
                    ),
                  ),
                ),
                if (like == null && _picked.length == 1)
                  MamButton(
                    label: l.pplShowSimilar,
                    icon: null,
                    size: MamButtonSize.sm,
                    onPressed: () {
                      setState(() => _like = faces.where((f) => f.id == _picked.first).firstOrNull);
                      _loadSimilar();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Every face of a file in one group (the server sends files interleaved), in first-seen
  /// order. Different files can share a name: they stay apart and say so.
  static List<_Group> _groups(List<FaceCard> faces) {
    final byFile = <int, _Group>{};
    for (final f in faces) {
      (byFile[f.fileId] ??= _Group(f.fileId, f.media)).faces.add(f);
    }
    final out = byFile.values.toList();
    final named = <String, int>{};
    for (final g in out) {
      named[g.name] = (named[g.name] ?? 0) + 1;
    }
    for (final g in out) {
      g.sameName = (named[g.name] ?? 0) > 1;
    }
    return out;
  }
}

class _Group {
  _Group(this.key, this.name);
  final int key;
  final String name;
  final faces = <FaceCard>[];
  bool sameName = false;
}

class _IdentifyGroup extends StatelessWidget {
  const _IdentifyGroup({required this.group, required this.picked, required this.onPicked, required this.onOpen});

  final _Group group;
  final List<int> picked;
  final ValueChanged<List<int>> onPicked;
  final ValueChanged<FaceCard> onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final g = group;
    final ids = [for (final f in g.faces) f.id];
    final all = ids.every(picked.contains);
    return Semantics(
      label: g.name,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.film, size: 14, color: c.fgFaint),
                const SizedBox(width: 8),
                Flexible(
                  child: _HoverLink(
                    text: g.name,
                    tooltip: l.pplOpenName(g.name),
                    onTap: () => onOpen(g.faces.first),
                    style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  l.pplFaceCount(g.faces.length),
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
                if (g.sameName) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message: l.pplSameNameHint,
                    child: Text(
                      '· ${l.pplSameName}',
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ),
                ],
                const Spacer(),
                MamButton(
                  label: all ? l.pplClear : l.pplSelectAllFromMedia,
                  icon: LucideIcons.checkSquare,
                  size: MamButtonSize.xs,
                  variant: MamButtonVariant.ghost,
                  onPressed: () => onPicked(
                    all ? picked.where((id) => !ids.contains(id)).toList() : {...picked, ...ids}.take(200).toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          FaceGrid(
            faces: g.faces,
            selected: picked,
            onSelect: onPicked,
            onOpen: onOpen,
            showMedia: false,
            label: l.pplFacesIn(g.name),
          ),
        ],
      ),
    );
  }
}

/// Text that turns accent and underlined under the pointer (a link button).
class _HoverLink extends StatefulWidget {
  const _HoverLink({required this.text, required this.onTap, required this.style, this.tooltip});
  final String text;
  final VoidCallback onTap;
  final TextStyle style;
  final String? tooltip;

  @override
  State<_HoverLink> createState() => _HoverLinkState();
}

class _HoverLinkState extends State<_HoverLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    Widget text = Text(
      widget.text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _hover
          ? widget.style.copyWith(color: c.accent, decoration: TextDecoration.underline, decorationColor: c.accent)
          : widget.style,
    );
    if (widget.tooltip != null) text = Tooltip(message: widget.tooltip, waitDuration: MamMotion.tooltip, child: text);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(onTap: widget.onTap, child: text),
    );
  }
}

/// One-click answer from the recogniser: these faces may be this named person.
class _LooksLike extends ConsumerStatefulWidget {
  const _LooksLike({required this.candidate, required this.faceIds, required this.onDone});
  final PersonCandidate candidate;
  final List<int> faceIds;
  final VoidCallback onDone;

  @override
  ConsumerState<_LooksLike> createState() => _LooksLikeState();
}

class _LooksLikeState extends ConsumerState<_LooksLike> {
  bool _busy = false;
  bool _hover = false;

  Future<void> _assign() async {
    final l = context.l10n;
    final p = widget.candidate;
    setState(() => _busy = true);
    try {
      await FaceActions(ref).assign(widget.faceIds, personId: p.id);
      if (!mounted) return;
      showToast(context, l.pplAddedTo(p.name ?? l.pplUnknownPerson), variant: ToastVariant.success);
      widget.onDone();
    } on Object catch (e) {
      if (mounted) {
        showToast(context, l.pplCouldNotSaveName, description: faceError(e, l), variant: ToastVariant.destructive);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final p = widget.candidate;
    final name = p.name ?? l.pplUnknownPerson;
    final label = similarityLabel(p.similarity, l);
    return Tooltip(
      message: l.pplTheseFacesAre(name),
      waitDuration: MamMotion.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: _busy ? null : _assign,
          child: Container(
            height: 28,
            padding: const EdgeInsetsDirectional.only(start: 2, end: 10),
            decoration: BoxDecoration(
              color: c.surface1,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _hover ? c.accent : c.accent.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PersonAvatar(id: p.id, name: p.name, thumbnailFaceId: p.thumbnailFaceId, labelled: true, size: 22),
                const SizedBox(width: 6),
                Text(
                  name,
                  style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.fg),
                ),
                if (label != null)
                  Text(
                    ' · $label',
                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Analyse media

const _maxFiles = 100;

Tone _stateTone(FaceJobState s) => switch (s) {
  FaceJobState.none => Tone.neutral,
  FaceJobState.pending => Tone.cued,
  FaceJobState.running => Tone.onair,
  FaceJobState.done => Tone.ready,
  FaceJobState.failed => Tone.danger,
};

String _stateLabel(FaceJobState s, AppLocalizations l) => switch (s) {
  FaceJobState.none => l.pplStateNone,
  FaceJobState.pending => l.pplStateWaiting,
  FaceJobState.running => l.pplStateRunning,
  FaceJobState.done => l.pplStateDone,
  FaceJobState.failed => l.pplStateFailed,
};

class _AnalyseMedia extends ConsumerStatefulWidget {
  const _AnalyseMedia();

  @override
  ConsumerState<_AnalyseMedia> createState() => _AnalyseMediaState();
}

class _AnalyseMediaState extends ConsumerState<_AnalyseMedia> {
  final _q = TextEditingController();
  String _query = '';
  int _offset = 0;
  List<int> _picked = [];
  bool _selectingAll = false;
  bool _starting = false;
  Timer? _poll;
  late final _debounce = Debounced((v) {
    if (!mounted || v == _query) return;
    setState(() {
      _query = v;
      _offset = 0;
      _picked = [];
    });
    _loadFiles();
  });
  late final _files = Fetch<Paged<FaceFile>>(() => ref.read(cloudApiProvider).listFaceFiles(q: _query, offset: _offset))
    ..addListener(_changed);
  late final _jobs = Fetch<Paged<FaceJob>>(() => ref.read(cloudApiProvider).listFaceJobs())..addListener(_changed);

  void _changed() {
    if (mounted) setState(() {});
  }

  void _loadFiles() => unawaited(_files.run());
  void _loadJobs() => unawaited(_jobs.run());

  @override
  void initState() {
    super.initState();
    _loadFiles();
    _loadJobs();
    // Refreshed every 4 s while anything waits or runs.
    _poll = Timer.periodic(const Duration(seconds: 4), (_) {
      bool busy(FaceJobState s) => s == FaceJobState.pending || s == FaceJobState.running;
      if (_files.data?.items.any((f) => busy(f.state)) ?? false) _loadFiles();
      if (_jobs.data?.items.any((j) => busy(j.state)) ?? false) _loadJobs();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _debounce.dispose();
    _files.dispose();
    _jobs.dispose();
    _q.dispose();
    super.dispose();
  }

  void _toggle(int id) => setState(() {
    if (_picked.contains(id)) {
      _picked = _picked.where((x) => x != id).toList();
    } else if (_picked.length >= _maxFiles) {
      showToast(context, context.l10n.pplAtMostMedia(_maxFiles));
    } else {
      _picked = [..._picked, id];
    }
  });

  /// "Select all" covers every result of the search not analysed yet, not only this page.
  Future<void> _selectAll() async {
    final l = context.l10n;
    final total = _files.data?.total ?? 0;
    setState(() => _selectingAll = true);
    try {
      final ids = <int>[];
      for (var o = 0; o < total && ids.length < _maxFiles; o += 100) {
        final page = await ref.read(cloudApiProvider).listFaceFiles(q: _query, offset: o, limit: 100);
        ids.addAll([
          for (final f in page.items)
            if (f.startable) f.fileId,
        ]);
        if (page.items.length < 100) break;
      }
      if (!mounted) return;
      setState(() => _picked = ids.take(_maxFiles).toList());
      if (ids.length > _maxFiles) {
        showToast(context, l.pplFirstSelected(_maxFiles), description: l.pplAnalyseThenRest);
      }
    } on Object catch (e) {
      if (mounted) {
        showToast(context, l.pplCouldNotSelect, description: faceError(e, l), variant: ToastVariant.destructive);
      }
    } finally {
      if (mounted) setState(() => _selectingAll = false);
    }
  }

  Future<void> _analyse() async {
    final l = context.l10n;
    final picked = _picked;
    setState(() => _starting = true);
    try {
      final ids = await FaceActions(ref).start(picked);
      if (!mounted) return;
      final n = ids.isNotEmpty ? ids.length : picked.length;
      showToast(context, l.pplAnalysing(n), description: l.pplProgressBelow, variant: ToastVariant.success);
      setState(() => _picked = []);
    } on Object catch (e) {
      // All or nothing: one unsuitable file fails the request, so show the list as it is now.
      _loadFiles();
      if (mounted) {
        showToast(context, l.pplNothingStarted, description: faceError(e, l), variant: ToastVariant.destructive);
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _retry(int jobId) async {
    final l = context.l10n;
    try {
      await FaceActions(ref).retry(jobId);
      if (mounted) showToast(context, l.pplTryingAgain, variant: ToastVariant.success);
    } on Object catch (e) {
      if (mounted) {
        showToast(context, l.pplCouldNotRetry, description: faceError(e, l), variant: ToastVariant.destructive);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(faceRevisionProvider, (_, _) {
      _loadFiles();
      _loadJobs();
    });
    final l = context.l10n;
    final c = context.mam;
    final files = _files;
    final total = files.data?.total ?? 0;
    final items = files.data?.items ?? const <FaceFile>[];
    final radius = BorderRadius.circular(usesDesktopSizes ? 10 : 12);

    final field = MamInput(
      controller: _q,
      placeholder: l.pplFindMedia,
      semanticLabel: l.pplFindMedia,
      onChanged: (v) {
        setState(() {});
        _debounce(v);
      },
    );
    final picks = [
      MamButton(
        label: _q.text.trim().isNotEmpty ? l.pplSelectAllNotAnalysedHere : l.pplSelectAllNotAnalysed,
        icon: _selectingAll ? LucideIcons.loader2 : LucideIcons.checkSquare,
        size: MamButtonSize.sm,
        variant: MamButtonVariant.ghost,
        onPressed: _selectingAll || total == 0 ? null : _selectAll,
      ),
      if (_picked.isNotEmpty)
        MamButton(
          label: l.pplClear,
          size: MamButtonSize.sm,
          variant: MamButtonVariant.ghost,
          onPressed: () => setState(() => _picked = []),
        ),
    ];
    final selected = Text(
      '${l.pplSelected(_picked.length)}${_picked.length >= _maxFiles ? ' · ${l.pplTheMostAtOnce}' : ''}',
      style: MamType.mono(size: MamType.xs, color: c.fgMuted),
    );
    final findPeople = MamButton.primary(
      label: l.pplFindPeople,
      icon: _starting ? LucideIcons.loader2 : LucideIcons.scanFace,
      size: MamButtonSize.sm,
      onPressed: _picked.isEmpty || _starting ? null : _analyse,
    );
    // Phone-narrow: the field, then the picking buttons, then the count and Find people.
    final Widget toolbar = isNarrowPhone(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: picks),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: selected),
                  const SizedBox(width: 8),
                  findPeople,
                ],
              ),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [SizedBox(width: 256, child: field), ...picks],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [selected, const SizedBox(width: 8), findPeople],
              ),
            ],
          );

    final Widget list;
    if (files.error != null && files.data == null) {
      list = _pane(MamErrorState(message: _message(files.error), what: l.pplWhatMedia, onRetry: _loadFiles));
    } else if (files.pending) {
      list = _pane(const MamLoading());
    } else if (items.isEmpty) {
      list = _pane(MamEmpty(title: _q.text.isNotEmpty ? l.pplNoMediaMatches(_q.text) : l.pplNoMediaToAnalyse));
    } else {
      list = Container(
        decoration: BoxDecoration(
          color: c.surface1,
          border: Border.all(color: c.line),
          borderRadius: radius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: l.pplMedia,
              container: true,
              child: Column(
                children: [
                  for (final (i, f) in items.indexed)
                    Container(
                      height: usesDesktopSizes ? 40 : 48,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
                      ),
                      child: Row(
                        children: [
                          Semantics(
                            label: l.pplSelectName(f.filename),
                            child: MamCheckbox(
                              value: _picked.contains(f.fileId),
                              onChanged: f.startable ? (_) => _toggle(f.fileId) : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              f.filename,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: MamType.sm, color: c.fg),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 64,
                            child: Text(
                              f.type,
                              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                            ),
                          ),
                          const SizedBox(width: 12),
                          ToneBadge(
                            _stateLabel(f.state, l),
                            tone: _stateTone(f.state),
                            dot: f.state == FaceJobState.running,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (total > 30)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    MamButton.icon(
                      icon: LucideIcons.chevronLeft,
                      tooltip: l.pplPreviousPage,
                      size: MamButtonSize.xs,
                      variant: MamButtonVariant.ghost,
                      onPressed: _offset == 0
                          ? null
                          : () {
                              setState(() => _offset = (_offset - 30).clamp(0, total));
                              _loadFiles();
                            },
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${_offset + 1}–${(_offset + 30).clamp(0, total)} / $total',
                      style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                    ),
                    const SizedBox(width: 4),
                    MamButton.icon(
                      icon: LucideIcons.chevronRight,
                      tooltip: l.pplNextPage,
                      size: MamButtonSize.xs,
                      variant: MamButtonVariant.ghost,
                      onPressed: _offset + 30 >= total
                          ? null
                          : () {
                              setState(() => _offset += 30);
                              _loadFiles();
                            },
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    final jobs = _jobs;
    final jobItems = jobs.data?.items ?? const <FaceJob>[];
    final Widget recent;
    if (jobs.error != null && jobs.data == null) {
      recent = _pane(MamErrorState(message: _message(jobs.error), what: l.pplWhatJobs, onRetry: _loadJobs));
    } else if (jobItems.isEmpty) {
      recent = Text(
        jobs.pending ? l.pgLoading : l.pplNothingAnalysed,
        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
      );
    } else {
      final wide = MediaQuery.sizeOf(context).width >= 640;
      recent = Container(
        decoration: BoxDecoration(
          color: c.surface1,
          border: Border.all(color: c.line),
          borderRadius: radius,
        ),
        child: Semantics(
          label: l.pplRecentAnalysis,
          container: true,
          child: Column(
            children: [
              for (final (i, j) in jobItems.indexed)
                Container(
                  constraints: BoxConstraints(minHeight: usesDesktopSizes ? 40 : 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          j.name.isNotEmpty ? j.name : l.pplMediaId(j.fileId),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.sm, color: c.fg),
                        ),
                      ),
                      if (j.state == FaceJobState.running) ...[
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 96,
                          child: Text(
                            '${j.stage != null ? '${j.stage} · ' : ''}${j.progress}%',
                            style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                          ),
                        ),
                      ],
                      if (wide) ...[
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 128,
                          child: Text(
                            formatDateTime(j.completeTime ?? j.startTime ?? j.createTime),
                            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                          ),
                        ),
                      ],
                      const SizedBox(width: 12),
                      ToneBadge(
                        _stateLabel(j.state, l),
                        tone: _stateTone(j.state),
                        dot: j.state == FaceJobState.running,
                      ),
                      if (j.state == FaceJobState.failed) ...[
                        const SizedBox(width: 12),
                        MamButton(
                          label: l.retry,
                          icon: LucideIcons.rotateCcw,
                          size: MamButtonSize.xs,
                          onPressed: () => _retry(j.id),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      label: l.pplAnalyseMedia,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toolbar,
          const SizedBox(height: 16),
          list,
          const SizedBox(height: 16),
          Text(l.pplRecentAnalysis, style: MamType.label(context)),
          const SizedBox(height: 8),
          recent,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- One person

/// One person's page: their appearances by media, faces that may also be them, rename and
/// join (`?id=`).
class PersonView extends ConsumerStatefulWidget {
  const PersonView({super.key, required this.id});
  final int id;

  @override
  ConsumerState<PersonView> createState() => _PersonViewState();
}

class _PersonViewState extends ConsumerState<PersonView> {
  late final _faces = Fetch<List<FaceCard>>(() => ref.read(cloudApiProvider).facesOfPerson(widget.id))
    ..addListener(_changed);
  late final _lookalikes = Fetch<List<FaceCard>>(() async => const [])..addListener(_changed);
  FacePerson? _byName;
  List<int> _picked = [];
  List<int> _extra = [];
  bool _lookFor = false;
  bool _adding = false;
  FaceThreshold _strictness = FaceThreshold.balanced;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await _faces.run();
    final name = _name;
    if (_knownPersons[widget.id] == null && name != null && _byName == null) {
      try {
        final list = await ref.read(cloudApiProvider).listPersons(q: name, limit: 100);
        final hit = list.items.where((p) => p.id == widget.id).firstOrNull;
        if (hit != null) _knownPersons[hit.id] = hit;
        if (mounted) setState(() => _byName = hit);
      } on Object catch (_) {}
    }
  }

  void _loadLookalikes() {
    final threshold = _strictness.value;
    unawaited(
      _lookalikes.run(fetch: () => ref.read(cloudApiProvider).personLookalikes(widget.id, threshold), clear: true),
    );
  }

  @override
  void dispose() {
    _faces.dispose();
    _lookalikes.dispose();
    super.dispose();
  }

  String? get _name => _faces.data?.where((f) => f.personName != null).firstOrNull?.personName;

  /// There is no single-card endpoint: the card comes from the lists already loaded, else
  /// from a name search, else it is pieced together from the person's faces.
  FacePerson? get _card {
    final name = _name;
    final base = _knownPersons[widget.id] ?? _byName;
    if (base != null) return base.withName(name ?? base.name);
    final faces = _faces.data;
    if (faces == null) return null;
    final best = [...faces]..sort((a, b) => b.quality.compareTo(a.quality));
    return FacePerson(
      id: widget.id,
      name: name,
      labelled: name != null,
      media: {for (final f in faces) f.fileId}.length,
      thumbnailFaceId: best.firstOrNull?.id,
    );
  }

  void _fail(String title, Object e) {
    if (!mounted) return;
    showToast(context, title, description: faceError(e, context.l10n), variant: ToastVariant.destructive);
  }

  Future<void> _act(FaceReview action, FacePerson card) async {
    final l = context.l10n;
    try {
      await FaceActions(ref).review(action == FaceReview.thumbnail ? _picked.take(1).toList() : _picked, action);
      if (!mounted) return;
      showToast(context, switch (action) {
        FaceReview.confirm => l.pplConfirmed,
        FaceReview.reject => l.pplRemovedFrom(personLabel(card.name, l)),
        FaceReview.thumbnail => l.pplPictureChanged,
      }, variant: ToastVariant.success);
      setState(() => _picked = []);
    } on Object catch (e) {
      _fail(l.pplCouldNotSave, e);
    }
  }

  Future<void> _rename(FacePerson card) async {
    final l = context.l10n;
    final value = await promptText(
      context,
      title: l.pplRenamePerson,
      message: l.pplRenameMessage,
      label: l.pplName,
      initial: card.name ?? '',
      confirmLabel: l.pplSave,
    );
    if (value == null || value.trim().isEmpty || !mounted) return;
    try {
      await FaceActions(ref).rename(widget.id, value);
    } on Object catch (e) {
      _fail(l.pplCouldNotSaveName, e);
    }
  }

  Future<void> _add(FacePerson card) async {
    final l = context.l10n;
    setState(() => _adding = true);
    try {
      await FaceActions(ref).assign(_extra, personId: widget.id);
      if (!mounted) return;
      showToast(context, l.pplAddedTo(personLabel(card.name, l)), variant: ToastVariant.success);
      setState(() => _extra = []);
    } on Object catch (e) {
      _fail(l.pplCouldNotAdd, e);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  void _openFace(FaceCard f) {
    final h = faceAssetHref(f.assetId, f.start);
    if (h != null) context.go(h);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(faceRevisionProvider, (_, _) {
      unawaited(_faces.run());
      if (_lookFor) unawaited(_lookalikes.run());
    });
    final l = context.l10n;
    final c = context.mam;
    final faces = _faces;
    if (faces.error != null && faces.data == null) {
      return MamErrorState(message: _message(faces.error), what: l.pplWhatThisPerson, onRetry: () => faces.run());
    }
    final card = _card;
    if (card == null) return const MamLoading();
    final label = personLabel(card.name, l);
    final appearances = faces.data?.length ?? 0;

    // Faces grouped by media, the media with most of them first.
    final byFile = <int, List<FaceCard>>{};
    for (final f in faces.data ?? const <FaceCard>[]) {
      if (f.status != 'rejected') (byFile[f.fileId] ??= []).add(f);
    }
    // The media with most faces first; equal ones keep their order (a stable sort, as the web's).
    final order = [for (final list in byFile.values) list..sort((a, b) => a.start.compareTo(b.start))];
    final byMedia = [for (final (i, list) in order.indexed) (i, list)]
      ..sort((a, b) {
        final c = b.$2.length.compareTo(a.$2.length);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    final fresh = [
      for (final f in _lookalikes.data ?? const <FaceCard>[])
        if (f.personId != widget.id) f,
    ];

    final header = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 16,
      children: [
        PersonAvatar.of(card, size: 88),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 0, maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: MamType.xl,
                  fontWeight: FontWeight.w600,
                  color: card.name == null ? c.fgMuted : c.fg,
                  fontStyle: card.name == null ? FontStyle.italic : null,
                  height: 1.4,
                ),
              ),
              Text(
                '${l.pplMediaCount(card.media)} · ${l.pplAppearanceCount(appearances)}',
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1.4),
              ),
              if (card.name == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SizedBox(width: 384, child: WhoIsThis(target: NameTarget.person(widget.id), autofocus: true)),
                ),
            ],
          ),
        ),
      ],
    );
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        MamButton.primary(
          label: l.pplFindInArchive,
          icon: LucideIcons.search,
          onPressed: () => context.go('/search?face=${widget.id}'),
        ),
        if (card.name != null) MamButton(label: l.pplRename, icon: LucideIcons.pencil, onPressed: () => _rename(card)),
        MamButton(
          label: l.pplSamePersonAs,
          icon: LucideIcons.gitMerge,
          onPressed: () async {
            final target = await showMergeDialog(context, card);
            if (target != null && context.mounted) context.go('/people?id=$target');
          },
        ),
      ],
    );

    final Widget appearancesBody;
    if (faces.pending) {
      appearancesBody = _pane(const MamLoading());
    } else if (byMedia.isEmpty) {
      appearancesBody = _pane(MamEmpty(title: l.pplNoAppearances, body: l.pplNoFacesYouCanSee));
    } else {
      appearancesBody = AutoFillGrid(
        min: 250,
        gap: 12,
        children: [
          for (final (_, list) in byMedia)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.surface1,
                border: Border.all(color: c.line),
                borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: faceAssetHref(list.first.assetId, list.first.start) == null
                            ? Text(
                                list.first.media,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                              )
                            : Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: _HoverLink(
                                  text: list.first.media.isNotEmpty ? list.first.media : l.pplUntitledMedia,
                                  tooltip: list.first.media,
                                  onTap: () => _openFace(list.first),
                                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                                ),
                              ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l.pplAppearanceCount(list.length),
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FaceGrid(
                    faces: list,
                    selected: _picked,
                    onSelect: (v) => setState(() => _picked = v),
                    onOpen: _openFace,
                    size: 64,
                    showMedia: false,
                    label: l.pplFacesIn(list.first.media),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final f in list.take(8))
                        if (faceAssetHref(f.assetId, f.start) != null)
                          _TimecodeChip(face: f, onTap: () => _openFace(f)),
                    ],
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return _PageColumn(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _BackLink(label: l.navPeople, onTap: () => context.go('/people')),
        ),
        LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 720
              ? Row(
                  children: [
                    Expanded(child: header),
                    const SizedBox(width: 16),
                    buttons,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [header, const SizedBox(height: 16), buttons],
                ),
        ),
        Semantics(
          label: l.pplAppearances,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 24,
                child: Row(
                  children: [
                    Text(l.pplAppearances, style: MamType.label(context)),
                    const Spacer(),
                    if (_picked.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            l.pplSelected(_picked.length),
                            style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                          ),
                          MamButton(
                            label: l.pplYesThisIsThem,
                            icon: LucideIcons.userCheck,
                            size: MamButtonSize.xs,
                            onPressed: () => _act(FaceReview.confirm, card),
                          ),
                          MamButton(
                            label: l.pplNotThem,
                            icon: LucideIcons.userX,
                            size: MamButtonSize.xs,
                            onPressed: () => _act(FaceReview.reject, card),
                          ),
                          if (_picked.length == 1)
                            MamButton(
                              label: l.pplUseAsPicture,
                              icon: LucideIcons.image,
                              size: MamButtonSize.xs,
                              onPressed: () => _act(FaceReview.thumbnail, card),
                            ),
                          MamButton(
                            label: l.pplClear,
                            size: MamButtonSize.xs,
                            variant: MamButtonVariant.ghost,
                            onPressed: () => setState(() => _picked = []),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              appearancesBody,
            ],
          ),
        ),
        Semantics(
          label: l.pplMaybeAlsoThem,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(l.pplMaybeAlsoThem, style: MamType.label(context)),
                  const SizedBox(width: 8),
                  if (_lookFor) ...[
                    StrictnessControl(
                      value: _strictness,
                      onChanged: (v) {
                        setState(() => _strictness = v);
                        _loadLookalikes();
                      },
                    ),
                    if (_lookalikes.fetching) ...[const SizedBox(width: 8), const MamSpinner(size: 14)],
                  ] else
                    MamButton(
                      label: l.pplFindLookalikes,
                      size: MamButtonSize.sm,
                      onPressed: () {
                        setState(() => _lookFor = true);
                        _loadLookalikes();
                      },
                    ),
                  const Spacer(),
                  if (_extra.isNotEmpty)
                    MamButton.primary(
                      label: l.pplAddTo(_extra.length, label),
                      icon: LucideIcons.userCheck,
                      size: MamButtonSize.sm,
                      onPressed: _adding ? null : () => _add(card),
                    ),
                ],
              ),
              if (_lookFor) ...[
                const SizedBox(height: 12),
                if (_lookalikes.error != null)
                  _pane(
                    MamErrorState(
                      message: _message(_lookalikes.error),
                      what: l.pplWhatLookalikes,
                      onRetry: _loadLookalikes,
                    ),
                  )
                else if (_lookalikes.pending)
                  _pane(const MamLoading())
                else if (fresh.isNotEmpty) ...[
                  Text(
                    l.pplPickTheOnes,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                  ),
                  const SizedBox(height: 12),
                  FaceGrid(
                    faces: fresh,
                    selected: _extra,
                    onSelect: (v) => setState(() => _extra = v),
                    onOpen: _openFace,
                    label: l.pplFacesLikeTheirs,
                  ),
                ] else
                  _pane(
                    MamEmpty(
                      title: l.pplNoOtherFaces,
                      action: _strictness != FaceThreshold.loose
                          ? MamButton(
                              label: l.pplLookMoreLoosely,
                              icon: LucideIcons.searchX,
                              size: MamButtonSize.sm,
                              variant: MamButtonVariant.ghost,
                              onPressed: () {
                                setState(() => _strictness = FaceThreshold.loose);
                                _loadLookalikes();
                              },
                            )
                          : null,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TimecodeChip extends StatefulWidget {
  const _TimecodeChip({required this.face, required this.onTap});
  final FaceCard face;
  final VoidCallback onTap;

  @override
  State<_TimecodeChip> createState() => _TimecodeChipState();
}

class _TimecodeChipState extends State<_TimecodeChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: context.l10n.pplPlayFromHere,
      waitDuration: MamMotion.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: c.hit,
              borderRadius: BorderRadius.circular(6),
              border: _hover ? Border.all(color: c.accent) : null,
            ),
            child: Text(
              faceTimecode(widget.face.start),
              style: MamType.mono(size: MamType.xs2, color: c.hitFg),
            ),
          ),
        ),
      ),
    );
  }
}

class _BackLink extends StatefulWidget {
  const _BackLink({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  State<_BackLink> createState() => _BackLinkState();
}

class _BackLinkState extends State<_BackLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Semantics(
          link: true,
          label: widget.label,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.arrowLeft, size: 16, color: c.accent),
              const SizedBox(width: 4),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: MamType.sm,
                  color: c.accent,
                  decoration: _hover ? TextDecoration.underline : null,
                  decorationColor: c.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Same person as

/// Joins two cards of the same person: the chosen one keeps its name and picture. Returns the
/// id of the person kept, or null when cancelled.
Future<int?> showMergeDialog(BuildContext context, FacePerson person) =>
    showMamDialog<int>(context, builder: (_) => MergeDialog(person: person));

class MergeDialog extends ConsumerStatefulWidget {
  const MergeDialog({super.key, required this.person});
  final FacePerson person;

  @override
  ConsumerState<MergeDialog> createState() => _MergeDialogState();
}

class _MergeDialogState extends ConsumerState<MergeDialog> {
  final _q = TextEditingController();
  late final _persons = _Persons(
    (q, offset) => ref.read(cloudApiProvider).listPersons(q: q, offset: offset, limit: _Persons.page),
  )..addListener(_changed);
  late final _debounce = Debounced((v) => unawaited(_persons.reload(v)));
  FacePerson? _target;
  bool _busy = false;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    unawaited(_persons.reload());
  }

  @override
  void dispose() {
    _debounce.dispose();
    _persons.dispose();
    _q.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final target = _target;
    if (target == null) return;
    final l = context.l10n;
    setState(() => _busy = true);
    try {
      await FaceActions(ref).merge(widget.person.id, target.id);
      if (!mounted) return;
      showToast(
        context,
        l.pplJoined,
        description: l.pplAllOn(personLabel(target.name, l)),
        variant: ToastVariant.success,
      );
      Navigator.of(context).pop(target.id);
    } on Object catch (e) {
      if (mounted) {
        showToast(context, l.pplCouldNotJoin, description: faceError(e, l), variant: ToastVariant.destructive);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final list = [
      for (final p in _persons.items)
        if (p.id != widget.person.id) p,
    ].take(30).toList();
    return MamDialog(
      title: l.pplSamePersonAs,
      icon: LucideIcons.gitMerge,
      description: l.pplMergeDescription(personLabel(widget.person.name, l)),
      actions: [
        MamButton(label: l.cancel, onPressed: () => Navigator.of(context).pop()),
        MamButton.primary(
          label: l.pplJoin,
          icon: _busy ? LucideIcons.loader2 : LucideIcons.gitMerge,
          onPressed: _target == null || _busy ? null : _join,
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          MamInput(
            controller: _q,
            autofocus: true,
            placeholder: l.pplFindPerson,
            semanticLabel: l.pplFindPerson,
            onChanged: _debounce.call,
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 288),
            decoration: BoxDecoration(
              border: Border.all(color: c.line),
              borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
            ),
            clipBehavior: Clip.antiAlias,
            child: list.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _persons.fetching ? l.pgLoading : l.pplNobodyMatchesPlain,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final p in list)
                        _MergeRow(person: p, selected: _target?.id == p.id, onTap: () => setState(() => _target = p)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _MergeRow extends StatefulWidget {
  const _MergeRow({required this.person, required this.selected, required this.onTap});
  final FacePerson person;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_MergeRow> createState() => _MergeRowState();
}

class _MergeRowState extends State<_MergeRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l = context.l10n;
    final p = widget.person;
    final on = widget.selected;
    return Semantics(
      selected: on,
      button: true,
      label: personLabel(p.name, l),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: on ? c.accent : (_hover ? c.surface3 : null),
            child: Row(
              children: [
                PersonAvatar.of(p, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    personLabel(p.name, l),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: MamType.sm,
                      color: on ? Colors.white : c.fg,
                      fontStyle: p.name == null ? FontStyle.italic : null,
                    ),
                  ),
                ),
                Text(
                  l.pplMediaCount(p.media),
                  style: TextStyle(fontSize: MamType.xs, color: on ? Colors.white.withValues(alpha: 0.8) : c.fgFaint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
