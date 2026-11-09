import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/cloud/cloud_models.dart';
import '../data/db/item_store.dart' show LibraryCollection;
import '../features/activity/activity_page.dart';
import '../features/cloud/cloud_asset_page.dart';
import '../features/cloud/cloud_favorites_page.dart';
import '../features/cloud/cloud_page.dart';
import '../features/cloud/cloud_search_page.dart';
import '../features/cloud/cloud_recycle_page.dart';
import '../features/cloud/cloud_uploads_page.dart';
import '../features/image_viewer/image_page.dart';
import '../features/library/library_page.dart';
import '../features/models/models_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_controller.dart';
import '../features/setup/setup_page.dart';
import '../features/manage/manage_page.dart';
import '../features/settings/settings_page.dart';
import '../features/workspace/workspace_page.dart';
import '../shared/widgets/app_shell.dart';

/// Fully in the cloud (the default, see [AppSettings.localLibrary]), the pages of files on
/// this device give way to the cloud's.
String? _cloudFirst(BuildContext context, GoRouterState state) =>
    ProviderScope.containerOf(context).read(settingsProvider).localLibrary ? null : '/cloud';

GoRouter buildRouter({String initialLocation = '/'}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    // First-run setup: full screen, without navigation.
    GoRoute(
      path: '/setup',
      pageBuilder: (context, state) => const NoTransitionPage(child: SetupPage()),
    ),
    ShellRoute(
      builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(
          path: '/',
          redirect: _cloudFirst,
          pageBuilder: (context, state) => const NoTransitionPage(child: LibraryPage()),
        ),
        GoRoute(
          path: '/video/:id',
          pageBuilder: (context, state) => _detailPage(
            state,
            WorkspacePage(
              videoId: state.pathParameters['id']!,
              initialTime: double.tryParse(state.uri.queryParameters['t'] ?? ''),
            ),
          ),
        ),
        GoRoute(
          path: '/image/:id',
          pageBuilder: (context, state) => _detailPage(
            state,
            ImagePage(imageId: state.pathParameters['id']!, select: state.uri.queryParameters['select']),
          ),
        ),
        GoRoute(
          path: '/favorites',
          redirect: _cloudFirst,
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: LibraryPage(collection: LibraryCollection.favorites)),
        ),
        GoRoute(
          path: '/recent',
          redirect: _cloudFirst,
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: LibraryPage(collection: LibraryCollection.recent)),
        ),
        GoRoute(
          path: '/search',
          pageBuilder: (context, state) => const NoTransitionPage(child: _SearchPages()),
        ),
        GoRoute(
          path: '/cloud',
          pageBuilder: (context, state) => const NoTransitionPage(child: CloudPage()),
        ),
        GoRoute(
          path: '/cloud/asset/:id',
          pageBuilder: (context, state) => _detailPage(
            state,
            CloudAssetPage(
              assetId: int.tryParse(state.pathParameters['id']!) ?? 0,
              initial: state.extra is CloudAsset ? state.extra! as CloudAsset : null,
            ),
          ),
        ),
        GoRoute(
          path: '/cloud/favorites',
          pageBuilder: (context, state) => const NoTransitionPage(child: CloudFavoritesPage()),
        ),
        GoRoute(path: '/cloud/uploads', pageBuilder: (context, state) => _detailPage(state, const CloudUploadsPage())),
        GoRoute(
          path: '/cloud/recycle',
          pageBuilder: (context, state) => const NoTransitionPage(child: CloudRecyclePage()),
        ),
        GoRoute(path: '/manage', pageBuilder: (context, state) => _detailPage(state, const ManagePage())),
        GoRoute(
          path: '/models',
          // Developer mode only.
          redirect: (context, state) =>
              ProviderScope.containerOf(context).read(settingsProvider).developerMode ? null : '/',
          pageBuilder: (context, state) => const NoTransitionPage(child: ModelsPage()),
        ),
        GoRoute(
          path: '/activity',
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: ActivityPage(videoPath: state.uri.queryParameters['video']),
          ),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) => const NoTransitionPage(child: SettingsPage()),
        ),
      ],
    ),
  ],
);

/// Video and image pages open over the library: on iOS they slide in and can be swiped
/// back; elsewhere they appear at once, like the other pages.
Page<void> _detailPage(GoRouterState state, Widget child) => defaultTargetPlatform == TargetPlatform.iOS
    ? CupertinoPage<void>(key: state.pageKey, child: child)
    : NoTransitionPage<void>(key: state.pageKey, child: child);

/// The local library's search with on-device AI or processing on; the cloud's otherwise.
class _SearchPages extends ConsumerWidget {
  const _SearchPages();

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(settingsProvider.select((s) => s.localLibrary)) ? const SearchPage() : const CloudSearchPage();
}
