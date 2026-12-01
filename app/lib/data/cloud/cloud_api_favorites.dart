import 'cloud_api.dart';

/// Bookmarks (`UserFavorite/GetAll|Add|Delete`), with the local fallback where the server has none.
// TODO(ws6): the bookmark endpoints (WS2 reads them for the Library's Bookmarks shortcut).
extension CloudFavoritesApi on CloudApi {}
