import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Lucide icons the vendored font (0.257) lacks or draws differently from the web's
/// lucide-react, drawn from their SVG source on the 24-unit grid (ISC license, see
/// assets/fonts/Lucide-LICENSE.txt).
enum LucideGlyph {
  grid2x2(['M12 3v18', 'M3 12h18', 'rect 3 3 18 18 2']),
  images([
    'm22 11-1.296-1.296a2.4 2.4 0 0 0-3.408 0L11 16',
    'M4 8a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2',
    'dot 13 7 1',
    'rect 8 2 14 14 2',
  ]),
  rows3(['rect 3 3 18 18 2', 'M21 9H3', 'M21 15H3']),
  scanSearch([
    'M3 7V5a2 2 0 0 1 2-2h2',
    'M17 3h2a2 2 0 0 1 2 2v2',
    'M21 17v2a2 2 0 0 1-2 2h-2',
    'M7 21H5a2 2 0 0 1-2-2v-2',
    'circle 12 12 3',
    'm16 16-1.9-1.9',
  ]),
  captions(['rect 3 5 18 14 2', 'M7 15h4M15 15h2M7 11h2M13 11h4']),
  folderTree([
    'M20 10a1 1 0 0 0 1-1V6a1 1 0 0 0-1-1h-2.5a1 1 0 0 1-.8-.4l-.9-1.2A1 1 0 0 0 15 3h-2a1 1 0 0 0-1 1v5a1 1 0 0 0 1 1Z',
    'M20 21a1 1 0 0 0 1-1v-3a1 1 0 0 0-1-1h-2.9a1 1 0 0 1-.88-.55l-.42-.85a1 1 0 0 0-.92-.6H13a1 1 0 0 0-1 1v5a1 1 0 0 0 1 1Z',
    'M3 5a2 2 0 0 0 2 2h3',
    'M3 3v13a2 2 0 0 0 2 2h3',
  ]),

  /// The folder outline (filled faintly with [LucideIcon.fillOpacity]).
  folder([
    'M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z',
  ]);

  const LucideGlyph(this.parts);
  final List<String> parts;
}

/// A [LucideGlyph] at [size] in [color] (the icon theme's by default), with lucide's 2-unit
/// stroke (or [strokeWidth]) and an optional fill of the closed shapes at [fillOpacity].
class LucideIcon extends StatelessWidget {
  const LucideIcon(this.glyph, {super.key, this.size, this.color, this.strokeWidth = 2, this.fillOpacity = 0});

  final LucideGlyph glyph;
  final double? size;
  final Color? color;
  final double strokeWidth;
  final double fillOpacity;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    return SizedBox.square(
      dimension: s,
      child: CustomPaint(
        painter: _GlyphPainter(glyph, color ?? theme.color ?? const Color(0xFF000000), strokeWidth, fillOpacity),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color, this.stroke, this.fill);

  final LucideGlyph glyph;
  final Color color;
  final double stroke;
  final double fill;

  static final _cache = <LucideGlyph, List<(Path, bool)>>{};

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    canvas.scale(k);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final solid = Paint()..color = color;
    for (final (path, dot) in _cache.putIfAbsent(glyph, () => [for (final p in glyph.parts) _parse(p)])) {
      if (dot) {
        canvas.drawPath(path, solid);
        continue;
      }
      if (fill > 0) canvas.drawPath(path, Paint()..color = color.withValues(alpha: color.a * fill));
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color || old.stroke != stroke || old.fill != fill;
}

/// One part: `rect x y w h r`, `circle cx cy r`, `dot cx cy r` (filled), or SVG path data.
(Path, bool) _parse(String d) {
  final words = d.split(' ');
  double n(int i) => double.parse(words[i]);
  switch (words.first) {
    case 'rect':
      return (Path()..addRRect(RRect.fromLTRBR(n(1), n(2), n(1) + n(3), n(2) + n(4), Radius.circular(n(5)))), false);
    case 'circle' || 'dot':
      return (Path()..addOval(Rect.fromCircle(center: Offset(n(1), n(2)), radius: n(3))), words.first == 'dot');
  }
  return (_svgPath(d), false);
}

/// SVG path data (M L H V C A Z, absolute and relative).
Path _svgPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[MmLlHhVvCcAaZz]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d).map((m) => m[0]!).toList();
  var i = 0;
  var cmd = 'M';
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  bool isCmd(String t) => RegExp('[A-Za-z]').hasMatch(t);
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (isCmd(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    switch (cmd.toUpperCase()) {
      case 'M':
        x = (rel ? x : 0) + next();
        y = (rel ? y : 0) + next();
        path.moveTo(x, y);
        sx = x;
        sy = y;
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = (rel ? x : 0) + next();
        y = (rel ? y : 0) + next();
        path.lineTo(x, y);
      case 'H':
        x = (rel ? x : 0) + next();
        path.lineTo(x, y);
      case 'V':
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
        x = sx;
        y = sy;
      default:
        i++;
    }
  }
  return path;
}
