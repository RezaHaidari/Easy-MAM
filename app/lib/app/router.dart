import 'package:go_router/go_router.dart';

import '../features/activity/activity_page.dart';
import '../features/image_viewer/image_page.dart';
import '../features/library/library_page.dart';
import '../features/models/models_page.dart';
import '../features/search/search_page.dart';
import '../features/settings/settings_page.dart';
import '../features/workspace/workspace_page.dart';
import '../shared/widgets/app_shell.dart';

GoRouter buildRouter({String initialLocation = '/'}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(
          path: '/',
          pageBuilder: (context, state) => const NoTransitionPage(child: LibraryPage()),
        ),
        GoRoute(
          path: '/video/:id',
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: WorkspacePage(
              videoId: state.pathParameters['id']!,
              initialTime: double.tryParse(state.uri.queryParameters['t'] ?? ''),
            ),
          ),
        ),
        GoRoute(
          path: '/image/:id',
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: ImagePage(imageId: state.pathParameters['id']!, select: state.uri.queryParameters['select']),
          ),
        ),
        GoRoute(
          path: '/search',
          pageBuilder: (context, state) => const NoTransitionPage(child: SearchPage()),
        ),
        GoRoute(
          path: '/models',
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
