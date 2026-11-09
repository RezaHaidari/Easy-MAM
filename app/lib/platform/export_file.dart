import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app/l10n.dart';
import '../app/providers.dart';

/// Hands an exported file to the user: a save dialog on desktops, the share sheet on phones
/// and tablets (Save to Files, AirDrop, Mail…). [name] is the suggested file name.
Future<void> exportTextFile(BuildContext context, String name, String content) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final platform = ProviderScope.containerOf(context).read(platformServicesProvider);
  if (platform.isMobile) {
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'exports'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, name));
    await file.writeAsString(content);
    await platform.share([file.path], origin: origin);
    return;
  }
  final location = await getSaveLocation(suggestedName: name);
  if (location == null) return;
  await File(location.path).writeAsString(content);
  messenger.showSnackBar(SnackBar(content: Text(l10n.exportedTo(location.path))));
}

/// Hands [bytes] to the user as a file named [name] (a frame saved as PNG): a save dialog on
/// desktops, the share sheet on phones and tablets.
Future<void> saveBytesAs(BuildContext context, String name, List<int> bytes) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final platform = ProviderScope.containerOf(context).read(platformServicesProvider);
  if (platform.isMobile) {
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'exports'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes);
    await platform.share([file.path], origin: origin);
    return;
  }
  final location = await getSaveLocation(suggestedName: name);
  if (location == null) return;
  await File(location.path).writeAsBytes(bytes);
  messenger.showSnackBar(SnackBar(content: Text(l10n.exportedTo(location.path))));
}
