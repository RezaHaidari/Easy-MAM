import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/library/library_controller.dart';
import '../platform/background_work.dart';
import '../features/models/models_controller.dart';
import '../features/settings/settings_controller.dart';
import '../l10n/app_localizations.dart';
import 'providers.dart';
import 'router.dart';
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
  late final GoRouter _router = buildRouter(initialLocation: widget.initialLocation);

  // Minimized / hidden: models stay loaded (ready when the user comes back) but their
  // working buffers and caches are released. Memory pressure: unload idle models too.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) {
      unawaited(ref.read(analysisEngineProvider).trim(1).then((_) {}, onError: (_) {}));
    }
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(engineSyncProvider); // push configuration changes to the engine
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: _router,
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
