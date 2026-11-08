import 'package:flutter/material.dart';

/// The colour tokens of the web app's v4 "Apple" design (`app/skin-apple.css` in
/// easy-mam-web-interface-2), so the app and the web look like one product.
///
/// Read them with `context.mam` (or [MamColors.of]).
@immutable
class MamColors extends ThemeExtension<MamColors> {
  const MamColors({
    required this.brightness,
    required this.surface0,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.surface4,
    required this.surfaceSel,
    required this.fg,
    required this.fgMuted,
    required this.fgFaint,
    required this.accent,
    required this.line,
    required this.lineStrong,
    required this.controlBg,
    required this.controlFg,
    required this.controlHover,
    required this.primary,
    required this.primaryFg,
    required this.mediaBg,
    required this.stage,
    required this.cardBg,
    required this.cardHover,
    required this.hit,
    required this.hitFg,
    required this.typeVideo,
    required this.typeImage,
    required this.typeAudio,
    required this.typeDoc,
    required this.typeCg,
    required this.typeCaption,
    required this.onair,
    required this.onairBg,
    required this.cued,
    required this.cuedBg,
    required this.ready,
    required this.readyBg,
    required this.info,
    required this.warn,
    required this.danger,
    required this.material,
    required this.sidebar,
    required this.toolbar,
    required this.field,
    required this.seg,
    required this.segOn,
    required this.hairline,
    required this.controlEdge,
    required this.shadowPop,
    required this.shadowDialog,
  });

  final Brightness brightness;

  /// Workspace background.
  final Color surface0;

  /// Panels.
  final Color surface1;

  /// Toolbars, headers, menus.
  final Color surface2;

  /// Inputs.
  final Color surface3;

  /// Hover.
  final Color surface4;

  /// Selection fill.
  final Color surfaceSel;

  final Color fg;
  final Color fgMuted;

  /// Labels and secondary facts.
  final Color fgFaint;

  /// Focus, links, selection.
  final Color accent;
  final Color line;
  final Color lineStrong;
  final Color controlBg;
  final Color controlFg;
  final Color controlHover;
  final Color primary;
  final Color primaryFg;

  /// Letterbox behind thumbnails.
  final Color mediaBg;

  /// Player backdrop.
  final Color stage;
  final Color cardBg;
  final Color cardHover;

  /// Search-match chips.
  final Color hit;
  final Color hitFg;
  final Color typeVideo;
  final Color typeImage;
  final Color typeAudio;
  final Color typeDoc;
  final Color typeCg;
  final Color typeCaption;

  /// Errors, offline, the playhead.
  final Color onair;
  final Color onairBg;

  /// Processing, in/out ranges.
  final Color cued;
  final Color cuedBg;

  /// Success.
  final Color ready;
  final Color readyBg;
  final Color info;
  final Color warn;
  final Color danger;

  /// Translucent menus and popovers (drawn over a blur).
  final Color material;
  final Color sidebar;
  final Color toolbar;

  /// Search and text fields.
  final Color field;

  /// Segmented control track and its selected segment.
  final Color seg;
  final Color segOn;
  final Color hairline;

  /// The thin edge and drop shadow of push buttons.
  final List<BoxShadow> controlEdge;

  /// Menus, popovers, toasts.
  final List<BoxShadow> shadowPop;
  final List<BoxShadow> shadowDialog;

  bool get isDark => brightness == Brightness.dark;

  /// The colour of a media type ("video", "image", "audio", "doc", "cg", "caption").
  Color ofType(String kind) => switch (kind) {
    'video' => typeVideo,
    'image' => typeImage,
    'audio' => typeAudio,
    'doc' || 'document' => typeDoc,
    'cg' || 'graphics' => typeCg,
    'caption' || 'captions' => typeCaption,
    _ => fgFaint,
  };

  static MamColors of(BuildContext context) => Theme.of(context).extension<MamColors>() ?? dark;

