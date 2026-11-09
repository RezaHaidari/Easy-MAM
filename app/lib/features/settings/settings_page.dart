import 'dart:async';
import 'dart:io';

import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/layout/breakpoints.dart';
import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/json.dart';
import '../../domain/entities/search_label.dart';
import '../script/widgets/script_panel.dart' show depthLabel;
import '../../shared/widgets/page_header.dart';
import '../../core/formatters.dart';
import '../../shared/widgets/section_card.dart';
import '../cloud/cloud_account.dart';
import 'settings_controller.dart';
import 'widgets/memory_usage.dart';
import 'widgets/proxy_settings.dart';
import 'widgets/cloud_settings.dart';
import 'widgets/cloud_team_settings.dart' show CloudUploadSettings;
import 'widgets/license_section.dart';
import 'widgets/members_section.dart';
import 'widgets/preference_cards.dart';
import 'widgets/settings_frame.dart';
import 'widgets/source_settings.dart';
import '../../shared/ui/ui.dart';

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
  var _tab = SettingsTab.license;

  /// iPhone: the section open (null: the list of sections).
  SettingsTab? _phoneSection;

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
    final ok = await confirmAction(
      context,
      title: l10n.clearCacheTitle,
      message: l10n.clearCacheBody,
      confirmLabel: l10n.clearCache,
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
    final cloud = ref.watch(cloudAccountProvider.select((s) => (signedIn: s.signedIn, project: s.project)));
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
    final role = cloud.project?.role;
    final manager = cloud.signedIn && const ['Owner', 'Admin'].contains(role);
    final tabs = [
      for (final t in SettingsTab.values)
        if (switch (t) {
          SettingsTab.license => cloud.signedIn,
          SettingsTab.members => manager,
          // (Library sources and video script settings are for on-device work.)
          SettingsTab.library => settings.localLibrary,
          SettingsTab.analysis => settings.localAiOn,
          SettingsTab.advanced => dev,
          _ => true,
        })
          t,
    ];
    final tab = tabs.contains(_tab) ? _tab : (tabs.contains(SettingsTab.license) ? SettingsTab.license : SettingsTab.preferences);
    // iPhone: the sections as a grouped list; each opens on its own (Back returns to it).
    final phone = isTouchPlatform(context) && WindowSize.of(context).isCompact;
    final section = _phoneSection;
    final cards = <Widget>[
                            // Fully in the cloud by default; on-device work only when asked for.
                            SectionCard(
                              key: const ValueKey((SettingsTab.preferences, 0)),
                              title: l10n.localSection,
                              description: l10n.localSectionText,
                              children: [
                                SettingRow(
                                  title: l10n.localAiTitle,
                                  description: l10n.localAiText,
                                  keywords: const ['ai', 'local', 'models', 'analysis', 'offline'],
                                  control: MamSwitch(
                                    value: settings.localAiOn,
                                    onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(localAi: v))),
                                  ),
                                ),
                                SettingRow(
                                  title: l10n.localProcessingTitle,
                                  description: l10n.localProcessingText,
                                  keywords: const ['thumbnail', 'proxy', 'local', 'processing'],
                                  control: MamSwitch(
                                    value: settings.localProcessingOn,
                                    onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(localProcessing: v))),
                                  ),
                                ),
                              ],
                            ),
                            // The web's Appearance card.
                            _Searchable(
                              key: const ValueKey((SettingsTab.preferences, 1)),
                              keywords: [l10n.pgAppearance, l10n.pgTheme, l10n.cellularDownloads, l10n.defaultMode, l10n.resetDefaults],
                              child: MamCard(
                              title: l10n.pgAppearance,
                              icon: LucideIcons.monitor,
                              trailing: MamButton(
                                label: l10n.resetDefaults,
                                size: MamButtonSize.xs,
                                variant: MamButtonVariant.ghost,
                                onPressed: () => unawaited(ctrl.resetToDefaults()),
                              ),
                              children: [
                                MamField(
                                  label: l10n.pgTheme,
                                  child: MamSegmented<ThemeMode>(
                                    segments: [
                                      MamSegment(value: ThemeMode.dark, label: l10n.themeDark),
                                      MamSegment(value: ThemeMode.light, label: l10n.themeLight),
                                      MamSegment(value: ThemeMode.system, label: l10n.themeSystem),
                                    ],
                                    selected: settings.themeMode,
                                    onChanged: (s) => unawaited(ctrl.update((x) => x.copyWith(themeMode: s))),
                                  ),
                                ),
                                if (ref.watch(platformServicesProvider).isMobile)
                                  MamField(
                                    label: l10n.cellularDownloads,
                                    hint: l10n.cellularDownloadsDescription,
                                    child: MamSwitch(
                                      value: settings.cellularDownloads,
                                      onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(cellularDownloads: v))),
                                    ),
                                  ),
                                // (The library's own search, with on-device AI.)
                                if (settings.localAiOn)
                                  MamField(
                                    label: l10n.defaultMode,
                                    hint: l10n.defaultModeDescription,
                                    child: MamSegmented<SearchMode>(
                                      segments: [
                                        MamSegment(value: SearchMode.fast, label: l10n.modeFast),
                                        MamSegment(value: SearchMode.accurate, label: l10n.modeAccurate),
                                      ],
                                      selected: settings.defaultMode,
                                      onChanged: (s) => unawaited(ctrl.update((x) => x.copyWith(defaultMode: s))),
                                    ),
                                  ),
                              ],
                            ),
                            ),
                            if (cloud.signedIn) ...[
                              const SecurityCard(key: ValueKey((SettingsTab.preferences, 2))),
                              const CloudUploadSettings(key: ValueKey((SettingsTab.preferences, 20))),
                              const LicenseSection(key: ValueKey((SettingsTab.license, 21))),
                              // Only owners and admins manage people, as on the web.
                              if (manager) const MembersSection(key: ValueKey((SettingsTab.members, 22))),
                            ],
                            const CloudSettings(key: ValueKey((SettingsTab.preferences, 23))),
                            if (cloud.signedIn)
                              ConnectionCard(
                                key: const ValueKey((SettingsTab.preferences, 24)),
                                version: version['emai']?.toString() ?? '—',
                              ),
                            const SourceSettings(key: ValueKey((SettingsTab.library, 3))),
                            SectionCard(
                              key: const ValueKey((SettingsTab.analysis, 4)),
                              title: l10n.sectionAnalysis,
                              description: l10n.sectionAnalysisDescription,
                              children: [
                                SettingRow(
                                  title: l10n.defaultDepth,
                                  description: l10n.defaultDepthDescription,
                                  control: MamSegmented<AnalysisDepth>(
                                    segments: [
                                      for (final d in AnalysisDepth.values)
                                        MamSegment(value: d, label: depthLabel(context, d)),
                                    ],
                                    selected: settings.defaultDepth,
                                    onChanged: (s) => unawaited(ctrl.update((x) => x.copyWith(defaultDepth: s))),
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
                              const ProxySettings(key: ValueKey((SettingsTab.advanced, 5))),
                            if (dev)
                              SectionCard(
                                key: const ValueKey((SettingsTab.advanced, 6)),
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
                                key: const ValueKey((SettingsTab.advanced, 7)),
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
                                    control: MamSwitch(
                                      value: settings.gpuLayers != 0,
                                      onChanged: (v) =>
                                          unawaited(ctrl.update((x) => x.copyWith(gpuLayers: () => v ? null : 0))),
                                    ),
                                  ),
                                  SettingRow(
                                    title: l10n.exactResults,
                                    description: l10n.exactResultsDescription,
                                    control: MamSwitch(
                                      value: settings.exactResults,
                                      onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(exactResults: v))),
                                    ),
                                  ),
                                ],
                              ),
                            if (dev)
                              SectionCard(
                                key: const ValueKey((SettingsTab.advanced, 8)),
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
                                key: const ValueKey((SettingsTab.advanced, 9)),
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
                                    control: MamSwitch(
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
                              key: const ValueKey((SettingsTab.storage, 10)),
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
                              key: const ValueKey((SettingsTab.about, 11)),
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
                                  SettingRow(
                                    title: 'llama.cpp',
                                    control: Text(version['llama_cpp']?.toString() ?? '—'),
                                  ),
                                  SettingRow(
                                    title: l10n.platform,
                                    control: Text('${Platform.operatingSystem} ${Platform.version.split(' ').first}'),
                                  ),
                                ],
                              ],
                            ),
                            if (dev)
                              SectionCard(
                                key: const ValueKey((SettingsTab.advanced, 12)),
                                title: l10n.sectionDeveloper,
                                description: l10n.sectionDeveloperDescription,
                                children: [
                                  SettingRow(
                                    title: l10n.developerMode,
                                    description: l10n.developerModeDescription,
                                    keywords: const ['developer', 'advanced', 'models', 'logs'],
                                    control: MamSwitch(
                                      value: true,
                                      onChanged: (_) => unawaited(ctrl.update((x) => x.copyWith(developerMode: false))),
                                    ),
                                  ),
                                ],
                              ),
    ];
    // One section at a time; a search looks through all of them (its matching rows).
    final q = _query.trim().toLowerCase();
    final shown = _query.isEmpty
        ? _visible(tab, cards)
        : [
            for (final w in cards)
              if (w is SectionCard || (w is _Searchable && SettingsQuery.matches(q, w.keywords))) w,
          ];
    final column = SettingsQuery(
      query: _query,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, w) in shown.indexed) ...[if (i > 0) const SizedBox(height: 20), w],
        ],
      ),
    );
    final searchField = MamInput(
      controller: _search,
      icon: LucideIcons.search,
      placeholder: l10n.pgSearchSettings,
      clearable: true,
      semanticLabel: l10n.pgSearchSettings,
      onChanged: _onSearch,
      onSubmitted: _onSearch,
    );

    if (phone) {
      final page = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (section != null && _query.isEmpty)
            PageHeader(
              leading: CupertinoNavigationBarBackButton(
                previousPageTitle: l10n.navSettings,
                onPressed: () => setState(() => _phoneSection = null),
              ),
              title: section.label(context),
            )
          else
            PageHeader(title: l10n.navSettings),
          Padding(padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.lg), child: searchField),
          Expanded(
            child: section == null && _query.isEmpty
                ? _SectionList(
                    tabs: tabs,
                    onSelect: (t) => setState(() {
                      _tab = t;
                      _phoneSection = t;
                    }),
                  )
                : SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.xxl),
                    child: column,
                  ),
          ),
        ],
      );
      if (section == null) return page;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _phoneSection = null);
        },
        child: page,
      );
    }
    // Macs and iPads: the web's settings frame (sections beside the open one).
    return SectionFrame<SettingsTab>(
      title: l10n.pgSettings,
      titleIcon: LucideIcons.settings,
      subtitle: cloud.project?.name,
      sections: [
        for (final t in tabs) FrameSection(id: t, label: t.label(context), icon: t.icon, description: t.description(context)),
      ],
      selected: tab,
      onSelect: _select,
      sidebarTop: searchField,
      links: [
        if (manager)
          FrameLink(
            label: l10n.pgManageProject,
            icon: LucideIcons.shieldCheck,
            onTap: () => unawaited(GoRouter.of(context).push('/manage')),
          ),
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1500), child: column),
        ),
      ),
    );
  }

  void _select(SettingsTab tab) {
    if (_query.isNotEmpty) _onSearch(_search.text = '');
    setState(() => _tab = tab);
  }

  /// The sections of [tab] (null: all, while searching).
  static List<Widget> _visible(SettingsTab? tab, List<Widget> all) => [
    for (final w in all)
      if (tab == null ||
          w.key is! ValueKey<(SettingsTab, int)> ||
          (w.key! as ValueKey<(SettingsTab, int)>).value.$1 == tab)
        w,
  ];
}

