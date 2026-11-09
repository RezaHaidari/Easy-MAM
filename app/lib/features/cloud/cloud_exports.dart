import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import 'cloud_account.dart';
import 'cloud_clipboard.dart' show refreshCloudFrom;

/// Renders a trim on the server (an export job) and, once done, downloads the file or saves
/// it as a new asset next to its source. Progress is told in toasts; the job goes on while
/// the user does other things.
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
  final name = mark.name.trim().isEmpty ? 'Trim ${mark.id}' : mark.name.trim();
  void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
  try {
    var job = await api.startExport(assetId, mark.start, mark.end, fileName: '$name.mp4');
    say(l10n.exportStarted(name));
    final deadline = DateTime.now().add(const Duration(minutes: 30));
    while (!job.finished && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(seconds: 2));
      job = await api.exportStatus(job);
    }
    if (!job.completed) {
      say(l10n.exportFailed(job.error ?? job.status));
      return;
    }
    if (asAsset) {
      await api.exportAsAsset(job, name);
      if (context.mounted) refreshCloudFrom(ref);
      say(l10n.exportReady(name));
    } else {
      final url = await api.exportDownloadUrl(job);
      say(l10n.exportReady(name));
      if (url.isNotEmpty) await launchUrl(Uri.parse(url));
    }
  } on CloudException catch (e) {
    say(l10n.exportFailed(e.message));
  }
}
