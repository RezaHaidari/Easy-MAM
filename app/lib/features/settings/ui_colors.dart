import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/json.dart';
import '../../shared/ui/color_labels.dart';
import 'settings_controller.dart';

// The colour customisation of Settings → Preferences → Colours (the web's `lib/ui-colors.ts`
// and `components/shell/color-preferences.tsx`): every token has a default per theme, an alias
// of another token or a mix of two; overrides are kept per theme on this device.

/// A token's default: a hex colour, another token's key, or a mix `a * amount + b * (1 − amount)`.
sealed class ColorDefault {
  const ColorDefault();
}

class HexDefault extends ColorDefault {
  const HexDefault(this.value);
  final String value;
}

class AliasDefault extends ColorDefault {
  const AliasDefault(this.key);
  final String key;
}

class MixDefault extends ColorDefault {
  const MixDefault(this.a, this.amount, this.b);
  final String a;
  final double amount;
  final String b;
}

ColorDefault _d(String v) => v.startsWith('#') ? HexDefault(v) : AliasDefault(v);

class UiColorField {
  UiColorField(this.key, this.label, Object dark, [Object? light])
    : dark = dark is ColorDefault ? dark : _d(dark as String),
      light = (light ?? dark) is ColorDefault ? (light ?? dark) as ColorDefault : _d((light ?? dark) as String);

  final String key;
  final String label;
  final ColorDefault dark;
  final ColorDefault light;

  ColorDefault of(Brightness b) => b == Brightness.dark ? dark : light;
}

class UiColorRow {
  const UiColorRow(this.label, this.fields);
  final String label;
  final List<UiColorField> fields;
}

class UiColorGroup {
  const UiColorGroup(this.id, this.label, this.description, this.rows);
  final String id;
  final String label;
  final String description;
  final List<UiColorRow> rows;
}

UiColorRow _pair(String label, String bg, String fg, Object darkBg, Object darkFg, [Object? lightBg, Object? lightFg]) =>
    UiColorRow(label, [UiColorField(bg, 'Background', darkBg, lightBg), UiColorField(fg, 'Text', darkFg, lightFg)]);

/// The groups of the Colours card, in the web's order (labels are translated by [uiColorText]).
final uiColorGroups = [
  UiColorGroup('interface', 'Interface', 'Shared surfaces, text, borders and focus colours.', [
    UiColorRow('Workspace / panels', [
      UiColorField('surface-0', 'Workspace', '#0b0d10', '#f1f3f6'),
      UiColorField('surface-1', 'Panels', '#14171c', '#ffffff'),
    ]),
    UiColorRow('Toolbars / inputs', [
      UiColorField('surface-2', 'Toolbars', '#1b1f26', '#f7f8fa'),
      UiColorField('surface-3', 'Inputs', '#232831', '#ffffff'),
    ]),
    UiColorRow('Hover / selection', [
      UiColorField('surface-4', 'Hover', '#2c323d', '#eceff3'),
      UiColorField('surface-sel', 'Selection', '#1d3557', '#e1ebff'),
    ]),
    UiColorRow('Text', [
      UiColorField('fg', 'Main', '#e3e7ed', '#111418'),
      UiColorField('fg-muted', 'Secondary', '#a3abb8', '#4a5261'),
    ]),
    UiColorRow('Labels / focus', [
      UiColorField('fg-faint', 'Labels', '#6f7886', '#6b7280'),
      UiColorField('accent', 'Focus / links', '#4c8dff', '#1f62d6'),
    ]),
    UiColorRow('Borders', [
      UiColorField('line', 'Dividers', '#262c35', '#e3e6eb'),
      UiColorField('line-strong', 'Strong', '#363e4a', '#cdd2da'),
    ]),
    UiColorRow('Selection outline', [UiColorField('selection-border', 'Border', 'accent')]),
  ]),
  UiColorGroup('controls', 'Buttons', 'Standard and primary action buttons.', [
    _pair('Standard buttons', 'control-bg', 'control-fg', 'surface-3', 'fg'),
    UiColorRow('Button hover', [UiColorField('control-hover', 'Background', 'surface-4')]),
    _pair('Primary action', 'primary', 'primary-fg', '#c2307a', '#ffffff', '#b02670'),
  ]),
  UiColorGroup('media', 'Media', 'Thumbnails, result cards, media types and search hits.', [
    UiColorRow('Thumbnail backdrop', [
      UiColorField('media-bg', 'Letterbox', '#000000', '#e6e9ee'),
      UiColorField('card-bg', 'Card', 'surface-1'),
    ]),
    UiColorRow('Player / viewer', [UiColorField('stage', 'Backdrop', '#000000', '#14171c')]),
    UiColorRow('Card hover', [UiColorField('card-hover', 'Background', const MixDefault('surface-4', 0.6, 'surface-1'))]),
    UiColorRow('Search hit', [
      UiColorField('hit', 'Highlight', const MixDefault('accent', 0.28, 'surface-1')),
      UiColorField('hit-fg', 'Text', 'fg'),
    ]),
    UiColorRow('Video / image', [
      UiColorField('type-video', 'Video', '#5aa9e6', '#1f6fb2'),
      UiColorField('type-image', 'Image', '#b48cf2', '#7446c4'),
    ]),
    UiColorRow('Audio / document', [
      UiColorField('type-audio', 'Audio', '#45c4b0', '#127a6b'),
      UiColorField('type-doc', 'Document', '#c9b28a', '#7a6236'),
    ]),
    UiColorRow('Graphics / captions', [
      UiColorField('type-cg', 'Graphics', '#e58fc0', '#a5306f'),
      UiColorField('type-caption', 'Captions', '#9fb3c8', '#4d6178'),
    ]),
  ]),
  UiColorGroup('labels', 'Colour labels', "The colours of the labels put on assets (Colour label in an asset's menu).", [
    UiColorRow('Red / orange', [
      UiColorField('label-red', 'Red', '#e5484d', '#d13438'),
      UiColorField('label-orange', 'Orange', '#f2a516', '#c77700'),
    ]),
    UiColorRow('Yellow / green', [
      UiColorField('label-yellow', 'Yellow', '#e8d44d', '#a68b00'),
      UiColorField('label-green', 'Green', '#2fb35a', '#19803c'),
    ]),
    UiColorRow('Blue / purple', [
      UiColorField('label-blue', 'Blue', '#4c8dff', '#1f62d6'),
      UiColorField('label-purple', 'Purple', '#8e6cf0', '#6a45c9'),
    ]),
    UiColorRow('Grey', [UiColorField('label-grey', 'Grey', '#8b95a3', '#6b7280')]),
  ]),
  UiColorGroup('status', 'Status colours', 'Broadcast tally semantics: green ready, amber processing, red error.', [
    _pair('Error / offline', 'onair-bg', 'onair', '#3a1214', '#e3342f', '#fde2e1', '#c8211c'),
    _pair('Processing', 'cued-bg', 'cued', '#3a2a0b', '#f2a516', '#fff0d1', '#b36b00'),
    _pair('Ready', 'ready-bg', 'ready', '#0f2c19', '#2fb35a', '#dcf3e3', '#19803c'),
    UiColorRow('Information / warning', [
      UiColorField('info', 'Information', '#4c8dff', '#1f62d6'),
      UiColorField('warn', 'Warning', '#f2a516', '#b36b00'),
    ]),
    UiColorRow('Errors', [UiColorField('danger', 'Error', '#e3342f', '#c8211c')]),
  ]),
];

