import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/cloud/cloud_models.dart';
import '../data/db/item_store.dart' show LibraryCollection;
import '../features/activity/activity_page.dart';
import '../features/cloud/cloud_account.dart';
import '../features/cloud/cloud_asset_page.dart';
import '../features/cloud/login_page.dart';
import '../features/cloud/cloud_page.dart';
import '../features/cloud/cloud_search_page.dart';
import '../features/cloud/cloud_recycle_page.dart';
import '../features/cloud/cloud_uploads_page.dart';
import '../features/cloud/public_share_page.dart';
import '../features/cloud/saved_page.dart';
import '../features/ask/ask_page.dart';
import '../features/contact_sheet/contact_sheet_page.dart';
import '../features/help/help_page.dart';
import '../features/legal/legal_page.dart';
import '../features/people/people_page.dart';
import '../features/timeline/timeline_page.dart';
import '../features/image_viewer/image_page.dart';
import '../features/library/library_page.dart';
import '../features/models/models_page.dart';
import '../features/search/search_page.dart';
import '../features/sequence/sequence_page.dart';
import '../features/settings/settings_controller.dart';
import '../features/setup/setup_page.dart';
import '../features/manage/manage_page.dart';
import '../features/settings/settings_page.dart';
import '../features/workspace/workspace_page.dart';
import '../shared/widgets/app_shell.dart';

/// Fully in the cloud (the default, see [AppSettings.localLibrary]), the pages of files on
/// this device give way to the cloud's.
String? _cloudFirst(BuildContext context, GoRouterState state) =>
    ProviderScope.containerOf(context).read(settingsProvider).localLibrary ? null : '/library';

/// [path] with the query of [state] (and [extra] parameters) kept: the old addresses lead to
/// the web's.
String _to(GoRouterState state, String path, [Map<String, String> extra = const {}]) {
  final query = {...state.uri.queryParameters, ...extra};
  return Uri(path: path, queryParameters: query.isEmpty ? null : query).toString();
}

/// Signed out, every page gives way to the login page; signed in, the login page to the
/// app (the setup screen is let be).
String? _signInFirst(BuildContext context, GoRouterState state) {
  final container = ProviderScope.containerOf(context);
  if (!container.read(signInRequiredProvider)) return null;
  final at = state.uri.path;
  // The shared page opens without a session (a link for chosen people asks for one itself),
  // and so do the legal policies.
  if (at == '/setup' || at == '/share' || at == '/legal') return null;
  final signedIn = container.read(cloudAccountProvider).signedIn;
  if (!signedIn && at != '/login') return '/login';
  if (signedIn && at == '/login') return '/ask';
  return null;
}

