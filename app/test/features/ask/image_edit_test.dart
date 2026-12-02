import 'dart:ui' as ui;

import 'package:easy_mam/features/ask/image_edit.dart';
import 'package:easy_mam/features/ask/logic/command.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('crop shapes: the largest centred rectangle of the ratio', () {
    expect(aspectRatioOf('16:9'), closeTo(16 / 9, 1e-9));
    expect(aspectRatioOf(null), isNull);
    expect(aspectRatioOf('wide'), isNull);
    expect(cropFor(1920, 1080, 1), const Rect.fromLTWH(420, 0, 1080, 1080));
    expect(cropFor(1000, 2000, 16 / 9).width, 1000);
    expect(cropFor(800, 600, null), const Rect.fromLTWH(0, 0, 800, 600));
  });

  test('light and colour: none for a neutral edit, the CSS filter otherwise', () {
    expect(editFilter(const ImageEdit()), isNull);
    expect(editFilter(const ImageEdit(turns: 1)), isNull);
    expect(adjusts(const ImageEdit(grayscale: true)), isTrue);
    expect(editFilter(const ImageEdit(brightness: 20)), isA<ColorFilter>());
  });

  test('renders turned and cropped at full size', () async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 40, 20), Paint()..color = const Color(0xFFFF0000));
    final image = await recorder.endRecording().toImage(40, 20);
    final png = await renderEdited(image, const ImageEdit(turns: 1, aspect: '1:1'));
    final codec = await ui.instantiateImageCodec(png);
    final out = (await codec.getNextFrame()).image;
    // Turned a quarter: 20 × 40, then a square crop: 20 × 20.
    expect(out.width, 20);
    expect(out.height, 20);
  });
}
