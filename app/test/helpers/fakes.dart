import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easy_mam/platform/platform_services.dart';
import 'package:easy_mam/app/providers.dart';
import 'package:easy_mam/core/app_paths.dart';
import 'package:easy_mam/core/json.dart';
import 'package:easy_mam/data/engine/fake_analysis_engine.dart';
import 'package:easy_mam/domain/entities/activity.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/domain/entities/model_descriptor.dart';
import 'package:easy_mam/domain/entities/search_label.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/domain/repositories/activity_repository.dart';
import 'package:easy_mam/domain/repositories/library_repository.dart';
import 'package:easy_mam/domain/repositories/model_repository.dart';
import 'package:easy_mam/domain/repositories/settings_repository.dart';
import 'package:easy_mam/domain/services/media_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

class InMemoryLibraryRepository implements LibraryRepository {
  List<VideoItem> videos = [];
  final labels = <String, List<SearchLabel>>{};
  @override
  Future<List<VideoItem>> loadVideos() async => videos;
  @override
  Future<void> saveVideos(List<VideoItem> v) async => videos = v;
  @override
  Future<List<SearchLabel>> loadLabels(String id) async => labels[id] ?? [];
  @override
  Future<void> saveLabels(String id, List<SearchLabel> l) async => labels[id] = l;
  @override
  Future<void> deleteVideoData(String id) async => labels.remove(id);
  @override
  String posterPathFor(String id) => '/nonexistent/$id.jpg';
}

class InMemoryActivityRepository implements ActivityRepository {
  List<ActivityRecord> saved = [];

  @override
  Future<List<ActivityRecord>> load() async => saved;

  @override
  Future<void> save(List<ActivityRecord> records) async => saved = [...records];

  @override
  String get location => Directory.systemTemp.path;
}

class InMemorySettingsRepository implements SettingsRepository {
  AppSettings settings = const AppSettings();
  @override
  Future<AppSettings> load() async => settings;
  @override
  Future<void> save(AppSettings s) async => settings = s;
  @override
  String get location => '/tmp/settings.json';
}

class InMemoryModelRepository implements ModelRepository {
  InMemoryModelRepository(this.models);
  final List<ModelDescriptor> models;
  final installedDirs = <String, String>{};
  @override
  Future<List<ModelDescriptor>> catalog() async => models;
  @override
  Future<Map<String, String>> installed() async => installedDirs;
  @override
  Future<void> install(ModelDescriptor m, {void Function(DownloadProgress)? onProgress, CancelSignal? cancel}) async {
    onProgress?.call(const DownloadProgress(50, 100));
    installedDirs[m.id] = '/models/${m.id}';
  }

  @override
  Future<void> remove(String id) async => installedDirs.remove(id);
  @override
  Future<ModelDescriptor> addFolder(String dir) async => throw UnimplementedError();
}

class FakeMediaPlayer implements MediaPlayer {
  final _position = StreamController<Duration>.broadcast();
  final _playing = StreamController<bool>.broadcast();
  Duration _pos = Duration.zero;
  bool _isPlaying = false;
  String? opened;

  @override
  Future<void> open(String path) async => opened = path;
  @override
  Future<void> play() async => _playing.add(_isPlaying = true);
  @override
  Future<void> pause() async => _playing.add(_isPlaying = false);
  @override
  Future<void> playOrPause() => _isPlaying ? pause() : play();
  @override
  Future<void> seek(Duration position, {bool fast = false}) async => _position.add(_pos = position);
  double _rate = 1;
  @override
  Future<void> stepFrame({bool forward = true}) => seek(_pos + Duration(milliseconds: forward ? 40 : -40));
  @override
  Future<void> setRate(double rate) async => _rate = rate;
  @override
  double get rate => _rate;
  @override
  Stream<Duration> get positionStream => _position.stream;
  @override
  Stream<bool> get playingStream => _playing.stream;
  @override
  Duration get position => _pos;
  @override
  Duration get duration => const Duration(minutes: 5);
  @override
  bool get isPlaying => _isPlaying;
  @override
  Widget buildView(BuildContext context) => const ColoredBox(color: Colors.black);
  @override
  Future<void> dispose() async {
    await _position.close();
    await _playing.close();
  }
}

String repoPath(String relative) {
  var dir = Directory.current;
  while (!File('${dir.path}/config/models.catalog.json').existsSync()) {
    dir = dir.parent;
  }
  return '${dir.path}/$relative';
}

List<ModelDescriptor> bundledCatalog() =>
    asJsonList(asJsonMap(jsonDecode(File(repoPath('config/models.catalog.json')).readAsStringSync()))['models'])
        .map((m) => ModelDescriptor.fromJson(asJsonMap(m)))
        .toList();

JsonMap pipelineDefaults() => asJsonMap(jsonDecode(File(repoPath('config/pipeline.defaults.json')).readAsStringSync()));