GoRouter buildRouter({String initialLocation = '/', Listenable? refresh}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: refresh,
  redirect: _signInFirst,
  routes: [
    GoRoute(
      path: '/login',
      pageBuilder: (context, state) => const NoTransitionPage(child: LoginPage()),
    ),
    // First-run setup: full screen, without navigation.
    GoRoute(
      path: '/setup',
      pageBuilder: (context, state) => const NoTransitionPage(child: SetupPage()),
    ),
    // The public viewer of a share link: no app frame, no sign-in needed to see it.
    GoRoute(
      path: '/share',
      pageBuilder: (context, state) => const NoTransitionPage(child: PublicSharePage()),
    ),
    // The legal policies: public, without the app frame (the web's `/legal/`).
    GoRoute(
      path: '/legal',
      pageBuilder: (context, state) => NoTransitionPage(
        child: LegalPage(
          policy: Policy.byId(state.uri.queryParameters['section']),
          from: PolicySource.values.asNameMap()[state.uri.queryParameters['from']] ?? PolicySource.login,
        ),
      ),
    ),
    // Permanent redirects from the app's earlier addresses to the web's.
    GoRoute(path: '/cloud', redirect: (_, state) => _to(state, '/library')),
    GoRoute(path: '/cloud/asset/:id', redirect: (_, state) => _to(state, '/asset', {'id': state.pathParameters['id']!})),
    GoRoute(path: '/cloud/favorites', redirect: (_, state) => _to(state, '/saved')),
    GoRoute(path: '/cloud/uploads', redirect: (_, state) => _to(state, '/uploads')),
    GoRoute(path: '/cloud/recycle', redirect: (_, state) => _to(state, '/recycle-bin')),
    GoRoute(path: '/video/:id', redirect: (_, state) => _to(state, '/local/video/${state.pathParameters['id']}')),
    GoRoute(path: '/image/:id', redirect: (_, state) => _to(state, '/local/image/${state.pathParameters['id']}')),
    GoRoute(path: '/favorites', redirect: (_, state) => '/local/favorites'),
    GoRoute(path: '/recent', redirect: (_, state) => '/local/recent'),
    GoRoute(path: '/models', redirect: (_, state) => '/local/models'),
    ShellRoute(
      builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
      routes: [
        // The web's home is Find.
        GoRoute(path: '/', redirect: (_, state) => _to(state, '/ask')),
        GoRoute(
          path: '/ask',
          pageBuilder: (context, state) => const NoTransitionPage(child: AskPage()),
        ),
        GoRoute(
          path: '/library',
          pageBuilder: (context, state) => const NoTransitionPage(child: CloudPage()),
        ),
        GoRoute(
          path: '/start',
          pageBuilder: (context, state) => const NoTransitionPage(child: _SearchPages()),
        ),
        GoRoute(
          path: '/search',
          pageBuilder: (context, state) => const NoTransitionPage(child: _SearchPages()),
        ),
        GoRoute(
          path: '/asset',
          pageBuilder: (context, state) => _detailPage(
            state,
            CloudAssetPage(
              key: ValueKey(state.uri.queryParameters['id']),
              assetId: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
              initial: state.extra is CloudAsset ? state.extra! as CloudAsset : null,
              startAt: double.tryParse(state.uri.queryParameters['t'] ?? ''),
            ),
          ),
        ),
        GoRoute(
          path: '/timeline',
          pageBuilder: (context, state) => const NoTransitionPage(child: TimelinePage()),
        ),
        GoRoute(
          path: '/saved',
          pageBuilder: (context, state) => NoTransitionPage(
            child: SavedPage(
              tab: switch (state.uri.queryParameters['tab']) {
                'favorites' => 1,
                'history' => 2,
                _ => 0,
              },
            ),
          ),
        ),
        GoRoute(path: '/uploads', pageBuilder: (context, state) => _detailPage(state, const CloudUploadsPage())),
        GoRoute(
          path: '/activity',
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: ActivityPage(videoPath: state.uri.queryParameters['video']),
          ),
        ),
        GoRoute(
          path: '/recycle-bin',
          pageBuilder: (context, state) => const NoTransitionPage(child: CloudRecyclePage()),
        ),
        GoRoute(
          path: '/people',
          pageBuilder: (context, state) => const NoTransitionPage(child: PeoplePage()),
        ),
        GoRoute(path: '/manage', pageBuilder: (context, state) => _detailPage(state, const ManagePage())),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: SettingsPage(section: SettingsTab.preferences)),
          routes: [
            for (final section in SettingsTab.values)
              GoRoute(
                path: section.name,
                pageBuilder: (context, state) => NoTransitionPage(child: SettingsPage(section: section)),
              ),
          ],
        ),
        GoRoute(
          path: '/help',
          pageBuilder: (context, state) => const NoTransitionPage(child: HelpPage()),
        ),
        GoRoute(
          path: '/contact-sheet',
          pageBuilder: (context, state) => const NoTransitionPage(child: ContactSheetPage()),
        ),
        // Numbered image frames played as one clip: a folder's (`?bin=12`) or a selection's
        // (`?ids=1,2,3`).
        GoRoute(
          path: '/sequence',
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: SequencePage(
              key: ValueKey(state.uri.query),
              bin: switch (int.tryParse(state.uri.queryParameters['bin'] ?? '')) {
                final b? when b > 0 => b,
                _ => null,
              },
              ids: [for (final s in (state.uri.queryParameters['ids'] ?? '').split(',')) ?int.tryParse(s)],
            ),
          ),
        ),
        // The library of files on this device (only with the local library switched on).
        GoRoute(
          path: '/local',
          redirect: _cloudFirst,
          pageBuilder: (context, state) => const NoTransitionPage(child: LibraryPage()),
          routes: [
            GoRoute(
              path: 'video/:id',
              pageBuilder: (context, state) => _detailPage(
                state,
                WorkspacePage(
                  videoId: state.pathParameters['id']!,
                  initialTime: double.tryParse(state.uri.queryParameters['t'] ?? ''),
                ),
              ),
            ),
            GoRoute(
              path: 'image/:id',
              pageBuilder: (context, state) => _detailPage(
                state,
                ImagePage(imageId: state.pathParameters['id']!, select: state.uri.queryParameters['select']),
              ),
            ),
            GoRoute(
              path: 'favorites',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: LibraryPage(collection: LibraryCollection.favorites)),
            ),
            GoRoute(
              path: 'recent',
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: LibraryPage(collection: LibraryCollection.recent)),
            ),
            GoRoute(
              path: 'models',
              // Developer mode only.
              redirect: (context, state) =>
                  ProviderScope.containerOf(context).read(settingsProvider).developerMode ? null : '/local',
              pageBuilder: (context, state) => const NoTransitionPage(child: ModelsPage()),
            ),
          ],
        ),
      ],
    ),
  ],
);

/// Asset, video and image pages open over the page they came from: on phones and tablets (iOS
/// and Android alike) they slide in and can be swiped back; elsewhere they appear at once,
/// like the other pages.
Page<void> _detailPage(GoRouterState state, Widget child) =>
    defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android
    ? CupertinoPage<void>(key: state.pageKey, child: child)
    : NoTransitionPage<void>(key: state.pageKey, child: child);

/// The local library's search with on-device AI or processing on; the cloud's otherwise.
class _SearchPages extends ConsumerWidget {
  const _SearchPages();

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(settingsProvider.select((s) => s.localLibrary)) ? const SearchPage() : const CloudSearchPage();
}
