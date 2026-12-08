import 'dart:async';
import 'dart:io';

import 'package:emai_engine/emai_engine.dart' show AnalysisDepth;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../core/json.dart';
import '../script/widgets/script_panel.dart' show depthLabel;
import '../../core/formatters.dart';
import '../../shared/widgets/section_card.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_capabilities.dart';
import '../legal/legal_page.dart';
import '../../shared/layout/status_strip.dart' show appVersion;
import 'settings_controller.dart';
import 'widgets/memory_usage.dart';
import 'widgets/proxy_settings.dart';
import 'widgets/cloud_settings.dart';
import 'widgets/cloud_team_settings.dart' show CloudUploadSettings;
import 'widgets/license_section.dart';
import 'widgets/members_section.dart';
import 'widgets/security_section.dart';
import 'widgets/preference_cards.dart';
import 'widgets/settings_frame.dart';
import 'widgets/source_settings.dart';
import '../../shared/ui/ui.dart';

/// Typed into the settings search, turns developer mode on.
const developerPhrase = 'ems developer';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, this.section});

  /// The section to open (`/settings/<section>`, as the web's settings addresses).
  final SettingsTab? section;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _search = TextEditingController();
  String _query = '';
  /// The open section (null: Plan & billing where the project has a plan, else Preferences,
  /// as the web's `/settings/`).
  SettingsTab? get _tab => widget.section;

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
    final caps = cloud.signedIn ? ref.watch(cloudCapabilitiesProvider).value : null;
    // Offered where the server has the MFA service (it answers 404 where it has none).
    final mfa = cloud.signedIn ? ref.watch(mfaStatusProvider) : null;
    final security =
        cloud.signedIn &&
        (_tab == SettingsTab.security || (mfa?.hasValue ?? false) || (mfa?.hasError == true && !mfaUnavailable(mfa?.error)));
    final local = settings.localLibrary;
    final tabs = [
      for (final t in SettingsTab.values)
        if (switch (t) {
          // The plan first: what you have, how long it lasts, and the way up.
          SettingsTab.license => caps?.licenseLinkingEnabled ?? false,
          SettingsTab.preferences => true,
          SettingsTab.security => security,
          SettingsTab.members => (caps?.invitationEnabled ?? false) && manager,
          // The app's own sections, for on-device work (About always).
          SettingsTab.library || SettingsTab.storage => local,
          SettingsTab.analysis => settings.localAiOn,
          SettingsTab.advanced => dev,
          SettingsTab.about => true,
        })
          t,
    ];
    final tab = tabs.contains(_tab)
        ? _tab!
        : (tabs.contains(SettingsTab.license) ? SettingsTab.license : SettingsTab.preferences);
    final cards = <Widget>[
      // The web's Preferences: Appearance, Browsing, On-device AI, Colours, Connection.
      const AppearanceCard(key: ValueKey((SettingsTab.preferences, 0))),
      const BrowsingCard(key: ValueKey((SettingsTab.preferences, 1))),
      const AiSettingsCard(key: ValueKey((SettingsTab.preferences, 2))),
      const ColorCard(key: ValueKey((SettingsTab.preferences, 3))),
      if (cloud.signedIn)
        ConnectionCard(key: const ValueKey((SettingsTab.preferences, 4)), version: version['emai']?.toString() ?? '—'),
      // The app's own: mobile data, uploads from this device, the Finder / Files folder, the
      // account.
      if (ref.watch(platformServicesProvider).isMobile) const MobileDataCard(key: ValueKey((SettingsTab.preferences, 7))),
      if (cloud.signedIn) const CloudUploadSettings(key: ValueKey((SettingsTab.preferences, 5))),
      const CloudSettings(key: ValueKey((SettingsTab.preferences, 6))),
      if (cloud.signedIn) ...[
        const SecuritySection(key: ValueKey((SettingsTab.security, 20))),
        const LicenseSection(key: ValueKey((SettingsTab.license, 21))),
        // Only owners and admins manage people, as on the web.
        if (manager) const MembersSection(key: ValueKey((SettingsTab.members, 22))),
      ],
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
              segments: [for (final d in AnalysisDepth.values) MamSegment(value: d, label: depthLabel(context, d))],
              selected: settings.defaultDepth,
              onChanged: (s) => unawaited(ctrl.update((x) => x.copyWith(defaultDepth: s))),
            ),
          ),
          SettingRow(
            title: l10n.speechLanguage,
            description: l10n.speechLanguageDescription,
            control: DropdownButton<String>(
              value: _speechLanguages.containsKey(settings.speechLanguage) ? settings.speechLanguage : 'auto',
              underline: const SizedBox.shrink(),
              isDense: true,
              style: Theme.of(context).textTheme.bodyMedium,
              borderRadius: BorderRadius.circular(10),
              items: [
                for (final e in _speechLanguages.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.key == 'auto' ? l10n.languageAuto : e.value)),
              ],
              onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(speechLanguage: v))),
            ),
          ),
          if (dev)
            SettingRow(
              title: l10n.tagThreshold,
              description: l10n.tagThresholdDescription,
              control: slider('analysis.tag_threshold', 0.3, 0.95, 13, (v) => v.toStringAsFixed(2), 0.6),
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
                value: _keepChoices.contains(settings.keepModelsMinutes) ? settings.keepModelsMinutes : 15,
                underline: const SizedBox.shrink(),
                isDense: true,
                style: Theme.of(context).textTheme.bodyMedium,
                borderRadius: BorderRadius.circular(10),
                items: [
                  for (final m in _keepChoices)
                    DropdownMenuItem(value: m, child: Text(m == 0 ? l10n.keepAlways : l10n.keepMinutes(m))),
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
                  value: _limitChoices.contains(settings.memoryLimitGb) ? settings.memoryLimitGb : 0,
                  underline: const SizedBox.shrink(),
                  isDense: true,
                  style: Theme.of(context).textTheme.bodyMedium,
                  borderRadius: BorderRadius.circular(10),
                  items: [
                    for (final g in _limitChoices)
                      DropdownMenuItem(value: g, child: Text(g == 0 ? l10n.memoryLimitAuto : '$g GB')),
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
                onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(gpuLayers: () => v ? null : 0))),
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
              control: slider('indexing.fps', 0.5, 4, 7, (v) => l10n.fpsShort(v.toStringAsFixed(1)), 1),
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
            SettingRow(title: l10n.smoothingWindow, control: slider('smoothing.window_sec', 1, 9, 8, seconds, 3)),
            SettingRow(
              title: l10n.threshold,
              description: l10n.thresholdDescription,
              control: slider('smoothing.threshold', 0.3, 0.9, 12, (v) => v.toStringAsFixed(2), 0.5),
            ),
            SettingRow(title: l10n.minDuration, control: slider('segments.min_duration_sec', 0, 10, 20, seconds, 2)),
            SettingRow(title: l10n.mergeGap, control: slider('segments.merge_gap_sec', 0, 10, 20, seconds, 3)),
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
              control: slider('verification.frames_per_segment', 2, 12, 10, (v) => v.round().toString(), 6),
            ),
            SettingRow(
              title: l10n.maxVerified,
              control: slider('verification.max_segments', 5, 100, 19, (v) => v.round().toString(), 40),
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
                onPressed: () => unawaited(launchUrl(Uri.file(ref.read(settingsRepositoryProvider).location))),
                child: Text(l10n.open),
              ),
            ),
          SettingRow(
            title: l10n.setResetSettings,
            description: l10n.setResetSettingsHint,
            control: OutlinedButton(onPressed: () => unawaited(ctrl.resetToDefaults()), child: Text(l10n.setReset)),
          ),
          SettingRow(
            title: l10n.clearCache,
            description: l10n.clearCacheDescription,
            control: OutlinedButton(onPressed: () => _clearCache(context, ref), child: Text(l10n.clear)),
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
          SettingRow(title: l10n.pgHelpAppVersion, control: const Text(appVersion)),
          SettingRow(title: l10n.pgHelpDeployment, control: const Text('Easy MAM Cloud')),
          SettingRow(
            title: l10n.pgHelpApi,
            control: Text(ref.watch(cloudClientProvider.select((client) => client.server))),
          ),
          SettingRow(
            title: l10n.setLegalPolicies,
            keywords: [for (final p in Policy.values) p.title],
            control: const PolicyLinks(from: PolicySource.about),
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

    final shown = _query.isEmpty
        ? _visible(tab, cards)
        : [
            for (final w in cards)
              if (w is SectionCard) w,
          ];
    final column = SettingsQuery(
      query: _query,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, w) in shown.indexed) ...[if (i > 0) SizedBox(height: rem(context, 20)), w],
        ],
      ),
    );
    // The web has no settings search; the app keeps one for its own sections (and the phrase
    // that turns developer mode on) while the on-device library is on.
    final searchField = local
        ? MamInput(
            controller: _search,
            icon: LucideIcons.search,
            placeholder: l10n.pgSearchSettings,
            clearable: true,
            semanticLabel: l10n.pgSearchSettings,
            onChanged: _onSearch,
            onSubmitted: _onSearch,
          )
        : null;
    final phone = MediaQuery.sizeOf(context).width < 768;
    // The web's settings frame: the sections beside the open one, a strip across the top on
    // phones.
    return SectionFrame<SettingsTab>(
      title: l10n.pgSettings,
      titleIcon: LucideIcons.settings,
      subtitle: cloud.project?.name,
      sections: [
        for (final t in tabs)
          FrameSection(id: t, label: t.label(context), icon: t.icon, description: t.description(context)),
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
        padding: EdgeInsets.all(rem(context, phone ? 12 : 16)),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (phone && searchField != null) ...[searchField, SizedBox(height: rem(context, 12))],
                column,
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _select(SettingsTab tab) {
    if (_query.isNotEmpty) _onSearch(_search.text = '');
    if (tab != _tab) context.go('/settings/${tab.name}');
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

/// The sections of settings: the web's Plan & billing, Preferences, Security and Members, then
/// the app's own, about this device.
enum SettingsTab { license, preferences, security, members, library, analysis, storage, advanced, about }

extension on SettingsTab {
  IconData get icon => switch (this) {
    SettingsTab.license => LucideIcons.creditCard,
    SettingsTab.preferences => LucideIcons.slidersHorizontal,
    SettingsTab.security => LucideIcons.keyRound,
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
      SettingsTab.security => l10n.secSection,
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
      SettingsTab.security => l10n.secSectionDesc,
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
