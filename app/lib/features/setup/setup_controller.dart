import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/entities/auto_models.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../platform/platform_services.dart';
import '../library/library_controller.dart';
import '../models/models_controller.dart';
import '../settings/settings_controller.dart';

enum SetupPhase { idle, checking, offline, waitingForWifi, notEnoughSpace, downloading, failed, done }

enum SetupItemStatus { waiting, downloading, done, failed }

/// One part of the app's AI to download (shown by what it does, never by model name).
class SetupItem {
  const SetupItem({required this.role, required this.modelId, required this.bytes, required this.status});

  final ModelRole role;
  final String modelId;
  final int bytes;
  final SetupItemStatus status;

  SetupItem withStatus(SetupItemStatus s) => SetupItem(role: role, modelId: modelId, bytes: bytes, status: s);
}

class SetupState {
  const SetupState({
    this.plan = const {},
    this.items = const [],
    this.phase = SetupPhase.idle,
    this.receivedBytes = 0,
    this.bytesPerSecond = 0,
    this.dismissed = false,
    this.neededBytes = 0,
    this.freeBytes = 0,
  });

  /// The best model per role for this device.
  final Map<ModelRole, String> plan;

  /// What has to be downloaded, in order (empty when everything is installed).
  final List<SetupItem> items;
  final SetupPhase phase;
  final int receivedBytes;
  final double bytesPerSecond;

  /// The user went on to the app while downloads continue.
  final bool dismissed;

  /// Space needed and free (for [SetupPhase.notEnoughSpace]).
  final int neededBytes, freeBytes;

  int get totalBytes => items.fold(0, (sum, i) => sum + i.bytes);

  /// Downloads are still to finish: new files wait with their analysis until then.
  bool get active => items.any((i) => i.status != SetupItemStatus.done);

  /// The setup screen is shown (until done, or the user continues).
  bool get showSplash => active && !dismissed;

  double? get fraction => totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0, 1).toDouble() : null;

  Duration? get remaining {
    if (bytesPerSecond <= 0 || phase != SetupPhase.downloading) return null;
    return Duration(seconds: ((totalBytes - receivedBytes) / bytesPerSecond).ceil());
  }

  /// Visual search is ready (files can be looked through), or downloads cannot go on now.
  bool get canContinue =>
      items.any((i) => i.role == ModelRole.frameEncoder && i.status == SetupItemStatus.done) ||
      !items.any((i) => i.role == ModelRole.frameEncoder) ||
      const {
        SetupPhase.offline,
        SetupPhase.waitingForWifi,
        SetupPhase.notEnoughSpace,
        SetupPhase.failed,
      }.contains(phase);

  SetupState copyWith({
    Map<ModelRole, String>? plan,
    List<SetupItem>? items,
    SetupPhase? phase,
    int? receivedBytes,
    double? bytesPerSecond,
    bool? dismissed,
    int? neededBytes,
    int? freeBytes,
  }) => SetupState(
    plan: plan ?? this.plan,
    items: items ?? this.items,
    phase: phase ?? this.phase,
    receivedBytes: receivedBytes ?? this.receivedBytes,
    bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
    dismissed: dismissed ?? this.dismissed,
    neededBytes: neededBytes ?? this.neededBytes,
    freeBytes: freeBytes ?? this.freeBytes,
  );
}

final setupProvider = NotifierProvider<SetupController, SetupState>(SetupController.new);

/// Installs the best models for this device by itself (see the catalog's "auto" table):
/// downloads what is missing, one after another, makes the planned models the active ones
/// and removes models it installed earlier that the plan no longer uses. Models chosen
/// by hand in developer mode are left alone.
class SetupController extends Notifier<SetupState> {
  static const _order = [ModelRole.frameEncoder, ModelRole.verifier, ModelRole.transcriber, ModelRole.segmenter];

  bool _running = false;

  /// Built before (the app was already running when on-device AI was turned on).
  var _built = false;
  Timer? _retry;
  final _samples = <(DateTime, int)>[];

  @override
  SetupState build() {
    ref.onDispose(() => _retry?.cancel());
    final device = ref.watch(deviceProfileProvider);
    // Models are only for on-device AI (off by default: the cloud does the work).
    final ai = ref.watch(settingsProvider.select((s) => s.localAiOn));
    if (device == null || !ai || ref.read(settingsProvider).manualModels) {
      // (Started without it: turning it on later must not bring the full-screen setup.)
      if (device != null) _built = true;
      return const SetupState();
    }
    final models = ref.read(modelsProvider);
    final plan = autoModelPlan(ref.read(bootstrapProvider).autoTiers, models.catalog, device);
    final byId = {for (final m in models.catalog) m.id: m};
    final items = [
      for (final role in _order)
        if (plan[role] case final id? when byId[id]?.isDownloadable ?? false)
          SetupItem(
            role: role,
            modelId: id,
            bytes: byId[id]!.sizeBytes,
            status: models.installed.containsKey(id) ? SetupItemStatus.done : SetupItemStatus.waiting,
          ),
    ];
    ref.listen(modelsProvider, (_, next) => _onDownloadProgress(next));
    Future.microtask(() {
      if (!ref.mounted) return;
      if (state.active) {
        unawaited(start());
      } else {
        unawaited(_finish());
      }
    });
    // The full-screen setup is for the first start; turned on later in Settings, the
    // downloads show in the progress chip.
    final later = _built;
    _built = true;
    return SetupState(plan: plan, items: items, receivedBytes: _doneBytes(items), dismissed: later);
  }

