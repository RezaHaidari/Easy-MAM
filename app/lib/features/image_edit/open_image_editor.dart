import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../data/cloud/cloud_models.dart';

/// Image files the editor can open (the web's `isEditableImage`).
bool isEditableImage(CloudAsset asset) =>
    asset.kind == CloudMediaKind.image && asset.ready && const {'JPG', 'JPEG', 'PNG', 'WEBP', 'GIF', 'BMP', 'TIF', 'TIFF', 'HEIC', 'AVIF'}.contains(asset.format);

/// Opens the image editor on [asset] (the asset page's Edit button).
// TODO(ws4): the image editor; this stub only says it is not there yet.
Future<void> openImageEditor(BuildContext context, CloudAsset asset) async {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.assetImageEditorSoon)));
}