/// A card the settings search finds by [keywords] (cards that are not [SectionCard]s).
class _Searchable extends StatelessWidget {
  const _Searchable({super.key, required this.keywords, required this.child});

  final List<String> keywords;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// iPhone: the sections of settings as an inset grouped list, as in the Settings app.
class _SectionList extends StatelessWidget {
  const _SectionList({required this.tabs, required this.onSelect});
  final List<SettingsTab> tabs;
  final ValueChanged<SettingsTab> onSelect;

  static Color _tint(SettingsTab t) => switch (t) {
    SettingsTab.license => const Color(0xFF34C759),
    SettingsTab.preferences => const Color(0xFF8E8E93),
    SettingsTab.members => const Color(0xFF32ADE6),
    SettingsTab.library => const Color(0xFF007AFF),
    SettingsTab.analysis => const Color(0xFFAF52DE),
    SettingsTab.storage => const Color(0xFF34C759),
    SettingsTab.advanced => const Color(0xFFFF9500),
    SettingsTab.about => const Color(0xFF8E8E93),
  };

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return ListView(
      padding: EdgeInsets.fromLTRB(context.gutter, Gap.sm, context.gutter, Gap.xxl),
      children: [
        CupertinoListSection.insetGrouped(
          margin: EdgeInsets.zero,
          backgroundColor: Colors.transparent,
          decoration: BoxDecoration(color: c.surface1, borderRadius: BorderRadius.circular(MamRadius.card)),
          separatorColor: c.line,
          children: [
            for (final t in tabs)
              CupertinoListTile(
                leading: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: _tint(t), borderRadius: BorderRadius.circular(7)),
                  child: Icon(t.icon, size: 18, color: Colors.white),
                ),
                title: Text(t.label(context), style: TextStyle(color: c.fg)),
                trailing: const CupertinoListTileChevron(),
                onTap: () => onSelect(t),
              ),
          ],
        ),
      ],
    );
  }
}

