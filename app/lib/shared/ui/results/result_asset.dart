import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../shared/ui/strings.dart';

import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../color_labels.dart';
import '../lucide_icons.dart';
import 'asset_card.dart' show AssetTone, resolutionClass;
import 'workspace.dart';

/// What an asset is (the web's `AssetType`, as `typeMeta` groups it).
enum ResultKind { video, image, audio, document, graphics, subtitle, captions, file }

/// An asset as a result view shows it, whatever it comes from (the cloud, the device): the
/// facts of the web's cards, list columns, preview and quick look.
class ResultAsset {
  const ResultAsset({
    required this.key,
    required this.id,
    required this.name,
    required this.kind,
    required this.picture,
    this.mediaId = '',
    this.width = 0,
    this.height = 0,
    this.fps = 0,
    this.channels = 0,
    this.durationSec = 0,
    this.extension = '',
    this.format = '',
    this.size = 0,
    this.created,
    this.createdBy = '',
    this.updated,
    this.updatedBy = '',
    this.description = '',
    this.bitrate = 0,
    this.aspect = '',
    this.tone = AssetTone.neutral,
    this.toneLabel = '',
    this.flags = const [],
    this.favorite = false,
    this.shortcut = false,
    this.archived = false,
    this.progress,
    this.label,
    this.rating,
  });

  /// Unique among the items of a view.
  final String key;

  /// The server's number for it (0 for an item that only lives on this device).
  final int id;

  /// The media ID people know it by (the server's `id`, or the number).
  final String mediaId;
  final String name;
  final ResultKind kind;

  /// The thumbnail drawn to [fit] (contain on cards, cover on the photo wall) at about
  /// [width] logical pixels.
  final Widget Function(BoxFit fit, double width) picture;
  final int width;
  final int height;

  /// Frames per second (0: unknown).
  final double fps;
  final int channels;
  final double durationSec;
  final String extension;

  /// The wrapper as the server names it (MPEG-4, QuickTime …).
  final String format;
  final int size;
  final DateTime? created;
  final String createdBy;
  final DateTime? updated;
  final String updatedBy;
  final String description;

  /// Bits per second.
  final int bitrate;
  final String aspect;
  final AssetTone tone;
  final String toneLabel;

  /// P / T / F: green when ready, red when missing.
  final List<({String letter, String label, bool ok})> flags;
  final bool favorite;
  final bool shortcut;
  final bool archived;

  /// The bar of the file being worked on (null: none; NaN: unknown how far).
  final double? progress;

  /// Its colour label (Finder-like marks kept per project).
  final ColorLabel? label;

  /// Stars out of five (the metadata field "Rating"); null: not rated.
  final int? rating;

  bool get playable => kind == ResultKind.video || kind == ResultKind.audio;
  String get dimensions => width > 0 && height > 0 ? '$width×$height' : '';
  String get resolution => resolutionClass(width, height);

  /// Width ÷ height for the photo wall (the type's usual shape when unknown).
  double get ratio {
    final r = width > 0 && height > 0 ? width / height : (kind == ResultKind.image ? 3 / 2 : 16 / 9);
    return r.clamp(0.45, 3.2).toDouble();
  }

  /// MP4, JPG … (the extension in capitals).
  String get kindLabel {
    final e = extension.isNotEmpty ? extension : format;
    return e.replaceFirst('.', '').toUpperCase();
  }

  /// What a broadcaster checks at a glance, under the name (the web's `cardFacts`).
  List<String> get facts {
    final rate = fps > 0 ? '${fpsLabel(fps)}p' : '';
    final audio = channels > 0 ? '$channels ch' : '';
    final bytes = size > 0 ? formatBytes(size) : '';
    return switch (kind) {
      ResultKind.video => [dimensions, rate, audio, kindLabel],
      ResultKind.image => [dimensions, kindLabel],
      ResultKind.audio => [audio, kindLabel, bytes],
      _ => [kindLabel, bytes],
    }.where((s) => s.isNotEmpty).toList();
  }
}

/// The label, icon and colour of a kind (the web's `TYPE_META`).
({String label, IconData icon, Color Function(MamColors) color}) kindMeta(ResultKind k) => switch (k) {
  ResultKind.video => (label: tr.libVideo, icon: LucideIcons.film, color: (c) => c.typeVideo),
  ResultKind.image => (label: tr.libImage, icon: LucideIcons.image, color: (c) => c.typeImage),
  ResultKind.audio => (label: tr.libAudio, icon: LucideIcons.music, color: (c) => c.typeAudio),
  ResultKind.document => (label: tr.libDocument, icon: LucideIcons.fileText, color: (c) => c.typeDoc),
  ResultKind.graphics => (label: tr.libGraphics, icon: LucideIcons.layers, color: (c) => c.typeCg),
  ResultKind.subtitle => (label: tr.libSubtitle, icon: LucideIcons.subtitles, color: (c) => c.typeCaption),
  ResultKind.captions => (label: tr.libCaptions, icon: LucideIcons.subtitles, color: (c) => c.typeCaption),
  ResultKind.file => (label: tr.libFile, icon: LucideIcons.file, color: (c) => c.fgFaint),
};

