import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import 'type_groups.dart';
import 'workspace.dart';

/// Library options, like a desktop file browser's Folder Options (the web's
/// `lib/library-options.ts`): how folders and files open, what the library shows when it opens,
/// how cards look, which file types are listed, and whether each folder keeps its own view.
/// Per device, kept with the workspace preferences (under `library_options`); card size, names
/// and hover playback stay in the workspace itself because search results share them.
///
/// API: [libraryOptionsProvider], `ref.setLibraryOptions`, [LibraryOptions] (pure: every change
/// returns a new value), [CardDisplay] / [CardDisplayScope] for the cards, [withoutExtension].

/// Folder cards open on one click (like a web page) or on a double-click (like Explorer).
enum FolderOpen {
  single('single'),
  doubleClick('double');

  const FolderOpen(this.id);
  final String id;
}

/// Double-click or Enter on a file: its asset page, or Quick look in place.
enum AssetOpen {
  page('page'),
  quickLook('quicklook');

  const AssetOpen(this.id);
  final String id;
}

/// What "Library" shows when nothing is open: the first folder, the last one used, or the top level.
enum LibraryStart { first, last, top }

/// Thumbnails whole inside the card (fit) or filling it edge to edge (fill).
enum ThumbFit { fit, fill }

/// Where the options are shown: the library (everything) or Browse / search results (cards and
/// opening).
enum OptionsScope { library, browse }

/// A folder's view and sort.
@immutable
class FolderLook {
  const FolderLook({this.view = ResultsMode.grid, this.sort = ResultsSort.name});

  final ResultsMode view;
  final ResultsSort sort;

  FolderLook copyWith({ResultsMode? view, ResultsSort? sort}) =>
      FolderLook(view: view ?? this.view, sort: sort ?? this.sort);

  JsonMap toJson() => {'view': view.name, 'sort': sort.name};

  static FolderLook fromJson(Object? raw, {FolderLook fallback = const FolderLook()}) {
    final j = asJsonMap(raw);
    return FolderLook(
      view: ResultsMode.values.asNameMap()[j['view']] ?? fallback.view,
      sort: ResultsSort.values.asNameMap()[j['sort']] ?? fallback.sort,
    );
  }

  @override
  bool operator ==(Object other) => other is FolderLook && other.view == view && other.sort == sort;

  @override
  int get hashCode => Object.hash(view, sort);
}

/// The file type group of a server asset type, for "Show these types": the groups of "Group by
/// media type" (`video`, `image`, `audio`, `document`, `graphics`, `caption`, `file`).
String typeGroupId(String? type) => typeGroups[typeGroupOf(type)].id;

/// A name without its file extension ("Interview.mp4" → "Interview"); dotfiles and long tails
/// are kept.
String withoutExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 && RegExp(r'^[a-z0-9]{1,5}$', caseSensitive: false).hasMatch(name.substring(dot + 1))
      ? name.substring(0, dot)
      : name;
}

@immutable
class LibraryOptions {
  const LibraryOptions({
    this.folderOpen = FolderOpen.single,
    this.assetOpen = AssetOpen.page,
    this.start = LibraryStart.first,
    this.tree = true,
    this.perFolder = false,
    this.showFolders = true,
    this.details = true,
    this.badges = true,
    this.flags = true,
    this.extensions = true,
    this.thumbFit = ThumbFit.fit,
    this.hiddenTypes = const [],
    this.shortcuts = true,
    this.look = const FolderLook(),
    this.folderLooks = const {},
    this.lastBin,
  });

  /// The defaults.
  static const defaults = LibraryOptions();

  final FolderOpen folderOpen;
  final AssetOpen assetOpen;
  final LibraryStart start;

  /// The folder tree beside the files (desktop).
  final bool tree;

  /// Each folder remembers its own view and sort; others use [look].
  final bool perFolder;

  /// Subfolders shown as cards before the files (off: only the tree shows them).
  final bool showFolders;

  /// The facts line under a card's name: frame size, frame rate, audio channels, type and age.
  final bool details;

  /// Status icons on the picture: rating, bookmark, shortcut, resolution.
  final bool badges;

  /// The P / T / F proxy, thumbnail and fingerprint letters.
  final bool flags;

  /// File name extensions (.mp4, .jpg) in names.
  final bool extensions;
  final ThumbFit thumbFit;

  /// Type groups ([typeGroupId]) left out of folder listings.
  final List<String> hiddenTypes;

  /// Shortcuts (links to assets that live in another folder).
  final bool shortcuts;

  /// View and sort for folders without their own.
  final FolderLook look;

  /// Folders with their own view and sort (when [perFolder] is on).
  final Map<int, FolderLook> folderLooks;

  /// The last folder opened, for [LibraryStart.last].
  final int? lastBin;

