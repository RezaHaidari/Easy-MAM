import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import 'cloud_account.dart';
import 'cloud_drive.dart';

/// A cloud folder (bin) to show; [id] null is the top of the library.
typedef CloudFolderKey = ({int? id, String name});

class CloudFolderState {
  const CloudFolderState({
    this.bins = const [],
    this.assets = const [],
    this.total = 0,
    this.loading = true,
    this.loadingMore = false,
    this.error,
    this.failure,
    this.retrying = false,
  });

  final List<CloudBin> bins;
  final List<CloudAsset> assets;

  /// Files in the folder (more may be loaded than [assets] holds).
  final int total;
  final bool loading;
  final bool loadingMore;
  final String? error;

  /// Why the folder could not be read (its request and status, for the details line).
  final CloudException? failure;

  /// The failure may pass: the folder is read again by itself shortly.
  final bool retrying;

  bool get hasMore => assets.length < total;
  bool get empty => !loading && bins.isEmpty && assets.isEmpty && error == null;

  CloudFolderState copyWith({
    List<CloudBin>? bins,
    List<CloudAsset>? assets,
    int? total,
    bool? loading,
    bool? loadingMore,
    String? Function()? error,
  }) => CloudFolderState(
    bins: bins ?? this.bins,
    assets: assets ?? this.assets,
    total: total ?? this.total,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: error != null ? error() : this.error,
    // A new error (or none) replaces the old failure.
    failure: error != null ? null : failure,
    retrying: error != null ? false : retrying,
  );
}

/// The folders inside a cloud folder (null: the top), for the folder tree; read when a
/// folder is first expanded, again after a refresh or a new folder.
final cloudBinsProvider = FutureProvider.family<List<CloudBin>, int?>((ref, parent) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  final bins = await ref.read(cloudApiProvider).bins(parent: parent);
  return bins..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});

final cloudFolderProvider = NotifierProvider.autoDispose.family<CloudFolder, CloudFolderState, CloudFolderKey>(
  CloudFolder.new,
);

/// One cloud folder: its folders and the first page of its files when opened, more pages
/// as the list scrolls.
class CloudFolder extends Notifier<CloudFolderState> {
  CloudFolder(this.folder);

  final CloudFolderKey folder;
  var _page = 0;
  var _generation = 0;

  /// Reads again after a failure that may pass (network, server busy or restarting):
  /// 5 s, 15 s, 30 s, then every minute while the folder is on screen.
  Timer? _retry;
  var _failures = 0;
  static const _retryDelays = [Duration(seconds: 5), Duration(seconds: 15), Duration(seconds: 30)];

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  CloudFolderState build() {
    // Signed in to another project: another library.
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    ref.onDispose(() => _retry?.cancel());
    Future.microtask(refresh);
    return const CloudFolderState();
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;
    _retry?.cancel();
    ref.invalidate(cloudBinsProvider(folder.id));
    final generation = ++_generation;
    state = state.copyWith(loading: true, error: () => null);
    try {
      final api = _api;
      final bins = await api.bins(parent: folder.id);
      if (!ref.mounted) return;
      // The top holds folders; files live in folders (some servers list none there).
      final page = folder.id == null
          ? await api.assets(0).catchError((Object _) => const CloudPage(assets: [], total: 0, page: 0))
          : await api.assets(folder.id!, binName: folder.name);
      if (!ref.mounted || generation != _generation) return;
      _page = 0;
      bins.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _failures = 0;
      // The top's listing has every file of the project: only the ones kept at the top.
      final assets = folder.id == null ? page.assets.where((a) => (a.binId ?? 0) == 0).toList() : page.assets;
      state = CloudFolderState(
        bins: bins,
        assets: assets,
        total: folder.id == null ? assets.length : page.total,
        loading: false,
      );
    } on CloudException catch (e) {
      if (!ref.mounted || generation != _generation) return;
      final again = e.temporary;
      if (again) {
        final wait = _failures < _retryDelays.length ? _retryDelays[_failures] : const Duration(minutes: 1);
        _failures++;
        _retry = Timer(wait, () => unawaited(refresh()));
      }
      state = CloudFolderState(
        bins: state.bins,
        assets: state.assets,
        total: state.total,
        loading: false,
        error: e.message,
        failure: e,
        retrying: again,
      );
    }
  }

  /// The next page of files (while the list nears its end).
  Future<void> loadMore() async {
    final id = folder.id;
    if (id == null || state.loadingMore || state.loading || !state.hasMore) return;
    final generation = _generation;
    state = state.copyWith(loadingMore: true);
    try {
      final page = await _api.assets(id, binName: folder.name, page: _page + 1);
      if (!ref.mounted || generation != _generation) return;
      _page++;
      final known = {for (final a in state.assets) a.id};
      state = state.copyWith(
        assets: [...state.assets, ...page.assets.where((a) => !known.contains(a.id))],
        total: page.total,
        loadingMore: false,
      );
    } on CloudException catch (e) {
      if (ref.mounted) state = state.copyWith(loadingMore: false, error: () => e.message);
    }
  }

  /// Takes [ids] out of the cloud.
  Future<void> delete(List<int> ids) async {
    await _api.deleteAssets(ids);
    ref.read(cloudDriveProvider.notifier).changed();
    if (!ref.mounted) return;
    state = state.copyWith(
      assets: [
        for (final a in state.assets)
          if (!ids.contains(a.id)) a,
      ],
      total: state.total - ids.length,
    );
  }

  Future<void> createFolder(String name) async {
    await _api.createBin(name, parent: folder.id ?? 0);
    ref.read(cloudDriveProvider.notifier).changed();
    ref.invalidate(cloudBinsProvider(folder.id));
    await refresh();
  }
}
