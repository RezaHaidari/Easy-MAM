import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../domain/entities/search_label.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/layout/compact_panel.dart';
import '../../../shared/ui/results/workspace.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';
import '../../cloud/cloud_search_page.dart' show searchFiltersOpenProvider;
import '../settings_controller.dart';
import '../ui_colors.dart';

/// Loading more results: on scrolling, or with a button (the web's `Paging`).
enum Paging { scroll, pages }

/// The web's workspace preferences that are not in [Workspace] itself (kept under the same
/// `workspace` settings, with the web's names in snake case).
extension WorkspacePrefs on Workspace {
  bool get filtersOpen => json['filters_open'] != false;
  Paging get paging => Paging.values.asNameMap()[json['paging']] ?? Paging.scroll;

  /// Find by media: the minimum match in percent (50–90, 70 by default).
  int get mediaMatchMin => switch (json['media_match_min']) {
    final num n when n >= 50 && n <= 90 => n.toInt(),
    _ => 70,
  };
}

/// Settings → Preferences → Appearance (the web's first card; Modern is the only design here).
class AppearanceCard extends ConsumerWidget {
  const AppearanceCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final ws = ref.watch(workspaceProvider);
    final panel = CompactPanelHost.active(context);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final ctrl = ref.read(settingsProvider.notifier);
    return MamCard(
      title: l10n.pgAppearance,
      icon: LucideIcons.monitor,
      children: [
        PrefField(
          label: l10n.pgTheme,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: MamSegmented<ThemeMode>(
              segments: [
                MamSegment(value: ThemeMode.dark, label: l10n.themeDark),
                MamSegment(value: ThemeMode.light, label: l10n.themeLight),
                MamSegment(value: ThemeMode.system, label: l10n.themeSystem),
              ],
              selected: themeMode,
              onChanged: (s) => unawaited(ctrl.update((x) => x.copyWith(themeMode: s))),
            ),
          ),
        ),
        PrefField(
          label: l10n.setThumbSize,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: MamSegmented<CardSize>(
              segments: const [
                MamSegment(value: CardSize.s, label: 'S'),
                MamSegment(value: CardSize.m, label: 'M'),
                MamSegment(value: CardSize.l, label: 'L'),
                MamSegment(value: CardSize.xl, label: 'XL'),
              ],
              selected: ws.thumbnailSize(panel: panel),
              onChanged: (v) => unawaited(ref.setThumbnailSize(v, panel: panel)),
            ),
          ),
        ),
        PrefField(
          label: l10n.setCardLabels,
          child: _Switch(value: ws.cardLabels, onChanged: (v) => unawaited(ref.setWorkspace({'card_labels': v}))),
        ),
        PrefField(
          label: l10n.setTypeTint,
          hint: l10n.setTypeTintHint,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: MamSegmented<TypeTint>(
              segments: [
                MamSegment(value: TypeTint.off, label: l10n.setTintOff),
                MamSegment(value: TypeTint.subtle, label: l10n.setTintSubtle),
                MamSegment(value: TypeTint.strong, label: l10n.setTintStrong),
              ],
              selected: ws.typeTint,
              onChanged: (v) => unawaited(ref.setWorkspace({'type_tint': v.name})),
            ),
          ),
        ),
        PrefField(
          label: l10n.setGroupByType,
          hint: l10n.setGroupByTypeHint,
          child: _Switch(value: ws.groupByType, onChanged: (v) => unawaited(ref.setWorkspace({'group_by_type': v}))),
        ),
      ],
    );
  }
}

/// Phones and tablets: large downloads wait for Wi-Fi unless allowed (the app's own, after
/// the web's cards).
class MobileDataCard extends ConsumerWidget {
  const MobileDataCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return MamCard(
      title: l10n.setMobileData,
      icon: LucideIcons.smartphone,
      children: [
        PrefField(
          label: l10n.cellularDownloads,
          hint: l10n.cellularDownloadsDescription,
          child: _Switch(
            value: ref.watch(settingsProvider.select((s) => s.cellularDownloads)),
            onChanged: (v) => unawaited(ref.read(settingsProvider.notifier).update((x) => x.copyWith(cellularDownloads: v))),
          ),
        ),
      ],
    );
  }
}

