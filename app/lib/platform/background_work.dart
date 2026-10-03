import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../features/library/library_controller.dart';
import '../features/library/sources_controller.dart';
import '../l10n/app_localizations.dart';
import 'platform_services.dart';

/// What background work is doing, for the UI (a notice while paused).
class BackgroundWorkState {
  const BackgroundWorkState({this.running = 0, this.paused = false, this.pausedForHeat = false, this.task});

  /// Items being indexed or analysed (running or queued).
  final int running;

  /// The engine waits: the app is in the background without the GPU, or the device is too hot.
  final bool paused;
  final bool pausedForHeat;

  /// A background task the system woke the app for ("refresh" or "process"): new files
  /// are found and prepared, their full analysis waits for the app to be opened.
  final String? task;
}

final backgroundWorkProvider = NotifierProvider<BackgroundWork, BackgroundWorkState>(BackgroundWork.new);

/// The background task running now ("refresh" or "process"), or null. Kept apart from
/// [backgroundWorkProvider], which watches the library, so the library can read it.
final backgroundTaskProvider = NotifierProvider<BackgroundTaskNotifier, String?>(BackgroundTaskNotifier.new);

class BackgroundTaskNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  // ignore: use_setters_to_change_properties
  void set(String? task) => state = task;
}

/// Keeps analysis safe and going on phones and tablets:
/// - While work runs, the screen stays on and (iOS 26) a continued-processing task shows
///   its progress; it keeps the work running after the user leaves the app when the
///   system grants the GPU.
/// - Leaving the app otherwise pauses the engine at its next safe point (iOS stops apps'
///   GPU work in the background); returning resumes it.
/// - At critical device temperature the engine pauses until it cools down.
/// - Watching something (Settings → Library sources), the system wakes the app now and
///   then to find new and deleted files (and while charging, to prepare new videos for
///   search); describing them waits until the app is opened, where the GPU may be used.
/// Desktops only get the (harmless) bookkeeping.
class BackgroundWork extends Notifier<BackgroundWorkState> {
  AppLifecycleListener? _lifecycle;
  final _subs = <StreamSubscription<Object?>>[];
  var _foreground = true;
  var _hot = false;
  var _taskActive = false;
  var _taskGpu = false;
  var _batchTotal = 0; // items started in the current batch (for overall progress)
  final _batchIds = <String>{};

  PlatformServices get _platform => ref.read(platformServicesProvider);

  @override
  BackgroundWorkState build() {
    final platform = _platform;
    if (platform.isMobile) {
      _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
      _subs
        ..add(platform.backgroundEvents.listen(_onBackgroundEvent))
        ..add(platform.thermal.listen(_onThermal))
        ..add(platform.backgroundTasks.listen((kind) => unawaited(_runTask(kind))))
        ..add(platform.backgroundTaskExpired.listen((_) => _taskExpired = true));
      unawaited(platform.thermalState().then(_onThermal));
      ref.listen(libraryProvider, (_, next) => _onLibrary(next));
      Future.microtask(() {
        if (ref.mounted) _onLibrary(ref.read(libraryProvider));
      });
    }
    ref.onDispose(() {
      _lifecycle?.dispose();
      for (final s in _subs) {
        unawaited(s.cancel());
      }
    });
    return const BackgroundWorkState();
  }

  AppLocalizations get _l10n => lookupAppLocalizations(PlatformDispatcher.instance.locale);

  void _onLibrary(LibraryState library) {
    final ids = {...library.progress.keys, ...library.analysis.keys};
    final wasRunning = state.running;
    if (ids.isEmpty) {
      if (wasRunning > 0) _finishBatch();
      _setState(running: 0);
      return;
    }
    if (_batchIds.isEmpty) _batchTotal = 0;
    for (final id in ids) {
      if (_batchIds.add(id)) _batchTotal++;
    }
    _setState(running: ids.length);
    if (wasRunning == 0) _startBatch();
    // Overall progress: finished items plus the fractions of the running ones.
    final finished = _batchTotal - ids.length;
    var partial = 0.0;
    for (final id in ids) {
      final p = library.analysis[id] ?? library.progress[id];
      if (p != null && p.stage != 'queued') partial += p.fraction.clamp(0, 1);
    }
    final fraction = _batchTotal == 0 ? 0.0 : (finished + partial) / _batchTotal;
    if (_taskActive) {
      unawaited(
        _platform.updateContinuedTask(
          fraction: fraction,
          subtitle: state.paused ? _l10n.backgroundPaused : _l10n.backgroundProgress(finished, _batchTotal),
        ),
      );
    }
  }

