import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../../features/settings/settings_controller.dart';

/// The size step of the grid views (the web's `CardSize`).
enum CardSize { s, m, l, xl }

/// The views of a result list (the web's `ViewMode`): grid, photo wall, list, filmstrip.
enum ResultsMode { grid, justified, list, filmstrip }

/// The web's sort orders (`lib/search/state.ts` SORTS), in its order.
enum ResultsSort { relevance, newest, oldest, name, nameDesc, longest, shortest, largest }

/// Colour by media type (Settings → Appearance; the web's `<html data-tint>`).
enum TypeTint { off, subtle, strong }

/// Minimum card widths of the grid view, by size step (`lib/workspace.ts` CARD_WIDTH).
const cardWidth = {CardSize.s: 168.0, CardSize.m: 228.0, CardSize.l: 300.0, CardSize.xl: 400.0};

/// Four, three, two or one column at the standard 452-point tray width.
const panelCardWidth = {CardSize.s: 90.0, CardSize.m: 124.0, CardSize.l: 166.0, CardSize.xl: 220.0};

/// Target row heights of the photo wall (`lib/workspace.ts` ROW_HEIGHT).
const rowHeight = {CardSize.s: 140.0, CardSize.m: 190.0, CardSize.l: 250.0, CardSize.xl: 340.0};

/// Per-device workspace preferences, as the web keeps them in the browser: the card size,
/// names under thumbnails, hover previews, and each page's view, sort and panel choices.
/// Stored with the settings (under `workspace`).
class Workspace {
  const Workspace(this.json);

  final JsonMap json;

  CardSize get cardSize => CardSize.values.asNameMap()[json['card_size']] ?? CardSize.m;
  CardSize thumbnailSize({required bool panel}) =>
      panel ? CardSize.values.asNameMap()[json['panel_card_size']] ?? CardSize.m : cardSize;
  bool get cardLabels => json['card_labels'] != false;
  bool get hoverPreview => json['hover_preview'] != false;

  /// Cards and rows take a light tint of their media type (subtle unless set).
  TypeTint get typeTint => TypeTint.values.asNameMap()[json['type_tint']] ?? TypeTint.subtle;

  /// Results grouped under a heading per media type (off by default: items move as pages load).
  bool get groupByType => json['group_by_type'] == true;

  /// A page's own value (`library.view`, `library.sort`, `library.tree`, `preview.tab` …).
  String? value(String key) => asJsonMap(json['pages'])[key] as String?;
  bool flag(String key, {bool fallback = true}) => switch (asJsonMap(json['pages'])[key]) {
    final bool b => b,
    _ => fallback,
  };

  ResultsMode mode(String page, {ResultsMode fallback = ResultsMode.grid}) =>
      ResultsMode.values.asNameMap()[value('$page.view')] ?? fallback;
  ResultsSort sort(String page, {ResultsSort fallback = ResultsSort.relevance}) =>
      ResultsSort.values.asNameMap()[value('$page.sort')] ?? fallback;
}

final workspaceProvider = Provider<Workspace>(
  (ref) => Workspace(asJsonMap(ref.watch(settingsProvider.select((s) => s.extra['workspace'])))),
);

/// Changes the workspace preferences.
extension WorkspaceWrite on WidgetRef {
  Future<void> setThumbnailSize(CardSize size, {required bool panel}) =>
      setWorkspace({(panel ? 'panel_card_size' : 'card_size'): size.name});

  Future<void> setWorkspace(JsonMap patch) => read(settingsProvider.notifier).update((s) {
    final cur = asJsonMap(s.extra['workspace']);
    return s.copyWith(
      extra: {
        ...s.extra,
        'workspace': {...cur, ...patch},
      },
    );
  });

  Future<void> setPagePref(String key, Object value) => read(settingsProvider.notifier).update((s) {
    final cur = asJsonMap(s.extra['workspace']);
    return s.copyWith(
      extra: {
        ...s.extra,
        'workspace': {
          ...cur,
          'pages': {...asJsonMap(cur['pages']), key: value},
        },
      },
    );
  });
}
