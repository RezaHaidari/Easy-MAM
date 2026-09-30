import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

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

  /// Mobile: the Photos picker (originals, copied into the app).
  Future<List<String>> pickPhotos();

  /// Mobile: the Files picker (files and folders, copied into the app).
  Future<List<String>> pickFiles();

  /// Files handed to the app: opened with it, shared to it or dropped on it (mobile).
  Stream<List<String>> get openedFiles;

  /// A drag with media is over the app (mobile; desktops use their own drop target).
  Stream<bool> get dragging;

  /// (done, total) while picked or dropped files are copied into the app.
  Stream<(int, int)> get importProgress;

  /// The share sheet (mobile) for [paths]; [origin] anchors it on tablets.
  Future<void> share(List<String> paths, {Rect? origin});

  /// Shows [path] in the file manager (desktops).
  Future<void> reveal(String path);

  /// Keeps large, re-downloadable data (models, caches) out of iCloud backups.
  Future<void> excludeFromBackup(String path);

  /// Free space for important data, in bytes (null when unknown).
  Future<int?> freeDiskSpace();

  Future<DeviceInfo?> deviceInfo();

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
}

/// [PlatformServices] over the `easymam/platform` channel (iOS: PlatformServices.swift;
/// macOS: MainFlutterWindow.swift), with plugin fallbacks on Windows and Linux.
class NativePlatformServices implements PlatformServices {
  NativePlatformServices() {
    if (Platform.isIOS || Platform.isMacOS) _channel.setMethodCallHandler(_onCall);
  }

  static const _channel = MethodChannel('easymam/platform');

  final _opened = StreamController<List<String>>.broadcast();
  final _dragging = StreamController<bool>.broadcast();
  final _progress = StreamController<(int, int)>.broadcast();
  final _thermal = StreamController<ThermalLevel>.broadcast();
  final _background = StreamController<BackgroundEvent>.broadcast();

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

  Future<List<String>> _pick(String method) async => await _channel.invokeListMethod<String>(method) ?? const [];

  @override
  Future<List<String>> pickPhotos() => _pick('pickPhotos');

  @override
  Future<List<String>> pickFiles() => _pick('pickFiles');

  @override
  Stream<List<String>> get openedFiles => _opened.stream;

  @override
  Stream<bool> get dragging => _dragging.stream;

  @override
  Stream<(int, int)> get importProgress => _progress.stream;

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

  @override
  Future<int?> freeDiskSpace() async => Platform.isIOS ? _channel.invokeMethod<int>('freeDiskSpace') : null;

  @override
  Future<DeviceInfo?> deviceInfo() async {
    if (!Platform.isIOS) return null;
    final m = await _channel.invokeMapMethod<Object?, Object?>('deviceInfo');
    return m == null ? null : DeviceInfo.fromMap(m);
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
