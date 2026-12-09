import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// iOS thermal pressure (ProcessInfo.ThermalState); desktops always report [nominal].
enum ThermalLevel { nominal, fair, serious, critical }

/// The device the app runs on, as far as the engine's model choice is concerned.
class DeviceInfo {
  const DeviceInfo({
    required this.model,
    required this.isTablet,
    required this.physicalMemory,
    this.availableMemory,
    this.backgroundGpu = false,
    this.simulator = false,
  });

  factory DeviceInfo.fromMap(Map<Object?, Object?> m) => DeviceInfo(
    model: m['model'] as String? ?? '',
    isTablet: m['isTablet'] == true,
    physicalMemory: (m['physicalMemory'] as num?)?.toInt() ?? 0,
    availableMemory: (m['availableMemory'] as num?)?.toInt(),
    backgroundGpu: m['backgroundGpu'] == true,
    simulator: m['simulator'] == true,
  );

  /// Hardware identifier, e.g. "iPhone16,1".
  final String model;
  final bool isTablet;

  /// Installed memory.
  final int physicalMemory;

  /// More memory iOS allows this app right now (its limit minus what it uses).
  final int? availableMemory;

  /// The device can run GPU work for background continued-processing tasks.
  final bool backgroundGpu;
  final bool simulator;
}

/// A background continued-processing task (iOS 26): whether it was accepted and may use the GPU.
class ContinuedTask {
  const ContinuedTask({required this.submitted, required this.gpu});
  final bool submitted;
  final bool gpu;
}

/// An item of the Photos library (referenced by its identifier, never copied).
class PhotoAsset {
  const PhotoAsset({
    required this.id,
    required this.isVideo,
    this.name,
    this.width = 0,
    this.height = 0,
    this.durationSec = 0,
    this.created,
    this.modified,
  });

  factory PhotoAsset.fromMap(Map<Object?, Object?> m) {
    DateTime? time(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;
    return PhotoAsset(
      id: m['id'] as String? ?? '',
      isVideo: m['video'] == true,
      name: m['name'] as String?,
      width: (m['width'] as num?)?.toInt() ?? 0,
      height: (m['height'] as num?)?.toInt() ?? 0,
      durationSec: (m['duration'] as num?)?.toDouble() ?? 0,
      created: time(m['created']),
      modified: time(m['modified']),
    );
  }

  final String id;
  final bool isVideo;

  /// The original file name (IMG_0042.HEIC), when known.
  final String? name;
  final int width, height;
  final double durationSec;
  final DateTime? created, modified;
}

/// What changed in the Photos library since a token (or everything, when [reset]).
class PhotoChanges {
  const PhotoChanges({
    this.added = const [],
    this.changed = const [],
    this.removed = const [],
    this.token,
    this.reset = false,
  });

  factory PhotoChanges.fromMap(Map<Object?, Object?> m) {
    List<PhotoAsset> assets(Object? v) => [
      for (final a in v as List<Object?>? ?? const []) PhotoAsset.fromMap(a! as Map<Object?, Object?>),
    ];
    return PhotoChanges(
      added: assets(m['added']),
      changed: assets(m['changed']),
      removed: [for (final id in m['removed'] as List<Object?>? ?? const []) id! as String],
      token: m['token'] as String?,
      reset: m['reset'] == true,
    );
  }

  final List<PhotoAsset> added, changed;
  final List<String> removed;

  /// Pass back to get the next changes.
  final String? token;

  /// [added] is the whole library (first scan, or the token was too old).
  final bool reset;
}

/// Picked in the Photos picker: items used from the library, and copies of those the app
/// may not read there.
class PhotoPick {
  const PhotoPick({this.assets = const [], this.files = const []});
  final List<PhotoAsset> assets;
  final List<String> files;
}

/// Whether the app may read the Photos library.
enum PhotosAccess { notDetermined, denied, limited, full }

/// Events the platform sends about background work.
enum BackgroundEvent { expired, continuedStarted, continuedExpired }

/// What the host platform offers beyond Flutter: importing media (Photos, Files, drag and
/// drop, "Open in"), sharing, storage and device facts, and keeping work going in the
/// background. Desktop implementations do what makes sense there; tests use a fake.
abstract class PlatformServices {
  /// Phones and tablets: imports are copied into the app, work pauses in the background.
  bool get isMobile;