  void _startBatch() {
    unawaited(_platform.setKeepAwake(true));
    if (!_foreground) return; // the system only accepts user-started tasks from the foreground
    unawaited(() async {
      final task = await _platform.startContinuedTask(
        title: _l10n.backgroundTitle,
        subtitle: _l10n.backgroundProgress(0, _batchTotal),
      );
      _taskActive = task.submitted;
      _taskGpu = task.gpu;
    }());
  }

  void _finishBatch() {
    _batchIds.clear();
    _batchTotal = 0;
    unawaited(_platform.setKeepAwake(false));
    if (_taskActive) unawaited(_platform.finishContinuedTask());
    _taskActive = false;
    _taskGpu = false;
    unawaited(_platform.endBackgroundWork());
  }

  void _onLifecycle(AppLifecycleState s) {
    final foreground = s == AppLifecycleState.resumed || s == AppLifecycleState.inactive;
    if (foreground == _foreground) return;
    _foreground = foreground;
    if (!foreground && state.running > 0) {
      // A few seconds to reach a safe point, then wait unless the system lets the GPU run.
      unawaited(_platform.beginBackgroundWork());
    }
    if (foreground) unawaited(_platform.endBackgroundWork());
    _applyPause();
    // Files found while the app was away get their full analysis now.
    if (foreground) ref.read(libraryProvider.notifier).resumePending();
  }

  var _taskExpired = false;

  /// A background task: find what changed in the watched places, make posters, and
  /// (processing task, while charging) index new videos for search on the CPU.
  Future<void> _runTask(String kind) async {
    _taskExpired = false;
    ref.read(backgroundTaskProvider.notifier).set(kind);
    state = BackgroundWorkState(running: state.running, paused: state.paused, pausedForHeat: _hot, task: kind);
    var ok = true;
    try {
      await ref.read(sourcesProvider.notifier).scanAll();
      if (kind == 'process' && !_taskExpired && !_hot) {
        final engine = ref.read(analysisEngineProvider)..setPaused(false);
        final library = ref.read(libraryProvider.notifier);
        // New videos, newest first, until the system's time is up.
        final store = ref.read(libraryProvider).store;
        for (final id in store.idsWhere(
          'kind = 0 AND pending = 1 AND analyzed = 0 ORDER BY added DESC',
          const [],
          500,
        )) {
          if (_taskExpired || !ref.mounted) break;
          await library.index(id, analyzeAfter: false);
        }
        if (ref.mounted) engine.setPaused(state.paused);
      }
    } catch (_) {
      ok = false;
    } finally {
      if (ref.mounted) {
        ref.read(backgroundTaskProvider.notifier).set(null);
        state = BackgroundWorkState(running: state.running, paused: state.paused, pausedForHeat: _hot);
      }
      await _platform.finishBackgroundTask(kind, success: ok && !_taskExpired);
    }
  }

  void _onBackgroundEvent(BackgroundEvent e) {
    switch (e) {
      case BackgroundEvent.expired:
        unawaited(_platform.endBackgroundWork());
      case BackgroundEvent.continuedStarted:
        _taskActive = true;
      case BackgroundEvent.continuedExpired:
        _taskActive = false;
        _taskGpu = false;
    }
    _applyPause();
  }

  void _onThermal(ThermalLevel level) {
    // Resume only once the device is back to "fair" or better.
    _hot = level == ThermalLevel.critical || (_hot && level == ThermalLevel.serious);
    _applyPause();
  }

  void _applyPause() {
    final background = !_foreground && !(_taskActive && _taskGpu);
    final paused = _hot || background;
    if (paused != state.paused || _hot != state.pausedForHeat) {
      ref.read(analysisEngineProvider).setPaused(paused);
      _setState(paused: paused);
      if (_taskActive) {
        unawaited(
          _platform.updateContinuedTask(
            subtitle: paused
                ? _l10n.backgroundPaused
                : _l10n.backgroundProgress(_batchTotal - state.running, _batchTotal),
          ),
        );
      }
    }
  }

  void _setState({int? running, bool? paused}) {
    state = BackgroundWorkState(
      running: running ?? state.running,
      paused: paused ?? state.paused,
      pausedForHeat: _hot,
      task: state.task,
    );
  }
}
