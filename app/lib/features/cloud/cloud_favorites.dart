import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/json.dart';
import '../../data/cloud/cloud_models.dart';
import '../library/library_controller.dart';
import 'cloud_account.dart';

final cloudFavoritesProvider = NotifierProvider<CloudFavorites, List<CloudAsset>>(CloudFavorites.new);

/// The cloud files the user starred, newest first: kept on this device per server and
/// project (as the web keeps them), with what is needed to show each one.
class CloudFavorites extends Notifier<List<CloudAsset>> {
  @override
  List<CloudAsset> build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    return _read();
  }

  (String, int)? get _where {
    final project = ref.read(cloudAccountProvider).project;
    if (project == null) return null;
    return (ref.read(cloudClientProvider).server, project.id);
  }

  List<CloudAsset> _read() {
    final where = _where;
    if (where == null) return const [];
    return [for (final j in ref.read(libraryProvider).store.cloudFavorites(where.$1, where.$2)) CloudAsset.fromJson(j)];
  }

  bool has(int id) => state.any((a) => a.id == id);

  /// Stars [assets] ([on]) or un-stars them.
  void set(Iterable<CloudAsset> assets, bool on) {
    final where = _where;
    if (where == null) return;
    final store = ref.read(libraryProvider).store;
    for (final a in assets) {
      store.setCloudFavorite(where.$1, where.$2, a.id, on ? snapshot(a) : null);
    }
    state = _read();
  }

  /// Stars [asset], or un-stars it when it is starred; whether it is starred now.
  bool toggle(CloudAsset asset) {
    final on = !has(asset.id);
    set([asset], on);
    return on;
  }

  /// [a] as the server describes it (what [CloudAsset.fromJson] reads back).
  static JsonMap snapshot(CloudAsset a) => {
    ...a.raw,
    'id_asset': a.id,
    'name': a.name,
    'type': switch (a.kind) {
      CloudMediaKind.video => 'Video',
      CloudMediaKind.image => 'Image',
      CloudMediaKind.audio => 'Audio',
      CloudMediaKind.other => 'Document',
    },
    'id_parent_bin': ?a.binId,
    'thumbnailUrl': ?a.thumbnailUrl,
    'proxyUrl': ?a.proxyUrl,
    'file_size': a.size,
    'real_duration': (a.durationSec * 1000).round(),
    'width': a.width,
    'height': a.height,
    if (a.created != null) 'createDate': a.created!.toIso8601String(),
    'extension': a.extension,
    'security_status': ?a.securityStatus,
    'description': a.description,
    'fps': a.fps,
  };
}
