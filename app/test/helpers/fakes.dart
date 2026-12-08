import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:easy_mam/platform/platform_services.dart';
import 'package:easy_mam/app/providers.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart' show signInRequiredProvider;
import 'package:easy_mam/core/app_paths.dart';
import 'package:easy_mam/core/json.dart';
import 'package:easy_mam/data/engine/fake_analysis_engine.dart';
import 'package:easy_mam/domain/entities/activity.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/data/db/item_store.dart';
import 'package:easy_mam/data/db/text_index.dart';
import 'package:easy_mam/domain/entities/auto_models.dart';
import 'package:easy_mam/domain/entities/library_source.dart';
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
  InMemoryLibraryRepository() {
    final dir = Directory.systemTemp.createTempSync('emai_library');
    items = ItemStore.open('${dir.path}/library.db', AppPaths(dir));
  }

  /// A real store on a temporary database.
  @override
  late final ItemStore items;

  /// Every item (tests seed and check the library through this).
  List<VideoItem> get videos => items.all();
  set videos(List<VideoItem> list) => items.putAll(list);

  final labels = <String, List<SearchLabel>>{};
  @override
  Future<List<SearchLabel>> loadLabels(String id) async => labels[id] ?? [];
  @override
  Future<void> saveLabels(String id, List<SearchLabel> l) async => labels[id] = l;
  @override
  Future<void> deleteVideoData(String id) async => labels.remove(id);
  @override
  String posterPathFor(String id) => '/nonexistent/$id.jpg';

  var sources = <LibrarySource>[];
  @override
  Future<List<LibrarySource>> loadSources() async => sources;
  @override
  Future<void> saveSources(List<LibrarySource> list) async => sources = [...list];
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
    if (installing case final run?) {
      await run(m, onProgress);
    } else {
      onProgress?.call(const DownloadProgress(50, 100));
    }
    installedDirs[m.id] = '/models/${m.id}';
  }

  /// Scripts a download (progress, waiting, failing by throwing).
  Future<void> Function(ModelDescriptor model, void Function(DownloadProgress)? onProgress)? installing;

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
  Future<void> openUrl(String url, {Map<String, String> headers = const {}}) async => opened = url;
  @override
  Future<void> play() async {
    _playing.add(_isPlaying = true);
    _levels.add(tone);
  }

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
  double _volume = 1;
  @override
  Future<void> setVolume(double volume) async => _volume = volume;
  @override
  double get volume => _volume;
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
  Stream<Duration> get durationStream => const Stream.empty();
  @override
  Stream<bool> get bufferingStream => const Stream.empty();
  @override
  Stream<Duration> get bufferStream => const Stream.empty();
  @override
  Stream<String> get errorStream => _errors.stream;
  final _errors = StreamController<String>.broadcast();

  /// Fails the open media (the player's error state).
  void fail(String message) => _errors.add(message);

  /// Levels as the meter reads them: a steady tone while playing (−12 dBFS left, −20 right).
  @override
  Stream<AudioLevels> get levelsStream => _levels.stream;
  final _levels = StreamController<AudioLevels>.broadcast();
  void emitLevels(AudioLevels levels) => _levels.add(levels);
  static const tone = AudioLevels(-12, -20);

  /// Two audio tracks, as a programme with two languages has.
  List<PlayerAudioTrack> tracks = const [PlayerAudioTrack('1', 'English'), PlayerAudioTrack('2', 'Deutsch')];
  @override
  Stream<List<PlayerAudioTrack>> get audioTracksStream => const Stream.empty();
  @override
  List<PlayerAudioTrack> get audioTracks => tracks;
  @override
  String? audioTrack = '1';
  @override
  Future<void> setAudioTrack(String id) async => audioTrack = id;
  @override
  Future<Uint8List?> screenshot() async => null;
  @override
  Widget buildView(BuildContext context) => const ColoredBox(color: Colors.black);
  @override
  Future<void> dispose() async {
    await _position.close();
    await _playing.close();
    await _errors.close();
    await _levels.close();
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
    this.device,
    this.signInRequired = false,
    this.extraOverrides = const [],
  }) : platform = FakePlatformServices(mobile: mobile),
       library = InMemoryLibraryRepository()..videos = [...videos],
       // (Tests are of a library in use unless they say: on-device AI and processing on, as
       // the app keeps them for a library that has items.)
       settingsRepo = InMemorySettingsRepository()
         ..settings = settings.copyWith(
           localAi: settings.localAi ?? true,
           localProcessing: settings.localProcessing ?? true,
         ),
       models = InMemoryModelRepository(bundledCatalog()),
       player = FakeMediaPlayer(),
       engine = engine ?? FakeAnalysisEngine(step: const Duration(milliseconds: 10)) {
    // Searches run in place (the fake clock does not wait for other isolates).
    TextIndex.runner = <R>(FutureOr<R> Function() work) async => work();
  }

  final InMemoryLibraryRepository library;
  final InMemorySettingsRepository settingsRepo;
  final InMemoryModelRepository models;
  final FakeMediaPlayer player;
  final FakeAnalysisEngine engine;
  final FakePlatformServices platform;
  final activity = InMemoryActivityRepository();

  /// A data folder of its own (written-out Photos items, converted photos).
  final paths = AppPaths(Directory.systemTemp.createTempSync('emai_harness'));

  /// The device models are chosen for; null keeps automatic setup off.
  final DeviceProfile? device;

  /// The app's login gate (off for tests of the library on its own).
  final bool signInRequired;

  /// More providers to override (a build define, say).
  final List<Override> extraOverrides;

  List<Override> overrides() => [
    bootstrapProvider.overrideWithValue(
      BootstrapData(
        paths: paths,
        settings: settingsRepo.settings,
        pipelineDefaults: pipelineDefaults(),
        catalog: models.models,
        installedModels: models.installedDirs,
        sources: library.sources,
        autoTiers: parseAutoTiers(jsonDecode(File(repoPath('config/models.catalog.json')).readAsStringSync())),
      ),
    ),
    deviceProfileProvider.overrideWithValue(device),
    engineBackendProvider.overrideWithValue(engine),
    libraryRepositoryProvider.overrideWithValue(library),
    activityRepositoryProvider.overrideWithValue(activity),
    settingsRepositoryProvider.overrideWithValue(settingsRepo),
    modelRepositoryProvider.overrideWithValue(models),
    mediaPlayerFactoryProvider.overrideWithValue(() => player),
    platformServicesProvider.overrideWithValue(platform),
    signInRequiredProvider.overrideWithValue(signInRequired),
    ...extraOverrides,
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

  /// Cloud sign-in: what the sheet returns for an address (null: closed), and the
  /// addresses opened.
  Future<String?> Function(Uri url)? onAuthenticate;
  final authenticated = <Uri>[];
  final secrets = <String, String>{};
  final launched = <String>[];
  Completer<String?>? _auth;

  @override
  Future<String?> authenticate(Uri url, {required String callbackScheme}) {
    authenticated.add(url);
    if (onAuthenticate case final f?) return f(url);
    return (_auth = Completer<String?>()).future;
  }

  @override
  Future<void> cancelAuthentication() async {
    _auth?.complete(null);
    _auth = null;
  }

  @override
  Future<String?> secureRead(String key) async => secrets[key];
  @override
  Future<void> secureWrite(String key, String value) async => secrets[key] = value;
  @override
  Future<void> secureDelete(String key) async => secrets.remove(key);
  @override
  Future<void> openFile(String path) async => launched.add(path);

  /// What Quick Look was asked to show.
  final quickLooks = <List<String>>[];
  @override
  Future<bool> quickLook(List<String> paths, {int index = 0}) async {
    quickLooks.add(paths);
    return true;
  }

  /// The shared session folder (null: none, as on Windows and Linux).
  String? sessionDirectory;

  /// The project whose Finder folder is shown, and the signals sent to it.
  int? cloudFolderProject;
  final cloudFolderSignals = <int>[];

  @override
  Future<String?> cloudSessionDirectory() async => sessionDirectory;
  @override
  Future<bool> cloudFolderSync(int? project) async {
    cloudFolderProject = project;
    return project != null;
  }

  @override
  Future<void> cloudFolderSignal(int project) async => cloudFolderSignals.add(project);

  /// Whether the person turned the folder on (System Settings on a Mac).
  bool cloudFolderOn = true;
  @override
  Future<bool> cloudFolderEnabled(int project) async => cloudFolderOn;
  @override
  Future<void> cloudFolderSettings() async => launched.add('cloud-folder-settings');
  @override
  Future<String?> cloudFolderReveal(int project, {bool open = true}) async {
    if (open) launched.add('cloud-folder:$project');
    return '/CloudStorage/EasyMAMAI-EasyMAMCloud';
  }

  @override
  Future<void> init({required Iterable<String> mediaExtensions}) async {}
  @override
  Future<List<String>> pickMedia({required Iterable<String> extensions, String? title, String? button}) async =>
      nextPick;
  @override
  Future<PhotoPick> pickPhotos() async => PhotoPick(assets: nextAssets, files: nextPick);
  @override
  Future<List<String>> pickFiles() async => nextPick;

  /// What the next pickPhotos returns from the library; the next pickFolder.
  List<PhotoAsset> nextAssets = const [];
  String? nextFolder;

  /// A scripted Photos library: its items, albums and access.
  final photos = <String, PhotoAsset>{};
  Map<String, List<String>> albums = const {};
  PhotosAccess photoAccess = PhotosAccess.full;
  bool watchingPhotos = false;
  final photosChangedEvents = StreamController<void>.broadcast();
  final forgotten = <String>[];
  final materialized = <String>[];

  /// Files that "moved" while the app was closed (restoreAccess).
  Map<String, String> moved = const {};

  @override
  Future<String?> pickFolder() async => nextFolder;
  @override
  Future<Map<String, String>> restoreAccess() async => moved;
  @override
  Future<void> forgetAccess(String path) async => forgotten.add(path);
  @override
  Future<bool> ensureLocal(String path) async => File(path).existsSync();
  @override
  Future<bool> convertImage(String source, String target) async {
    File(target).writeAsBytesSync(File(source).readAsBytesSync());
    return true;
  }

  @override
  Future<PhotosAccess> photosAccess({bool request = false}) async => photoAccess;
  @override
  Future<void> watchPhotos(bool on) async => watchingPhotos = on;
  @override
  Stream<void> get photosChanged => photosChangedEvents.stream;

  /// Ids of the library when the last token was given out (to compute changes).
  final _snapshots = <String, Set<String>>{};

  @override
  Future<PhotoChanges> photoChanges(String? token) async {
    final now = Set.of(photos.keys);
    final next = 't${_snapshots.length + 1}';
    _snapshots[next] = now;
    final before = token == null ? null : _snapshots[token];
    if (before == null) return PhotoChanges(added: photos.values.toList(), token: next, reset: true);
    return PhotoChanges(
      added: [for (final id in now.difference(before)) photos[id]!],
      removed: before.difference(now).toList(),
      token: next,
    );
  }

  @override
  Future<List<PhotoAsset>> photoAssets(List<String> ids) async => [for (final id in ids) ?photos[id]];
  @override
  Future<Map<String, List<String>>> photoAlbums() async => albums;
  @override
  Future<bool> photoThumbnail(String id, String output, {int maxSide = 480}) async => photos.containsKey(id);

  @override
  Future<String?> materializePhoto(String id, {required String directory, required String name}) async {
    final asset = photos[id];
    if (asset == null) return null;
    materialized.add(id);
    final file = File('$directory/$name.${asset.isVideo ? 'mov' : 'jpg'}')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(const [0]);
    return file.path;
  }

  @override
  Stream<List<String>> get openedFiles => opened.stream;
  @override
  Stream<bool> get dragging => drags.stream;
  @override
  Stream<(int, int)> get importProgress => progress.stream;
  @override
  Future<void> share(List<String> paths, {Rect? origin}) async => shared.add(paths);

  /// Links and text given to the share sheet.
  final sharedText = <String>[];

  @override
  Future<bool> shareText(String text, {Rect? origin}) async {
    sharedText.add(text);
    return true;
  }

  @override
  Future<void> reveal(String path) async => shared.add([path]);

  NetworkKind network = NetworkKind.wifi;

  final bgTasks = StreamController<String>.broadcast();
  final bgExpired = StreamController<String>.broadcast();
  final finishedTasks = <String>[];
  (bool, bool)? scheduled;

  bool keepRunning = false;
  bool busy = false;

  @override
  Future<void> setBusy(bool on) async => busy = on;

  @override
  Future<void> setKeepRunning(bool on) async => keepRunning = on;
  @override
  Future<void> backgroundReady() async {}
  @override
  Future<void> scheduleBackgroundTasks({required bool refresh, required bool process}) async =>
      scheduled = (refresh, process);
  @override
  Stream<String> get backgroundTasks => bgTasks.stream;
  @override
  Stream<String> get backgroundTaskExpired => bgExpired.stream;
  @override
  Future<void> finishBackgroundTask(String kind, {bool success = true}) async => finishedTasks.add(kind);

  @override
  Future<NetworkKind> networkKind() async => network;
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