final uiColorFields = [for (final g in uiColorGroups) for (final r in g.rows) ...r.fields];
final _byKey = {for (final f in uiColorFields) f.key: f};

/// `#abc` / `#AABBCC` → `#aabbcc`; null when not a hex colour.
String? normalizeHex(String value) {
  final hex = value.trim().toLowerCase();
  if (RegExp(r'^#[0-9a-f]{6}$').hasMatch(hex)) return hex;
  if (RegExp(r'^#[0-9a-f]{3}$').hasMatch(hex)) return '#${hex.substring(1).split('').map((c) => '$c$c').join()}';
  return null;
}

/// Only known tokens with hex values, per theme (`{version: 1, palettes: {dark, light}}`).
Map<Brightness, Map<String, String>> sanitizeColorPalettes(Object? value) {
  final out = {Brightness.dark: <String, String>{}, Brightness.light: <String, String>{}};
  final j = asJsonMap(value);
  if (j['version'] != 1) return out;
  final palettes = asJsonMap(j['palettes']);
  for (final b in Brightness.values) {
    for (final MapEntry(:key, :value) in asJsonMap(palettes[b.name]).entries) {
      final hex = value is String ? normalizeHex(value) : null;
      if (_byKey.containsKey(key) && hex != null) out[b]![key] = hex;
    }
  }
  return out;
}

/// Every token's colour in [theme]: the override, else the default, aliases and mixes followed,
/// so untouched colours still follow the tokens they derive from.
Map<String, String> resolveUiColors(Brightness theme, [Map<String, String> overrides = const {}]) {
  final resolved = <String, String>{};
  String resolve(String key) {
    final done = resolved[key];
    if (done != null) return done;
    final custom = normalizeHex(overrides[key] ?? '');
    if (custom != null) return resolved[key] = custom;
    return resolved[key] = switch (_byKey[key]!.of(theme)) {
      HexDefault(:final value) => value,
      AliasDefault(key: final other) => resolve(other),
      MixDefault(:final a, :final amount, :final b) => _mix(resolve(a), amount, resolve(b)),
    };
  }

  for (final f in uiColorFields) {
    resolve(f.key);
  }
  return resolved;
}

String _mix(String a, double amount, String b) {
  int ch(String h, int i) => int.parse(h.substring(i, i + 2), radix: 16);
  return '#${[1, 3, 5].map((i) => (ch(a, i) * amount + ch(b, i) * (1 - amount)).round().toRadixString(16).padLeft(2, '0')).join()}';
}

Color hexColor(String hex) => Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

/// Where the overrides are kept (settings, under `extra`).
const uiColorsKey = 'ui_colors';

