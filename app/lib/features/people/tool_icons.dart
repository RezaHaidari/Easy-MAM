import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// lucide-react icons that the vendored Lucide font lacks, drawn from their SVG source on the
/// 24-unit grid (ISC license, see assets/fonts/Lucide-LICENSE.txt).
enum ToolGlyph {
  userRoundSearch(['circle 10 8 5', 'M2 21a8 8 0 0 1 10.434-7.62', 'circle 18 18 3', 'm22 22-1.9-1.9']),
  usersRound([
    'M18 21a8 8 0 0 0-16 0',
    'circle 10 8 5',
    'M22 20c0-3.37-2-6.5-4-8a5 5 0 0 0-.45-8.3',
  ]),
  userRound(['circle 12 8 5', 'M20 21a8 8 0 0 0-16 0']);

  const ToolGlyph(this.parts);
  final List<String> parts;
}

class ToolIcon extends StatelessWidget {
  const ToolIcon(this.glyph, {super.key, this.size, this.color});

  final ToolGlyph glyph;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    return SizedBox.square(
      dimension: s,
      child: CustomPaint(painter: _Painter(glyph, color ?? theme.color ?? const Color(0xFF000000))),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.glyph, this.color);
  final ToolGlyph glyph;
  final Color color;
  static final _cache = <ToolGlyph, List<Path>>{};

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final p in _cache.putIfAbsent(glyph, () => [for (final d in glyph.parts) _parse(d)])) {
      canvas.drawPath(p, line);
    }
  }

  @override
  bool shouldRepaint(_Painter old) => old.glyph != glyph || old.color != color;
}

Path _parse(String d) {
  final w = d.split(' ');
  if (w.first == 'circle') {
    return Path()
      ..addOval(Rect.fromCircle(center: Offset(double.parse(w[1]), double.parse(w[2])), radius: double.parse(w[3])));
  }
  final path = Path();
  final tokens = RegExp(r'[MmLlHhVvCcAaZz]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d).map((m) => m[0]!).toList();
  var i = 0;
  var cmd = 'M';
  var x = 0.0, y = 0.0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp('[A-Za-z]').hasMatch(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    switch (cmd.toUpperCase()) {
      case 'M':
        x = (rel ? x : 0) + next();
        y = (rel ? y : 0) + next();
        path.moveTo(x, y);
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = (rel ? x : 0) + next();
        y = (rel ? y : 0) + next();
        path.lineTo(x, y);
      case 'C':
        final v = [for (var k = 0; k < 6; k++) next()];
        final (ox, oy) = rel ? (x, y) : (0.0, 0.0);
        path.cubicTo(v[0] + ox, v[1] + oy, v[2] + ox, v[3] + oy, v[4] + ox, v[5] + oy);
        x = v[4] + ox;
        y = v[5] + oy;
      case 'A':
        final rx = next(), ry = next(), rot = next(), large = next(), sweep = next();
        x = (rel ? x : 0) + next();
        y = (rel ? y : 0) + next();
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: rot * math.pi / 180,
          largeArc: large != 0,
          clockwise: sweep != 0,
        );
      case 'Z':
        path.close();
      default:
        i++;
    }
  }
  return path;
}
