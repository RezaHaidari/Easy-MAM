import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Colour of the n-th object (stable for an image).
Color objectColor(int index) => LabelPalette.of(index);

/// An object's mask, ready to draw: a tinted fill, its outline, and the raw bits
/// for hit-testing. Built once per object (decoding is off the UI's hot path).
class MaskArt {
  MaskArt._(this.bits, this.width, this.height, this.fill, this.edge, this.coverage);

  final Uint8List bits;
  final int width;
  final int height;

  /// Opaque object colour inside the mask, transparent outside (paint with opacity).
  final ui.Image fill;

  /// The mask's border, 1–2 px wide at mask resolution.
  final ui.Image edge;
  final double coverage;

  /// Whether the point (0..1 of the image) is inside the object.
  bool contains(double x, double y) {
    final px = (x * width).floor(), py = (y * height).floor();
    if (px < 0 || py < 0 || px >= width || py >= height) return false;
    return bits[py * width + px] != 0;
  }

  static Future<MaskArt> build(ObjectMask mask, Color color) async {
    final w = mask.width, h = mask.height;
    final bits = mask.decode();
    final fill = Uint8List(w * h * 4);
    final edge = Uint8List(w * h * 4);
    final r = (color.r * 255).round(), g = (color.g * 255).round(), b = (color.b * 255).round();
    var on = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        if (bits[i] == 0) continue;
        on++;
        fill[i * 4] = r;
        fill[i * 4 + 1] = g;
        fill[i * 4 + 2] = b;
        fill[i * 4 + 3] = 255;
        // Border: an inside pixel with an outside neighbour (or at the image edge).
        final border =
            x == 0 ||
            y == 0 ||
            x == w - 1 ||
            y == h - 1 ||
            bits[i - 1] == 0 ||
            bits[i + 1] == 0 ||
            bits[i - w] == 0 ||
            bits[i + w] == 0;
        if (border) {
          edge[i * 4] = 255;
          edge[i * 4 + 1] = 255;
          edge[i * 4 + 2] = 255;
          edge[i * 4 + 3] = 255;
        }
      }
    }
    final images = await Future.wait([_decode(fill, w, h), _decode(edge, w, h)]);
    return MaskArt._(bits, w, h, images[0], images[1], w * h == 0 ? 0 : on / (w * h));
  }

  static Future<ui.Image> _decode(Uint8List rgba, int w, int h) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  void dispose() {
    fill.dispose();
    edge.dispose();
  }
}

/// Draws the masks over the image: the selected objects in full colour with the rest
/// of the image dimmed (a spotlight), the hovered one outlined, or all of them.
class MaskPainter extends CustomPainter {
  MaskPainter({
    required this.objects,
    required this.arts,
    required this.selected,
    required this.hovered,
    required this.showAll,
    required this.opacity,
    required this.outlines,
    required this.labelStyle,
  });

  final List<Annotation> objects;
  final Map<String, MaskArt> arts;
  final Set<String> selected;
  final String? hovered;
  final bool showAll;
  final double opacity;
  final bool outlines;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final dst = Offset.zero & size;
    final paint = Paint()..filterQuality = FilterQuality.medium;

    // Spotlight: dim everything except the selected objects.
    if (selected.isNotEmpty) {
      canvas.saveLayer(dst, Paint());
      canvas.drawRect(dst, Paint()..color = Colors.black.withValues(alpha: 0.55));
      for (final a in objects) {
        final art = arts[a.id];
        if (art == null || !selected.contains(a.id)) continue;
        canvas.drawImageRect(art.fill, _src(art), dst, Paint()..blendMode = BlendMode.dstOut);
      }
      canvas.restore();
    }

    for (final a in objects) {
      final art = arts[a.id];
      final isSelected = selected.contains(a.id);
      final isHovered = a.id == hovered;
      if (!(isSelected || isHovered || showAll)) continue;
      if (art == null) {
        // Box only (no mask model): draw the rectangle.
        final r = a.region;
        if (r == null) continue;
        final rect = Rect.fromLTRB(
          r.left * size.width,
          r.top * size.height,
          r.right * size.width,
          r.bottom * size.height,
        );
        canvas.drawRect(
          rect,
          Paint()
            ..color = objectColor(objects.indexOf(a)).withValues(alpha: isSelected || isHovered ? 1 : 0.7)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        continue;
      }
      final fillAlpha = isSelected ? opacity * 0.6 : (isHovered ? opacity * 0.8 : opacity * 0.55);
      canvas.drawImageRect(art.fill, _src(art), dst, paint..color = Color.fromRGBO(255, 255, 255, fillAlpha));
      if (outlines || isSelected || isHovered) {
        canvas.drawImageRect(
          art.edge,
          _src(art),
          dst,
          paint..color = Colors.white.withValues(alpha: isSelected || isHovered ? 1.0 : 0.7),
        );
      }
    }

    // Label pills for the selected and hovered objects.
    for (final a in objects) {
      if (!(selected.contains(a.id) || a.id == hovered)) continue;
      final r = a.region;
      if (r == null) continue;
      final tp = TextPainter(
        text: TextSpan(text: a.label, style: labelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 260);
      var x = r.left * size.width;
      var y = r.top * size.height - tp.height - 8;
      if (y < 2) y = r.top * size.height + 4;
      x = x.clamp(2, (size.width - tp.width - 14).clamp(2, double.infinity)).toDouble();
      final pill = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, tp.width + 12, tp.height + 6), const Radius.circular(6));
      canvas.drawRRect(pill, Paint()..color = objectColor(objects.indexOf(a)));
      tp.paint(canvas, Offset(x + 6, y + 3));
    }
  }

  static Rect _src(MaskArt art) => Rect.fromLTWH(0, 0, art.width.toDouble(), art.height.toDouble());

  @override
  bool shouldRepaint(MaskPainter old) =>
      old.objects != objects ||
      old.arts.length != arts.length ||
      old.selected != selected ||
      old.hovered != hovered ||
      old.showAll != showAll ||
      old.opacity != opacity ||
      old.outlines != outlines;
}