/// The overrides of both themes.
final uiColorPalettesProvider = Provider<Map<Brightness, Map<String, String>>>(
  (ref) => sanitizeColorPalettes(ref.watch(settingsProvider.select((s) => s.extra[uiColorsKey]))),
);

extension UiColorWrite on WidgetRef {
  Future<void> _savePalettes(Map<Brightness, Map<String, String>> p) => read(settingsProvider.notifier).update(
    (s) => s.copyWith(
      extra: {
        ...s.extra,
        uiColorsKey: {
          'version': 1,
          'palettes': {for (final e in p.entries) e.key.name: e.value},
        },
      },
    ),
  );

  Future<void> setUiColor(Brightness theme, String key, String hex) {
    final p = read(uiColorPalettesProvider);
    final value = normalizeHex(hex);
    if (value == null || !_byKey.containsKey(key)) return Future.value();
    return _savePalettes({
      ...p,
      theme: {...?p[theme], key: value},
    });
  }

  Future<void> resetUiColors(Brightness theme) {
    final p = read(uiColorPalettesProvider);
    return _savePalettes({...p, theme: const {}});
  }
}

/// [base] with the overrides of its theme applied (tokens derived from a changed one follow it).
MamColors applyUiColors(MamColors base, Map<String, String> overrides) {
  if (overrides.isEmpty) return base;
  final r = resolveUiColors(base.brightness, overrides);
  Color c(String key, Color fallback) => overrides.containsKey(key) || _derivedChanged(key, base.brightness, overrides)
      ? hexColor(r[key]!)
      : fallback;
  return MamColors(
    brightness: base.brightness,
    surface0: c('surface-0', base.surface0),
    surface1: c('surface-1', base.surface1),
    surface2: c('surface-2', base.surface2),
    surface3: c('surface-3', base.surface3),
    surface4: c('surface-4', base.surface4),
    surfaceSel: c('surface-sel', base.surfaceSel),
    fg: c('fg', base.fg),
    fgMuted: c('fg-muted', base.fgMuted),
    fgFaint: c('fg-faint', base.fgFaint),
    accent: c('accent', base.accent),
    line: c('line', base.line),
    lineStrong: c('line-strong', base.lineStrong),
    controlBg: c('control-bg', base.controlBg),
    controlFg: c('control-fg', base.controlFg),
    controlHover: c('control-hover', base.controlHover),
    primary: c('primary', base.primary),
    primaryFg: c('primary-fg', base.primaryFg),
    mediaBg: c('media-bg', base.mediaBg),
    stage: c('stage', base.stage),
    cardBg: c('card-bg', base.cardBg),
    cardHover: c('card-hover', base.cardHover),
    hit: c('hit', base.hit),
    hitFg: c('hit-fg', base.hitFg),
    typeVideo: c('type-video', base.typeVideo),
    typeImage: c('type-image', base.typeImage),
    typeAudio: c('type-audio', base.typeAudio),
    typeDoc: c('type-doc', base.typeDoc),
    typeCg: c('type-cg', base.typeCg),
    typeCaption: c('type-caption', base.typeCaption),
    onair: c('onair', base.onair),
    onairBg: c('onair-bg', base.onairBg),
    cued: c('cued', base.cued),
    cuedBg: c('cued-bg', base.cuedBg),
    ready: c('ready', base.ready),
    readyBg: c('ready-bg', base.readyBg),
    info: c('info', base.info),
    warn: c('warn', base.warn),
    danger: c('danger', base.danger),
    material: base.material,
    sidebar: base.sidebar,
    toolbar: base.toolbar,
    field: base.field,
    seg: base.seg,
    segOn: base.segOn,
    hairline: base.hairline,
    controlEdge: base.controlEdge,
    shadowPop: base.shadowPop,
    shadowDialog: base.shadowDialog,
  );
}

/// A token whose default derives (by alias or mix) from an overridden one.
bool _derivedChanged(String key, Brightness b, Map<String, String> overrides) => switch (_byKey[key]?.of(b)) {
  AliasDefault(key: final other) => overrides.containsKey(other) || _derivedChanged(other, b, overrides),
  MixDefault(:final a, b: final other) =>
    overrides.containsKey(a) ||
        overrides.containsKey(other) ||
        _derivedChanged(a, b, overrides) ||
        _derivedChanged(other, b, overrides),
  _ => false,
};

/// Applies the stored colour overrides to everything under it (the web's `ColorPreferences`,
/// mounted once in the app's builder), the colour labels included.
class UiColorScope extends ConsumerWidget {
  const UiColorScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palettes = ref.watch(uiColorPalettesProvider);
    ColorLabel.override = (context, label) {
      final b = context.mam.brightness;
      final hex = palettes[b]?['label-${label.name}'];
      return hex == null ? null : hexColor(hex);
    };
    final theme = Theme.of(context);
    final base = theme.extension<MamColors>();
    final overrides = base == null ? const <String, String>{} : palettes[base.brightness] ?? const {};
    if (base == null || overrides.isEmpty) return child;
    return Theme(
      data: theme.copyWith(extensions: [...theme.extensions.values.where((e) => e is! MamColors), applyUiColors(base, overrides)]),
      child: child,
    );
  }
}
