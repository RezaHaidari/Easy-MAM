import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../../core/json.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import 'image_transform.dart';

/// Where an edited picture goes: next to the original (`copy`), or into its collection.
enum SaveMode { copy, collection }

/// Reads and decodes a picture: the original file, or the preview copy ([preview]).
Future<ui.Image> decodePicture(CloudApi api, CloudAsset asset, {bool preview = false}) async {
  final client = api.client;
  final String url;
  if (preview) {
    final raw = asset.proxyUrl ?? asset.thumbnailUrl;
    if (raw == null) throw const CloudException('This picture has no preview copy.');
    url = client.absolute(raw);
  } else {
    url = (await api.downloadLink(asset.id)).$1;
  }
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/edit-${asset.id}-${DateTime.now().microsecondsSinceEpoch}');
  try {
    await client.download(url, file);
    final bytes = await file.readAsBytes();
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      return (await codec.getNextFrame()).image;
    } on Object {
      throw const CloudException('This picture\'s format cannot be opened here.');
    }
  } finally {
    unawaited(file.delete().catchError((Object _) => file));
  }
}

/// Paints the edited picture into [canvas]: [scale] 1 renders the crop at full resolution (the
/// saved file), less a preview. With [withCrop] false the whole turned picture is drawn (the
/// editor shows the crop as a frame over it).
void paintEdited(Canvas canvas, ui.Image image, Edits e, {double scale = 1, bool withCrop = true}) {
  final src = (w: image.width, h: image.height);
  final o = orientedSize(src.w, src.h, e.rotate);
  final c = withCrop ? cropPixels(e, src) : (x: 0, y: 0, w: o.w, h: o.h);
  canvas
    ..save()
    ..scale(scale)
    ..translate(-c.x.toDouble(), -c.y.toDouble())
    // Into the turned frame's centre, mirror on screen axes, then turn the source.
    ..translate(o.w / 2, o.h / 2)
    ..scale(e.flipH ? -1 : 1, e.flipV ? -1 : 1)
    ..rotate(e.rotate * math.pi / 180);
  final paint = Paint()..filterQuality = FilterQuality.high;
  if (!isNeutral(e.adjust)) paint.colorFilter = ColorFilter.matrix(adjustMatrix(e.adjust!));
  canvas
    ..drawImage(image, Offset(-src.w / 2, -src.h / 2), paint)
    ..restore();
}

/// Largest picture the editor renders (as the browser's canvas limit).
const maxPixels = 268000000;

/// Renders the edits at full resolution into a new file's bytes (the original is not touched).
Future<({Uint8List bytes, String name, String type})> renderEdited(ui.Image image, Edits e, CloudAsset asset) async {
  final c = cropPixels(e, (w: image.width, h: image.height));
  if (c.w * c.h > maxPixels || c.w > 32767 || c.h > 32767) {
    throw CloudException('This picture is too large to edit here (${c.w} × ${c.h} px). Crop it smaller first.');
  }
  final out = outputFor(asset.name, asset.extension);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  // JPEG has no transparency: a white background instead of black.
  if (out.type == 'image/jpeg') {
    canvas.drawRect(Rect.fromLTWH(0, 0, c.w.toDouble(), c.h.toDouble()), Paint()..color = const Color(0xFFFFFFFF));
  }
  paintEdited(canvas, image, e);
  final rendered = await recorder.endRecording().toImage(c.w, c.h);
  try {
    if (out.type == 'image/png') {
      final png = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw const CloudException('The picture could not be saved.');
      return (bytes: png.buffer.asUint8List(), name: out.name, type: out.type);
    }
    final rgba = await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (rgba == null) throw const CloudException('The picture could not be saved.');
    final pixels = img.Image.fromBytes(
      width: c.w,
      height: c.h,
      bytes: rgba.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return (bytes: img.encodeJpg(pixels, quality: 92), name: out.name, type: out.type);
  } finally {
    rendered.dispose();
  }
}

/// Uploads [bytes] as a new asset next to [asset] (same folder) or into its collection, and
/// waits for the server to accept it; returns the new asset's id when the server tells it.
Future<int?> uploadEdited(CloudApi api, Uint8List bytes, String name, String type, CloudAsset asset, SaveMode mode) async {
  final client = api.client;
  final data = asJsonMap(
    await client.post(
      'FileUpload/direct-upload',
      body: {
        'fileName': name,
        'sizeBytes': bytes.length,
        'contentType': type,
        if (mode == SaveMode.collection) 'idCollection': asset.id else 'idParentBin': asset.binId ?? 0,
        'assetName': name,
        'existingFileAction': 0,
        'maxThumbnailCount': 40,
        'minTimeDiffBetweenThumbnails': 10,
      },
    ),
  );
  final partSize = (data['partSizeBytes'] as num?)?.toInt() ?? 0;
  final partCount = (data['partCount'] as num?)?.toInt() ?? 0;
  final sessionId = '${data['sessionId'] ?? ''}';
  final mode2 = data['uploadMode'] as String? ?? 'Presigned';
  if (sessionId.isEmpty || partSize <= 0 || partCount <= 0) {
    throw const CloudException('The server returned an upload plan this app cannot use.');
  }
  final plan = UploadPlan(
    sessionId: sessionId,
    operationId: '${data['operationId'] ?? ''}',
    partSize: partSize,
    partCount: partCount,
    expiresAt: DateTime.now().add(const Duration(hours: 1)),
    mode: mode2,
    partTemplate: data['partContentEndpointTemplate'] as String?,
  );
  final tags = <String>[];
  for (var part = 1; part <= partCount; part++) {
    final start = (part - 1) * partSize;
    tags.add(await api.uploadPart(plan, part, Uint8List.sublistView(bytes, start, math.min(bytes.length, start + partSize))));
  }
  await api.completeUpload(sessionId, tags);
  if (plan.operationId.isEmpty) return null;
  var wait = const Duration(seconds: 1);
  for (var i = 0; i < 60; i++) {
    final check = await api.uploadCheck(plan.operationId);
    if (check.done) return check.assetId;
    if (check.failed) throw CloudException(check.errorDetail ?? 'The server could not accept the edited picture.');
    await Future<void>.delayed(wait);
    if (wait < const Duration(seconds: 6)) wait *= 2;
  }
  return null;
}

/// Tags (missing ones) and filled metadata fields from one asset onto another.
Future<void> copyTagsAndMetadata(CloudApi api, int from, int to) async {
  final tags = await api.tags(from), existing = await api.tags(to);
  final have = {for (final t in existing) t.value.toLowerCase()};
  for (final t in tags) {
    if (!have.contains(t.value.toLowerCase())) await api.addTag(to, t.value);
  }
  final src = await api.metadata(from), dst = await api.metadata(to);
  bool filled(String v) => v.trim().isNotEmpty;
  for (final page in dst) {
    if (!page.canEdit) continue;
    final s = src.where((p) => p.id == page.id).firstOrNull;
    if (s == null || !s.fields.any((f) => filled(f.value))) continue;
    final values = <String, String>{
      for (final f in page.fields)
        if (s.fields.where((x) => x.relationId == f.relationId).firstOrNull case final v? when filled(v.value))
          f.metadataId: v.value,
    };
    await api.saveMetadata(to, page, values);
  }
}