/// The index of [k]'s group in `typeGroups` (video, photos, audio, documents, graphics,
/// captions, other files).
int kindGroup(ResultKind k) => switch (k) {
  ResultKind.video => 0,
  ResultKind.image => 1,
  ResultKind.audio => 2,
  ResultKind.document => 3,
  ResultKind.graphics => 4,
  ResultKind.subtitle || ResultKind.captions => 5,
  ResultKind.file => 6,
};

ResultKind resultKindOf(String type) => switch (type) {
  'Video' => ResultKind.video,
  'Image' => ResultKind.image,
  'Audio' => ResultKind.audio,
  'Document' => ResultKind.document,
  'CG_Item' || 'VGX' || 'VMY' => ResultKind.graphics,
  'Subtitle' => ResultKind.subtitle,
  'Closed_Caption' => ResultKind.captions,
  _ => ResultKind.file,
};

Color toneColor(MamColors c, AssetTone tone) => switch (tone) {
  AssetTone.ready => c.ready,
  AssetTone.cued => c.cued,
  AssetTone.danger => c.danger,
  AssetTone.info => c.info,
  AssetTone.neutral => c.fgFaint,
};

const _commonRates = [23.976, 24, 25, 29.97, 30, 47.952, 48, 50, 59.94, 60, 100, 119.88, 120];

/// "25", "29.97" (the web's `fpsLabel`).
String fpsLabel(double fps) {
  if (fps <= 0 || !fps.isFinite) return '';
  final near = _commonRates.where((r) => (r - fps).abs() < 0.01).firstOrNull?.toDouble();
  final v = near ?? fps;
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  final digits = (v * 100) == (v * 100).roundToDouble() ? 2 : 3;
  return v.toStringAsFixed(digits).replaceFirst(RegExp(r'0+$'), '');
}

/// `m:ss` or `h:mm:ss` (the web's `shortDuration`); '' when none.
String shortDuration(double seconds) {
  if (seconds <= 0 || !seconds.isFinite) return '';
  final total = seconds.round();
  final h = total ~/ 3600, m = total % 3600 ~/ 60, s = total % 60;
  String two(int v) => '$v'.padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// SMPTE timecode of a length or position (the web's `msToTimecode`), 25 fps when unknown.
String smpte(double seconds, double fps) => timecode(seconds, fps > 0 ? fps : 25);

/// "12s ago", "5m ago", "3h ago", "4d ago" (the web's `relativeAge`).
String relativeAge(DateTime? t, {DateTime? now}) {
  if (t == null) return '—';
  final s = math.max(0, (now ?? DateTime.now()).difference(t).inSeconds);
  if (s < 60) return '${s}s ago';
  if (s < 3600) return '${s ~/ 60}m ago';
  if (s < 86400) return '${s ~/ 3600}h ago';
  return '${s ~/ 86400}d ago';
}

/// "2026-11-09 14:05" (the web's `formatDateTime` without seconds).
String formatDateTime(DateTime? t, {bool seconds = false}) {
  if (t == null) return '—';
  final d = t.toLocal();
  String two(int v) => '$v'.padLeft(2, '0');
  final time = '${two(d.hour)}:${two(d.minute)}${seconds ? ':${two(d.second)}' : ''}';
  return '${d.year}-${two(d.month)}-${two(d.day)} $time';
}

/// "12.50 Mb/s", "320 kb/s" (the web's `formatBitrate`).
String formatBitrate(int bps) {
  if (bps <= 0) return '—';
  if (bps >= 1e6) return '${(bps / 1e6).toStringAsFixed(2)} Mb/s';
  if (bps >= 1e3) return '${(bps / 1e3).round()} kb/s';
  return '$bps b/s';
}

/// [items] in [sort] order (the web's `sortAssets`); relevance keeps the given order.
List<T> sortResults<T>(List<T> items, ResultsSort sort, ResultAsset Function(T) view) {
  if (sort == ResultsSort.relevance) return items;
  final list = [...items];
  int time(T x) => view(x).created?.millisecondsSinceEpoch ?? 0;
  int byName(T a, T b) => _natural(view(a).name, view(b).name);
  final compare = switch (sort) {
    ResultsSort.newest => (T a, T b) => time(b) - time(a),
    ResultsSort.oldest => (T a, T b) => time(a) - time(b),
    ResultsSort.name => byName,
    ResultsSort.nameDesc => (T a, T b) => byName(b, a),
    ResultsSort.longest => (T a, T b) => view(b).durationSec.compareTo(view(a).durationSec),
    ResultsSort.shortest => (T a, T b) => view(a).durationSec.compareTo(view(b).durationSec),
    ResultsSort.largest => (T a, T b) => view(b).size - view(a).size,
    ResultsSort.relevance => (T a, T b) => 0,
  };
  return list..sort(compare);
}

/// Case-insensitive comparison with numbers in order ("clip2" before "clip10"), as
/// `Intl.Collator(numeric: true)` sorts.
int _natural(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final x = re.allMatches(a.toLowerCase()).toList();
  final y = re.allMatches(b.toLowerCase()).toList();
  for (var i = 0; i < math.min(x.length, y.length); i++) {
    final p = x[i][0]!, q = y[i][0]!;
    final np = int.tryParse(p), nq = int.tryParse(q);
    final c = np != null && nq != null ? np.compareTo(nq) : p.compareTo(q);
    if (c != 0) return c;
  }
  return x.length - y.length;
}