  /// Called once the UI listens: files opened before this are delivered to [openedFiles].
  Future<void> init({required Iterable<String> mediaExtensions});

  /// Desktop: one panel for videos, images and folders.
  Future<List<String>> pickMedia({required Iterable<String> extensions, String? title, String? button});

  /// Mobile: the Photos picker; items stay in the library.
  Future<PhotoPick> pickPhotos();

  /// Mobile: the Files picker (files and folders), used where they are.
  Future<List<String>> pickFiles();

  /// One folder to watch (Files app; the folder panel on desktops); null when cancelled.
  Future<String?> pickFolder();

  /// Mobile: resumes access to every file and folder picked earlier (call at startup);
  /// returns the ones that moved, old path to new path.
  Future<Map<String, String>> restoreAccess();

  /// Mobile: gives up access to a picked file or folder.
  Future<void> forgetAccess(String path);

  /// Makes a picked file readable now (an iCloud Drive file may be in the cloud only).
  Future<bool> ensureLocal(String path);

  /// Writes [source] (HEIC, RAW …) as a JPEG [target] the engine can read.
  Future<bool> convertImage(String source, String target);

  /// The Photos library (iOS). [request] asks the user when they were never asked.
  Future<PhotosAccess> photosAccess({bool request = false});

  /// Report changes of the Photos library while the app runs ([photosChanged]).
  Future<void> watchPhotos(bool on);
  Stream<void> get photosChanged;

  /// Every image and video of the library ([token] null), or the changes since [token].
  Future<PhotoChanges> photoChanges(String? token);

  /// Current details of [ids] (those still in the library).
  Future<List<PhotoAsset>> photoAssets(List<String> ids);

  /// User albums and the items in each.
  Future<Map<String, List<String>>> photoAlbums();

  /// A JPEG of the item, at most [maxSide] wide or high (posters).
  Future<bool> photoThumbnail(String id, String output, {int maxSide = 480});

  /// Writes the item's current version to `directory/name.ext` (photos as JPEG) and
  /// returns the path; null when it is no longer in the library.
  Future<String?> materializePhoto(String id, {required String directory, required String name});

  /// Files handed to the app: opened with it, shared to it or dropped on it (mobile).
  Stream<List<String>> get openedFiles;

  /// A drag with media is over the app (mobile; desktops use their own drop target).
  Stream<bool> get dragging;

  /// (done, total) while picked or dropped files are copied into the app.
  Stream<(int, int)> get importProgress;

  /// The share sheet (mobile) for [paths]; [origin] anchors it on tablets.
  Future<void> share(List<String> paths, {Rect? origin});

  /// The system's share sheet (iOS) or share menu (macOS) for a link or text; false when
  /// there is none (other systems).
  Future<bool> shareText(String text, {Rect? origin});

  /// Shows [path] in the file manager (desktops).
  Future<void> reveal(String path);

  /// Keeps large, re-downloadable data (models, caches) out of iCloud backups.
  Future<void> excludeFromBackup(String path);

  /// Free space for important data, in bytes (null when unknown).
  Future<int?> freeDiskSpace();

  Future<DeviceInfo?> deviceInfo();

  /// How the device is online (phones: Wi-Fi or mobile data); [NetworkKind.unknown] on desktops.
  Future<NetworkKind> networkKind();

  Stream<ThermalLevel> get thermal;
  Future<ThermalLevel> thermalState();

  /// Keeps the screen on (while analysis runs).
  Future<void> setKeepAwake(bool on);

  /// A few seconds after leaving the foreground, so running work reaches a safe point.
  Future<void> beginBackgroundWork();
  Future<void> endBackgroundWork();