  static const dark = MamColors(
    brightness: Brightness.dark,
    surface0: Color(0xFF1E1E1E),
    surface1: Color(0xFF252527),
    surface2: Color(0xFF2B2B2D),
    surface3: Color(0xFF39393C),
    surface4: Color(0xFF343437),
    surfaceSel: Color(0xFF1F4472),
    fg: Color(0xFFF5F5F7),
    fgMuted: Color(0xFFB3B3B8),
    fgFaint: Color(0xFF8E8E93),
    accent: Color(0xFF0A84FF),
    line: Color(0xFF333336),
    lineStrong: Color(0xFF46464A),
    controlBg: Color(0xFF48484B),
    controlFg: Color(0xFFF5F5F7),
    controlHover: Color(0xFF545458),
    primary: Color(0xFF0A84FF),
    primaryFg: Color(0xFFFFFFFF),
    mediaBg: Color(0xFF111113),
    stage: Color(0xFF000000),
    cardBg: Color(0xFF29292B),
    cardHover: Color(0xFF2F2F32),
    hit: Color(0xFF173A63),
    hitFg: Color(0xFFF5F5F7),
    typeVideo: Color(0xFF64D2FF),
    typeImage: Color(0xFFBF5AF2),
    typeAudio: Color(0xFF66D4CF),
    typeDoc: Color(0xFFD6A96B),
    typeCg: Color(0xFFFF375F),
    typeCaption: Color(0xFFA1A1A6),
    onair: Color(0xFFFF453A),
    onairBg: Color(0xFF3B1B1A),
    cued: Color(0xFFFF9F0A),
    cuedBg: Color(0xFF3A2A11),
    ready: Color(0xFF30D158),
    readyBg: Color(0xFF13301D),
    info: Color(0xFF0A84FF),
    warn: Color(0xFFFF9F0A),
    danger: Color(0xFFFF453A),
    material: Color(0xD128282A), // rgb(40 40 42 / .82)
    sidebar: Color(0xFF2A2A2C),
    toolbar: Color(0xFF2D2D2F),
    field: Color(0xFF3A3A3C),
    seg: Color(0xFF2F2F31),
    segOn: Color(0xFF636366),
    hairline: Color(0x17FFFFFF), // white / .09
    controlEdge: [
      BoxShadow(color: Color(0x73000000), spreadRadius: 0.5), // 0 0 0 .5px black/.45
      BoxShadow(color: Color(0x4D000000), offset: Offset(0, 1), blurRadius: 1.5),
    ],
    shadowPop: [
      BoxShadow(color: Color(0x99000000), spreadRadius: 0.5),
      BoxShadow(color: Color(0x80000000), offset: Offset(0, 12), blurRadius: 32),
    ],
    shadowDialog: [
      BoxShadow(color: Color(0x40000000), spreadRadius: 0.5),
      BoxShadow(color: Color(0x59000000), offset: Offset(0, 22), blurRadius: 60),
    ],
  );

  static const light = MamColors(
    brightness: Brightness.light,
    surface0: Color(0xFFF2F2F7),
    surface1: Color(0xFFFFFFFF),
    surface2: Color(0xFFF7F7F9),
    surface3: Color(0xFFFFFFFF),
    surface4: Color(0xFFEBEBF0),
    surfaceSel: Color(0xFFDCEAFF),
    fg: Color(0xFF1D1D1F),
    fgMuted: Color(0xFF515154),
    fgFaint: Color(0xFF86868B),
    accent: Color(0xFF007AFF),
    line: Color(0xFFE5E5EA),
    lineStrong: Color(0xFFD1D1D6),
    controlBg: Color(0xFFFFFFFF),
    controlFg: Color(0xFF1D1D1F),
    controlHover: Color(0xFFF5F5F7),
    primary: Color(0xFF007AFF),
    primaryFg: Color(0xFFFFFFFF),
    mediaBg: Color(0xFFE9E9EE),
    stage: Color(0xFF1C1C1E),
    cardBg: Color(0xFFFFFFFF),
    cardHover: Color(0xFFFBFBFD),
    hit: Color(0xFFD6E6FF),
    hitFg: Color(0xFF1D1D1F),
    typeVideo: Color(0xFF0071E3),
    typeImage: Color(0xFF8944AB),
    typeAudio: Color(0xFF0F8F86),
    typeDoc: Color(0xFF9A6B2F),
    typeCg: Color(0xFFD6266B),
    typeCaption: Color(0xFF6E6E73),
    onair: Color(0xFFD70015),
    onairBg: Color(0xFFFFE5E3),
    cued: Color(0xFFB25000),
    cuedBg: Color(0xFFFFF1DD),
    ready: Color(0xFF1A8F37),
    readyBg: Color(0xFFE2F6E7),
    info: Color(0xFF007AFF),
    warn: Color(0xFFB25000),
    danger: Color(0xFFD70015),
    material: Color(0xDBF6F6F6), // rgb(246 246 246 / .86)
    sidebar: Color(0xFFECECEE),
    toolbar: Color(0xFFF6F6F6),
    field: Color(0xFFE4E4E9),
    seg: Color(0xFFE8E8ED),
    segOn: Color(0xFFFFFFFF),
    hairline: Color(0x1A000000), // black / .1
    controlEdge: [
      BoxShadow(color: Color(0x29000000), spreadRadius: 0.5),
      BoxShadow(color: Color(0x1F000000), offset: Offset(0, 0.5), blurRadius: 1.5),
    ],
    shadowPop: [
      BoxShadow(color: Color(0x1F000000), spreadRadius: 0.5),
      BoxShadow(color: Color(0x24000000), offset: Offset(0, 10), blurRadius: 30),
    ],
    shadowDialog: [
      BoxShadow(color: Color(0x40000000), spreadRadius: 0.5),
      BoxShadow(color: Color(0x59000000), offset: Offset(0, 22), blurRadius: 60),
    ],
  );

