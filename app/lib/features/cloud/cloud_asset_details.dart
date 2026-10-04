import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import 'cloud_account.dart';

/// Something about a cloud file read from the server: loading, its value, or why it failed.
class Loaded<T> {
  const Loaded({this.value, this.loading = true, this.error});
  final T? value;
  final bool loading;
  final String? error;
}

class CloudAssetDetails {
  const CloudAssetDetails({
    this.tags = const Loaded(),
    this.metadata = const Loaded(),
    this.marks = const Loaded(),
    this.busy = false,
  });

  final Loaded<List<CloudTag>> tags;
  final Loaded<List<MetadataPage>> metadata;
  final Loaded<List<CloudMark>> marks;

  /// A change is being saved.
  final bool busy;

  CloudAssetDetails copyWith({
    Loaded<List<CloudTag>>? tags,
    Loaded<List<MetadataPage>>? metadata,
    Loaded<List<CloudMark>>? marks,
    bool? busy,
  }) => CloudAssetDetails(
    tags: tags ?? this.tags,
    metadata: metadata ?? this.metadata,
    marks: marks ?? this.marks,
    busy: busy ?? this.busy,
  );
}

final cloudAssetDetailsProvider = NotifierProvider.autoDispose
    .family<CloudAssetDetailsController, CloudAssetDetails, int>(CloudAssetDetailsController.new);

/// A cloud file's tags, metadata and markers and trims: read when its page opens, changed
/// one at a time (each change reads the list again, so it shows what the server kept).
class CloudAssetDetailsController extends Notifier<CloudAssetDetails> {
  CloudAssetDetailsController(this.assetId);
  final int assetId;

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  CloudAssetDetails build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    Future.microtask(() {
      unawaited(loadTags());
      unawaited(loadMetadata());
      unawaited(loadMarks());
    });
    return const CloudAssetDetails();
  }

  Future<void> loadTags() =>
      _load<List<CloudTag>>(() => _api.tags(assetId), (s, v) => s.copyWith(tags: v), (s) => s.tags.value);

  Future<void> loadMetadata() => _load<List<MetadataPage>>(
    () => _api.metadata(assetId),
    (s, v) => s.copyWith(metadata: v),
    (s) => s.metadata.value,
  );

  Future<void> loadMarks() =>
      _load<List<CloudMark>>(() => _api.marks(assetId), (s, v) => s.copyWith(marks: v), (s) => s.marks.value);

  Future<void> _load<T>(
    Future<T> Function() read,
    CloudAssetDetails Function(CloudAssetDetails s, Loaded<T> v) put,
    T? Function(CloudAssetDetails s) current,
  ) async {
    if (!ref.mounted) return;
    state = put(state, Loaded<T>(value: current(state)));
    try {
      final value = await read();
      if (ref.mounted) state = put(state, Loaded<T>(value: value, loading: false));
    } on CloudException catch (e) {
      if (ref.mounted) state = put(state, Loaded<T>(value: current(state), loading: false, error: e.message));
    }
  }

  /// Runs a change and reads [reload] again; the error's message, or null when it worked.
  Future<String?> _change(Future<void> Function() change, Future<void> Function() reload) async {
    state = state.copyWith(busy: true);
    try {
      await change();
      await reload();
      return null;
    } on CloudException catch (e) {
      return e.message;
    } finally {
      if (ref.mounted) state = state.copyWith(busy: false);
    }
  }

  Future<String?> addTag(String tag) => _change(() => _api.addTag(assetId, tag), loadTags);
  Future<String?> deleteTag(CloudTag tag) => _change(() => _api.deleteTag(tag.id), loadTags);

  Future<String?> saveMetadata(MetadataPage page, Map<String, String> values) =>
      _change(() => _api.saveMetadata(assetId, page, values), loadMetadata);

  Future<String?> saveMark(CloudMark mark) =>
      _change(() => mark.id <= 0 ? _api.addMark(assetId, mark) : _api.editMark(assetId, mark), loadMarks);

  Future<String?> deleteMark(CloudMark mark) => _change(() => _api.deleteMark(mark.id), loadMarks);

  Future<String?> assetFromTrim(CloudMark mark) => _change(() => _api.assetFromTrim(mark.id), () async {});
}