  /// Asks the system to keep running user-started work in the background, with progress.
  Future<ContinuedTask> startContinuedTask({required String title, required String subtitle});
  Future<void> updateContinuedTask({double? fraction, String? subtitle});
  Future<void> finishContinuedTask({bool success = true});
  Stream<BackgroundEvent> get backgroundEvents;

  /// Dart listens: background task events held so far are delivered (call at startup).
  Future<void> backgroundReady();

  /// Ask the system to wake the app now and then ([refresh]) and while charging
  /// ([process]) to keep the library in step; both false cancels.
  Future<void> scheduleBackgroundTasks({required bool refresh, required bool process});

  /// The system woke the app for a task ("refresh" or "process"); and when its time is up.
  Stream<String> get backgroundTasks;
  Stream<String> get backgroundTaskExpired;

  /// The task is done (the system may suspend the app again).
  Future<void> finishBackgroundTask(String kind, {bool success = true});

  /// Desktops: closing the window keeps the app running (in the menu bar) while [on].
  Future<void> setKeepRunning(bool on);

  /// Desktops: work is queued or running, so the system must not slow the app down when
  /// it is in the background (macOS App Nap).
  Future<void> setBusy(bool on);

  /// Opens [url] in the system's secure sign-in sheet (Apple platforms; elsewhere the
  /// browser). Completes with the address the sign-in returned to when it has the scheme
  /// [callbackScheme], or null when the sheet was closed or [cancelAuthentication] called.
  Future<String?> authenticate(Uri url, {required String callbackScheme});
  Future<void> cancelAuthentication();

  /// Secrets (cloud account tokens): the Keychain on Apple platforms, a file only this
  /// user can read elsewhere.
  Future<String?> secureRead(String key);
  Future<void> secureWrite(String key, String value);
  Future<void> secureDelete(String key);

  /// Opens [path] with the app the system uses for it.
  Future<void> openFile(String path);

  /// Previews [paths] with the system's Quick Look (the panel on a Mac, a full-screen
  /// preview on iOS), starting at [index]: Word, Excel, PowerPoint, PDF, text, pictures.
  /// Elsewhere the first file opens in its app. False when nothing could show it.
  Future<bool> quickLook(List<String> paths, {int index = 0});

  /// Where the cloud session is shared with the Finder / Files extension (the app group's
  /// `Session` folder), or null where there is no such extension.
  Future<String?> cloudSessionDirectory();

  /// Shows "Easy MAM Cloud" in Finder (Locations) or the Files app for [project], or removes
  /// it ([project] null). True when it is shown.
  Future<bool> cloudFolderSync(int? project);

  /// Asks the extension to look for changes in the cloud.
  Future<void> cloudFolderSignal(int project);

  /// Where the folder is on this device; [open] also shows it (Finder, the Files app).
  Future<String?> cloudFolderReveal(int project, {bool open = true});

  /// Whether the person has the folder turned on (a new one is off on a Mac until turned on
  /// in System Settings; on iOS it can be turned off in the Files app).
  Future<bool> cloudFolderEnabled(int project);

  /// Opens where the folder is turned on (System Settings on a Mac, the Files app on iOS).
  Future<void> cloudFolderSettings();
}

/// [PlatformServices] over the `easymam/platform` channel (iOS: PlatformServices.swift;
/// macOS: MainFlutterWindow.swift; Android: MainActivity.kt and Windows: url_scheme.cpp, sign-in
/// returns only), with plugin fallbacks on Android, Windows and Linux.
class NativePlatformServices implements PlatformServices {
  NativePlatformServices() {
    if (Platform.isIOS || Platform.isMacOS || Platform.isAndroid || Platform.isWindows) {
      _channel.setMethodCallHandler(_onCall);
    }
  }

  static const _channel = MethodChannel('easymam/platform');

