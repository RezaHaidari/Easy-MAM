import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/ui/strings.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../layout/breakpoints.dart';
import '../../layout/compact_panel.dart';
import '../data_grid.dart';
import '../lucide_glyph.dart';
import '../lucide_icons.dart';
import '../mam_button.dart';
import '../mam_menu.dart';
import '../mam_popover.dart';
import '../page_bar.dart';
import '../mam_segmented.dart';
import '../swipe.dart';
import 'asset_card.dart' show JustifiedLayout, JustifiedRow;
import 'folder_items.dart';
import 'preview_panel.dart';
import 'quick_look.dart';
import 'highlight.dart';
import 'library_options.dart';
import 'type_groups.dart';
import 'result_asset.dart';
import 'result_cards.dart';
import 'sections.dart';
import 'selection.dart';
import 'workspace.dart';

/// What can be done with the assets of a [ResultsView] (the web's `useAssetActions`): menus,
/// the batch bar's buttons and the keyboard call these.
abstract class ResultActions<T> {
  void open(T item, {double? seconds});

  /// The right-click menu of [item] (acting on [selection] when it is part of it).
  /// [quickLook] adds Quick look.
  List<MamMenuEntry> menu(T item, List<T> selection, {VoidCallback? quickLook});

  /// Original file and proxy (the Download button's menu).
  List<MamMenuEntry> downloadEntries(List<T> items);
  Future<void> move(List<T> items);
  Future<void> copyTo(List<T> items);
  /// Done once the bookmarks are saved (or could not be).
  Future<void> toggleFavorite(List<T> items);
  Future<void> remove(List<T> items);
  void cut(List<T> items);
  void copyToClipboard(List<T> items);
  Future<void> rename(T item);

  /// One asset shared from the batch bar (null: no Share button).
  void Function(BuildContext button)? share(T item) => null;

  /// Find similar media (null: not offered).
  VoidCallback? findSimilar(T item) => null;

  /// Wraps a card or row so it can be dragged (onto folders, out of the app).
  Widget draggable(T item, List<T> selection, Widget child) => child;

  /// Edit: tags, metadata, rating or names of the selection (null: no Edit button).
  VoidCallback? edit(List<T> items) => null;

  /// The Rate button's menu (null: ratings are off here).
  List<MamMenuEntry>? rateEntries(List<T> items) => null;

  /// Rates [items] (Shift+1…5; null clears). Does nothing where ratings are off.
  Future<void> rate(List<T> items, int? rating) async {}

  /// The batch bar's "…" menu: contact sheet, CSV export.
  List<MamMenuEntry> moreEntries(List<T> items) => const [];

  /// On empty space, for everything listed: "Contact sheet of these N", "Export these N as CSV".
  List<MamMenuEntry> resultsEntries(List<T> items) => const [];
}

/// The page's own content of the docked preview and quick look.
abstract class ResultMedia<T> {
  /// The player, picture viewer or document of [item] ([quickLook]: the full window).
  Widget media(BuildContext context, T item, {required bool quickLook, double? startAt});

  /// The preview's tabs after Info: (id, label, badge, content).
  List<PreviewTab> tabs(BuildContext context, T item);
}

/// A fact about a list for the phone's info sheet: "Duration" · "12 min". [action] is a
/// link after the value ("Show all").
class ResultsFact {
  const ResultsFact(this.label, this.value, {this.action, this.onAction});

  final String label;
  final String value;
  final String? action;
  final VoidCallback? onAction;
}

/// Everything below a page's own controls: the toolbar (or the batch bar while something is
/// selected), the chosen view, selection with the rubber band, the keyboard, menus, the
/// docked preview and quick look (the web's `results/results-view.tsx`). Shared by the
/// library, favorites and search.
class ResultsView<T> extends ConsumerStatefulWidget {
  const ResultsView({
    super.key,
    required this.page,
    required this.items,
    required this.asset,
    required this.actions,
    required this.media,
    required this.empty,
    this.total,
    this.loading = false,
    this.fetchingMore = false,
    this.hasMore = false,
    this.loadMore,
    this.heading,
    this.aside,
    this.infoTitle,
    this.facts = const [],
    this.factsNote,
    this.before,
    this.ranked = true,
    this.initialFocus,
    this.folderItems,
    this.backgroundMenu,
    this.onSelectionChange,
    this.defaultSort = ResultsSort.relevance,
    this.highlight,
    this.mode,
    this.onMode,
    this.sort,
    this.onSort,
    this.leading = const [],
    this.group,
    this.onTopSection,
    this.openWith = AssetOpen.page,
    this.tools,
    this.viewOptions,
  });

  /// Phones: a row of the View menu for the page's own view options (in place of a button).
  final MamMenuEntry? viewOptions;

  /// Double-click / Enter opens the asset page (default) or Quick look (Library options).
  final AssetOpen openWith;

  /// Extra toolbar buttons, before the preview button (View options).
  final Widget? tools;

  /// Cards at the start of the grid, before the assets: files uploading into the folder on
  /// screen (`uploadsInto`). Built with the label shown or not.
  final List<Widget Function(bool showLabel)> leading;

  /// The words searched for, marked in the names.
  final String? highlight;

  /// The view and sort when the page keeps them (the search, in its address); otherwise
  /// they are remembered per [page].
  final ResultsMode? mode;
  final ValueChanged<ResultsMode>? onMode;
  final ResultsSort? sort;
  final ValueChanged<ResultsSort>? onSort;

  /// Where the view and sort are remembered (`library`, `favorites`, `search`).
  final String page;
  final List<T> items;
  final ResultAsset Function(T item) asset;
  final ResultActions<T> actions;
  final ResultMedia<T> media;
  final Widget empty;
  final int? total;
  final bool loading;
  final bool fetchingMore;
  final bool hasMore;
  final VoidCallback? loadMore;

  /// Left part of the toolbar.
  final Widget? heading;

  /// Notes and switches about this list, after the result count.
  final Widget? aside;

  /// Phones: the info sheet's title (Info by default).
  final String? infoTitle;

  /// Phones: what the info sheet lists after the result count, in place of [aside] (the
  /// folder's items, running time and size).
  final List<ResultsFact> facts;

  /// Phones: a line under [facts] (what they count, and when).
  final String? factsNote;

  /// Above the results.
  final Widget? before;

  /// The server ranked the results (otherwise relevance reads "Default order").
  final bool ranked;

  /// Select and reveal this item's key once it is loaded ("Show in folder").
  final String? initialFocus;

  /// Folders shown before the assets (the library).
  final FolderItems? folderItems;

  /// Right-click on empty space: the page's commands around the view's own [entries].
  final List<MamMenuEntry> Function(List<MamMenuEntry> entries)? backgroundMenu;
  final ValueChanged<List<T>>? onSelectionChange;
  final ResultsSort defaultSort;

  /// Headings over runs of the items (a day on the timeline), in the grid, the photo wall and
  /// the filmstrip; the items keep [defaultSort] (no sort menu) and the heading at the top stays
  /// pinned while its items scroll under it.
  final List<ViewSection> Function(List<T> items)? group;

  /// The section at the top of the view changed (with [group]).
  final ValueChanged<String>? onTopSection;

  @override
  ConsumerState<ResultsView<T>> createState() => ResultsViewState<T>();
}

const _gap = 12.0;
const _pad = 16.0;
const _gapWall = 6.0;

/// Shift + these digits rate the selection (`0` clears).
final _ratingKeys = {
  LogicalKeyboardKey.digit0: 0,
  LogicalKeyboardKey.digit1: 1,
  LogicalKeyboardKey.digit2: 2,
  LogicalKeyboardKey.digit3: 3,
  LogicalKeyboardKey.digit4: 4,
  LogicalKeyboardKey.digit5: 5,
};

/// Height of a section heading row.
const _headerH = 44.0;

/// The keys of the views (`1` … `4`).
final _viewKeys = {
  LogicalKeyboardKey.digit1: ResultsMode.grid,
  LogicalKeyboardKey.digit2: ResultsMode.justified,
  LogicalKeyboardKey.digit3: ResultsMode.list,
  LogicalKeyboardKey.digit4: ResultsMode.filmstrip,
};

