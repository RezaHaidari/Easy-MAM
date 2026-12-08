import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/ui.dart' show promptText;
import '../ask/logic/names.dart' show plainClipName, sourceTitle;
import 'cloud_account.dart';
import 'cloud_clipboard.dart' show refreshCloudFrom;

/// An export started in this run of the app (the Activity page's Exports tab).
class TrackedExport {
  const TrackedExport({required this.job, required this.label, required this.asAsset, this.savedAssetId, this.error});

  final CloudExport job;
  final String label;

  /// Saved as a new asset (otherwise a file download).
  final bool asAsset;
  final int? savedAssetId;
  final String? error;

  TrackedExport copyWith({CloudExport? job, int? savedAssetId, String? error}) => TrackedExport(
    job: job ?? this.job,
    label: label,
    asAsset: asAsset,
    savedAssetId: savedAssetId ?? this.savedAssetId,
    error: error ?? this.error,
  );
}

final cloudExportsProvider = NotifierProvider<CloudExports, List<TrackedExport>>(CloudExports.new);

/// The exports of this run, newest first.
class CloudExports extends Notifier<List<TrackedExport>> {
  @override
  List<TrackedExport> build() => const [];

  void put(TrackedExport e) => state = [e, ...state.where((x) => x.job.id != e.job.id)];

  void update(int id, TrackedExport Function(TrackedExport e) change) =>
      state = [for (final e in state) e.job.id == id ? change(e) : e];

  void dismiss(int id) => state = [
    for (final e in state)
      if (e.job.id != id) e,
  ];

  /// Reads [id]'s status again.
  Future<void> refresh(int id) async {
    final e = state.where((x) => x.job.id == id).firstOrNull;
    if (e == null) return;
    final job = await ref.read(cloudApiProvider).exportStatus(e.job);
    update(id, (x) => x.copyWith(job: job));
  }
}

/// Renders a trim on the server (an export job) and, once done, downloads the file or saves
/// it as a new asset next to its source, named after the source ("Trump Warns Iran – Q&A"; a
/// new asset's name is asked first). Progress is told in toasts; the job goes on while the
/// user does other things.
Future<void> exportTrim(
  BuildContext context,
  WidgetRef ref, {
  required int assetId,
  required CloudMark mark,
  required bool asAsset,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final api = ref.read(cloudApiProvider);
  String? source;
  try {
    source = (await api.asset(assetId)).name;
  } on CloudException {
    source = null;
  }
  final own = mark.name.trim();
  var name = switch (source) {
    null => own.isEmpty ? 'Trim ${mark.id}' : own,
    final s when own.isEmpty => plainClipName(s, mark.start, mark.end),
    final s => '${sourceTitle(s)} – $own',
  };
  if (asAsset) {
    if (!context.mounted) return;
    final asked = await promptText(
      context,
      title: l10n.markExportAsset,
      label: l10n.markName,
      initial: name,
      confirmLabel: l10n.export,
    );
    if (asked == null || asked.trim().isEmpty) return;
    name = asked.trim();
  }
  void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
  final exports = ref.read(cloudExportsProvider.notifier);
  int? jobId;
  try {
    var job = await api.startExport(assetId, mark.start, mark.end, fileName: '$name.mp4');
    jobId = job.id;
    exports.put(TrackedExport(job: job, label: name, asAsset: asAsset));
    say(l10n.exportStarted(name));
    final deadline = DateTime.now().add(const Duration(minutes: 30));
    while (!job.finished && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(seconds: 2));
      job = await api.exportStatus(job);
      exports.update(job.id, (e) => e.copyWith(job: job));
    }
    if (!job.completed) {
      say(l10n.exportFailed(job.error ?? job.status));
      return;
    }
    if (asAsset) {
      final saved = await api.exportAsAsset(job, name);
      exports.update(job.id, (e) => e.copyWith(savedAssetId: saved));
      if (context.mounted) refreshCloudFrom(ref);
      say(l10n.exportReady(name));
    } else {
      final url = await api.exportDownloadUrl(job);
      say(l10n.exportReady(name));
      if (url.isNotEmpty) await launchUrl(Uri.parse(url));
    }
  } on CloudException catch (e) {
    if (jobId != null) exports.update(jobId, (x) => x.copyWith(error: e.message));
    say(l10n.exportFailed(e.message));
  }
}