  /// The options Browse shares with the library (`BROWSE_KEYS`).
  static const browseKeys = ['assetOpen', 'details', 'badges', 'flags', 'extensions', 'thumbFit'];

  LibraryOptions copyWith({
    FolderOpen? folderOpen,
    AssetOpen? assetOpen,
    LibraryStart? start,
    bool? tree,
    bool? perFolder,
    bool? showFolders,
    bool? details,
    bool? badges,
    bool? flags,
    bool? extensions,
    ThumbFit? thumbFit,
    List<String>? hiddenTypes,
    bool? shortcuts,
    FolderLook? look,
    Map<int, FolderLook>? folderLooks,
    int? lastBin,
  }) => LibraryOptions(
    folderOpen: folderOpen ?? this.folderOpen,
    assetOpen: assetOpen ?? this.assetOpen,
    start: start ?? this.start,
    tree: tree ?? this.tree,
    perFolder: perFolder ?? this.perFolder,
    showFolders: showFolders ?? this.showFolders,
    details: details ?? this.details,
    badges: badges ?? this.badges,
    flags: flags ?? this.flags,
    extensions: extensions ?? this.extensions,
    thumbFit: thumbFit ?? this.thumbFit,
    hiddenTypes: hiddenTypes ?? this.hiddenTypes,
    shortcuts: shortcuts ?? this.shortcuts,
    look: look ?? this.look,
    folderLooks: folderLooks ?? this.folderLooks,
    lastBin: lastBin ?? this.lastBin,
  );

  /// The view and sort folder [bin] shows.
  FolderLook lookOf(int? bin) => (bin != null && perFolder ? folderLooks[bin] : null) ?? look;

  /// Whether [bin] has a view of its own right now.
  bool ownLook(int? bin) => bin != null && perFolder && folderLooks.containsKey(bin);

  /// Changes the view or sort of the open folder (only that folder when folders keep their own).
  LibraryOptions withLook(int? bin, {ResultsMode? view, ResultsSort? sort}) {
    if (bin != null && perFolder) {
      return copyWith(folderLooks: {...folderLooks, bin: lookOf(bin).copyWith(view: view, sort: sort)});
    }
    return copyWith(look: look.copyWith(view: view, sort: sort));
  }

  /// Makes [bin]'s view the default and drops every folder's own view.
  LibraryOptions applyToAll(int? bin) => copyWith(look: lookOf(bin), folderLooks: const {});

  /// Drops every folder's own view.
  LibraryOptions resetFolders() => copyWith(folderLooks: const {});

  /// Shows or hides a type group.
  LibraryOptions toggleType(String group) => copyWith(
    hiddenTypes: hiddenTypes.contains(group)
        ? [for (final g in hiddenTypes) if (g != group) g]
        : [...hiddenTypes, group],
  );

  /// Shows [group] alone ("Only").
  LibraryOptions onlyType(String group) => copyWith(
    hiddenTypes: [for (final g in typeGroups) if (g.id != group) g.id],
  );

  /// Everything back to the defaults (the remembered last folder is kept).
  LibraryOptions reset() => LibraryOptions(lastBin: lastBin);

  /// Resets what [scope] shows (Browse leaves the library-only options alone).
  LibraryOptions resetScope(OptionsScope scope) => scope == OptionsScope.library
      ? reset()
      : copyWith(
          assetOpen: defaults.assetOpen,
          details: defaults.details,
          badges: defaults.badges,
          flags: defaults.flags,
          extensions: defaults.extensions,
          thumbFit: defaults.thumbFit,
        );

  /// How many options differ from the defaults (the dot on the toolbar button).
  int changedCount([OptionsScope scope = OptionsScope.library]) {
    final shared = [
      assetOpen != defaults.assetOpen,
      details != defaults.details,
      badges != defaults.badges,
      flags != defaults.flags,
      extensions != defaults.extensions,
      thumbFit != defaults.thumbFit,
    ];
    if (scope == OptionsScope.browse) return shared.where((x) => x).length;
    return [
      ...shared,
      folderOpen != defaults.folderOpen,
      start != defaults.start,
      showFolders != defaults.showFolders,
      shortcuts != defaults.shortcuts,
      perFolder != defaults.perFolder,
      hiddenTypes.isNotEmpty,
    ].where((x) => x).length;
  }

  /// Whether a folder listing shows an asset of [type] (the server's) under these options.
  bool isListed(String? type, {bool shortcut = false}) {
    if (!shortcuts && shortcut) return false;
    return hiddenTypes.isEmpty || !hiddenTypes.contains(typeGroupId(type));
  }