class ResultsViewState<T> extends ConsumerState<ResultsView<T>> {
  final _sel = SelectionController();
  final _registry = TileRegistry();
  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'results');
  final _gridFocus = FocusNode(debugLabel: 'results-list');
  String? _focusKey;
  int? _anchor;
  var _previewOpen = true;
  String? _previewKey;
  double? _startAt;
  String? _revealed;

  // The last click, to tell a double click.
  String? _lastClick;
  DateTime _lastClickAt = DateTime(0);

  /// The last press (the tile under it, where and when): a double-click keeps to the asset it
  /// began on even when the preview panel moved the cards between its two clicks (the web's
  /// `useStableDoubleClick`).
  ({String? key, Offset at, Duration time})? _firstPress;

  /// The asset a stray second press belongs to, until it is released.
  String? _strayFor;

  /// Clicks the stray press would still make (on whatever was under it) are ignored until then.
  DateTime _ignoreClicksUntil = DateTime(0);

  /// While the panel is closed, a click opens it only once it cannot be the first half of a
  /// double-click (the panel narrows the results; a double-click goes straight to the asset).
  Timer? _panelTimer;
  static const _panelDelay = Duration(milliseconds: 350);

  /// The current layout, for the keyboard (set while building).
  _Nav? _nav;

  ResultsMode get _mode => widget.mode ?? ref.read(workspaceProvider).mode(widget.page);
  ResultsSort get _sortValue =>
      widget.sort ?? ref.read(workspaceProvider).sort(widget.page, fallback: widget.defaultSort);

  late List<T> _items;
  late Map<String, int> _index;

  /// The headings of [ResultsView.group] (null: none).
  List<ViewSection>? _sections;

  /// Tops of the rows of the sectioned view on screen, and which section each row is in.
  List<double> _rowTops = const [];
  List<int> _rowSection = const [];
  List<bool> _rowHeader = const [];
  final _pinned = ValueNotifier<ViewSection?>(null);
  String? _topKey;

  /// Grouped by media type right now.
  var _byType = false;

  /// More than one kind of media is loaded (the toolbar offers grouping only then).
  bool _mixed = false;

  String _key(T item) => widget.asset(item).key;

  @override
  void initState() {
    super.initState();
    _sel.addListener(_changed);
    _scroll.addListener(_trackTop);
  }

  /// The section whose rows are at the top: reported (the timeline's scrubber follows it) and
  /// pinned while its heading has scrolled away, but not while the next heading comes in under it.
  void _trackTop() {
    final sections = _sections;
    if (sections == null || _rowTops.isEmpty || !_scroll.hasClients) return;
    final offset = _scroll.offset;
    var r = 0;
    while (r + 1 < _rowTops.length && _rowTops[r + 1] <= offset) {
      r++;
    }
    final at = _rowSection[r];
    if (at >= sections.length) return;
    final key = sections[at].key;
    if (key != _topKey) {
      _topKey = key;
      widget.onTopSection?.call(key);
    }
    var incoming = false;
    for (var i = r + 1; i < _rowTops.length && _rowTops[i] < offset + _headerH; i++) {
      if (_rowTops[i] > offset && _rowHeader[i]) incoming = true;
    }
    _pinned.value = _rowTops[r] < offset && !incoming ? sections[at] : null;
  }

  /// Records the rows of a sectioned view for [_trackTop].
  void _setRows(List<double> heights, List<int> section, List<bool> header, double top) {
    final tops = <double>[];
    var y = top;
    for (final h in heights) {
      tops.add(y);
      y += h;
    }
    _rowTops = tops;
    _rowSection = section;
    _rowHeader = header;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _trackTop();
    });
  }

  /// A view with its pinned heading over it.
  Widget _withPinned(Widget view, {double pad = _pad}) => Stack(
    fit: StackFit.expand,
    children: [
      view,
      ValueListenableBuilder<ViewSection?>(
        valueListenable: _pinned,
        builder: (context, section, _) => section == null
            ? const SizedBox.shrink()
            : Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: _headerH,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.mam.surface0,
                      border: Border(bottom: BorderSide(color: context.mam.line)),
                    ),
                    child: SectionHeading(section: section, pad: pad),
                  ),
                ),
              ),
      ),
    ],
  );

  void _changed() {
    if (!mounted) return;
    setState(() {});
    widget.onSelectionChange?.call(_selected);
  }

  @override
  void dispose() {
    _panelTimer?.cancel();
    _sel
      ..removeListener(_changed)
      ..dispose();
    _scroll.dispose();
    _pinned.dispose();
    _focus.dispose();
    _gridFocus.dispose();
    super.dispose();
  }

  List<T> get _selected => [
    for (final a in _items)
      if (_sel.contains(_key(a))) a,
  ];

  List<FolderEntry> get _selectedFolders => [
    for (final f in widget.folderItems?.folders ?? const <FolderEntry>[])
      if (_sel.contains(folderKey(f.id))) f,
  ];

  T? get _focusItem => _focusKey == null ? null : _at(_index[_focusKey]);
  T? _at(int? i) => i == null || i < 0 || i >= _items.length ? null : _items[i];
  T? get _previewItem => _previewKey == null ? null : _at(_index[_previewKey]);

  void _selectOnly(T a) {
    final k = _key(a);
    _sel.replace({k});
    _focusKey = k;
    _anchor = _index[k];
  }

  void _selectRange(int to) {
    final from = _anchor ?? to;
    final (a, b) = (math.min(from, to), math.max(from, to));
    _sel.replace({for (var i = a; i <= b; i++) _key(_items[i])});
    _focusKey = _key(_items[to]);
  }

  void _toggle(T a) {
    final k = _key(a);
    final next = {..._sel.ids};
    next.contains(k) ? next.remove(k) : next.add(k);
    _sel.replace(next);
    _focusKey = k;
    _anchor = _index[k];
  }

  String? _tileAt(Offset global) => _registry.visible().where((t) => t.$2.contains(global)).firstOrNull?.$1;

  /// A press close in time and place to a press on a tile, on something else: the second
  /// click of a double-click whose first click moved the cards.
  bool _isStray(PointerDownEvent e) {
    final p = _firstPress;
    if (p == null || p.key == null || e.buttons != kPrimaryButton) return false;
    final near = (e.position - p.at).distance <= (e.kind == PointerDeviceKind.touch ? 24 : 6);
    return near && e.timeStamp - p.time < SelectionController.doubleClick && _tileAt(e.position) != p.key;
  }

  void _onPress(PointerDownEvent e) {
    if (e.buttons != kPrimaryButton) {
      _firstPress = _strayFor = null;
      return;
    }
    if (_isStray(e)) {
      _strayFor = _firstPress!.key;
      return;
    }
    _strayFor = null;
    _firstPress = (key: _tileAt(e.position), at: e.position, time: e.timeStamp);
  }

  /// The stray press let go: its double-click opens the asset it began on.
  void _onRelease(PointerUpEvent e) {
    final key = _strayFor;
    if (key == null) return;
    _strayFor = _firstPress = null;
    _ignoreClicksUntil = DateTime.now().add(const Duration(milliseconds: 200));
    final a = _at(_index[key]);
    if (a != null) _open(a);
  }

  /// Shows [a] in the preview: at once while the panel is open, else once the click cannot be
  /// the first half of a double-click.
  void _previewOnClick(T a) {
    _panelTimer?.cancel();
    final k = _key(a);
    final open = _previewOpen && _previewItem != null && !WindowSize.of(context).isCompact;
    if (open) {
      setState(() {
        _previewKey = k;
        _startAt = null;
      });
      return;
    }
    _panelTimer = Timer(_panelDelay, () {
      if (!mounted) return;
      setState(() {
        _previewKey = k;
        _startAt = null;
      });
    });
  }

  /// A click on a card: selects it (⌘ adds, ⇧ a range) and shows it in the preview; a
  /// double click opens it. Touch screens open with a tap unless selecting.
  void _click(T a) {
    if (DateTime.now().isBefore(_ignoreClicksUntil)) return;
    final k = _key(a);
    if (!isDesktopPlatform && !_sel.selecting) {
      _open(a);
      return;
    }
    if (!isDesktopPlatform) {
      _toggle(a);
      return;
    }
    _focus.requestFocus();
    final keys = HardwareKeyboard.instance;
    final ctrl = keys.isMetaPressed || keys.isControlPressed;
    final now = DateTime.now();
    final double =
        !ctrl &&
        !keys.isShiftPressed &&
        _lastClick == k &&
        now.difference(_lastClickAt) < SelectionController.doubleClick;
    _lastClick = k;
    _lastClickAt = double ? DateTime(0) : now;
    if (!double) _previewOnClick(a);
    if (keys.isShiftPressed) {
      _selectRange(_index[k]!);
    } else if (ctrl) {
      _toggle(a);
    } else {
      _selectOnly(a);
    }
    if (double) _open(a);
  }

  /// Opens [a] as the Library options say: its page, or Quick look in place.
  void _open(T a) {
    _panelTimer?.cancel();
    widget.openWith == AssetOpen.quickLook ? _quickLook(a) : widget.actions.open(a);
  }

  void _selectAll() => _sel.replace({for (final a in _items) _key(a)});

  void _clear() {
    _sel.replace(const {});
    setState(() => _previewKey = null);
  }

  /// I / the toolbar button: hide the panel, or show it with the asset under the cursor.
  void _togglePreview() {
    final preview = _previewItem;
    if (CompactPanelHost.active(context)) {
      final item = preview ?? _focusItem ?? _items.firstOrNull;
      if (item != null) {
        unawaited(
          showModalBottomSheet<void>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (sheet) => FractionallySizedBox(
              heightFactor: 0.95,
              child: PreviewPanel<T>(
                item: item,
                asset: widget.asset(item),
                count: _sel.count,
                actions: widget.actions,
                media: widget.media,
                startAt: _startAt,
                onClose: () => Navigator.pop(sheet),
                onQuickLook: () => _quickLook(item),
              ),
            ),
          ),
        );
      }
      return;
    }
    setState(() {
      if (!_previewOpen || preview == null) {
        final focus = _focusItem;
        final pick = preview ?? (focus != null && _sel.contains(_key(focus)) ? focus : _selected.lastOrNull);
        if (pick != null) _previewKey = _key(pick);
        _previewOpen = true;
      } else {
        _previewOpen = false;
      }
    });
  }

  void _quickLook(T a) {
    final i = _index[_key(a)];
    if (i == null) return;
    unawaited(
      showQuickLook<T>(
        context,
        items: _items,
        index: i,
        asset: widget.asset,
        media: widget.media,
        onOpen: widget.actions.open,
        onIndex: (j) {
          _selectOnly(_items[j]);
          _nav?.reveal(j);
        },
        onRate: widget.actions.rateEntries(_items) == null ? null : (a, n) => widget.actions.rate([a], n),
      ).then((_) => _focus.requestFocus()),
    );
  }

  void _toggleGrouped() => unawaited(ref.setWorkspace({'group_by_type': !ref.read(workspaceProvider).groupByType}));

  void _setMode(ResultsMode m) =>
      widget.onMode != null ? widget.onMode!(m) : unawaited(ref.setPagePref('${widget.page}.view', m.name));
  void _setSort(ResultsSort s) =>
      widget.onSort != null ? widget.onSort!(s) : unawaited(ref.setPagePref('${widget.page}.sort', s.name));
  CardSize _thumbnailSize(Workspace ws) => ws.thumbnailSize(panel: CompactPanelHost.active(context));
  void _setSize(CardSize s) => unawaited(ref.setThumbnailSize(s, panel: CompactPanelHost.active(context)));

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isAltPressed) return KeyEventResult.ignored;
    final ctrl = keys.isMetaPressed || keys.isControlPressed;
    final k = e.logicalKey;
    final at = _focusKey == null ? -1 : (_index[_focusKey] ?? -1);
    final selected = _selected;
    final focus = _focusItem;
    final moves = {
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.pageUp,
      LogicalKeyboardKey.pageDown,
    };
    if (moves.contains(k) && _nav != null && _items.isNotEmpty) {
      final to = at < 0 ? 0 : _nav!.move(at, k);
      if (keys.isShiftPressed) {
        _anchor ??= math.max(0, at);
        _selectRange(to);
      } else {
        _selectOnly(_items[to]);
      }
      if (_previewKey != null) setState(() => _previewKey = _key(_items[to]));
      _nav!.reveal(to);
    } else if (k == LogicalKeyboardKey.home && _items.isNotEmpty) {
      _selectOnly(_items.first);
      _nav?.reveal(0);
    } else if (k == LogicalKeyboardKey.end && _items.isNotEmpty) {
      _selectOnly(_items.last);
      _nav?.reveal(_items.length - 1);
    } else if (k == LogicalKeyboardKey.space && focus != null) {
      _quickLook(focus);
    } else if (k == LogicalKeyboardKey.enter && focus != null) {
      _open(focus);
    } else if (ctrl && k == LogicalKeyboardKey.keyA) {
      _selectAll();
    } else if (ctrl && k == LogicalKeyboardKey.keyC && selected.isNotEmpty) {
      widget.actions.copyToClipboard(selected);
    } else if (ctrl && k == LogicalKeyboardKey.keyX && selected.isNotEmpty) {
      widget.actions.cut(selected);
    } else if (k == LogicalKeyboardKey.f2 && focus != null) {
      unawaited(widget.actions.rename(focus));
    } else if (keys.isShiftPressed &&
        !ctrl &&
        _ratingKeys.containsKey(k) &&
        selected.isNotEmpty &&
        widget.actions.rateEntries(selected) != null) {
      // Shift+1…5 rates the selection, Shift+0 clears (plain numbers switch the view).
      final n = _ratingKeys[k]!;
      unawaited(widget.actions.rate(selected, n == 0 ? null : n));
    } else if (k == LogicalKeyboardKey.keyB && !ctrl && selected.isNotEmpty) {
      widget.actions.toggleFavorite(selected);
    } else if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) && selected.isNotEmpty) {
      unawaited(widget.actions.remove(selected));
    } else if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) &&
        _selectedFolders.isNotEmpty &&
        widget.folderItems?.onDeleteSelected != null) {
      widget.folderItems!.onDeleteSelected!(_selectedFolders);
    } else if (k == LogicalKeyboardKey.escape && _sel.isNotEmpty) {
      _clear();
    } else if (k == LogicalKeyboardKey.keyI && !ctrl) {
      _togglePreview();
    } else if (_viewKeys[k] != null && !ctrl) {
      _setMode(_viewKeys[k]!);
    } else if ((k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd) &&
        !ctrl) {
      final s = _thumbnailSize(ref.read(workspaceProvider));
      _setSize(CardSize.values[math.min(CardSize.values.length - 1, s.index + 1)]);
    } else if ((k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract) && !ctrl) {
      final s = _thumbnailSize(ref.read(workspaceProvider));
      _setSize(CardSize.values[math.max(0, s.index - 1)]);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// View commands for a right-click on empty space ([compact]: the toolbar's View button;
  /// [phone]: its short phone menu).
  List<MamMenuEntry> _viewEntries({bool compact = false, bool phone = false}) {
    final ws = ref.read(workspaceProvider);
    final mode = _mode;
    final sort = _sortValue;
    const modeNames = [
      (ResultsMode.grid, '1'),
      (ResultsMode.justified, '2'),
      (ResultsMode.list, '3'),
      (ResultsMode.filmstrip, '4'),
    ];
    String modeName(ResultsMode m) => switch (m) {
      ResultsMode.grid => tr.libGrid,
      ResultsMode.justified => tr.libPhotoWall,
      ResultsMode.list => tr.libList,
      ResultsMode.filmstrip => tr.libFilmstripMenu,
    };
    final modes = [
      for (final (m, key) in modeNames)
        MamMenuItem(label: modeName(m), shortcut: phone ? null : key, checked: mode == m, onSelect: () => _setMode(m)),
    ];
    final sizes = MamSubmenu(
      label: tr.libThumbnailSize,
      icon: LucideIcons.image,
      items: [
        for (final z in CardSize.values)
          MamMenuItem(label: z.name.toUpperCase(), checked: _thumbnailSize(ws) == z, onSelect: () => _setSize(z)),
      ],
    );
    if (phone) {
      // Phones: a few short rows; the layout and the actions on the list are one row each,
      // and there is no preview panel to show.
      final actions = [
        MamMenuItem(label: tr.libSelectAll, disabled: _items.isEmpty, onSelect: _selectAll),
        if (_sel.isNotEmpty) MamMenuItem(label: tr.libClearSelection, onSelect: () => _sel.replace(const {})),
        if (_items.isNotEmpty) ...widget.actions.resultsEntries(_items),
      ];
      return [
        MamSubmenu(label: tr.phoneViewLayout(modeName(mode)), icon: LucideIcons.layoutGrid, items: modes),
        if (mode == ResultsMode.grid || mode == ResultsMode.justified) sizes,
        MamMenuItem(
          label: tr.libOptNames,
          checked: ws.cardLabels,
          onSelect: () => unawaited(ref.setWorkspace({'card_labels': !ws.cardLabels})),
        ),
        if (widget.group == null)
          MamMenuItem(
            label: tr.phoneViewGroup,
            icon: LucideIcons.layers,
            checked: ws.groupByType,
            onSelect: _toggleGrouped,
          ),
        ?widget.viewOptions,
        const MamMenuSeparator(),
        MamSubmenu(label: tr.phoneViewActions, icon: LucideIcons.listChecks, items: actions),
      ];
    }
    return [
      if (compact) ...modes else MamSubmenu(label: tr.libView, icon: LucideIcons.layoutGrid, items: modes),
      if (!compact)
        MamSubmenu(
          label: tr.libSortBy,
          icon: LucideIcons.rows,
          items: [
            for (final s in ResultsSort.values)
              MamMenuItem(
                label: sortLabel(s, ranked: widget.ranked),
                checked: sort == s,
                onSelect: () => _setSort(s),
              ),
          ],
        ),
      if (mode == ResultsMode.grid || mode == ResultsMode.justified) sizes,
      MamMenuItem(
        label: tr.libShowNamesUnderThumbnails,
        checked: ws.cardLabels,
        onSelect: () => unawaited(ref.setWorkspace({'card_labels': !ws.cardLabels})),
      ),
      if (widget.group == null)
        MamMenuItem(
          label: tr.browseGroupByMediaType,
          icon: LucideIcons.layers,
          checked: ws.groupByType,
          onSelect: _toggleGrouped,
        ),
      const MamMenuSeparator(),
      MamMenuItem(label: tr.libSelectAll, shortcut: 'Ctrl+A', disabled: _items.isEmpty, onSelect: _selectAll),
      if (_sel.isNotEmpty)
        MamMenuItem(label: tr.libClearSelection, shortcut: 'Esc', onSelect: () => _sel.replace(const {})),
      MamMenuItem(
        label: _previewOpen ? tr.libHidePreviewPanel : tr.libShowPreviewPanel,
        icon: LucideIcons.eye,
        shortcut: 'I',
        onSelect: _togglePreview,
      ),
      if (_items.isNotEmpty && widget.actions.resultsEntries(_items).isNotEmpty) ...[
        const MamMenuSeparator(),
        ...widget.actions.resultsEntries(_items),
      ],
    ];
  }

  List<MamMenuEntry> _backgroundEntries() {
    final view = _viewEntries();
    return widget.backgroundMenu?.call(view) ?? view;
  }

  /// A right-click on a card: it is selected first (unless already part of the selection).
  List<MamMenuEntry> _assetMenu(T a) {
    if (!_sel.contains(_key(a))) _selectOnly(a);
    return widget.actions.menu(a, _selected, quickLook: () => _quickLook(a));
  }

  @override
  Widget build(BuildContext context) => TypeTintScope(
    tint: ref.watch(workspaceProvider.select((w) => w.typeTint)),
    child: HighlightScope(text: widget.highlight, child: _build(context)),
  );

  Widget _build(BuildContext context) {
    final ws = ref.watch(workspaceProvider);
    final mode = widget.mode ?? ws.mode(widget.page);
    final sort = widget.group != null
        ? widget.defaultSort
        : (widget.sort ?? ws.sort(widget.page, fallback: widget.defaultSort));
    _items = sortResults(widget.items, sort, widget.asset);
    // "Group by media type": video, photos, documents … under their own headings. Not beside
    // folders.
    final folderList = widget.folderItems;
    final canGroup =
        widget.group == null &&
        (folderList?.folders.isEmpty ?? true) &&
        folderList?.draft == null &&
        widget.leading.isEmpty;
    final firstGroup = _items.isEmpty ? 0 : kindGroup(widget.asset(_items.first).kind);
    _mixed = canGroup && _items.any((a) => kindGroup(widget.asset(a).kind) != firstGroup);
    _byType = canGroup && ws.groupByType;
    if (widget.group != null) {
      _sections = widget.group!(_items);
    } else if (_byType) {
      final g = groupByMediaType(_items, (a) => typeGroups[kindGroup(widget.asset(a).kind)].types.first);
      _items = g.items;
      _sections = [
        for (final r in g.runs)
          ViewSection(
            key: typeGroups[r.group].id,
            start: r.start,
            count: r.count,
            label: _TypeHeading(
              kind: widget.asset(_items[r.start]).kind,
              label: typeGroups[r.group].label(context.l10n),
            ),
            detail: _thousands(r.count),
          ),
      ];
    } else {
      _sections = null;
    }
    _index = {for (final (i, a) in _items.indexed) _key(a): i};
    if (_sections == null) _pinned.value = null;

    // Drop selected items that left the results (a new folder, a deletion).
    final shown = {
      ..._index.keys,
      for (final f in widget.folderItems?.folders ?? const <FolderEntry>[]) folderKey(f.id),
    };
    if (_sel.ids.any((k) => !shown.contains(k))) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sel.retain(shown.contains));
    }
    // "Show in folder": select the asset once its page of results has loaded.
    final reveal = widget.initialFocus;
    if (reveal != null && _revealed != reveal && _index.containsKey(reveal)) {
      _revealed = reveal;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _selectOnly(_items[_index[reveal]!]);
        _nav?.reveal(_index[reveal]!);
      });
    }

    final bp = WindowSize.of(context);
    final phone = bp.isCompact;
    final panel = CompactPanelHost.active(context);
    final preview = _previewItem;
    final showPreview = _previewOpen && preview != null && !phone;
    final selected = _selected;
    final folders = widget.folderItems;
    final hasFolders = (folders?.folders.isNotEmpty ?? false) || folders?.draft != null;

    final Widget body;
    if (widget.loading) {
      // The grid it stands for: the same columns and card height, so nothing jumps when it loads.
      final details = CardDisplayScope.of(context).details;
      body = _SkeletonGrid(
        minWidth: (width) => _minCardWidth(ws, width),
        height: (w) => resultCardHeight(w, label: ws.cardLabels, details: details),
      );
    } else if (_items.isEmpty && !hasFolders && (widget.leading.isEmpty || mode != ResultsMode.grid)) {
      body = MamContextMenu(items: _backgroundEntries, child: widget.empty);
    } else {
      body = switch (mode) {
        ResultsMode.list => _list(ws),
        ResultsMode.justified => _justified(ws),
        ResultsMode.filmstrip => _filmstrip(),
        ResultsMode.grid => _grid(ws),
      };
    }

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A selection takes the toolbar's place, so it costs no extra row.
        if (_sel.isNotEmpty && isDesktopPlatform)
          _BatchBar(
            count: _sel.count,
            allSelected: _sel.count == _items.length + (folders?.folders.length ?? 0),
            onClear: () => _sel.replace(const {}),
            onSelectAll: _selectAll,
            onQuickLook: () {
              final pick = preview ?? _focusItem ?? selected.firstOrNull;
              if (pick != null) _quickLook(pick);
            },
            assets: selected,
            actions: widget.actions,
          )
        else
          LayoutBuilder(
            builder: (context, bounds) {
              if (CompactPanelHost.compactToolbar(context) ||
                  (isDesktopPlatform && bounds.maxWidth < 740 && widget.heading == null)) {
                return _compactToolbar();
              }
              return _Toolbar(
                heading: widget.heading,
                aside: widget.aside,
                total: widget.total ?? _items.length,
                loaded: _items.length,
                loading: widget.loading,
                sort: sort,
                onSort: widget.group != null ? null : _setSort,
                mode: mode,
                onMode: _setMode,
                ranked: widget.ranked,
                previewOpen: _previewOpen,
                onPreview: _togglePreview,
                grouped: widget.group != null ? null : (_mixed || _byType ? _byType : null),
                onGrouped: _toggleGrouped,
                size: ws.thumbnailSize(panel: panel),
                onSize: _setSize,
                selecting: !isDesktopPlatform && _sel.selecting,
                onSelecting: isDesktopPlatform ? null : () => _sel.selecting = !_sel.selecting,
                tools: widget.tools,
              );
            },
          ),
        ?widget.before,
        Expanded(
          child: Focus(
            focusNode: _focus,
            onKeyEvent: mode == ResultsMode.list ? null : _onKey,
            child: MamContextMenu(
              items: _backgroundEntries,
              child: MarqueeSelector(
                selection: _sel,
                registry: _registry,
                scroll: _scroll,
                skip: _isStray,
                enabled: isDesktopPlatform && mode != ResultsMode.list && !widget.loading,
                onEmptyClick: () {
                  _focus.requestFocus();
                  setState(() => _previewKey = null);
                },
                child: body,
              ),
            ),
          ),
        ),
        if (!isDesktopPlatform && _sel.selecting) _phoneBar(selected),
      ],
    );

    final view = showPreview
        ? _PreviewSplit(
            results: content,
            // Touch screens: swipe left or right for the next or previous result.
            preview: SwipePager(
              onSwipe: (step) {
                final next = _at((_index[_key(preview)] ?? -1) + step);
                if (next == null) return;
                _selectOnly(next);
                setState(() => _previewKey = _key(next));
              },
              child: PreviewPanel<T>(
                key: ValueKey(_key(preview)),
                item: preview,
                asset: widget.asset(preview),
                count: _sel.count,
                actions: widget.actions,
                media: widget.media,
                startAt: _startAt,
                onClose: () => setState(() => _previewOpen = false),
                onQuickLook: () => _quickLook(preview),
              ),
            ),
          )
        : content;
    // Around the results and the panel: the second press of a double-click is told apart here.
    return Listener(onPointerDown: _onPress, onPointerUp: _onRelease, child: view);
  }

  Widget _phoneBar(List<T> selected) {
    final c = context.mam;
    final a = widget.actions;
    Widget button(IconData icon, String label, VoidCallback? onTap, {bool danger = false}) =>
        IconButton(tooltip: label, color: danger ? c.danger : c.accent, onPressed: onTap, icon: Icon(icon));
    final any = selected.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: c.material,
        border: Border(top: BorderSide(color: c.hairline, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 50,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Builder(
                builder: (b) => button(
                  LucideIcons.download,
                  tr.libDownload,
                  any ? () => unawaited(showMamMenuAt(b, entries: a.downloadEntries(selected))) : null,
                ),
              ),
              button(LucideIcons.bookmark, tr.browseBookmark, any ? () => a.toggleFavorite(selected) : null),
              button(LucideIcons.folderInput, tr.libMove, any ? () => unawaited(a.move(selected)) : null),
              button(LucideIcons.files, tr.libCopyTo, any ? () => unawaited(a.copyTo(selected)) : null),
              button(LucideIcons.trash2, tr.libDelete, any ? () => unawaited(a.remove(selected)) : null, danger: true),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ cards

  /// A card known to the rubber band, with its menu, drag and clicks.
  Widget _tile(T a, Widget card) {
    final k = _key(a);
    return SelectableTile(
      key: ValueKey(k),
      id: k,
      registry: _registry,
      selected: _sel.contains(k),
      showSelection: false,
      child: MamContextMenu(
        items: () => _assetMenu(a),
        title: widget.asset(a).name,
        child: widget.actions.draggable(
          a,
          _sel.contains(k) ? _selected : [a],
          GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _click(a), child: card),
        ),
      ),
    );
  }

  Widget _folderTile(FolderEntry f, {required bool compact}) {
    final items = widget.folderItems!;
    final k = folderKey(f.id);
    return SelectableTile(
      key: ValueKey(k),
      id: k,
      registry: _registry,
      selected: _sel.contains(k),
      showSelection: false,
      child: FolderTile(
        folder: f,
        items: items,
        compact: compact,
        selected: _sel.contains(k),
        onSelect: () {
          if (!_sel.contains(k)) _sel.replace({k});
        },
      ),
    );
  }

  /// The folder cards before the assets (or the draft of a new one).
  List<Widget> _folderCards({required bool compact}) {
    final items = widget.folderItems;
    if (items == null) return const [];
    return [
      if (items.draft != null) FolderTile.draft(items: items, compact: compact),
      for (final f in items.folders) _folderTile(f, compact: compact),
    ];
  }

  Widget _footer() {
    final c = context.mam;
    final loaded = _items.length;
    return SizedBox(
      height: 56,
      child: Center(
        child: widget.fetchingMore
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
                  const SizedBox(width: 8),
                  Text(
                    tr.libLoadingMore,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                  ),
                ],
              )
            : widget.hasMore
            ? MamButton(label: tr.libLoadMore, size: MamButtonSize.sm, onPressed: widget.loadMore)
            : loaded > 0
            ? Text(
                tr.libAllNResultsShown(loaded),
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              )
            : null,
      ),
    );
  }

  /// Fetches the next page when the end comes into view.
  Widget _paged(Widget scrollable) => NotificationListener<ScrollNotification>(
    onNotification: (n) {
      if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 400 && widget.hasMore && !widget.fetchingMore) {
        widget.loadMore?.call();
      }
      return false;
    },
    child: scrollable,
  );

  // ------------------------------------------------------------------ grid

  Widget _compactToolbar() {
    final total = widget.total ?? _items.length;
    final count = widget.loading ? tr.libSearching : tr.libNResults2(total);
    final sort = sortLabel(_sortValue, ranked: widget.ranked);
    return CompactToolbar(
      leading:
          widget.heading ??
          Text(
            count,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MamType.mono(size: 12, color: context.mam.fgMuted),
          ),
      actions: [
        if (widget.heading != null || widget.aside != null || widget.facts.isNotEmpty)
          Builder(
            builder: (anchor) => MamButton.icon(
              icon: LucideIcons.info,
              tooltip: tr.libInfo,
              size: MamButtonSize.sm,
              onPressed: () => showMamPopover<void>(
                anchor,
                width: 280,
                builder: (_) => ResultsInfo(
                  title: widget.infoTitle ?? tr.libInfo,
                  facts: [
                    ResultsFact(
                      tr.phoneInfoResults,
                      widget.loading ? '…' : MaterialLocalizations.of(context).formatDecimal(total),
                    ),
                    ...widget.facts,
                  ],
                  note: widget.factsNote,
                  aside: widget.facts.isEmpty ? widget.aside : null,
                ),
              ),
            ),
          ),
        if (widget.group == null)
          ConstrainedBox(
            // Phones: the sort is an icon; its menu says which one is on.
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 600 ? 32 : 126),
            child: ToolbarMenuButton(
              icon: LucideIcons.arrowUpDown,
              tooltip: tr.libSortBy,
              label: MediaQuery.sizeOf(context).width < 600 ? null : sort,
              entries: () => [
                for (final s in ResultsSort.values)
                  MamMenuItem(
                    label: sortLabel(s, ranked: widget.ranked),
                    checked: _sortValue == s,
                    onSelect: () => _setSort(s),
                  ),
                if (_sortValue != ResultsSort.relevance && _items.length < total)
                  MamMenuLabel(tr.libTheServerRanksSearchResultsSorting(_items.length)),
              ],
            ),
          ),
        // A grid, not sliders: sliders are the search filters.
        ToolbarMenuButton(
          icon: LucideIcons.layoutGrid,
          tooltip: tr.libView,
          entries: () => _viewEntries(compact: true, phone: isNarrowPhone(context)),
        ),
        ?widget.tools,
      ],
    );
  }

  /// The narrowest a grid card may be in a view [width] wide.
  double _minCardWidth(Workspace ws, double width) => CompactPanelHost.active(context)
      ? panelCardWidth[ws.thumbnailSize(panel: true)]!
      : width < 640
      ? 140.0
      : cardWidth[ws.cardSize]!;

  Widget _grid(Workspace ws) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      final inner = math.max(0.0, width - _pad * 2);
      final min = _minCardWidth(ws, width);
      final cols = math.max(1, ((inner + _gap) / (min + _gap)).floor());
      final cardW = (inner - _gap * (cols - 1)) / cols;
      // Without the facts line (Library options) the name sits on a shorter label.
      final h = resultCardHeight(cardW, label: ws.cardLabels, details: CardDisplayScope.of(context).details);
      final folderH = folderCardHeight(cardW);
      final folders = _folderCards(compact: false);
      final foldersHeight = folders.isEmpty ? 0.0 : _pad + (folders.length / cols).ceil() * (folderH + _gap) - _gap;
      final rowH = h + _gap;
      final sections = _sections;
      if (sections != null) return _sectionedGrid(ws, sections, box, cols, h);
      _nav = _Nav(
        move: (i, k) {
          final page = math.max(1, (box.maxHeight / rowH).floor()) * cols;
          final step = switch (k) {
            LogicalKeyboardKey.arrowLeft => -1,
            LogicalKeyboardKey.arrowRight => 1,
            LogicalKeyboardKey.arrowUp => -cols,
            LogicalKeyboardKey.arrowDown => cols,
            LogicalKeyboardKey.pageUp => -page,
            _ => page,
          };
          final rtl = Directionality.of(context) == TextDirection.rtl && step.abs() == 1 ? -1 : 1;
          return (i + step * rtl).clamp(0, _items.length - 1);
        },
        reveal: (i) => _revealOffset(foldersHeight + _pad + (i ~/ cols) * rowH, h, box.maxHeight),
      );
      return _paged(
        CustomScrollView(
          controller: _scroll,
          slivers: [
            if (folders.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(_pad, _pad, _pad, 0),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: _gap,
                    crossAxisSpacing: _gap,
                    mainAxisExtent: folderH,
                  ),
                  delegate: SliverChildListDelegate(folders),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(_pad, _pad, _pad, _pad),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: _gap,
                  crossAxisSpacing: _gap,
                  mainAxisExtent: h,
                ),
                itemCount: widget.leading.length + _items.length,
                itemBuilder: (context, at) {
                  if (at < widget.leading.length) return widget.leading[at](ws.cardLabels);
                  final a = _items[at - widget.leading.length];
                  final k = _key(a);
                  return _tile(
                    a,
                    ResultCard(
                      asset: widget.asset(a),
                      selected: _sel.contains(k),
                      focused: _focusKey == k,
                      showLabel: ws.cardLabels,
                      onToggle: isDesktopPlatform ? () => _toggle(a) : null,
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(child: _footer()),
          ],
        ),
      );
    },
  );

  /// The grid in sections: a heading row before each run of cards (a day on the timeline).
  Widget _sectionedGrid(Workspace ws, List<ViewSection> sections, BoxConstraints box, int cols, double h) {
    final layout = sectionRows([for (final s in sections) (start: s.start, count: s.count)], cols);
    final rows = layout.rows;
    final rowOf = layout.rowOf;
    final heights = [for (final r in rows) r.header ? _headerH : h + _gap];
    _setRows(heights, [for (final r in rows) r.section], [for (final r in rows) r.header], 0);
    double topOf(int r) => heights.take(r).fold(0.0, (s, x) => s + x);
    _nav = _Nav(
      move: (i, k) {
        if (_items.isEmpty) return 0;
        final rtl = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
        if (k == LogicalKeyboardKey.arrowLeft) return (i - rtl).clamp(0, _items.length - 1);
        if (k == LogicalKeyboardKey.arrowRight) return (i + rtl).clamp(0, _items.length - 1);
        final perPage = math.max(1, (box.maxHeight / (h + _gap)).floor());
        final delta = switch (k) {
          LogicalKeyboardKey.arrowUp => -1,
          LogicalKeyboardKey.arrowDown => 1,
          LogicalKeyboardKey.pageUp => -perPage,
          _ => perPage,
        };
        return moveInRows(rows, rowOf, math.min(i, _items.length - 1), delta);
      },
      reveal: (i) => i < rowOf.length ? _revealOffset(topOf(rowOf[i]), h, box.maxHeight) : null,
    );
    return _withPinned(
      _paged(
        CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (context, r) {
                final row = rows[r];
                if (row.header) {
                  return SizedBox(
                    height: _headerH,
                    child: SectionHeading(section: sections[row.section]),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(_pad, 0, _pad, _gap),
                  child: SizedBox(
                    height: h,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var j = 0; j < cols; j++) ...[
                          if (j > 0) const SizedBox(width: _gap),
                          Expanded(
                            child: row.from + j < row.to
                                ? Builder(
                                    builder: (context) {
                                      final a = _items[row.from + j];
                                      final k = _key(a);
                                      return _tile(
                                        a,
                                        ResultCard(
                                          asset: widget.asset(a),
                                          selected: _sel.contains(k),
                                          focused: _focusKey == k,
                                          showLabel: ws.cardLabels,
                                          onToggle: isDesktopPlatform ? () => _toggle(a) : null,
                                        ),
                                      );
                                    },
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
            const SliverPadding(padding: EdgeInsets.only(bottom: _pad - _gap)),
            SliverToBoxAdapter(child: _footer()),
          ],
        ),
      ),
    );
  }

  void _revealOffset(double top, double height, double viewport) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (top < p.pixels) {
      _scroll.jumpTo(math.max(0, top - _pad));
    } else if (top + height > p.pixels + viewport) {
      _scroll.jumpTo(math.min(p.maxScrollExtent, top + height - viewport + _pad));
    }
  }

  // ------------------------------------------------------------------ photo wall

  Widget _justified(Workspace ws) => LayoutBuilder(
    builder: (context, box) {
      final inner = math.max(0.0, box.maxWidth - _pad * 2);
      final panel = CompactPanelHost.active(context);
      final size = ws.thumbnailSize(panel: panel);
      final target = panel ? panelCardWidth[size]! * 9 / 16 : rowHeight[size]!;
      final sections = _sections;
      if (sections != null) return _sectionedWall(ws, sections, box, inner, target);
      final layout = JustifiedLayout(
        width: inner,
        target: target,
        gap: _gapWall,
        ratioAt: (i) => i < _items.length ? widget.asset(_items[i]).ratio : null,
      );
      final rows = <JustifiedRow>[];
      for (var r = layout.row(0); r != null; r = layout.row(rows.length)) {
        rows.add(r);
      }
      final folders = _folderCards(compact: false);
      final folderWidth = panel ? panelCardWidth[size]! : 200.0;
      final fcols = math.max(1, ((inner + _gap) / (folderWidth + _gap)).floor());
      final fw = (inner - _gap * (fcols - 1)) / fcols;
      final folderH = folderCardHeight(fw);
      final foldersHeight = folders.isEmpty ? 0.0 : _pad + (folders.length / fcols).ceil() * (folderH + _gap) - _gap;
      int rowOf(int i) => rows.indexWhere((r) => i >= r.start && i < r.end);
      double topOf(int r) => foldersHeight + _pad + rows.take(r).fold(0.0, (s, x) => s + x.height + _gapWall);
      _nav = _Nav(
        move: (i, k) {
          if (k == LogicalKeyboardKey.arrowLeft) return math.max(0, i - 1);
          if (k == LogicalKeyboardKey.arrowRight) return math.min(_items.length - 1, i + 1);
          final r = rowOf(i);
          if (r < 0) return i;
          final delta = switch (k) {
            LogicalKeyboardKey.arrowUp => -1,
            LogicalKeyboardKey.arrowDown => 1,
            LogicalKeyboardKey.pageUp => -4,
            _ => 4,
          };
          final target = rows[(r + delta).clamp(0, rows.length - 1)];
          final offset = rows[r].widths.take(i - rows[r].start).fold(0.0, (s, w) => s + w);
          var acc = 0.0;
          for (var j = 0; j < target.length; j++) {
            acc += target.widths[j];
            if (acc >= offset) return target.start + j;
          }
          return target.end - 1;
        },
        reveal: (i) {
          final r = rowOf(i);
          if (r >= 0) _revealOffset(topOf(r), rows[r].height, box.maxHeight);
        },
      );
      return _paged(
        CustomScrollView(
          controller: _scroll,
          slivers: [
            if (folders.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(_pad, _pad, _pad, 0),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: fcols,
                    mainAxisSpacing: _gap,
                    crossAxisSpacing: _gap,
                    mainAxisExtent: folderH,
                  ),
                  delegate: SliverChildListDelegate(folders),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.all(_pad),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, r) {
                  final row = rows[r];
                  return Padding(
                    padding: EdgeInsets.only(bottom: r == rows.length - 1 ? 0 : _gapWall),
                    child: SizedBox(
                      height: row.height,
                      child: Row(
                        children: [
                          for (var j = 0; j < row.length; j++) ...[
                            if (j > 0) const SizedBox(width: _gapWall),
                            SizedBox(
                              width: row.widths[j],
                              child: Builder(
                                builder: (context) {
                                  final a = _items[row.start + j];
                                  final k = _key(a);
                                  return _tile(
                                    a,
                                    ResultPhoto(
                                      asset: widget.asset(a),
                                      selected: _sel.contains(k),
                                      focused: _focusKey == k,
                                      showLabel: ws.cardLabels,
                                      onToggle: isDesktopPlatform ? () => _toggle(a) : null,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(child: _footer()),
          ],
        ),
      );
    },
  );

  /// The photo wall in sections: a heading before each run, each run justified on its own.
  Widget _sectionedWall(Workspace ws, List<ViewSection> sections, BoxConstraints box, double inner, double target) {
    // Rows of photos (start, widths, height) or headings (section).
    final rows = <({int section, JustifiedRow? photos})>[];
    for (final (si, s) in sections.indexed) {
      rows.add((section: si, photos: null));
      final layout = JustifiedLayout(
        width: inner,
        target: target,
        gap: _gapWall,
        ratioAt: (i) => i < s.count ? widget.asset(_items[s.start + i]).ratio : null,
      );
      var n = 0;
      for (var r = layout.row(0); r != null; r = layout.row(++n)) {
        rows.add((section: si, photos: r));
      }
    }
    final heights = [for (final r in rows) r.photos == null ? _headerH : r.photos!.height + _gapWall];
    _setRows(heights, [for (final r in rows) r.section], [for (final r in rows) r.photos == null], 0);
    _nav = _Nav(
      move: (i, k) =>
          (i +
                  switch (k) {
                    LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp => -1,
                    LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowDown => 1,
                    LogicalKeyboardKey.pageUp => -10,
                    _ => 10,
                  })
              .clamp(0, math.max(0, _items.length - 1)),
      reveal: (i) {},
    );
    return _withPinned(
      _paged(
        CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (context, r) {
                final row = rows[r];
                final photos = row.photos;
                if (photos == null) {
                  return SizedBox(
                    height: _headerH,
                    child: SectionHeading(section: sections[row.section]),
                  );
                }
                final base = sections[row.section].start;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(_pad, 0, _pad, _gapWall),
                  child: SizedBox(
                    height: photos.height,
                    child: Row(
                      children: [
                        for (var j = 0; j < photos.length; j++) ...[
                          if (j > 0) const SizedBox(width: _gapWall),
                          SizedBox(
                            width: photos.widths[j],
                            child: Builder(
                              builder: (context) {
                                final a = _items[base + photos.start + j];
                                final k = _key(a);
                                return _tile(
                                  a,
                                  ResultPhoto(
                                    asset: widget.asset(a),
                                    selected: _sel.contains(k),
                                    focused: _focusKey == k,
                                    showLabel: ws.cardLabels,
                                    onToggle: isDesktopPlatform ? () => _toggle(a) : null,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
            const SliverPadding(padding: EdgeInsets.only(bottom: _pad)),
            SliverToBoxAdapter(child: _footer()),
          ],
        ),
      ),
    );
  }

  /// The filmstrip in sections: a heading before each run of rows.
  Widget _sectionedFilmstrip(List<ViewSection> sections, BoxConstraints box) {
    const row = ResultFilmRow.extent;
    final rows = <({int section, int? index})>[
      for (final (si, s) in sections.indexed) ...[
        (section: si, index: null),
        for (var i = s.start; i < s.start + s.count; i++) (section: si, index: i),
      ],
    ];
    final heights = [for (final r in rows) r.index == null ? _headerH : row];
    _setRows(heights, [for (final r in rows) r.section], [for (final r in rows) r.index == null], 0);
    _nav = _Nav(
      move: (i, k) =>
          (i +
                  switch (k) {
                    LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp => -1,
                    LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowDown => 1,
                    LogicalKeyboardKey.pageUp => -5,
                    _ => 5,
                  })
              .clamp(0, math.max(0, _items.length - 1)),
      reveal: (i) {},
    );
    return _withPinned(
      _paged(
        CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (context, r) {
                final x = rows[r];
                if (x.index == null) {
                  return SizedBox(
                    height: _headerH,
                    child: SectionHeading(section: sections[x.section], pad: 12),
                  );
                }
                final a = _items[x.index!];
                final k = _key(a);
                return SizedBox(
                  height: row,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: _tile(
                      a,
                      ResultFilmRow(asset: widget.asset(a), selected: _sel.contains(k), focused: _focusKey == k),
                    ),
                  ),
                );
              },
            ),
            SliverToBoxAdapter(child: _footer()),
          ],
        ),
      ),
      pad: 12,
    );
  }

  // ------------------------------------------------------------------ filmstrip

  Widget _filmstrip() => LayoutBuilder(
    builder: (context, box) {
      final folders = _folderCards(compact: true);
      final inner = math.max(0.0, box.maxWidth - 24);
      final fcols = math.max(1, ((inner + 6) / (200 + 6)).floor());
      final foldersHeight = folders.isEmpty ? 0.0 : 8 + (folders.length / fcols).ceil() * 42.0 - 6;
      const row = ResultFilmRow.extent;
      final sections = _sections;
      if (sections != null) return _sectionedFilmstrip(sections, box);
      _nav = _Nav(
        move: (i, k) =>
            (i +
                    switch (k) {
                      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp => -1,
                      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowDown => 1,
                      LogicalKeyboardKey.pageUp => -5,
                      _ => 5,
                    })
                .clamp(0, _items.length - 1),
        reveal: (i) => _revealOffset(foldersHeight + 8 + i * row, row - 8, box.maxHeight),
      );
      return _paged(
        CustomScrollView(
          controller: _scroll,
          slivers: [
            if (folders.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: fcols,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    mainAxisExtent: 36,
                  ),
                  delegate: SliverChildListDelegate(folders),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              sliver: SliverFixedExtentList.builder(
                itemExtent: row,
                itemCount: _items.length,
                itemBuilder: (context, i) {
                  final a = _items[i];
                  final k = _key(a);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _tile(
                      a,
                      ResultFilmRow(asset: widget.asset(a), selected: _sel.contains(k), focused: _focusKey == k),
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(child: _footer()),
          ],
        ),
      );
    },
  );

  // ------------------------------------------------------------------ list

  Widget _list(Workspace ws) {
    final c = context.mam;
    final folders = _folderCards(compact: true);
    _nav = null;
    final columns = <GridColumn<T>>[
      GridColumn(
        id: 'thumb',
        header: '',
        label: tr.libThumbnail,
        width: 72,
        sortable: false,
        resizable: false,
        cell: (context, a) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 60,
              height: 34,
              child: ColoredBox(color: c.mediaBg, child: widget.asset(a).picture(BoxFit.contain, 120)),
            ),
          ),
        ),
      ),
      GridColumn(
        id: 'name',
        header: tr.libName,
        width: 320,
        text: (a) => widget.asset(a).name,
        cell: (context, a) {
          final v = widget.asset(a);
          final tinting = ref.read(workspaceProvider).typeTint;
          return Row(
            children: [
              // A stripe in the colour of the media type.
              if (tinting != TypeTint.off) ...[
                Container(
                  width: 3,
                  height: 20,
                  decoration: BoxDecoration(color: kindMeta(v.kind).color(c), borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: toneColor(c, v.tone), shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              if (v.label != null) ...[
                Semantics(
                  label: tr.browseColourLabel(v.label!.label(context)),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: v.label!.of(context), shape: BoxShape.circle),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: HighlightText(
                  CardDisplayScope.of(context).name(v.name),
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          );
        },
      ),
      GridColumn(id: 'id', header: tr.libMediaId, width: 130, mono: true, text: (a) => widget.asset(a).mediaId),
      GridColumn(
        id: 'type',
        header: tr.libType,
        width: 104,
        text: (a) => kindMeta(widget.asset(a).kind).label,
        cell: (context, a) {
          final m = kindMeta(widget.asset(a).kind);
          return Row(
            children: [
              Icon(m.icon, size: 14, color: m.color(c)),
              const SizedBox(width: 6),
              Flexible(child: Text(m.label, overflow: TextOverflow.ellipsis)),
            ],
          );
        },
      ),
      GridColumn(
        id: 'duration',
        header: tr.libDuration,
        width: 112,
        mono: true,
        align: TextAlign.end,
        sortValue: (a) => widget.asset(a).durationSec,
        text: (a) {
          final v = widget.asset(a);
          return v.playable ? smpte(v.durationSec, v.fps) : '';
        },
      ),
      GridColumn(
        id: 'res',
        header: tr.libResolution,
        width: 120,
        sortValue: (a) => widget.asset(a).height,
        text: (a) => '${widget.asset(a).dimensions} ${widget.asset(a).resolution}'.trim(),
        cell: (context, a) {
          final v = widget.asset(a);
          return Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${v.dimensions} '),
                TextSpan(
                  text: v.resolution,
                  style: TextStyle(color: c.fgFaint),
                ),
              ],
            ),
            style: MamType.mono(size: MamType.sm, color: c.fg),
          );
        },
      ),
      GridColumn(
        id: 'fps',
        header: tr.libFps,
        width: 64,
        mono: true,
        align: TextAlign.end,
        sortValue: (a) => widget.asset(a).fps,
        text: (a) => widget.asset(a).playable ? fpsLabel(widget.asset(a).fps) : '',
      ),
      GridColumn(
        id: 'format',
        header: tr.libFormat,
        width: 90,
        text: (a) => widget.asset(a).format.isNotEmpty ? widget.asset(a).format : widget.asset(a).extension,
      ),
      GridColumn(
        id: 'size',
        header: tr.libSize,
        width: 90,
        mono: true,
        align: TextAlign.end,
        sortValue: (a) => widget.asset(a).size,
        text: (a) => formatBytesWeb(widget.asset(a).size),
      ),
      GridColumn(
        id: 'created',
        header: tr.libCreated,
        width: 150,
        mono: true,
        sortValue: (a) => widget.asset(a).created?.millisecondsSinceEpoch ?? 0,
        text: (a) => formatDateTime(widget.asset(a).created),
      ),
      GridColumn(id: 'by', header: tr.libCreatedBy, width: 120, text: (a) => widget.asset(a).createdBy),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (folders.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxHeight: 176),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final inner = math.max(0.0, box.maxWidth - 24);
                final cols = math.max(1, ((inner + 6) / (200 + 6)).floor());
                return GridView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    mainAxisExtent: 36,
                  ),
                  children: folders,
                );
              },
            ),
          ),
        Expanded(
          child: MamDataGrid<T>(
            rows: _items,
            columns: columns,
            rowId: _key,
            storageKey: 'results',
            rowHeight: 38,
            focusNode: _gridFocus,
            selection: _sel.ids.toSet(),
            onSelectionChange: (ids) {
              _sel.replace(ids.toSet());
              _focusKey = ids.lastOrNull;
            },
            onRowClick: _previewOnClick,
            onActivate: _open,
            rowMenu: (a, sel) => widget.actions.menu(a, sel, quickLook: () => _quickLook(a)),
            onEndReached: () {
              if (widget.hasMore && !widget.fetchingMore) widget.loadMore?.call();
            },
            rowWrapper: (a, row) => widget.actions.draggable(a, _sel.contains(_key(a)) ? _selected : [a], row),
            onExtraKey: (e, row) {
              final keys = HardwareKeyboard.instance;
              if (e.logicalKey == LogicalKeyboardKey.space && row != null) {
                _quickLook(row);
                return true;
              }
              if (e.logicalKey == LogicalKeyboardKey.keyI && !keys.isMetaPressed && !keys.isControlPressed) {
                _togglePreview();
                return true;
              }
              return false;
            },
          ),
        ),
        if (widget.hasMore || widget.fetchingMore)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.line)),
            ),
            child: _footer(),
          ),
      ],
    );
  }
}

/// How the keyboard cursor moves in the view on screen, and how an item is scrolled to.
class _Nav {
  _Nav({required this.move, required this.reveal});
  final int Function(int index, LogicalKeyboardKey key) move;
  final void Function(int index) reveal;
}

/// "Best match" (or "Default order" for unranked lists), "Newest first" …
String sortLabel(ResultsSort s, {required bool ranked}) => switch (s) {
  ResultsSort.relevance => ranked ? tr.libBestMatch : tr.libDefaultOrder,
  ResultsSort.newest => tr.libNewestFirst,
  ResultsSort.oldest => tr.libOldestFirst,
  ResultsSort.name => tr.libNameAZ,
  ResultsSort.nameDesc => tr.libNameZA,
  ResultsSort.longest => tr.libLongestFirst,
  ResultsSort.shortest => tr.libShortestFirst,
  ResultsSort.largest => tr.libLargestFileFirst,
};

/// The results toolbar (`Toolbar`): heading, count, sort, view switch, size slider, preview.
class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.heading,
    required this.aside,
    required this.grouped,
    required this.onGrouped,
    required this.total,
    required this.loaded,
    required this.loading,
    required this.sort,
    required this.onSort,
    required this.mode,
    required this.onMode,
    required this.ranked,
    required this.previewOpen,
    required this.onPreview,
    required this.size,
    required this.onSize,
    required this.selecting,
    required this.onSelecting,
    this.tools,
  });

  final Widget? heading;

  /// Before the preview button (View options).
  final Widget? tools;
  final Widget? aside;

  /// Grouped by media type (null: no button, nothing to group).
  final bool? grouped;
  final VoidCallback onGrouped;
  final int total;
  final int loaded;
  final bool loading;
  final ResultsSort sort;
  final ValueChanged<ResultsSort>? onSort;
  final ResultsMode mode;
  final ValueChanged<ResultsMode> onMode;
  final bool ranked;
  final bool previewOpen;
  final VoidCallback onPreview;
  final CardSize size;
  final ValueChanged<CardSize> onSize;
  final bool selecting;
  final VoidCallback? onSelecting;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final width = MediaQuery.sizeOf(context).width;
    final partial = onSort != null && sort != ResultsSort.relevance && loaded < total;
    final panel = CompactPanelHost.active(context);
    return Container(
      height: usesDesktopSizes ? 40 : 44,
      padding: EdgeInsets.symmetric(horizontal: width >= 768 ? 16 : 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          if (heading != null) ...[heading!, const SizedBox(width: 8)],
          loading
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
                    const SizedBox(width: 6),
                    Text(
                      tr.libSearching,
                      style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                    ),
                  ],
                )
              : Text(
                  tr.libNResults(_thousands(total)),
                  style: MamType.mono(size: MamType.sm, color: c.fgMuted),
                  semanticsLabel: tr.libNResults2(total),
                ),
          if (aside != null) ...[const SizedBox(width: 8), aside!],
          const SizedBox(width: 8),
          // A narrow bar scrolls its controls, as the web's does.
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                children: [
                  if (onSelecting != null) ...[
                    MamButton(
                      label: selecting ? context.l10n.done : context.l10n.selectItems,
                      variant: MamButtonVariant.toolbar,
                      size: MamButtonSize.sm,
                      onPressed: onSelecting,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (onSort != null)
                    MamSelect<ResultsSort>(
                      value: sort,
                      width: 160,
                      tooltip: tr.libSort,
                      options: [for (final s in ResultsSort.values) (s, sortLabel(s, ranked: ranked))],
                      onChanged: onSort!,
                    ),
                  if (partial) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: tr.libTheServerRanksSearchResultsSorting(loaded),
                      child: Icon(LucideIcons.info, size: 14, color: c.fgFaint),
                    ),
                  ],
                  const SizedBox(width: 6),
                  MamSegmented<ResultsMode>(
                    selected: mode,
                    onChanged: onMode,
                    segments: [
                      MamSegment(
                        value: ResultsMode.grid,
                        iconWidget: const LucideIcon(LucideGlyph.grid2x2),
                        tooltip: tr.libGrid2,
                      ),
                      MamSegment(
                        value: ResultsMode.justified,
                        iconWidget: const LucideIcon(LucideGlyph.images),
                        tooltip: tr.libPhotoWall2,
                      ),
                      MamSegment(value: ResultsMode.list, icon: LucideIcons.layoutList, tooltip: tr.libList2),
                      MamSegment(
                        value: ResultsMode.filmstrip,
                        iconWidget: const LucideIcon(LucideGlyph.rows3),
                        tooltip: tr.libFilmstrip,
                      ),
                    ],
                  ),
                  if ((mode == ResultsMode.grid || mode == ResultsMode.justified) && (width >= 1024 || panel)) ...[
                    const SizedBox(width: 6),
                    _SizeSlider(value: size, onChanged: onSize),
                  ],
                  if (grouped != null && (width >= 768 || panel)) ...[
                    const SizedBox(width: 6),
                    SizedBox.square(
                      dimension: isDesktopPlatform ? 28 : 36,
                      child: MamButton.icon(
                        icon: LucideIcons.layers,
                        tooltip: grouped! ? tr.browseStopGroupingByMediaType : tr.browseGroupByMediaType,
                        active: grouped!,
                        onPressed: onGrouped,
                      ),
                    ),
                  ],
                  if (tools != null) ...[const SizedBox(width: 6), tools!],
                  if (width >= 768 || panel) ...[
                    const SizedBox(width: 6),
                    SizedBox.square(
                      dimension: isDesktopPlatform ? 28 : 36,
                      child: MamButton.icon(
                        icon: LucideIcons.eye,
                        tooltip: previewOpen ? tr.libHidePreviewI : tr.libShowPreviewI,
                        active: previewOpen,
                        onPressed: onPreview,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// The thumbnail size: a slim range of four steps (`size-slider`, 80 pt).
class _SizeSlider extends StatelessWidget {
  const _SizeSlider({required this.value, required this.onChanged});
  final CardSize value;
  final ValueChanged<CardSize> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: tr.libThumbnailSize2,
      waitDuration: MamMotion.tooltip,
      child: SizedBox(
        width: 80,
        height: 20,
        child: SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            activeTrackColor: c.accent,
            inactiveTrackColor: c.fg.withValues(alpha: 0.15),
            thumbColor: Colors.white,
            overlayShape: SliderComponentShape.noOverlay,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7, elevation: 1.5),
            tickMarkShape: SliderTickMarkShape.noTickMark,
            padding: EdgeInsets.zero,
          ),
          child: Slider(
            value: value.index.toDouble(),
            max: 3,
            divisions: 3,
            semanticFormatterCallback: (v) => CardSize.values[v.round()].name.toUpperCase(),
            onChanged: (v) => onChanged(CardSize.values[v.round()]),
          ),
        ),
      ),
    );
  }
}

/// The batch bar (`BatchBar`): what can be done with the selection, in the toolbar's place.
class _BatchBar<T> extends StatelessWidget {
  const _BatchBar({
    required this.count,
    required this.allSelected,
    required this.onClear,
    required this.onSelectAll,
    required this.onQuickLook,
    required this.assets,
    required this.actions,
  });

  final int count;
  final bool allSelected;
  final VoidCallback onClear;
  final VoidCallback onSelectAll;
  final VoidCallback onQuickLook;
  final List<T> assets;
  final ResultActions<T> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) => _bar(context, box.maxWidth));

  /// [width] is the bar's own: in a narrow results pane (beside the preview) the buttons
  /// keep their icons and drop their labels, as the web's do on a narrow window.
  Widget _bar(BuildContext context, double width) {
    final c = context.mam;
    final share = assets.length == 1 ? actions.share(assets.single) : null;
    final edit = actions.edit(assets);
    final rate = actions.rateEntries(assets);
    final more = actions.moreEntries(assets);
    // [width] is the bar's own: in a narrow results pane (beside the preview) the buttons keep
    // their icons and drop their labels first, as the web's do on a narrow window.
    final extra = (share != null ? 80 : 0) + (edit != null ? 70 : 0) + (more.isNotEmpty ? 32 : 0);
    final sm = width >= 820 + extra;
    final lg = width >= 930 + extra + (rate != null ? 70 : 0);
    Widget button(IconData icon, String label, VoidCallback? onTap, {bool show = true, bool danger = false}) =>
        MamButton(
          icon: icon,
          label: show ? label : null,
          tooltip: show ? null : label,
          size: MamButtonSize.sm,
          variant: danger ? MamButtonVariant.danger : MamButtonVariant.standard,
          onPressed: onTap,
        );
    final none = assets.isEmpty;
    if (width < 680 || CompactPanelHost.active(context)) {
      return CompactToolbar(
        leading: Row(
          children: [
            MamButton.icon(icon: LucideIcons.x, tooltip: tr.libClearSelection, onPressed: onClear),
            const SizedBox(width: 4),
            Flexible(child: Text(tr.libNSelected(count), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          MamButton.icon(icon: LucideIcons.eye, tooltip: tr.libQuickLook, onPressed: none ? null : onQuickLook),
          MamButton.icon(
            icon: LucideIcons.bookmark,
            tooltip: tr.browseBookmark,
            onPressed: none ? null : () => actions.toggleFavorite(assets),
          ),
          Builder(
            builder: (anchor) => ToolbarMenuButton(
              icon: LucideIcons.moreHorizontal,
              tooltip: tr.browseMore,
              entries: () => [
                if (!allSelected) MamMenuItem(label: tr.libSelectAll, onSelect: onSelectAll),
                if (!none) ...[
                  if (edit != null) MamMenuItem(label: tr.browseEdit, icon: LucideIcons.pencil, onSelect: edit),
                  MamSubmenu(label: tr.libDownload, icon: LucideIcons.download, items: actions.downloadEntries(assets)),
                  if (share != null)
                    MamMenuItem(label: tr.libShare, icon: LucideIcons.share2, onSelect: () => share(anchor)),
                  MamMenuItem(
                    label: tr.libMove,
                    icon: LucideIcons.folderInput,
                    onSelect: () => unawaited(actions.move(assets)),
                  ),
                  MamMenuItem(
                    label: tr.libCopyTo,
                    icon: LucideIcons.files,
                    onSelect: () => unawaited(actions.copyTo(assets)),
                  ),
                  if (rate != null) MamSubmenu(label: tr.browseRate, icon: LucideIcons.star, items: rate),
                  ...more,
                  const MamMenuSeparator(),
                  MamMenuItem(
                    label: tr.libDelete,
                    icon: LucideIcons.trash2,
                    danger: true,
                    onSelect: () => unawaited(actions.remove(assets)),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }
    return Container(
      height: 40,
      padding: EdgeInsets.symmetric(horizontal: width >= 768 ? 16 : 12),
      decoration: BoxDecoration(
        color: c.surfaceSel,
        border: Border(bottom: BorderSide(color: c.accent.withValues(alpha: 0.4))),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 24,
            child: MamButton.icon(
              icon: LucideIcons.x,
              tooltip: tr.libClearSelection,
              size: MamButtonSize.sm,
              onPressed: onClear,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            tr.libNSelected(count),
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
          ),
          const SizedBox(width: 8),
          if (!allSelected)
            MamButton(
              label: tr.libSelectAll,
              variant: MamButtonVariant.ghost,
              size: MamButtonSize.sm,
              onPressed: onSelectAll,
            ),
          const Spacer(),
          Flexible(
            flex: 100,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                children: [
                  for (final w in [
                    button(LucideIcons.eye, tr.libQuickLook, none ? null : onQuickLook, show: sm),
                    if (edit != null)
                      Tooltip(
                        message: tr.browseEditHint,
                        waitDuration: MamMotion.tooltip,
                        child: button(LucideIcons.pencil, tr.browseEdit, none ? null : edit, show: sm),
                      ),
                    Builder(
                      builder: (b) => MamButton(
                        icon: LucideIcons.download,
                        label: sm ? tr.libDownload : null,
                        tooltip: sm ? null : tr.libDownload,
                        trailingIcon: sm ? LucideIcons.chevronDown : null,
                        size: MamButtonSize.sm,
                        onPressed: none
                            ? null
                            : () =>
                                  unawaited(showMamMenuAt(b, entries: actions.downloadEntries(assets), alignEnd: true)),
                      ),
                    ),
                    if (share != null)
                      Builder(builder: (b) => button(LucideIcons.share2, tr.libShare, () => share(b), show: sm)),
                    button(
                      LucideIcons.folderInput,
                      tr.libMove,
                      none ? null : () => unawaited(actions.move(assets)),
                      show: sm,
                    ),
                    button(
                      LucideIcons.files,
                      tr.libCopyTo,
                      none ? null : () => unawaited(actions.copyTo(assets)),
                      show: sm,
                    ),
                    button(
                      LucideIcons.bookmark,
                      tr.browseBookmark,
                      none ? null : () => actions.toggleFavorite(assets),
                      show: lg,
                    ),
                    if (rate != null)
                      Builder(
                        builder: (b) => button(
                          LucideIcons.star,
                          tr.browseRate,
                          none ? null : () => unawaited(showMamMenuAt(b, entries: rate)),
                          show: lg,
                        ),
                      ),
                    if (more.isNotEmpty)
                      Builder(
                        builder: (b) => MamButton(
                          icon: LucideIcons.moreHorizontal,
                          tooltip: tr.browseMore,
                          size: MamButtonSize.sm,
                          onPressed: none ? null : () => unawaited(showMamMenuAt(b, entries: more, alignEnd: true)),
                        ),
                      ),
                    button(
                      LucideIcons.trash2,
                      tr.libDelete,
                      none ? null : () => unawaited(actions.remove(assets)),
                      show: sm,
                      danger: true,
                    ),
                  ]) ...[const SizedBox(width: 4), w],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The results and the docked preview side by side: the results keep at least 40 %, the
/// preview starts at 30 % (300 pt at least, 55 % at most); the 4-pt divider lights up.
class _PreviewSplit extends StatefulWidget {
  const _PreviewSplit({required this.results, required this.preview});
  final Widget results;
  final Widget preview;

  static double? _fraction;

  @override
  State<_PreviewSplit> createState() => _PreviewSplitState();
}

class _PreviewSplitState extends State<_PreviewSplit> {
  var _hover = false;
  var _drag = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return LayoutBuilder(
      builder: (context, box) {
        final total = box.maxWidth;
        final f = _PreviewSplit._fraction ?? 0.30;
        final side = (total * f)
            .clamp(math.min(300.0, total * 0.6), math.max(math.min(300.0, total * 0.6), total * 0.55))
            .toDouble();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: widget.results),
            MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => setState(() => _drag = true),
                onHorizontalDragEnd: (_) => setState(() => _drag = false),
                onHorizontalDragUpdate: (d) =>
                    setState(() => _PreviewSplit._fraction = ((side - d.delta.dx) / total).clamp(0.05, 0.6)),
                child: Container(
                  width: 4,
                  color: _drag ? c.accent : (_hover ? c.accent.withValues(alpha: 0.6) : c.surface0),
                ),
              ),
            ),
            SizedBox(width: side, child: widget.preview),
          ],
        );
      },
    );
  }
}

/// Placeholder cards while the first page loads.
class _SkeletonGrid extends StatelessWidget {
  const _SkeletonGrid({required this.minWidth, required this.height});

  /// The narrowest card for a view this wide, and a card's height at a width (the grid's own).
  final double Function(double width) minWidth;
  final double Function(double cardWidth) height;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return LayoutBuilder(
      builder: (context, box) {
        final inner = math.max(0.0, box.maxWidth - _pad * 2);
        final cols = math.max(1, ((inner + _gap) / (minWidth(box.maxWidth) + _gap)).floor());
        final w = (inner - _gap * (cols - 1)) / cols;
        Widget bar(double width, double height) => Container(width: width, height: height, color: c.surface3);
        return ExcludeSemantics(
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(_pad),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisSpacing: _gap,
              crossAxisSpacing: _gap,
              mainAxisExtent: height(w),
            ),
            itemCount: 12,
            itemBuilder: (context, i) => Container(
              decoration: BoxDecoration(
                color: c.cardBg,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: c.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ColoredBox(color: c.surface3),
                  ),
                  // The name lines, as far as the card has room for them (none without names).
                  Expanded(
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: AlignmentDirectional.topStart,
                        maxHeight: double.infinity,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [bar(w * 0.75 - 16, 12), const SizedBox(height: 6), bar(w * 0.5 - 16, 10)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Debug name of a mode, for tests.
@visibleForTesting
String modeName(ResultsMode m) => m.name;

/// The heading of a media type's section: its icon in the type's colour, and its name.
class _TypeHeading extends StatelessWidget {
  const _TypeHeading({required this.kind, required this.label});
  final ResultKind kind;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final meta = kindMeta(kind);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(meta.icon, size: 16, color: meta.color(c)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: c.fg)),
      ],
    );
  }
}

/// A section's heading: its label (12-pt semibold) and a faint count, at the row's foot.
class SectionHeading extends StatelessWidget {
  const SectionHeading({super.key, required this.section, this.pad = _pad});
  final ViewSection section;
  final double pad;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      header: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            DefaultTextStyle.merge(
              style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
              child: section.label,
            ),
            if (section.detail != null) ...[
              const SizedBox(width: 8),
              Text(
                section.detail!,
                style: MamType.mono(size: MamType.xs, color: c.fgFaint),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The toolbar's info sheet on phones: a short title, then the facts as two columns (label
/// and value) and a note under them.
class ResultsInfo extends StatelessWidget {
  const ResultsInfo({super.key, required this.title, required this.facts, this.note, this.aside});

  final String title;
  final List<ResultsFact> facts;
  final String? note;

  /// The page's own note about the list, when it gives no facts.
  final Widget? aside;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final value = TextStyle(fontSize: MamType.sm, color: c.fg, fontFeatures: const [FontFeature.tabularFigures()]);
    return SingleChildScrollView(
      // A sheet on phones has its drag handle above.
      padding: EdgeInsets.fromLTRB(16, isNarrowPhone(context) ? 4 : 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
          ),
          const SizedBox(height: 8),
          for (final (i, f) in facts.indexed)
            Container(
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(f.label, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
                  ),
                  const SizedBox(width: 12),
                  Text(f.value, style: value),
                  if (f.action != null && f.onAction != null) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Navigator.maybePop(context);
                        f.onAction!();
                      },
                      child: Text(f.action!, style: TextStyle(fontSize: MamType.sm, color: c.accent)),
                    ),
                  ],
                ],
              ),
            ),
          if (note != null) ...[
            const SizedBox(height: 6),
            Text(note!, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1.35)),
          ],
          if (aside != null) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: [aside!]),
            ),
          ],
        ],
      ),
    );
  }
}
