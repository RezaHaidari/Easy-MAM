import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/providers.dart';
import '../../data/cloud/cloud_sync_engine.dart';
import '../settings/settings_controller.dart';
import 'cloud_account.dart';
import 'cloud_sync_host.dart';

/// "Easy MAM Cloud" in Finder (Locations) and the Files app.
class CloudDriveState {
  const CloudDriveState({this.available = false, this.shown = false, this.enabled = true, this.path, this.error});

  /// This system has the folder (macOS and iOS for now).
  final bool available;
  final bool shown;

  /// Turned on by the person: a new folder on a Mac stays off (and nothing syncs) until it
  /// is turned on in System Settings → General → Login Items & Extensions.
  final bool enabled;

  /// Where it is on this device (~/Library/CloudStorage/… on a Mac).
  final String? path;
  final String? error;
}

final cloudDriveProvider = NotifierProvider<CloudDrive, CloudDriveState>(CloudDrive.new);

/// Keeps the folder in step with the account and Settings → Cloud: shown while signed in
/// (unless turned off), for the project signed in to; removed on sign-out. While the app
/// runs it asks the folder to look for cloud changes every few minutes, and soon after the
/// app changes something itself (uploads, new folders, deletes).
class CloudDrive extends Notifier<CloudDriveState> with WidgetsBindingObserver {
  Timer? _poll;
  Timer? _soon;
  int? _project;
  var _applying = Future<void>.value();

  static const pollEvery = Duration(minutes: 3);

  @override
  CloudDriveState build() {
    ref.listen(
      cloudAccountProvider.select((s) => (phase: s.phase, project: s.signedIn ? s.project?.id : null)),
      (_, _) => _queue(),
    );
    ref.listen(settingsProvider.select((s) => s.cloudFolder), (_, _) => _queue());
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _poll?.cancel();
      _soon?.cancel();
    });
    Future.microtask(_queue);
    return const CloudDriveState();
  }

  /// Back in the app: a look for changes made elsewhere meanwhile (and whether the folder
  /// was turned on in System Settings meanwhile).
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    changed();
    if (state.shown && !state.enabled) _queue();
  }

  /// One change at a time, in order (adding and removing a domain take a moment).
  void _queue() => _applying = _applying.then((_) => _apply()).catchError((Object _) {});

  Future<void> _apply() async {
    if (!ref.mounted) return;
    final platform = ref.read(platformServicesProvider);
    final account = ref.read(cloudAccountProvider);
    // Still finding out whether there is a session: nothing changes yet (removing the folder
    // would drop what was downloaded into it).
    final settled = const {CloudPhase.signedIn, CloudPhase.signedOut}.contains(account.phase);
    final project = account.signedIn && ref.read(settingsProvider).cloudFolder ? account.project?.id : null;
    if (await platform.cloudSessionDirectory() == null) {
      // Windows and Linux: the app serves the folder itself.
      final native = ref.read(syncRootNativeProvider);
      if (native == null || !await native.available()) {
        if (ref.mounted) state = const CloudDriveState();
        return;
      }
      if (settled) await _host(native, project);
      return;
    }
    if (!settled) return;
    try {
      final shown = await platform.cloudFolderSync(project);
      final path = shown && project != null ? await platform.cloudFolderReveal(project, open: false) : null;
      final enabled = !shown || project == null || await platform.cloudFolderEnabled(project);
      if (!ref.mounted) return;
      _project = shown ? project : null;
      state = CloudDriveState(available: true, shown: shown, enabled: enabled, path: path);
      // A look at the cloud now: changes made while the app was closed show at once.
      if (shown) changed();
    } on Object catch (e) {
      _project = null;
      if (ref.mounted) state = CloudDriveState(available: true, error: '$e');
    }
    _poll?.cancel();
    if (_project != null) _poll = Timer.periodic(pollEvery, (_) => _signal());
  }

  // ---- Windows and Linux --------------------------------------------------------------------

  CloudSyncHost? _syncHost;

  /// Serves the folder for [project] (null: takes it away).
  Future<void> _host(SyncRootNative native, int? project) async {
    final current = _syncHost;
    if (current != null && current.project != project) {
      _syncHost = null;
      // Signed out or turned off: gone from the sidebar and the disk too.
      await current.stop(unregister: true).catchError((Object _) {});
    }
    _poll?.cancel();
    if (project == null) {
      _project = null;
      if (ref.mounted) state = const CloudDriveState(available: true);
      return;
    }
    try {
      if (_syncHost == null) {
        final host = CloudSyncHost(
          native,
          CloudSyncEngine(
            ref.read(cloudApiProvider),
            cacheDir: Directory(p.join(ref.read(appPathsProvider).cacheDir.path, 'cloud-folder')),
            windowsNames: Platform.isWindows,
          ),
          root: CloudSyncHost.defaultRoot(),
          project: project,
        );
        await host.start();
        _syncHost = host;
      }
      _project = project;
      if (ref.mounted) state = CloudDriveState(available: true, shown: true, path: _syncHost!.root);
      _poll = Timer.periodic(pollEvery, (_) => _signal());
    } on Object catch (e) {
      _project = null;
      if (ref.mounted) state = CloudDriveState(available: true, error: '$e');
    }
  }

  Future<void> _signal() async {
    final project = _project;
    if (project == null) return;
    if (_syncHost case final host?) return host.poll();
    try {
      await ref.read(platformServicesProvider).cloudFolderSignal(project);
    } on Object {
      // the folder looks again on the next signal
    }
  }

  /// The app changed something in the cloud: the folder looks again shortly (changes in a
  /// row are seen together).
  void changed() {
    if (_project == null) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), () => unawaited(_signal()));
  }

  /// Opens where the folder is turned on (System Settings on a Mac).
  Future<void> openSettings() => ref.read(platformServicesProvider).cloudFolderSettings();

  /// Shows the folder in Finder (or the Files app); where it is turned on while it is off.
  Future<void> open() async {
    if (!state.enabled) return openSettings();
    final project = _project;
    if (project == null) return;
    if (_syncHost case final host?) return ref.read(platformServicesProvider).openFile(host.root);
    await ref.read(platformServicesProvider).cloudFolderReveal(project);
  }
}