/// Settings → Preferences → Browsing.
class BrowsingCard extends ConsumerWidget {
  const BrowsingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final ws = ref.watch(workspaceProvider);
    return MamCard(
      title: l10n.setBrowsing,
      icon: LucideIcons.slidersHorizontal,
      children: [
        PrefField(
          label: l10n.setHoverPlay,
          hint: l10n.setHoverPlayHint,
          child: _Switch(value: ws.hoverPreview, onChanged: (v) => unawaited(ref.setWorkspace({'hover_preview': v}))),
        ),
        PrefField(
          label: l10n.setFilterPanel,
          hint: l10n.setFilterPanelHint,
          child: _Switch(
            value: ws.filtersOpen,
            onChanged: (v) {
              ref.read(searchFiltersOpenProvider.notifier).set(v);
              unawaited(ref.setWorkspace({'filters_open': v}));
            },
          ),
        ),
        PrefField(
          label: l10n.setPaging,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: MamSegmented<Paging>(
              segments: [
                MamSegment(value: Paging.scroll, label: l10n.setPagingScroll),
                MamSegment(value: Paging.pages, label: l10n.setPagingButton),
              ],
              selected: ws.paging,
              onChanged: (v) => unawaited(ref.setWorkspace({'paging': v.name})),
            ),
          ),
        ),
        PrefField(
          label: l10n.setMediaMatch,
          hint: l10n.setMediaMatchHint,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: MamFormSelect<int>(
              width: 144,
              semanticLabel: l10n.setMediaMatch,
              value: ws.mediaMatchMin,
              options: [
                for (final v in const [50, 60, 70, 80, 90])
                  MamOption(v, v == 70 ? l10n.setMediaMatchDefault(v) : '$v%'),
              ],
              onChanged: (v) => unawaited(ref.setWorkspace({'media_match_min': v})),
            ),
          ),
        ),
      ],
    );
  }
}

/// Settings → Preferences → On-device AI: the slot of the web's `AiSettingsCard` (Chrome's
/// built-in AI there; the app's own on-device AI and processing here, fully in the cloud
/// unless switched on).
class AiSettingsCard extends ConsumerWidget {
  const AiSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    return MamCard(
      title: l10n.setOnDeviceAi,
      icon: LucideIcons.sparkles,
      children: [
        Text(
          l10n.setOnDeviceAiPrivacy,
          style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
        ),
        PrefField(
          label: l10n.setUseOnDeviceAi,
          hint: l10n.localAiText,
          child: _Switch(
            value: settings.localAiOn,
            onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(localAi: v))),
          ),
        ),
        PrefField(
          label: l10n.localProcessingTitle,
          hint: l10n.localProcessingText,
          child: _Switch(
            value: settings.localProcessingOn,
            onChanged: (v) => unawaited(ctrl.update((x) => x.copyWith(localProcessing: v))),
          ),
        ),
        // The library's own search, with on-device AI.
        if (settings.localAiOn)
          PrefField(
            label: l10n.defaultMode,
            hint: l10n.defaultModeDescription,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: MamSegmented<SearchMode>(
                segments: [
                  MamSegment(value: SearchMode.fast, label: l10n.modeFast),
                  MamSegment(value: SearchMode.accurate, label: l10n.modeAccurate),
                ],
                selected: settings.defaultMode,
                onChanged: (s) => unawaited(ctrl.update((x) => x.copyWith(defaultMode: s))),
              ),
            ),
          ),
      ],
    );
  }
}

/// Same colour customisation as the other EMS consoles: per theme, kept on this device.
class ColorCard extends ConsumerWidget {
  const ColorCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final theme = c.brightness;
    final resolved = resolveUiColors(theme, ref.watch(uiColorPalettesProvider)[theme] ?? const {});
    return MamCard(
      title: l10n.setColours(theme == Brightness.dark ? l10n.setDark : l10n.setLight),
      icon: LucideIcons.palette,
      children: [
        for (final g in uiColorGroups)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(uiColorText(g.label), style: MamType.label(context)),
              ),
              LayoutBuilder(
                builder: (context, box) {
                  final fields = [for (final r in g.rows) ...r.fields];
                  // Two columns from 640 wide (sm:grid-cols-2, gap-x-6).
                  final cols = MediaQuery.sizeOf(context).width >= 640 ? 2 : 1;
                  final w = cols == 2 ? (box.maxWidth - 24) / 2 : box.maxWidth;
                  return Wrap(
                    spacing: 24,
                    runSpacing: 4,
                    children: [
                      for (final f in fields)
                        SizedBox(
                          width: w,
                          child: _ColorField(field: f, theme: theme, hex: resolved[f.key]!),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: MamButton(
            label: l10n.setResetColours,
            icon: LucideIcons.rotateCcw,
            size: MamButtonSize.sm,
            onPressed: () => unawaited(ref.resetUiColors(theme)),
          ),
        ),
      ],
    );
  }
}

class _ColorField extends ConsumerWidget {
  const _ColorField({required this.field, required this.theme, required this.hex});

  final UiColorField field;
  final Brightness theme;
  final String hex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          Builder(
            builder: (anchor) => Semantics(
              button: true,
              label: uiColorText(field.label),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => unawaited(
                    showMamPopover<void>(
                      anchor,
                      width: 232,
                      alignEnd: false,
                      builder: (_) => _ColorPicker(
                        initial: hex,
                        onPick: (v) => unawaited(ref.setUiColor(theme, field.key, v)),
                      ),
                    ),
                  ),
                  child: Container(
                    width: 32,
                    height: 20,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: c.lineStrong),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: hexColor(hex), borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              uiColorText(field.label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
            ),
          ),
          Text(hex, style: MamType.mono(size: MamType.xs, color: c.fgFaint)),
        ],
      ),
    );
  }
}

