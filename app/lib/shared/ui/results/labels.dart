import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../data/db/item_store.dart';
import '../../../features/cloud/cloud_account.dart';
import '../../../features/library/library_controller.dart';
import '../color_labels.dart';

/// Colour labels for assets, like Finder's (the web's `lib/labels.ts` and `lib/label-store.ts`):
/// a quick way to mark and find things by colour ("red label"). The server has no field for
/// them yet (proposed: Asset/setColor), so they are kept per project on this device. A colour
/// the server does send for an asset wins. The palette is [ColorLabel].
///
/// API:
///  - `ref.watch(labelStoreProvider)`: this project's labels, asset id → [ColorLabel];
///    `ref.read(labelStoreProvider.notifier).set(ids, label)` (null removes), `.idsWith(label)`.
///  - [labelOf] / [labelOfAsset]: the label shown for an asset; [labelsInUse]: "red,blue".
export '../color_labels.dart' show ColorLabel;

/// How many labelled assets one label search loads at most (`search_query.dart`).
export '../../../features/cloud/search/search_query.dart' show labelSearchLimit, colorLabelName;

/// Whether [v] names a label ("red").
bool isLabel(Object? v) => ColorLabel.tryParse(v) != null;

/// The label of an asset: the server's colour when it sends one, else the one kept here.
ColorLabel? labelOf(({int id, String? type, Object? color}) asset, Map<int, ColorLabel> map) =>
    asset.type != 'Bin' && isLabel(asset.color) ? ColorLabel.tryParse(asset.color) : map[asset.id];

/// [labelOf] for a cloud asset (its `type` and `color` as the server sent them).
ColorLabel? labelOfAsset(CloudAsset asset, Map<int, ColorLabel> map) =>
    labelOf((id: asset.id, type: asStringOrNull(asset.raw['type']), color: asset.raw['color']), map);

/// The labels in use, in palette order, as "red,blue" (a string, so a selection stays stable).
String labelsInUse(Map<int, ColorLabel> map) {
  final used = map.values.toSet();
  return [
    for (final l in ColorLabel.values)
      if (used.contains(l)) l.name,
  ].join(',');
}

final labelStoreProvider = NotifierProvider<LabelStore, Map<int, ColorLabel>>(LabelStore.new);

/// The colour labels of the signed-in project, kept on this device (with the project's other
/// preferences, as the web keeps them in the browser).
class LabelStore extends Notifier<Map<int, ColorLabel>> {
  static const key = 'labels';

  ItemStore get _store => ref.read(libraryProvider).store;

  String? get _scope {
    final project = ref.read(cloudAccountProvider).project;
    return project == null ? null : '${ref.read(cloudClientProvider).server}#${project.id}';
  }

  @override
  Map<int, ColorLabel> build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    final scope = _scope;
    if (scope == null) return const {};
    final saved = asJsonMap(_store.readPref('$key@$scope'));
    return {
      for (final MapEntry(key: id, :value) in saved.entries)
        if ((int.tryParse(id) ?? 0) > 0 && isLabel(value)) int.parse(id): ColorLabel.tryParse(value)!,
    };
  }

  /// Gives [ids] the [label] (null removes it).
  void set(Iterable<int> ids, ColorLabel? label) {
    final map = {...state};
    for (final id in ids) {
      if (label != null) {
        map[id] = label;
      } else {
        map.remove(id);
      }
    }
    final scope = _scope;
    if (scope != null) _store.writePref('$key@$scope', {for (final e in map.entries) '${e.key}': e.value.name});
    state = map;
  }

  /// The assets with [label], by id.
  List<int> idsWith(ColorLabel label) => [
    for (final MapEntry(key: id, :value) in state.entries)
      if (value == label) id,
  ]..sort();
}
