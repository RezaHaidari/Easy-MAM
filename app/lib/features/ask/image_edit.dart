import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show consolidateHttpClientResponseBytes;
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import 'logic/command.dart';

/// Whether an edit changes the light or colour.
bool adjusts(ImageEdit e) =>
    (e.brightness ?? 0) != 0 || (e.contrast ?? 0) != 0 || (e.saturation ?? 0) != 0 || (e.grayscale ?? false);

/// The CSS filter the web applies (`brightness(b) contrast(c) saturate(s)`), as a colour matrix.
ColorFilter? editFilter(ImageEdit e) {
  if (!adjusts(e)) return null;
  final b = 1 + (e.brightness ?? 0) / 100;
  final c = 1 + (e.contrast ?? 0) / 100;
  final s = (e.grayscale ?? false) ? 0.0 : 1 + (e.saturation ?? 0) / 100;
  // Saturation (the CSS / SVG feColorMatrix "saturate" values).
  final sat = <double>[
    0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0, //
    0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0, //
    0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0, //
    0, 0, 0, 1, 0,
  ];
  // Brightness then contrast: v' = ((v · b) − 0.5) · c + 0.5 (in 0–255 units for the offset).
  final offset = (0.5 - 0.5 * c) * 255;
  final scale = b * c;
  final out = List<double>.filled(20, 0);
  for (var row = 0; row < 4; row++) {
    for (var col = 0; col < 5; col++) {
      final v = sat[row * 5 + col];
      out[row * 5 + col] = row < 3 ? (col < 4 ? v * scale : v * scale + offset) : v;
    }
  }
  for (var row = 0; row < 3; row++) {
    out[row * 5 + 4] = offset;
  }
  return ColorFilter.matrix(out);
}

/// "16:9" as a ratio; null when uncropped.
double? aspectRatioOf(String? aspect) {
  final m = RegExp(r'^(\d+):(\d+)$').firstMatch(aspect ?? '');
  return m == null ? null : int.parse(m[1]!) / int.parse(m[2]!);
}

/// The largest centred rectangle of [ratio] inside a [w]×[h] picture.
Rect cropFor(double w, double h, double? ratio) {
  if (ratio == null) return Rect.fromLTWH(0, 0, w, h);
  final fw = w / h > ratio ? h * ratio : w;
  final fh = w / h > ratio ? h : w / ratio;
  return Rect.fromLTWH((w - fw) / 2, (h - fh) / 2, fw, fh);
}

/// The full-size picture of an image asset (its proxy, else its thumbnail).
String? imageSource(CloudAsset a) => a.proxyUrl ?? a.thumbnailUrl;

/// Renders [edit] on [image] at full size: turned, mirrored, cropped to the shape, light and
/// colour applied. PNG bytes.
Future<Uint8List> renderEdited(ui.Image image, ImageEdit edit) async {
  final turns = edit.turns ?? 0;
  final turned = turns.isOdd;
  final w = (turned ? image.height : image.width).toDouble();
  final h = (turned ? image.width : image.height).toDouble();
  final crop = cropFor(w, h, aspectRatioOf(edit.aspect));
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, crop.width, crop.height));
  canvas
    ..translate(-crop.left, -crop.top)
    ..translate(w / 2, h / 2)
    ..rotate(turns * math.pi / 2)
    ..scale((edit.flipH ?? false) ? -1 : 1, (edit.flipV ?? false) ? -1 : 1);
  final paint = Paint()..filterQuality = FilterQuality.high;
  final filter = editFilter(edit);
  if (filter != null) paint.colorFilter = filter;
  canvas.drawImage(image, Offset(-image.width / 2, -image.height / 2), paint);
  final out = await recorder.endRecording().toImage(crop.width.round(), crop.height.round());
  final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
  out.dispose();
  if (bytes == null) throw StateError('The picture could not be saved.');
  return bytes.buffer.asUint8List();
}

/// Downloads [asset]'s picture, renders [edit] and writes the copy to a temporary file named
/// like the original ("Final (edited).png"); its path.
Future<String> editedCopyFile(CloudClient client, CloudAsset asset, ImageEdit edit) async {
  final source = imageSource(asset);
  if (source == null) throw StateError('This picture has no file to edit.');
  final url = client.absolute(source);
  final request = await HttpClient().getUrl(Uri.parse(url));
  client.mediaHeaders(url).forEach(request.headers.set);
  final response = await request.close();
  if (response.statusCode >= 400) throw StateError('The picture could not be loaded (${response.statusCode}).');
  final bytes = await consolidateHttpClientResponseBytes(response);
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final png = await renderEdited(frame.image, edit);
  frame.image.dispose();
  final dir = await getTemporaryDirectory();
  final base = p.basenameWithoutExtension(asset.name).trim();
  final file = File(p.join(dir.path, 'ask-edits', '${base.isEmpty ? 'picture' : base} (edited).png'));
  await file.parent.create(recursive: true);
  await file.writeAsBytes(png);
  return file.path;
}
