import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/cloud/cloud_auto_upload.dart';
import '../features/activity/notifications.dart';
import '../features/cloud/cloud_drive.dart';
import '../features/library/library_controller.dart';
import '../features/library/sources_controller.dart';
import '../platform/background_work.dart';
import '../shared/layout/compact_panel.dart';
import '../features/models/models_controller.dart';
import '../features/settings/settings_controller.dart';
import '../features/cloud/cloud_account.dart';
import '../features/setup/setup_controller.dart';
import '../l10n/app_localizations.dart';
import 'providers.dart';
import 'router.dart';
import '../features/settings/ui_colors.dart';
import 'theme.dart';

class EasyMamApp extends ConsumerStatefulWidget {
  const EasyMamApp({super.key, this.initialLocation = '/', this.openFiles = const []});
  final String initialLocation;

  /// Files to import once the app is up (from the command line).
  final List<String> openFiles;

  @override
  ConsumerState<EasyMamApp> createState() => _EasyMamAppState();
}

class _EasyMamAppState extends ConsumerState<EasyMamApp> with WidgetsBindingObserver {
  // The setup screen comes first while the app downloads its models.
  late final GoRouter _router = buildRouter(
    initialLocation: ref.read(setupProvider).showSplash ? '/setup' : widget.initialLocation,
    refresh: _account,
  );

  /// Signing in and out moves between the login page and the app.
  final _account = ValueNotifier<bool>(false);

  // Minimized / hidden: models stay loaded (ready when the user comes back) but their
  // working buffers and caches are released. Memory pressure: unload idle models too.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) {
      unawaited(ref.read(analysisEngineProvider).trim(1).then((_) {}, onError: (_) {}));
    }
  }

  // Crossing the web's phone width (768) redraws the app with the phone or desktop sizes.
  @override
  void didChangeMetrics() {
    final phone = Breakpoint.ofWidth(_windowWidth()).isPhone;
    if (phone != MamLayout.phone) setState(() {});
  }

  double _windowWidth() {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    return view == null ? 1280 : view.physicalSize.width / view.devicePixelRatio;
  }

  @override
  void didHaveMemoryPressure() {
    PaintingBinding.instance.imageCache.clear();
    unawaited(ref.read(analysisEngineProvider).trim(2).then((_) {}, onError: (_) {}));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Pauses work when a phone or tablet leaves the app, keeps it going where the system allows.
    ref.read(backgroundWorkProvider);
    // Watched folders and libraries (and files added one by one) are kept in step.
    ref.read(sourcesProvider);
    // Watched folders set to upload automatically follow into the cloud.
    ref.read(cloudAutoUploadProvider);
    // "Easy MAM Cloud" in Finder and the Files app follows the account.
    ref.read(cloudDriveProvider);
    // Finished analyses and uploads are collected for the notification centre.
    ref.read(notificationsProvider);
    if (widget.openFiles.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(libraryProvider.notifier).importPaths(widget.openFiles).ignore(),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    _account.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(engineSyncProvider); // push configuration changes to the engine
    ref.listen(cloudAccountProvider.select((s) => s.signedIn), (_, signedIn) => _account.value = signedIn);
    // Setup screen while models download (until the user continues), then the library.
    ref.listen(setupProvider.select((s) => (s.showSplash, s.active)), (previous, next) {
      final atSetup = _router.state.uri.path == '/setup';
      if (next.$1 && !atSetup) _router.go('/setup');
      if (atSetup && (!next.$2 || (previous?.$1 == true && !next.$1))) _router.go('/');
    });
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    MamLayout.updateFor(_windowWidth());
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: _router,
      builder: (context, child) => UiColorScope(child: CompactPanelHost(child: child ?? const SizedBox.shrink())),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