  static int _doneBytes(List<SetupItem> items) =>
      items.where((i) => i.status == SetupItemStatus.done).fold(0, (sum, i) => sum + i.bytes);

  void _onDownloadProgress(ModelsState models) {
    final current = state.items.where((i) => i.status == SetupItemStatus.downloading).firstOrNull;
    if (current == null) return;
    final received = _doneBytes(state.items) + (models.downloads[current.modelId]?.receivedBytes ?? 0);
    final now = DateTime.now();
    _samples
      ..add((now, received))
      ..removeWhere((s) => now.difference(s.$1) > const Duration(seconds: 8));
    var speed = state.bytesPerSecond;
    if (_samples.length > 1) {
      final span = now.difference(_samples.first.$1).inMilliseconds / 1000;
      if (span >= 1) speed = (received - _samples.first.$2) / span;
    }
    state = state.copyWith(receivedBytes: received, bytesPerSecond: speed);
  }

  /// Downloads what is missing. Waits (and checks again every few seconds) while offline
  /// or on mobile data without permission.
  Future<void> start() async {
    if (_running || !state.active) return;
    _running = true;
    _retry?.cancel();
    try {
      await _run();
    } finally {
      _running = false;
    }
  }

  Future<void> _run() async {
    final platform = ref.read(platformServicesProvider);
    state = state.copyWith(phase: SetupPhase.checking);
    final missing = state.items.where((i) => i.status != SetupItemStatus.done).toList();
    final needed = (missing.fold(0, (sum, i) => sum + i.bytes) * 1.1).round();
    final free = await platform.freeDiskSpace();
    if (!ref.mounted) return;
    if (free != null && free < needed) {
      state = state.copyWith(phase: SetupPhase.notEnoughSpace, neededBytes: needed, freeBytes: free);
      _retryLater();
      return;
    }
    final network = await platform.networkKind();
    if (!ref.mounted) return;
    if (network == NetworkKind.none) {
      state = state.copyWith(phase: SetupPhase.offline);
      _retryLater();
      return;
    }
    if (network == NetworkKind.cellular && !ref.read(settingsProvider).cellularDownloads) {
      state = state.copyWith(phase: SetupPhase.waitingForWifi);
      _retryLater();
      return;
    }

    state = state.copyWith(phase: SetupPhase.downloading);
    for (final item in missing) {
      final model = ref.read(modelsProvider).catalog.where((m) => m.id == item.modelId).firstOrNull;
      if (model == null) continue;
      _setStatus(item.modelId, SetupItemStatus.downloading);
      _samples.clear();
      await ref.read(modelsProvider.notifier).download(model, activate: false);
      if (!ref.mounted) return;
      final ok = ref.read(modelsProvider).installed.containsKey(item.modelId);
      _setStatus(item.modelId, ok ? SetupItemStatus.done : SetupItemStatus.failed);
      state = state.copyWith(receivedBytes: _doneBytes(state.items));
      if (!ok) {
        state = state.copyWith(phase: SetupPhase.failed);
        return;
      }
    }
    await _finish();
  }

  void _setStatus(String modelId, SetupItemStatus status) =>
      state = state.copyWith(items: [for (final i in state.items) i.modelId == modelId ? i.withStatus(status) : i]);

  void _retryLater() {
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 4), () {
      if (ref.mounted) unawaited(start());
    });
  }

  /// Everything is installed: the planned models become the active ones, models an
  /// earlier plan installed are removed, and files waiting for the models are analysed.
  Future<void> _finish() async {
    if (state.plan.isEmpty) return;
    final settings = ref.read(settingsProvider);
    final models = ref.read(modelsProvider.notifier);
    final installed = ref.read(modelsProvider).installed;
    final planned = state.plan.values.where(installed.containsKey).toSet();
    var active = settings.activeModels;
    for (final MapEntry(key: role, value: id) in state.plan.entries) {
      if (installed.containsKey(id)) active = {...active, role: id};
    }
    final unused = [
      for (final id in settings.autoInstalled)
        if (!planned.contains(id) && installed.containsKey(id)) id,
    ];
    await ref
        .read(settingsProvider.notifier)
        .update(
          (s) => s.copyWith(
            activeModels: active,
            autoInstalled: {...s.autoInstalled.where((id) => !unused.contains(id)), ...planned}.toList(),
          ),
        );
    for (final id in unused) {
      final model = ref.read(modelsProvider).catalog.where((m) => m.id == id).firstOrNull;
      if (model != null) await models.remove(model);
    }
    if (!ref.mounted) return;
    state = state.copyWith(phase: SetupPhase.done);
    ref.read(libraryProvider.notifier).resumePending();
  }

  /// After a failed download.
  Future<void> retry() {
    state = state.copyWith(
      items: [
        for (final i in state.items) i.status == SetupItemStatus.failed ? i.withStatus(SetupItemStatus.waiting) : i,
      ],
    );
    return start();
  }

  /// Download over mobile data from now on.
  Future<void> useMobileData() async {
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(cellularDownloads: true));
    await start();
  }

  /// Go on to the app; downloads continue.
  void dismiss() => state = state.copyWith(dismissed: true);

  /// Show the setup screen again (from the library's progress chip).
  void reopen() => state = state.copyWith(dismissed: false);
}
