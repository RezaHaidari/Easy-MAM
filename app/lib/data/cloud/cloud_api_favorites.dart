import '../../core/json.dart';
import 'cloud_api.dart';
import 'cloud_client.dart';

/// Bookmarks (`UserFavorite/GetAll|Add|Delete`, the web's `lib/api/favorites.ts`): the signed-in
/// user's assets and folders in the selected project. The body names exactly one target and
/// never a user. Add and Delete are safe to repeat; deleted or unreadable targets drop out of the
/// list on their own. Servers without the API keep bookmarks on this device instead
/// (`features/cloud/cloud_favorites.dart`).
extension CloudFavoritesApi on CloudApi {
  /// Whether the server keeps bookmarks: older servers answer 404/405.
  Future<bool> favoritesAvailable() async {
    try {
      await client.post('UserFavorite/GetAll', body: const {'PageIndex': 0, 'PageSize': 1});
      return true;
    } on CloudException catch (e) {
      return !(e.status == 404 || e.status == 405);
    }
  }

  /// Bookmarks an asset ([asset]) or a folder ([bin]).
  Future<void> addFavorite({int? asset, int? bin}) => client.post('UserFavorite/Add', body: _target(asset, bin));

  Future<void> removeFavorite({int? asset, int? bin}) => client.post('UserFavorite/Delete', body: _target(asset, bin));

  /// A page of bookmarks, filtered and sorted by the server.
  Future<FavoritePage> favorites(FavoriteQuery q) async {
    final page = asJsonMap(await client.post('UserFavorite/GetAll', body: q.toJson()));
    final items = [
      for (final i in asJsonList(page['items'])) FavoriteItem.fromJson(asJsonMap(i)),
    ].where((i) => (i.assetId ?? 0) > 0 || (i.binId ?? 0) > 0).toList();
    return FavoritePage(total: (page['totalItem'] as num?)?.toInt() ?? items.length, items: items);
  }
}

JsonMap _target(int? asset, int? bin) {
  assert((asset == null) != (bin == null), 'a bookmark names exactly one target');
  return asset != null ? {'id_asset': asset} : {'id_bin': bin};
}

/// What a bookmark list asks for (`UserFavorite/GetAll`).
class FavoriteQuery {
  const FavoriteQuery({
    this.pageIndex = 0,
    this.pageSize = 20,
    this.type,
    this.searchText = '',
    this.sortBy = 'created_at',
    this.descending = true,
  });

  /// Zero-based.
  final int pageIndex;

  /// 1–100.
  final int pageSize;

  /// `Asset`, `Bin`, or null for both.
  final String? type;
  final String searchText;

  /// `created_at` or `name`.
  final String sortBy;
  final bool descending;

  JsonMap toJson() => {
    'PageIndex': pageIndex < 0 ? 0 : pageIndex,
    'PageSize': pageSize.clamp(1, 100),
    'Type': type,
    'SearchText': searchText.trim(),
    'SortBy': sortBy,
    'Descending': descending,
  };

  @override
  bool operator ==(Object other) =>
      other is FavoriteQuery &&
      other.pageIndex == pageIndex &&
      other.pageSize == pageSize &&
      other.type == type &&
      other.searchText == searchText &&
      other.sortBy == sortBy &&
      other.descending == descending;

  @override
  int get hashCode => Object.hash(pageIndex, pageSize, type, searchText, sortBy, descending);
}

/// One bookmark as the server lists it.
class FavoriteItem {
  const FavoriteItem({
    required this.id,
    this.assetId,
    this.binId,
    this.name = '',
    this.type,
    this.parentBin,
    this.createdAt = '',
  });

  factory FavoriteItem.fromJson(JsonMap j) => FavoriteItem(
    id: (j['id_user_favorite'] as num?)?.toInt() ?? 0,
    assetId: (j['id_asset'] as num?)?.toInt(),
    binId: (j['id_bin'] as num?)?.toInt(),
    name: j['name'] as String? ?? '',
    type: j['type'] as String?,
    parentBin: (j['id_parent_bin'] as num?)?.toInt(),
    createdAt: j['created_at'] as String? ?? '',
  );

  final int id;
  final int? assetId;
  final int? binId;
  final String name;

  /// The asset's media type, or `Bin` for a folder.
  final String? type;
  final int? parentBin;
  final String createdAt;
}

class FavoritePage {
  const FavoritePage({required this.total, required this.items});
  final int total;
  final List<FavoriteItem> items;
}
