import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'logic/media.dart';

/// A small preview of a photo a request searched with (a PNG data URL, [size] px on its long
/// side), as the web's `makeThumb`. Videos and sounds have none here (the web takes a frame of a
/// video in the browser; the app keeps the sound icon for them).
Future<String?> makeThumb(String path, AskMediaKind kind, {int size = 160}) async {
  if (kind != AskMediaKind.image) return null;
  try {
    final bytes = await File(path).readAsBytes();
    final probe = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(probe);
    final w = descriptor.width;
    final h = descriptor.height;
    final scale = size / (w > h ? w : h);
    final codec = await descriptor.instantiateCodec(
      targetWidth: (w * scale).round().clamp(1, size),
      targetHeight: (h * scale).round().clamp(1, size),
    );
    final frame = await codec.getNextFrame();
    final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    descriptor.dispose();
    probe.dispose();
    if (png == null) return null;
    return 'data:image/png;base64,${base64Encode(png.buffer.asUint8List())}';
  } catch (_) {
    return null;
  }
}