/// The sections of settings (the web's Plan & billing, Preferences and Members, then what
/// is about this device).
enum SettingsTab { license, preferences, members, library, analysis, storage, advanced, about }

extension on SettingsTab {
  IconData get icon => switch (this) {
    SettingsTab.license => LucideIcons.creditCard,
    SettingsTab.preferences => LucideIcons.slidersHorizontal,
    SettingsTab.members => LucideIcons.users,
    SettingsTab.library => LucideIcons.library,
    SettingsTab.analysis => LucideIcons.sparkles,
    SettingsTab.storage => LucideIcons.hardDrive,
    SettingsTab.advanced => LucideIcons.wrench,
    SettingsTab.about => LucideIcons.info,
  };

  String label(BuildContext context) {
    final l10n = context.l10n;
    return switch (this) {
      SettingsTab.license => l10n.pgSecPlan,
      SettingsTab.preferences => l10n.pgSecPreferences,
      SettingsTab.members => l10n.pgSecMembers,
      SettingsTab.library => l10n.settingsTabLibrary,
      SettingsTab.analysis => l10n.sectionAnalysis,
      SettingsTab.storage => l10n.sectionStorage,
      SettingsTab.advanced => l10n.settingsTabAdvanced,
      SettingsTab.about => l10n.sectionAbout,
    };
  }

  String description(BuildContext context) {
    final l10n = context.l10n;
    return switch (this) {
      SettingsTab.license => l10n.pgSecPlanDesc,
      SettingsTab.preferences => l10n.pgSecPreferencesDesc,
      SettingsTab.members => l10n.pgSecMembersDesc,
      SettingsTab.library => l10n.pgSecLibraryDesc,
      SettingsTab.analysis => l10n.pgSecAnalysisDesc,
      SettingsTab.storage => l10n.pgSecStorageDesc,
      SettingsTab.advanced => l10n.pgSecAdvancedDesc,
      SettingsTab.about => l10n.pgSecAboutDesc,
    };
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
