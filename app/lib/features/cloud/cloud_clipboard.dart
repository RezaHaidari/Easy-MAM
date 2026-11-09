import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../shared/ui/ui.dart';
import 'cloud_account.dart';
import 'cloud_drive.dart';
import 'cloud_folder.dart';

/// Files and folders cut or copied in the cloud browser, waiting to be pasted.
class CloudClipboardState {
  const CloudClipboardState({this.assets = const [], this.bins = const [], this.cut = false, this.names = const []});

  final List<int> assets;
  final List<int> bins;
  final bool cut;

  /// The names of what is held (for "Paste “clip.mp4”").
  final List<String> names;

  /// What is held, as the web says it: the name of one item, or "3 items".
  String get label => count == 1 ? (names.firstOrNull ?? '1 item') : '$count items';

  int get count => assets.length + bins.length;
  bool get isEmpty => count == 0;
}

final cloudClipboardProvider = NotifierProvider<CloudClipboard, CloudClipboardState>(CloudClipboard.new);

class CloudClipboard extends Notifier<CloudClipboardState> {
  @override
  CloudClipboardState build() => const CloudClipboardState();

  void put({
    List<int> assets = const [],
    List<int> bins = const [],
    required bool cut,
    List<String> names = const [],
  }) => state = CloudClipboardState(assets: assets, bins: bins, cut: cut, names: names);

  void clear() => state = const CloudClipboardState();

  /// Moves (after Cut) or copies what is held into the folder [target] (0: the top).
  Future<int> paste(int target) async {
    final held = state;
    if (held.isEmpty) return 0;
    final api = ref.read(cloudApiProvider);
    if (held.cut) {
      if (held.assets.isNotEmpty) await api.moveAssets(held.assets, target);
      if (held.bins.isNotEmpty) await api.moveBins(held.bins, target);
      clear(); // a cut moves once
    } else {
      if (held.assets.isNotEmpty) await api.copyAssets(held.assets, target);
      if (held.bins.isNotEmpty) await api.copyBins(held.bins, target);
    }
    refreshCloud(ref);
    return held.count;
  }
}

/// Reads the cloud's folders and files again after a change (and tells Finder / Files).
void refreshCloud(Ref ref) {
  ref.invalidate(cloudFolderProvider);
  ref.invalidate(cloudBinsProvider);
  ref.read(cloudDriveProvider.notifier).changed();
}

/// [refreshCloud] from a widget.
void refreshCloudFrom(WidgetRef ref) {
  ref.invalidate(cloudFolderProvider);
  ref.invalidate(cloudBinsProvider);
  ref.read(cloudDriveProvider.notifier).changed();
}

/// The web's folder colours.
const folderColors = <(String, Color)>[
  ('#e5484d', Color(0xFFE5484D)),
  ('#f2a516', Color(0xFFF2A516)),
  ('#2fb35a', Color(0xFF2FB35A)),
  ('#14b8a6', Color(0xFF14B8A6)),
  ('#4c8dff', Color(0xFF4C8DFF)),
  ('#8e6cf0', Color(0xFF8E6CF0)),
  ('#e058a8', Color(0xFFE058A8)),
  ('#8b95a3', Color(0xFF8B95A3)),
];

/// Asks for a folder colour: `#rrggbb`, '' for none, or null when dismissed.
Future<String?> pickFolderColor(BuildContext context, {String? current}) => showMamDialog<String>(
  context,
  builder: (dialog) {
    final l10n = dialog.l10n;
    final c = dialog.mam;
    Widget swatch(String value, Color? color) => Tooltip(
      message: color == null ? l10n.cloudColorNone : value,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => Navigator.pop(dialog, value),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color ?? Colors.transparent,
            shape: BoxShape.circle,
            border: Border.all(
              color: current == value || (color == null && (current ?? '').isEmpty) ? c.fg : c.lineStrong,
              width: current == value ? 2.5 : 1,
            ),
          ),
          child: color == null ? Icon(Icons.block_rounded, size: 16, color: c.fgFaint) : null,
        ),
      ),
    );
    return MamDialog(
      title: l10n.cloudColor,
      icon: LucideIcons.palette,
      body: Wrap(
        spacing: Gap.md,
        runSpacing: Gap.md,
        children: [swatch('', null), for (final (value, color) in folderColors) swatch(value, color)],
      ),
    );
  },
);

/// Asks which processing job to run on the server for files; null when dismissed.
Future<CloudJobType?> pickCloudJob(BuildContext context) => showMamDialog<CloudJobType>(
  context,
  builder: (dialog) {
    final l10n = dialog.l10n;
    String label(CloudJobType t) => switch (t) {
      CloudJobType.thumbnail => l10n.jobThumbnail,
      CloudJobType.proxy => l10n.jobProxy,
      CloudJobType.transcode => l10n.jobTranscode,
      CloudJobType.qualityCheck => l10n.jobQualityCheck,
      CloudJobType.visualIndex => l10n.jobVisualIndex,
      CloudJobType.speechToText => l10n.jobSpeechToText,
      CloudJobType.fingerprint => l10n.jobFingerprint,
    };
    return MamDialog(
      title: l10n.jobsProcessTitle,
      icon: LucideIcons.cpu,
      padBody: false,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // (Transcoding needs a preset: the web's Manage page sets those up.)
          for (final t in CloudJobType.values.where((t) => t != CloudJobType.transcode))
            ListTile(title: Text(label(t)), onTap: () => Navigator.pop(dialog, t)),
        ],
      ),
    );
  },
);

/// The label of a job type.
String cloudJobLabel(BuildContext context, CloudJobType? t, String fallback) {
  final l10n = context.l10n;
  return switch (t) {
    CloudJobType.thumbnail => l10n.jobThumbnail,
    CloudJobType.proxy => l10n.jobProxy,
    CloudJobType.transcode => l10n.jobTranscode,
    CloudJobType.qualityCheck => l10n.jobQualityCheck,
    CloudJobType.visualIndex => l10n.jobVisualIndex,
    CloudJobType.speechToText => l10n.jobSpeechToText,
    CloudJobType.fingerprint => l10n.jobFingerprint,
    null => fallback.replaceAll('_', ' '),
  };
}