  @override
  MamColors copyWith() => this;

  @override
  MamColors lerp(covariant MamColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return MamColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      surface0: c(surface0, other.surface0),
      surface1: c(surface1, other.surface1),
      surface2: c(surface2, other.surface2),
      surface3: c(surface3, other.surface3),
      surface4: c(surface4, other.surface4),
      surfaceSel: c(surfaceSel, other.surfaceSel),
      fg: c(fg, other.fg),
      fgMuted: c(fgMuted, other.fgMuted),
      fgFaint: c(fgFaint, other.fgFaint),
      accent: c(accent, other.accent),
      line: c(line, other.line),
      lineStrong: c(lineStrong, other.lineStrong),
      controlBg: c(controlBg, other.controlBg),
      controlFg: c(controlFg, other.controlFg),
      controlHover: c(controlHover, other.controlHover),
      primary: c(primary, other.primary),
      primaryFg: c(primaryFg, other.primaryFg),
      mediaBg: c(mediaBg, other.mediaBg),
      stage: c(stage, other.stage),
      cardBg: c(cardBg, other.cardBg),
      cardHover: c(cardHover, other.cardHover),
      hit: c(hit, other.hit),
      hitFg: c(hitFg, other.hitFg),
      typeVideo: c(typeVideo, other.typeVideo),
      typeImage: c(typeImage, other.typeImage),
      typeAudio: c(typeAudio, other.typeAudio),
      typeDoc: c(typeDoc, other.typeDoc),
      typeCg: c(typeCg, other.typeCg),
      typeCaption: c(typeCaption, other.typeCaption),
      onair: c(onair, other.onair),
      onairBg: c(onairBg, other.onairBg),
      cued: c(cued, other.cued),
      cuedBg: c(cuedBg, other.cuedBg),
      ready: c(ready, other.ready),
      readyBg: c(readyBg, other.readyBg),
      info: c(info, other.info),
      warn: c(warn, other.warn),
      danger: c(danger, other.danger),
      material: c(material, other.material),
      sidebar: c(sidebar, other.sidebar),
      toolbar: c(toolbar, other.toolbar),
      field: c(field, other.field),
      seg: c(seg, other.seg),
      segOn: c(segOn, other.segOn),
      hairline: c(hairline, other.hairline),
      controlEdge: t < 0.5 ? controlEdge : other.controlEdge,
      shadowPop: t < 0.5 ? shadowPop : other.shadowPop,
      shadowDialog: t < 0.5 ? shadowDialog : other.shadowDialog,
    );
  }
}

extension MamColorsContext on BuildContext {
  /// The v4 colour tokens of the current theme.
  MamColors get mam => MamColors.of(this);
}