class TestHarness {
  TestHarness({
    List<VideoItem> videos = const [],
    AppSettings settings = const AppSettings(),
    FakeAnalysisEngine? engine,
    bool mobile = false,
  }) : platform = FakePlatformServices(mobile: mobile),
       library = InMemoryLibraryRepository()..videos = [...videos],
       settingsRepo = InMemorySettingsRepository()..settings = settings,
       models = InMemoryModelRepository(bundledCatalog()),
       player = FakeMediaPlayer(),
       engine = engine ?? FakeAnalysisEngine(step: const Duration(milliseconds: 10));

  final InMemoryLibraryRepository library;
  final InMemorySettingsRepository settingsRepo;
  final InMemoryModelRepository models;
  final FakeMediaPlayer player;
  final FakeAnalysisEngine engine;
  final FakePlatformServices platform;
  final activity = InMemoryActivityRepository();

  List<Override> overrides() => [
    bootstrapProvider.overrideWithValue(
      BootstrapData(
        paths: AppPaths(Directory.systemTemp),
        settings: settingsRepo.settings,
        pipelineDefaults: pipelineDefaults(),
        catalog: models.models,
        installedModels: models.installedDirs,
        videos: library.videos,
      ),
    ),
    engineBackendProvider.overrideWithValue(engine),
    libraryRepositoryProvider.overrideWithValue(library),
    activityRepositoryProvider.overrideWithValue(activity),
    settingsRepositoryProvider.overrideWithValue(settingsRepo),
    modelRepositoryProvider.overrideWithValue(models),
    mediaPlayerFactoryProvider.overrideWithValue(() => player),
    platformServicesProvider.overrideWithValue(platform),
  ];
}

/// Platform services with scripted picks and recorded calls.
class FakePlatformServices implements PlatformServices {
  FakePlatformServices({this.mobile = false});

  final bool mobile;

  /// What the next pickPhotos / pickFiles / pickMedia returns.
  List<String> nextPick = const [];
  final shared = <List<String>>[];
  final keepAwake = <bool>[];
  final continued = <String>[]; // start, update, finish
  var backgroundWork = 0;
  DeviceInfo? device;
  final opened = StreamController<List<String>>.broadcast();
  final drags = StreamController<bool>.broadcast();
  final progress = StreamController<(int, int)>.broadcast();
  final thermalEvents = StreamController<ThermalLevel>.broadcast();
  final background = StreamController<BackgroundEvent>.broadcast();
  ContinuedTask continuedResult = const ContinuedTask(submitted: true, gpu: false);

  @override
  bool get isMobile => mobile;
  @override
  Future<void> init({required Iterable<String> mediaExtensions}) async {}
  @override
  Future<List<String>> pickMedia({required Iterable<String> extensions, String? title, String? button}) async =>
      nextPick;
  @override
  Future<List<String>> pickPhotos() async => nextPick;
  @override
  Future<List<String>> pickFiles() async => nextPick;
  @override
  Stream<List<String>> get openedFiles => opened.stream;
  @override
  Stream<bool> get dragging => drags.stream;
  @override
  Stream<(int, int)> get importProgress => progress.stream;
  @override
  Future<void> share(List<String> paths, {Rect? origin}) async => shared.add(paths);
  @override
  Future<void> reveal(String path) async => shared.add([path]);
  @override
  Future<void> excludeFromBackup(String path) async {}
  @override
  Future<int?> freeDiskSpace() async => 64 << 30;
  @override
  Future<DeviceInfo?> deviceInfo() async => device;
  @override
  Stream<ThermalLevel> get thermal => thermalEvents.stream;
  @override
  Future<ThermalLevel> thermalState() async => ThermalLevel.nominal;
  @override
  Future<void> setKeepAwake(bool on) async => keepAwake.add(on);
  @override
  Future<void> beginBackgroundWork() async => backgroundWork++;
  @override
  Future<void> endBackgroundWork() async => backgroundWork--;
  @override
  Future<ContinuedTask> startContinuedTask({required String title, required String subtitle}) async {
    continued.add('start');
    return continuedResult;
  }

  @override
  Future<void> updateContinuedTask({double? fraction, String? subtitle}) async => continued.add('update');
  @override
  Future<void> finishContinuedTask({bool success = true}) async => continued.add('finish');
  @override
  Stream<BackgroundEvent> get backgroundEvents => background.stream;
}

/// A library item backed by a real (empty) file, so "file missing" checks pass.
VideoItem sampleVideo({String id = 'v1', String? indexedWith}) => VideoItem(
  id: id,
  path: (File('${Directory.systemTemp.path}/emai_widget_test_$id.mp4')..writeAsBytesSync(const [0])).path,
  name: 'Holiday trip $id.mp4',
  addedAt: DateTime(2026, 9, 1),
  durationSec: 300,
  width: 1920,
  height: 1080,
  indexedWith: indexedWith,
);