  JsonMap toJson() => {
    'folder_open': folderOpen.id,
    'asset_open': assetOpen.id,
    'start': start.name,
    'tree': tree,
    'per_folder': perFolder,
    'show_folders': showFolders,
    'details': details,
    'badges': badges,
    'flags': flags,
    'extensions': extensions,
    'thumb_fit': thumbFit.name,
    'hidden_types': hiddenTypes,
    'shortcuts': shortcuts,
    'look': look.toJson(),
    'folder_looks': {for (final MapEntry(:key, :value) in folderLooks.entries) '$key': value.toJson()},
    'last_bin': ?lastBin,
  };

  /// The stored options; [pages] holds what earlier versions kept on their own (`library.tree`,
  /// `library.view`, `library.sort`), used until the options are first saved.
  static LibraryOptions fromJson(Object? raw, {JsonMap pages = const {}}) {
    final j = asJsonMap(raw);
    bool flag(String key, bool fallback) => switch (j[key]) {
      final bool b => b,
      _ => fallback,
    };
    final legacy = FolderLook(
      view: ResultsMode.values.asNameMap()[pages['library.view']] ?? ResultsMode.grid,
      sort: ResultsSort.values.asNameMap()[pages['library.sort']] ?? ResultsSort.name,
    );
    final groups = {for (final g in typeGroups) g.id};
    return LibraryOptions(
      folderOpen: FolderOpen.values.where((v) => v.id == j['folder_open']).firstOrNull ?? FolderOpen.single,
      assetOpen: AssetOpen.values.where((v) => v.id == j['asset_open']).firstOrNull ?? AssetOpen.page,
      start: LibraryStart.values.asNameMap()[j['start']] ?? LibraryStart.first,
      tree: flag('tree', pages['library.tree'] is bool ? pages['library.tree']! as bool : true),
      perFolder: flag('per_folder', false),
      showFolders: flag('show_folders', true),
      details: flag('details', true),
      badges: flag('badges', true),
      flags: flag('flags', true),
      extensions: flag('extensions', true),
      thumbFit: ThumbFit.values.asNameMap()[j['thumb_fit']] ?? ThumbFit.fit,
      hiddenTypes: [
        for (final g in asJsonList(j['hidden_types']))
          if (g is String && groups.contains(g)) g,
      ],
      shortcuts: flag('shortcuts', true),
      look: j.containsKey('look') ? FolderLook.fromJson(j['look']) : legacy,
      folderLooks: {
        for (final MapEntry(:key, :value) in asJsonMap(j['folder_looks']).entries)
          if (int.tryParse(key) case final int bin) bin: FolderLook.fromJson(value),
      },
      lastBin: j['last_bin'] is num ? (j['last_bin']! as num).toInt() : null,
    );
  }
}

extension WorkspaceLibraryOptions on Workspace {
  LibraryOptions get libraryOptions =>
      LibraryOptions.fromJson(json['library_options'], pages: asJsonMap(json['pages']));
}

final libraryOptionsProvider = Provider<LibraryOptions>((ref) => ref.watch(workspaceProvider).libraryOptions);

/// Changes the library options.
extension LibraryOptionsWrite on WidgetRef {
  Future<void> setLibraryOptions(LibraryOptions Function(LibraryOptions o) change) =>
      setWorkspace({'library_options': change(read(libraryOptionsProvider)).toJson()});
}

/// What cards show besides the picture and name (the library's options; Browse shares them,
/// other lists use the defaults).
@immutable
class CardDisplay {
  const CardDisplay({
    this.details = true,
    this.badges = true,
    this.flags = true,
    this.extensions = true,
    this.fill = false,
  });

  CardDisplay.of(LibraryOptions o)
    : details = o.details,
      badges = o.badges,
      flags = o.flags,
      extensions = o.extensions,
      fill = o.thumbFit == ThumbFit.fill;

  final bool details;
  final bool badges;
  final bool flags;
  final bool extensions;

  /// Thumbnails cover the card (cropped) instead of fitting inside it.
  final bool fill;

  /// The name as a card shows it (with or without its extension).
  String name(String name) => extensions ? name : withoutExtension(name);

  @override
  bool operator ==(Object other) =>
      other is CardDisplay &&
      other.details == details &&
      other.badges == badges &&
      other.flags == flags &&
      other.extensions == extensions &&
      other.fill == fill;

  @override
  int get hashCode => Object.hash(details, badges, flags, extensions, fill);
}

/// The [CardDisplay] of the cards below (`CardDisplayContext`).
class CardDisplayScope extends InheritedWidget {
  const CardDisplayScope({super.key, required this.display, required super.child});

  final CardDisplay display;

  static CardDisplay of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CardDisplayScope>()?.display ?? const CardDisplay();

  @override
  bool updateShouldNotify(CardDisplayScope old) => old.display != display;
}
