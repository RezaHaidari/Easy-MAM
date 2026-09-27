import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../shared/widgets/section_card.dart';
import '../../library/library_controller.dart';
import '../settings_controller.dart';

/// Proxy resolutions offered (short side in pixels).
const proxyHeights = [360, 480, 540, 720, 1080];

/// Proxy frame-rate caps; 0 keeps the source rate.
const proxyFrameRates = [24.0, 25.0, 30.0, 60.0, 0.0];

/// Settings -> Proxy: the lightweight MP4 copy used for preview and AI processing.
class ProxySettings extends ConsumerStatefulWidget {
  const ProxySettings({super.key});

  @override
  ConsumerState<ProxySettings> createState() => _ProxySettingsState();
}

class _ProxySettingsState extends ConsumerState<ProxySettings> {
  late final Future<List<String>> _encoders = ref.read(analysisEngineProvider).proxyEncoders();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final library = ref.watch(libraryProvider);
    final libraryCtrl = ref.read(libraryProvider.notifier);

    T value<T>(String key, T fallback) {
      final v = ctrl.pipelineValue('indexing.proxy.$key');
      if (fallback is double) return (v is num ? v.toDouble() : fallback) as T;
      if (fallback is int) return (v is num ? v.toInt() : fallback) as T;
      return v is T ? v : fallback;
    }

    void set(String key, Object? v) => unawaited(ctrl.setPipelineValue('indexing.proxy.$key', v));

    final enabled = value('enabled', true);
    final height = value('height', 480);
    final fps = value('max_fps', 30.0);
    final quality = value('quality', 'standard');
    final encoder = value('encoder', 'auto');
    final withProxy = library.videos.where((v) => v.hasProxy).length;
    final dropdownStyle = theme.textTheme.bodyMedium;

    Widget dropdown<T>({required T current, required List<(T, String)> items, required ValueChanged<T> onChanged}) =>
        DropdownButton<T>(
          value: items.any((i) => i.$1 == current) ? current : items.first.$1,
          underline: const SizedBox.shrink(),
          isDense: true,
          style: dropdownStyle,
          borderRadius: BorderRadius.circular(10),
          items: [for (final (v, label) in items) DropdownMenuItem(value: v, child: Text(label))],
          onChanged: enabled ? (v) => v == null ? null : onChanged(v) : null,
        );

    return SectionCard(
      title: l10n.sectionProxy,
      description: l10n.sectionProxyDescription,
      children: [
        SettingRow(
          title: l10n.proxyEnabled,
          description: l10n.proxyEnabledDescription,
          control: Switch(
            value: enabled,
            onChanged: (v) async {
              await ctrl.setPipelineValue('indexing.proxy.enabled', v);
              if (v) unawaited(libraryCtrl.ensureProxies());
            },
          ),
        ),
        SettingRow(
          title: l10n.proxyResolution,
          description: l10n.proxyResolutionDescription,
          control: dropdown<int>(
            current: height,
            items: [for (final h in proxyHeights) (h, '${h}p')],
            onChanged: (v) => set('height', v),
          ),
        ),
        SettingRow(
          title: l10n.proxyFrameRate,
          control: dropdown<double>(
            current: fps,
            items: [for (final f in proxyFrameRates) (f, f == 0 ? l10n.proxyFrameRateOriginal : '${f.round()} fps')],
            onChanged: (v) => set('max_fps', v),
          ),
        ),
        SettingRow(
          title: l10n.proxyQuality,
          description: l10n.proxyQualityDescription,
          control: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 'low', label: Text(l10n.qualityLow)),
              ButtonSegment(value: 'standard', label: Text(l10n.qualityStandard)),
              ButtonSegment(value: 'high', label: Text(l10n.qualityHigh)),
            ],
            selected: {quality},
            onSelectionChanged: enabled ? (s) => set('quality', s.first) : null,
          ),
        ),
        SettingRow(
          title: l10n.proxyAudio,
          description: l10n.proxyAudioDescription,
          control: Switch(value: value('audio', true), onChanged: enabled ? (v) => set('audio', v) : null),
        ),
        SettingRow(
          title: l10n.proxyEncoder,
          description: l10n.proxyEncoderDescription,
          control: FutureBuilder<List<String>>(
            future: _encoders,
            builder: (context, snap) => dropdown<String>(
              current: encoder,
              items: [('auto', l10n.proxyEncoderAuto), for (final e in snap.data ?? const <String>[]) (e, e)],
              onChanged: (v) => set('encoder', v),
            ),
          ),
        ),
        SettingRow(
          title: l10n.proxyForAnalysis,
          description: l10n.proxyForAnalysisDescription,
          control: Switch(
            value: value('use_for_analysis', true),
            onChanged: enabled ? (v) => set('use_for_analysis', v) : null,
          ),
        ),
        SettingRow(
          title: l10n.proxyForPreview,
          description: l10n.proxyForPreviewDescription,
          control: Switch(
            value: settings.proxyPreview,
            onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(proxyPreview: v))),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  withProxy == 0
                      ? l10n.proxyStorageNone
                      : l10n.proxyStorage(withProxy, formatBytes(libraryCtrl.proxyBytes)),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
              TextButton(
                onPressed: enabled
                    ? () {
                        unawaited(libraryCtrl.applyProxySettings());
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.proxyApplyStarted)));
                      }
                    : null,
                child: Text(l10n.proxyApply),
              ),
              const SizedBox(width: Gap.xs),
              TextButton(
                onPressed: withProxy == 0 ? null : () => unawaited(libraryCtrl.deleteAllProxies()),
                child: Text(l10n.proxyDeleteAll),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
