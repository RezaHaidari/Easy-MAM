import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/cloud/cloud_models.dart';
import '../../library/library_controller.dart';
import '../cloud_asset_details.dart';

/// Who keeps a video's markers and trims: the cloud (for one of its files) or the library
/// database on this device (for a library video). The timeline, the Markers list and the
/// editor work the same on both.
sealed class MarkOwner {
  const MarkOwner();

  /// Whether the marks are on the server (which can cut a trim into a file of its own).
  bool get inCloud => this is CloudMarkOwner;
}

final class CloudMarkOwner extends MarkOwner {
  const CloudMarkOwner(this.assetId);
  final int assetId;

  @override
  bool operator ==(Object other) => other is CloudMarkOwner && other.assetId == assetId;
  @override
  int get hashCode => assetId.hashCode;
}

final class LocalMarkOwner extends MarkOwner {
  const LocalMarkOwner(this.itemId);
  final String itemId;

  @override
  bool operator ==(Object other) => other is LocalMarkOwner && other.itemId == itemId;
  @override
  int get hashCode => itemId.hashCode;
}

final localMarksProvider = NotifierProvider.autoDispose.family<LocalMarksController, List<CloudMark>, String>(
  LocalMarksController.new,
);

/// The markers and trims of a library video, kept in the library database.
class LocalMarksController extends Notifier<List<CloudMark>> {
  LocalMarksController(this.itemId);
  final String itemId;

  @override
  List<CloudMark> build() {
    ref.watch(libraryProvider.select((s) => s.store));
    return _read();
  }

  List<CloudMark> _read() => [
    for (final m in ref.read(libraryProvider).store.marks(itemId))
      CloudMark(id: m.id, name: m.name, start: m.start, end: m.end, description: m.note, marker: m.marker),
  ];

  /// Adds or changes [mark] (null: it worked).
  String? save(CloudMark mark) {
    ref.read(libraryProvider).store.saveMark(itemId, (
      id: mark.id,
      name: mark.name,
      start: mark.start,
      end: mark.end,
      note: mark.description,
      marker: mark.marker,
    ));
    state = _read();
    return null;
  }

  String? delete(CloudMark mark) {
    ref.read(libraryProvider).store.deleteMark(mark.id);
    state = _read();
    return null;
  }
}

/// The marks of [owner], following their changes.
Loaded<List<CloudMark>> watchMarks(WidgetRef ref, MarkOwner owner) => switch (owner) {
  CloudMarkOwner(:final assetId) => ref.watch(cloudAssetDetailsProvider(assetId).select((d) => d.marks)),
  LocalMarkOwner(:final itemId) => Loaded(value: ref.watch(localMarksProvider(itemId)), loading: false),
};

/// [owner]'s marks as they are now (outside a build).
List<CloudMark> readMarks(WidgetRef ref, MarkOwner owner) => switch (owner) {
  CloudMarkOwner(:final assetId) => ref.read(cloudAssetDetailsProvider(assetId)).marks.value ?? const [],
  LocalMarkOwner(:final itemId) => ref.read(localMarksProvider(itemId)),
};

/// Whether a change to [owner]'s marks is being saved.
bool watchMarksBusy(WidgetRef ref, MarkOwner owner) => switch (owner) {
  CloudMarkOwner(:final assetId) => ref.watch(cloudAssetDetailsProvider(assetId).select((d) => d.busy)),
  LocalMarkOwner() => false,
};

/// Adds or changes a mark; the error's message, or null when it worked.
Future<String?> saveMarkOf(WidgetRef ref, MarkOwner owner, CloudMark mark) async => switch (owner) {
  CloudMarkOwner(:final assetId) => await ref.read(cloudAssetDetailsProvider(assetId).notifier).saveMark(mark),
  LocalMarkOwner(:final itemId) => ref.read(localMarksProvider(itemId).notifier).save(mark),
};

Future<String?> deleteMarkOf(WidgetRef ref, MarkOwner owner, CloudMark mark) async => switch (owner) {
  CloudMarkOwner(:final assetId) => await ref.read(cloudAssetDetailsProvider(assetId).notifier).deleteMark(mark),
  LocalMarkOwner(:final itemId) => ref.read(localMarksProvider(itemId).notifier).delete(mark),
};
