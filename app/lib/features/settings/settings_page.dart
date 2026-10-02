import 'dart:async';
import 'dart:io';

import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/layout/breakpoints.dart';
import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/json.dart';
import '../../domain/entities/search_label.dart';
import '../script/widgets/script_panel.dart' show depthLabel;
import '../../shared/widgets/masonry.dart';
import '../../shared/widgets/page_header.dart';
import '../../core/formatters.dart';
import '../../shared/widgets/section_card.dart';
import 'settings_controller.dart';
import 'widgets/memory_usage.dart';
import 'widgets/proxy_settings.dart';
import 'widgets/source_settings.dart';

/// Typed into the settings search, turns developer mode on.
const developerPhrase = 'ems developer';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    if (text.trim().toLowerCase() == developerPhrase) {
      _search.clear();
      setState(() => _query = '');
      final settings = ref.read(settingsProvider.notifier);
      unawaited(settings.update((s) => s.copyWith(developerMode: true)));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.developerModeOn)));
      return;
    }
    setState(() => _query = text);
  }

  Future<void> _clearCache(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.clearCacheTitle),
        content: Text(l10n.clearCacheBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.clearCache)),
        ],
      ),
    );
    if (ok != true) return;
    final dir = ref.read(appPathsProvider).cacheDir;
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.cacheCleared)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = ref.watch(settingsProvider);
    final dev = settings.developerMode;
    final ctrl = ref.read(settingsProvider.notifier);
    final paths = ref.watch(appPathsProvider);
    final version = ref.watch(analysisEngineProvider).versionInfo();

    double number(String path, double fallback) => asDoubleOr(ctrl.pipelineValue(path), fallback);
    bool flag(String path, bool fallback) => asBoolOr(ctrl.pipelineValue(path), fallback);

    Widget slider(String path, double min, double max, int divisions, String Function(double) label, double fallback) {
      final v = number(path, fallback).clamp(min, max).toDouble();
      return SizedBox(
        width: 260,
        child: Row(
          children: [
            Expanded(
              child: Slider(
                value: v,
                min: min,
                max: max,
                divisions: divisions,
                label: label(v),
                onChanged: (x) => unawaited(ctrl.setPipelineValue(path, double.parse(x.toStringAsFixed(2)))),
              ),
            ),
            SizedBox(
              width: 54,
              child: Text(
                label(v),
                textAlign: TextAlign.end,
                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
          ],
        ),
      );
    }

    String seconds(double v) => l10n.secondsShort(v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 1));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: l10n.navSettings,
          subtitle: l10n.settingsSubtitle,
          actions: [TextButton(onPressed: () => unawaited(ctrl.resetToDefaults()), child: Text(l10n.resetDefaults))],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.lg),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                onSubmitted: _onSearch,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: l10n.searchSettings,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l10n.clear,
                          icon: const Icon(Icons.close),
                          onPressed: () => _onSearch(_search.text = ''),
                        ),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final columns = MasonryColumns.columnsFor(c.maxWidth - 2 * context.gutter);
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.xxl),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    // One column reads best at a comfortable line length.
                    constraints: BoxConstraints(maxWidth: columns == 1 ? 820 : double.infinity),
                    child: SettingsQuery(
                      query: _query,
                      child: MasonryColumns(
                        columns: columns,
                        spacing: Gap.xl,
                        runSpacing: Gap.xl,
                        children: [
                          SectionCard(
                            title: l10n.sectionGeneral,
                            children: [
                              if (ref.watch(platformServicesProvider).isMobile)
                                SettingRow(
                                  title: l10n.cellularDownloads,
                                  description: l10n.cellularDownloadsDescription,
                                  control: Switch(
                                    value: settings.cellularDownloads,
                                    onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(cellularDownloads: v))),
                                  ),
                                ),
                              SettingRow(
                                title: l10n.theme,
                                control: SegmentedButton<ThemeMode>(
                                  showSelectedIcon: false,
                                  segments: [
                                    ButtonSegment(value: ThemeMode.system, label: Text(l10n.themeSystem)),
                                    ButtonSegment(value: ThemeMode.light, label: Text(l10n.themeLight)),
                                    ButtonSegment(value: ThemeMode.dark, label: Text(l10n.themeDark)),
                                  ],
                                  selected: {settings.themeMode},
                                  onSelectionChanged: (s) =>
                                      unawaited(ctrl.update((x) => x.copyWith(themeMode: s.first))),
                                ),
                              ),
                              SettingRow(
                                title: l10n.defaultMode,
                                description: l10n.defaultModeDescription,
                                control: SegmentedButton<SearchMode>(
                                  showSelectedIcon: false,
                                  segments: [
                                    ButtonSegment(value: SearchMode.fast, label: Text(l10n.modeFast)),
                                    ButtonSegment(value: SearchMode.accurate, label: Text(l10n.modeAccurate)),
                                  ],
                                  selected: {settings.defaultMode},
                                  onSelectionChanged: (s) =>
                                      unawaited(ctrl.update((x) => x.copyWith(defaultMode: s.first))),
                                ),
                              ),
                            ],
                          ),
                          const SourceSettings(),
                          SectionCard(
                            title: l10n.sectionAnalysis,
                            description: l10n.sectionAnalysisDescription,
                            children: [
                              SettingRow(
                                title: l10n.defaultDepth,
                                description: l10n.defaultDepthDescription,
                                control: SegmentedButton<AnalysisDepth>(
                                  showSelectedIcon: false,
                                  segments: [
                                    for (final d in AnalysisDepth.values)
                                      ButtonSegment(value: d, label: Text(depthLabel(context, d))),
                                  ],
                                  selected: {settings.defaultDepth},
                                  onSelectionChanged: (s) =>
                                      unawaited(ctrl.update((x) => x.copyWith(defaultDepth: s.first))),
                                ),
                              ),
                              SettingRow(
                                title: l10n.speechLanguage,
                                description: l10n.speechLanguageDescription,
                                control: DropdownButton<String>(
                                  value: _speechLanguages.containsKey(settings.speechLanguage)
                                      ? settings.speechLanguage
                                      : 'auto',
                                  underline: const SizedBox.shrink(),
                                  isDense: true,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                  borderRadius: BorderRadius.circular(10),
                                  items: [
                                    for (final e in _speechLanguages.entries)
                                      DropdownMenuItem(
                                        value: e.key,
                                        child: Text(e.key == 'auto' ? l10n.languageAuto : e.value),
                                      ),
                                  ],
                                  onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(speechLanguage: v))),
                                ),
                              ),
                              if (dev)
                                SettingRow(
                                  title: l10n.tagThreshold,
                                  description: l10n.tagThresholdDescription,
                                  control: slider(
                                    'analysis.tag_threshold',
                                    0.3,
                                    0.95,
                                    13,
                                    (v) => v.toStringAsFixed(2),
                                    0.6,
                                  ),
                                ),
                            ],
                          ),
                          if (dev && SettingsQuery.matches(_query.trim().toLowerCase(), [l10n.sectionProxy, 'proxy']))
                            const ProxySettings(),
                          if (dev)
                            SectionCard(
                              title: l10n.sectionMemory,
                              description: l10n.sectionMemoryDescription,
                              children: [
                                SettingRow(
                                  title: l10n.keepModelsReady,
                                  description: l10n.keepModelsReadyDescription,
                                  control: DropdownButton<int>(
                                    value: _keepChoices.contains(settings.keepModelsMinutes)
                                        ? settings.keepModelsMinutes
                                        : 15,
                                    underline: const SizedBox.shrink(),
                                    isDense: true,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                    borderRadius: BorderRadius.circular(10),
                                    items: [
                                      for (final m in _keepChoices)
                                        DropdownMenuItem(
                                          value: m,
                                          child: Text(m == 0 ? l10n.keepAlways : l10n.keepMinutes(m)),
                                        ),
                                    ],
                                    onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(keepModelsMinutes: v))),
                                  ),
                                ),
                                // Phones and tablets: the system sets each app's limit.
                                if (!ref.watch(platformServicesProvider).isMobile)
                                  SettingRow(
                                    title: l10n.memoryLimit,
                                    description: l10n.memoryLimitDescription,
                                    control: DropdownButton<int>(
                                      value: _limitChoices.contains(settings.memoryLimitGb)
                                          ? settings.memoryLimitGb
                                          : 0,
                                      underline: const SizedBox.shrink(),
                                      isDense: true,
                                      style: Theme.of(context).textTheme.bodyMedium,
                                      borderRadius: BorderRadius.circular(10),
                                      items: [
                                        for (final g in _limitChoices)
                                          DropdownMenuItem(
                                            value: g,
                                            child: Text(g == 0 ? l10n.memoryLimitAuto : '$g GB'),
                                          ),
                                      ],
                                      onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(memoryLimitGb: v))),
                                    ),
                                  ),
                                const MemoryUsage(),
                              ],
                            ),
                          if (dev)
                            SectionCard(
                              title: l10n.sectionPerformance,
                              description: l10n.sectionPerformanceDescription,
                              children: [
                                SettingRow(
                                  title: l10n.computeDevice,
                                  description: l10n.computeDeviceDescription,
                                  control: DropdownButton<String>(
                                    value: settings.onnxProvider,
                                    underline: const SizedBox.shrink(),
                                    isDense: true,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                    borderRadius: BorderRadius.circular(10),
                                    items: [
                                      DropdownMenuItem(value: 'auto', child: Text(l10n.deviceAuto)),
                                      DropdownMenuItem(value: 'cpu', child: Text(l10n.deviceCpu)),
                                      const DropdownMenuItem(value: 'cuda', child: Text('NVIDIA CUDA')),
                                      const DropdownMenuItem(value: 'dml', child: Text('DirectML')),
                                      const DropdownMenuItem(value: 'coreml', child: Text('Core ML')),
                                      const DropdownMenuItem(value: 'openvino', child: Text('OpenVINO')),
                                    ],
                                    onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(onnxProvider: v))),
                                  ),
                                ),
                                SettingRow(
                                  title: l10n.threads,
                                  control: DropdownButton<int>(
                                    value: settings.threads,
                                    underline: const SizedBox.shrink(),
                                    isDense: true,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                    borderRadius: BorderRadius.circular(10),
                                    items: [
                                      DropdownMenuItem(value: 0, child: Text(l10n.threadsAuto)),
                                      for (final n in [2, 4, 8, 16]) DropdownMenuItem(value: n, child: Text('$n')),
                                    ],
                                    onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(threads: v))),
                                  ),
                                ),
                                SettingRow(
                                  title: l10n.verifierOnGpu,
                                  description: l10n.verifierOnGpuDescription,
                                  control: Switch(
                                    value: settings.gpuLayers != 0,
                                    onChanged: (v) =>
                                        unawaited(ctrl.update((x) => x.copyWith(gpuLayers: () => v ? null : 0))),
                                  ),
                                ),
                                SettingRow(
                                  title: l10n.exactResults,
                                  description: l10n.exactResultsDescription,
                                  control: Switch(
                                    value: settings.exactResults,
                                    onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(exactResults: v))),
                                  ),
                                ),
                              ],
                            ),
                          if (dev)
                            SectionCard(
                              title: l10n.sectionIndexing,
                              children: [
                                SettingRow(
                                  title: l10n.samplingRate,
                                  description: l10n.samplingRateDescription,
                                  control: slider(
                                    'indexing.fps',
                                    0.5,
                                    4,
                                    7,
                                    (v) => l10n.fpsShort(v.toStringAsFixed(1)),
                                    1,
                                  ),
                                ),
                              ],
                            ),
                          if (dev)
                            SectionCard(
                              title: l10n.sectionResults,
                              description: l10n.sectionResultsDescription,
                              children: [
                                SettingRow(
                                  title: l10n.smoothingMethod,
                                  description: l10n.smoothingMethodDescription,
                                  control: DropdownButton<String>(
                                    value: ctrl.pipelineValue('smoothing.method') as String? ?? 'viterbi',
                                    underline: const SizedBox.shrink(),
                                    isDense: true,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                    borderRadius: BorderRadius.circular(10),
                                    items: [
                                      DropdownMenuItem(value: 'viterbi', child: Text(l10n.methodViterbi)),
                                      DropdownMenuItem(value: 'hysteresis', child: Text(l10n.methodHysteresis)),
                                      DropdownMenuItem(value: 'threshold', child: Text(l10n.methodThreshold)),
                                    ],
                                    onChanged: (v) => unawaited(ctrl.setPipelineValue('smoothing.method', v)),
                                  ),
                                ),
                                SettingRow(
                                  title: l10n.smoothingWindow,
                                  control: slider('smoothing.window_sec', 1, 9, 8, seconds, 3),
                                ),
                                SettingRow(
                                  title: l10n.threshold,
                                  description: l10n.thresholdDescription,
                                  control: slider(
                                    'smoothing.threshold',
                                    0.3,
                                    0.9,
                                    12,
                                    (v) => v.toStringAsFixed(2),
                                    0.5,
                                  ),
                                ),
                                SettingRow(
                                  title: l10n.minDuration,
                                  control: slider('segments.min_duration_sec', 0, 10, 20, seconds, 2),
                                ),
                                SettingRow(
                                  title: l10n.mergeGap,
                                  control: slider('segments.merge_gap_sec', 0, 10, 20, seconds, 3),
                                ),
                                SettingRow(
                                  title: l10n.snapToShots,
                                  description: l10n.snapToShotsDescription,
                                  control: Switch(
                                    value: flag('segments.snap_to_shots', true),
                                    onChanged: (v) => unawaited(ctrl.setPipelineValue('segments.snap_to_shots', v)),
                                  ),
                                ),
                                SettingRow(
                                  title: l10n.framesPerSegment,
                                  description: l10n.framesPerSegmentDescription,
                                  control: slider(
                                    'verification.frames_per_segment',
                                    2,
                                    12,
                                    10,
                                    (v) => v.round().toString(),
                                    6,
                                  ),
                                ),
                                SettingRow(
                                  title: l10n.maxVerified,
                                  control: slider(
                                    'verification.max_segments',
                                    5,
                                    100,
                                    19,
                                    (v) => v.round().toString(),
                                    40,
                                  ),
                                ),
                              ],
                            ),
                          SectionCard(
                            title: l10n.sectionStorage,
                            children: [
                              SettingRow(
                                title: l10n.storageUsed,
                                description: l10n.storageUsedDescription,
                                keywords: const ['space', 'disk', 'size'],
                                control: Text(switch (ref.watch(storageUsageProvider)) {
                                  AsyncData(:final value) => formatBytes(value),
                                  _ => '…',
                                }),
                              ),
                              if (dev)
                                SettingRow(
                                  title: l10n.dataFolder,
                                  description: paths.root.path,
                                  control: TextButton(
                                    onPressed: () => unawaited(launchUrl(Uri.directory(paths.root.path))),
                                    child: Text(l10n.openFolder),
                                  ),
                                ),
                              if (dev)
                                SettingRow(
                                  title: l10n.settingsFile,
                                  description: l10n.settingsFileDescription,
                                  control: TextButton(
                                    onPressed: () =>
                                        unawaited(launchUrl(Uri.file(ref.read(settingsRepositoryProvider).location))),
                                    child: Text(l10n.open),
                                  ),
                                ),
                              SettingRow(
                                title: l10n.clearCache,
                                description: l10n.clearCacheDescription,
                                control: OutlinedButton(
                                  onPressed: () => _clearCache(context, ref),
                                  child: Text(l10n.clear),
                                ),
                              ),
                            ],
                          ),
                          SectionCard(
                            title: l10n.sectionAbout,
                            children: [
                              SettingRow(
                                title: l10n.appTitle,
                                description: l10n.aboutDescription,
                                control: Text(version['emai']?.toString() ?? '—'),
                              ),
                              if (dev) ...[
                                SettingRow(
                                  title: 'ONNX Runtime',
                                  description: (version['onnxruntime_providers'] as List?)?.join(', '),
                                  control: Text(version['onnxruntime']?.toString() ?? '—'),
                                ),
                                SettingRow(title: 'llama.cpp', control: Text(version['llama_cpp']?.toString() ?? '—')),
                                SettingRow(
                                  title: l10n.platform,
                                  control: Text('${Platform.operatingSystem} ${Platform.version.split(' ').first}'),
                                ),
                              ],
                            ],
                          ),
                          if (dev)
                            SectionCard(
                              title: l10n.sectionDeveloper,
                              description: l10n.sectionDeveloperDescription,
                              children: [
                                SettingRow(
                                  title: l10n.developerMode,
                                  description: l10n.developerModeDescription,
                                  keywords: const ['developer', 'advanced', 'models', 'logs'],
                                  control: Switch(
                                    value: true,
                                    onChanged: (_) => unawaited(ctrl.update((x) => x.copyWith(developerMode: false))),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Languages offered for the speech transcript (Whisper supports ~100; any ISO
/// code can also be set in settings.json).
const _speechLanguages = {
  'auto': 'Auto',
  'en': 'English',
  'fa': 'فارسی (Persian)',
  'ar': 'العربية (Arabic)',
  'de': 'Deutsch',
  'es': 'Español',
  'fr': 'Français',
  'it': 'Italiano',
  'ja': '日本語',
  'ko': '한국어',
  'pt': 'Português',
  'ru': 'Русский',
  'tr': 'Türkçe',
  'zh': '中文',
};

/// Minutes an idle model stays loaded (0 = until the app closes).
const _keepChoices = [0, 60, 30, 15, 5, 1];

/// Model memory limit in GB (0 = automatic).
const _limitChoices = [0, 4, 8, 12, 16, 24, 32, 64];
