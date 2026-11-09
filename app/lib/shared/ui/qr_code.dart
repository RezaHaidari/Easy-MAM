import 'package:flutter/material.dart';

import '../../core/qr.dart';

/// A QR code of [value] (the web's `QrCode`): always dark on white, with a four-module quiet
/// zone, since scanners need the contrast in either theme.
class QrCodeView extends StatelessWidget {
  const QrCodeView({super.key, required this.value, required this.label, this.size = 136, this.radius = 10});

  final String value;
  final String label;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: label,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CustomPaint(size: Size.square(size), painter: _QrPainter(encodeQr(value))),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.matrix);
  final List<List<bool>> matrix;

  static const quiet = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final n = matrix.length + quiet * 2;
    final unit = size.width / n;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final dark = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var y = 0; y < matrix.length; y++) {
      final row = matrix[y];
      for (var x = 0; x < row.length; x++) {
        if (!row[x]) continue;
        var end = x;
        while (end + 1 < row.length && row[end + 1]) {
          end++;
        }
        canvas.drawRect(Rect.fromLTWH((x + quiet) * unit, (y + quiet) * unit, (end - x + 1) * unit, unit + 0.5), dark);
        x = end;
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.matrix != matrix;
}