/// A hex field and a few swatches (the browser's colour input on the web).
class _ColorPicker extends StatefulWidget {
  const _ColorPicker({required this.initial, required this.onPick});

  final String initial;
  final ValueChanged<String> onPick;

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late final _hex = TextEditingController(text: widget.initial);

  static const _swatches = [
    '#000000', '#14171c', '#2c323d', '#6f7886', '#a3abb8', '#e3e7ed', '#ffffff', //
    '#e3342f', '#f2a516', '#e8d44d', '#2fb35a', '#45c4b0', '#4c8dff', '#1f62d6', //
    '#8e6cf0', '#b48cf2', '#c2307a', '#e58fc0', '#c9b28a', '#5aa9e6', '#9fb3c8',
  ];

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _apply(String v) {
    final hex = normalizeHex(v);
    if (hex == null) return;
    _hex.text = hex;
    widget.onPick(hex);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final current = normalizeHex(_hex.text);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in _swatches)
                GestureDetector(
                  onTap: () => _apply(s),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: hexColor(s),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: current == s ? c.accent : c.line, width: current == s ? 2 : 1),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          MamInput(
            controller: _hex,
            mono: true,
            semanticLabel: 'Hex',
            onSubmitted: _apply,
            onChanged: (v) {
              if (normalizeHex(v) != null && v.length == 7) _apply(v);
            },
          ),
        ],
      ),
    );
  }
}

/// The Colours card's group and field names: data of the palette (`lib/ui-colors.ts`), shown as
/// they are while the app speaks English only.
String uiColorText(String text) => text;

/// Where the app is connected (the web's Connection card).
class ConnectionCard extends ConsumerWidget {
  const ConnectionCard({super.key, required this.version});

  final String version;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final account = ref.watch(cloudAccountProvider);
    final server = ref.watch(cloudClientProvider).server;
    return MamCard(
      title: l10n.pgConnection,
      icon: LucideIcons.server,
      children: [
        PropertyList(
          labelWidth: 150,
          items: [
            (l10n.pgConnDeployment, const Text('Easy MAM Cloud')),
            (
              l10n.pgConnApi,
              Text(
                server,
                style: MamType.mono(size: MamType.sm, color: c.fg),
              ),
            ),
            (l10n.pgConnProject, Text(account.project?.name ?? '—')),
            (l10n.pgConnSignedInAs, Text(account.user?.displayName ?? '—')),
            if (account.project?.role != null) (l10n.pgConnRole, Text(account.project!.role)),
            (l10n.setLiveUpdates, Text(l10n.setNotAvailable)),
            (
              l10n.pgConnVersion,
              Text(
                version,
                style: MamType.mono(size: MamType.sm, color: c.fg),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: MamSwitch(value: value, onChanged: onChanged),
  );
}

/// A labelled row of the Preferences cards (the web's `Field`): the label in a 150-pt
/// right-aligned column beside the control, as the web lays it out; a hint under the control.
/// Phone-narrow windows: the label on the left (two lines at most) beside a switch, or above
/// any other control.
class PrefField extends StatelessWidget {
  const PrefField({super.key, required this.label, required this.child, this.hint});

  final String label;
  final Widget child;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = usesDesktopSizes ? MamType.sm : 14.0;
    final hintText = hint == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(hint!, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1.35)),
          );
    if (isNarrowPhone(context)) {
      final labelText = Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: size, color: c.fg, height: 1.3),
      );
      if (child is _Switch) {
        return Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [labelText, ?hintText],
              ),
            ),
            const SizedBox(width: Gap.md),
            MamSwitch(value: (child as _Switch).value, onChanged: (child as _Switch).onChanged),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [labelText, const SizedBox(height: 6), child, ?hintText],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              label,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: size, color: c.fgMuted),
            ),
          ),
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [child, ?hintText],
          ),
        ),
      ],
    );
  }
}