  final _opened = StreamController<List<String>>.broadcast();
  final _dragging = StreamController<bool>.broadcast();
  final _progress = StreamController<(int, int)>.broadcast();
  final _thermal = StreamController<ThermalLevel>.broadcast();
  final _background = StreamController<BackgroundEvent>.broadcast();
  final _photosChanged = StreamController<void>.broadcast();
  final _bgTasks = StreamController<String>.broadcast();
  final _bgExpired = StreamController<String>.broadcast();

  Future<void> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'opened' || 'dropped':
        _opened.add([for (final p in call.arguments as List<Object?>) p! as String]);
      case 'dropEnter':
        _dragging.add(true);
      case 'dropExit':
        _dragging.add(false);
      case 'importProgress':
        final m = call.arguments as Map<Object?, Object?>;
        _progress.add(((m['done'] as num).toInt(), (m['total'] as num).toInt()));
      case 'thermal':
        _thermal.add(_level(call.arguments));
      case 'backgroundExpired':
        _background.add(BackgroundEvent.expired);
      case 'continuedTaskStarted':
        _background.add(BackgroundEvent.continuedStarted);
      case 'continuedTaskExpired':
        _background.add(BackgroundEvent.continuedExpired);
      case 'photosChanged':
        _photosChanged.add(null);
      case 'backgroundTask':
        _bgTasks.add(call.arguments as String? ?? 'refresh');
      case 'backgroundTaskExpired':
        _bgExpired.add(call.arguments as String? ?? 'refresh');
      case 'authCallback':
        // Android and Windows: the browser opened easymam://auth/callback?… (see [authenticate];
        // Windows: windows/runner/url_scheme.cpp).
        _browserSignIn?.complete(call.arguments as String?);
        _browserSignIn = null;
    }
  }

  static ThermalLevel _level(Object? v) => ThermalLevel.values[((v as num?)?.toInt() ?? 0).clamp(0, 3)];

  @override
  bool get isMobile => Platform.isIOS || Platform.isAndroid;

  @override
  Future<void> init({required Iterable<String> mediaExtensions}) async {
    if (!Platform.isIOS) return;
    await _channel.invokeMethod<void>('ready', {'extensions': mediaExtensions.toList()});
  }

  @override
  Future<List<String>> pickMedia({required Iterable<String> extensions, String? title, String? button}) async {
    if (Platform.isMacOS) {
      try {
        final paths = await _channel.invokeListMethod<String>('pickMedia', {
          'title': ?title,
          'button': ?button,
          'extensions': extensions.toList(),
        });
        return paths ?? const [];
      } on MissingPluginException {
        // an older runner without the channel: fall back to the plugin
      }
    }
    final files = await openFiles(
      acceptedTypeGroups: [XTypeGroup(label: title, extensions: extensions.toList())],
      confirmButtonText: button,
    );
    return [for (final f in files) f.path];
  }

  @override
  Future<PhotoPick> pickPhotos() async {
    if (Platform.isAndroid) {
      // The system picker (Photos, Files …) through file_selector.
      final files = await openFiles(
        acceptedTypeGroups: const [
          XTypeGroup(mimeTypes: ['image/*', 'video/*']),
        ],
      );
      return PhotoPick(files: [for (final f in files) f.path]);
    }
    final m = await _channel.invokeMapMethod<Object?, Object?>('pickPhotos') ?? const {};
    return PhotoPick(
      assets: [
        for (final a in m['assets'] as List<Object?>? ?? const []) PhotoAsset.fromMap(a! as Map<Object?, Object?>),
      ],
      files: [for (final f in m['files'] as List<Object?>? ?? const []) f! as String],
    );
  }

  @override
  Future<List<String>> pickFiles() async {
    if (Platform.isAndroid) return [for (final f in await openFiles()) f.path];
    return await _channel.invokeListMethod<String>('pickFiles') ?? const [];
  }

  @override
  Future<String?> pickFolder() async {
    if (Platform.isIOS || Platform.isMacOS) {
      try {
        return await _channel.invokeMethod<String>('pickFolder');
      } on MissingPluginException {
        // fall back to the plugin
      }
    }
    return getDirectoryPath();
  }

  @override
  Future<Map<String, String>> restoreAccess() async {
    if (!Platform.isIOS) return const {};
    final moved = await _channel.invokeListMethod<Map<Object?, Object?>>('restoreAccess') ?? const [];
    return {for (final m in moved) m['stored']! as String: m['path']! as String};
  }

  @override
  Future<void> forgetAccess(String path) async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('forgetAccess', {'path': path});
  }

  @override
  Future<bool> ensureLocal(String path) async {
    if (!Platform.isIOS) return File(path).existsSync();
    return await _channel.invokeMethod<bool>('ensureLocal', {'path': path}) ?? false;
  }

  @override
  Future<bool> convertImage(String source, String target) async {
    if (!Platform.isIOS && !Platform.isMacOS) return false;
    try {
      return await _channel.invokeMethod<bool>('convertImage', {'source': source, 'target': target}) ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<PhotosAccess> photosAccess({bool request = false}) async {
    if (!Platform.isIOS) return PhotosAccess.denied;
    final v = await _channel.invokeMethod<String>('photosAccess', {'request': request});
    return PhotosAccess.values.asNameMap()[v] ?? PhotosAccess.denied;
  }

  @override
  Future<void> watchPhotos(bool on) async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('watchPhotos', {'on': on});
  }

  @override
  Stream<void> get photosChanged => _photosChanged.stream;

  @override
  Future<PhotoChanges> photoChanges(String? token) async {
    if (!Platform.isIOS) return const PhotoChanges(reset: true);
    final m = await _channel.invokeMapMethod<Object?, Object?>('photoChanges', {'token': ?token});
    return m == null ? const PhotoChanges(reset: true) : PhotoChanges.fromMap(m);
  }

  @override
  Future<List<PhotoAsset>> photoAssets(List<String> ids) async {
    if (!Platform.isIOS || ids.isEmpty) return const [];
    final list = await _channel.invokeListMethod<Map<Object?, Object?>>('photoAssets', {'ids': ids}) ?? const [];
    return [for (final m in list) PhotoAsset.fromMap(m)];
  }

  @override
  Future<Map<String, List<String>>> photoAlbums() async {
    if (!Platform.isIOS) return const {};
    final list = await _channel.invokeListMethod<Map<Object?, Object?>>('photoAlbums') ?? const [];
    return {
      for (final m in list) m['name']! as String: [for (final id in m['ids']! as List<Object?>) id! as String],
    };
  }

  @override
  Future<bool> photoThumbnail(String id, String output, {int maxSide = 480}) async {
    if (!Platform.isIOS) return false;
    return await _channel.invokeMethod<bool>('photoThumbnail', {'id': id, 'output': output, 'maxSide': maxSide}) ??
        false;
  }

  @override
  Future<String?> materializePhoto(String id, {required String directory, required String name}) async {
    if (!Platform.isIOS) return null;
    return _channel.invokeMethod<String>('materializePhoto', {'id': id, 'directory': directory, 'name': name});
  }

  @override
  Stream<List<String>> get openedFiles => _opened.stream;

  @override
  Stream<bool> get dragging => _dragging.stream;

  @override
  Stream<(int, int)> get importProgress => _progress.stream;

  @override
  Future<bool> shareText(String text, {Rect? origin}) async {
    if (!Platform.isIOS && !Platform.isMacOS) return false;
    try {
      await _channel.invokeMethod<void>('shareText', {
        'text': text,
        if (origin != null) 'origin': [origin.left, origin.top, origin.width, origin.height],
      });
      return true;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> share(List<String> paths, {Rect? origin}) async {
    if (!Platform.isIOS) return reveal(paths.first);
    await _channel.invokeMethod<void>('share', {
      'paths': paths,
      if (origin != null) 'origin': [origin.left, origin.top, origin.width, origin.height],
    });
  }

  @override
  Future<void> reveal(String path) async {
    try {
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', path]);
      } else if (Platform.isWindows) {
        await Process.run('explorer', ['/select,', path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [p.dirname(path)]);
      }
    } on ProcessException {
      // no file manager available: nothing to show
    }
  }

  @override
  Future<void> excludeFromBackup(String path) async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('excludeFromBackup', {'path': path});
  }

  bool get _apple => Platform.isIOS || Platform.isMacOS;
  Completer<String?>? _browserSignIn;

  @override
  Future<String?> authenticate(Uri url, {required String callbackScheme}) async {
    if (_apple) {
      return _channel.invokeMethod<String>('authenticate', {'url': url.toString(), 'scheme': callbackScheme});
    }
    // The browser cannot hand the address back: the sign-in ends on the local return
    // address (see CloudAuthFlow), which then cancels this, or (Android) on the app's
    // own address, which MainActivity (Windows: url_scheme.cpp) passes back as 'authCallback'.
    _browserSignIn?.complete(null);
    final done = _browserSignIn = Completer<String?>();
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) return null;
    return done.future;
  }

  @override
  Future<void> cancelAuthentication() async {
    if (_apple) {
      await _channel.invokeMethod<void>('cancelAuthentication');
    } else {
      _browserSignIn?.complete(null);
      _browserSignIn = null;
    }
  }

  Future<File> _secrets() async => File(p.join((await getApplicationSupportDirectory()).path, 'secrets.json'));

  Future<Map<String, Object?>> _readSecrets() async {
    try {
      return Map<String, Object?>.from(jsonDecode(await (await _secrets()).readAsString()) as Map);
    } on Object {
      return {};
    }
  }

  Future<void> _writeSecrets(Map<String, Object?> values) async {
    final file = await _secrets();
    await file.writeAsString(jsonEncode(values), flush: true);
    if (!Platform.isWindows) await Process.run('chmod', ['600', file.path]);
  }

  @override
  Future<String?> secureRead(String key) async =>
      _apple ? _channel.invokeMethod<String>('secureRead', {'key': key}) : (await _readSecrets())[key] as String?;

  @override
  Future<void> secureWrite(String key, String value) async {
    if (_apple) {
      await _channel.invokeMethod<bool>('secureWrite', {'key': key, 'value': value});
    } else {
      await _writeSecrets({...await _readSecrets(), key: value});
    }
  }

  @override
  Future<String?> cloudSessionDirectory() async {
    if (!_apple) return null;
    try {
      return await _channel.invokeMethod<String>('cloudSessionDirectory');
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> cloudFolderSync(int? project) async {
    if (!_apple) return false;
    return await _channel.invokeMethod<bool>('cloudFolderSync', {'enabled': project != null, 'project': project}) ??
        false;
  }

  @override
  Future<void> cloudFolderSignal(int project) async {
    if (_apple) await _channel.invokeMethod<bool>('cloudFolderSignal', {'project': project});
  }

  @override
  Future<bool> cloudFolderEnabled(int project) async =>
      _apple && (await _channel.invokeMethod<bool>('cloudFolderEnabled', {'project': project}) ?? false);

  @override
  Future<void> cloudFolderSettings() async {
    if (_apple) await _channel.invokeMethod<bool>('cloudFolderSettings');
  }

  @override
  Future<String?> cloudFolderReveal(int project, {bool open = true}) async =>
      _apple ? _channel.invokeMethod<String>('cloudFolderReveal', {'project': project, 'open': open}) : null;

  @override
  Future<void> secureDelete(String key) async {
    if (_apple) {
      await _channel.invokeMethod<void>('secureDelete', {'key': key});
    } else {
      await _writeSecrets({...await _readSecrets()}..remove(key));
    }
  }

  @override
  Future<bool> quickLook(List<String> paths, {int index = 0}) async {
    if (paths.isEmpty) return false;
    if (Platform.isMacOS || Platform.isIOS) {
      try {
        return await _channel.invokeMethod<bool>('quickLook', {'paths': paths, 'index': index}) ?? false;
      } on MissingPluginException {
        // an older native side: open it instead
      } on PlatformException {
        return false;
      }
    }
    await openFile(paths[index.clamp(0, paths.length - 1)]);
    return true;
  }

  @override
  Future<void> openFile(String path) async {
    try {
      if (Platform.isMacOS) {
        await Process.run('open', [path]);
      } else if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [path]);
      } else {
        await share([path]);
      }
    } on ProcessException {
      // nothing can open it
    }
  }

  @override
  Future<int?> freeDiskSpace() async => Platform.isIOS ? _channel.invokeMethod<int>('freeDiskSpace') : null;

  @override
  Future<DeviceInfo?> deviceInfo() async {
    if (!Platform.isIOS) return null;
    final m = await _channel.invokeMapMethod<Object?, Object?>('deviceInfo');
    return m == null ? null : DeviceInfo.fromMap(m);
  }

  @override
  Future<void> backgroundReady() async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('backgroundReady');
  }

  @override
  Future<void> scheduleBackgroundTasks({required bool refresh, required bool process}) async {
    if (Platform.isIOS) {
      await _channel.invokeMethod<void>('scheduleBackgroundTasks', {'refresh': refresh, 'process': process});
    }
  }

  @override
  Stream<String> get backgroundTasks => _bgTasks.stream;

  @override
  Stream<String> get backgroundTaskExpired => _bgExpired.stream;

  @override
  Future<void> finishBackgroundTask(String kind, {bool success = true}) async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('finishBackgroundTask', {'kind': kind, 'success': success});
  }

  @override
  Future<void> setBusy(bool on) async {
    if (!Platform.isMacOS) return;
    try {
      await _channel.invokeMethod<void>('setBusy', {'on': on});
    } on MissingPluginException {
      // an older runner
    }
  }

  @override
  Future<void> setKeepRunning(bool on) async {
    if (!Platform.isMacOS) return;
    try {
      await _channel.invokeMethod<void>('keepRunning', {'on': on});
    } on MissingPluginException {
      // an older runner
    }
  }

  @override
  Future<NetworkKind> networkKind() async {
    if (!Platform.isIOS) return NetworkKind.unknown;
    return NetworkKind.values.asNameMap()[await _channel.invokeMethod<String>('networkKind')] ?? NetworkKind.unknown;
  }

  @override
  Stream<ThermalLevel> get thermal => _thermal.stream;

  @override
  Future<ThermalLevel> thermalState() async =>
      Platform.isIOS ? _level(await _channel.invokeMethod<int>('thermalState')) : ThermalLevel.nominal;

  @override
  Future<void> setKeepAwake(bool on) async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('setKeepAwake', {'on': on});
  }

  @override
  Future<void> beginBackgroundWork() async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('beginBackgroundWork');
  }

  @override
  Future<void> endBackgroundWork() async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('endBackgroundWork');
  }

  @override
  Future<ContinuedTask> startContinuedTask({required String title, required String subtitle}) async {
    if (!Platform.isIOS) return const ContinuedTask(submitted: false, gpu: false);
    final m = await _channel.invokeMapMethod<Object?, Object?>('startContinuedTask', {
      'title': title,
      'subtitle': subtitle,
    });
    return ContinuedTask(submitted: m?['submitted'] == true, gpu: m?['gpu'] == true);
  }

  @override
  Future<void> updateContinuedTask({double? fraction, String? subtitle}) async {
    if (!Platform.isIOS) return;
    await _channel.invokeMethod<void>('updateContinuedTask', {'fraction': ?fraction, 'subtitle': ?subtitle});
  }

  @override
  Future<void> finishContinuedTask({bool success = true}) async {
    if (Platform.isIOS) await _channel.invokeMethod<void>('finishContinuedTask', {'success': success});
  }

  @override
  Stream<BackgroundEvent> get backgroundEvents => _background.stream;
}

enum NetworkKind { unknown, wifi, cellular, none }
