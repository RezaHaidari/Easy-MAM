import 'dart:math' as math;

/// The image editor's edits (the web's `lib/image-edit/transform.ts`): a quarter-turn rotation,
/// mirroring, a crop, and light and colour. Nothing touches the original file: the edits are
/// this small state, and the result is rendered into a new file.
///
/// The crop is a rectangle in the edited (rotated and mirrored) picture, in fractions of its
/// width and height, so it stays valid at any preview size and follows the picture when it turns.
class CropRect {
  const CropRect(this.x, this.y, this.w, this.h);
  final double x, y, w, h;

  @override
  bool operator ==(Object other) => other is CropRect && other.x == x && other.y == y && other.w == w && other.h == h;

  @override
  int get hashCode => Object.hash(x, y, w, h);

  @override
  String toString() => 'CropRect($x, $y, $w, $h)';
}

/// Light and colour, −100…100 each (0 leaves the picture as it is), and black and white.
class Adjust {
  const Adjust({this.brightness = 0, this.contrast = 0, this.saturation = 0, this.grayscale = false});
  final double brightness, contrast, saturation;
  final bool grayscale;

  Adjust copyWith({double? brightness, double? contrast, double? saturation, bool? grayscale}) => Adjust(
    brightness: brightness ?? this.brightness,
    contrast: contrast ?? this.contrast,
    saturation: saturation ?? this.saturation,
    grayscale: grayscale ?? this.grayscale,
  );

  @override
  bool operator ==(Object other) =>
      other is Adjust &&
      other.brightness == brightness &&
      other.contrast == contrast &&
      other.saturation == saturation &&
      other.grayscale == grayscale;

  @override
  int get hashCode => Object.hash(brightness, contrast, saturation, grayscale);
}

const noAdjust = Adjust();
bool isNeutral(Adjust? a) => a == null || (a.brightness == 0 && a.contrast == 0 && a.saturation == 0 && !a.grayscale);

const fullCrop = CropRect(0, 0, 1, 1);

class Edits {
  const Edits({this.rotate = 0, this.flipH = false, this.flipV = false, this.crop = fullCrop, this.adjust});

  /// 0, 90, 180 or 270.
  final int rotate;

  /// Mirror left–right / top–bottom, as seen on screen (after rotating).
  final bool flipH;
  final bool flipV;
  final CropRect crop;

  /// Light and colour; none when null.
  final Adjust? adjust;

  Edits copyWith({int? rotate, bool? flipH, bool? flipV, CropRect? crop, Adjust? adjust, bool clearAdjust = false}) =>
      Edits(
        rotate: rotate ?? this.rotate,
        flipH: flipH ?? this.flipH,
        flipV: flipV ?? this.flipV,
        crop: crop ?? this.crop,
        adjust: clearAdjust ? null : adjust ?? this.adjust,
      );

  @override
  bool operator ==(Object other) =>
      other is Edits &&
      other.rotate == rotate &&
      other.flipH == flipH &&
      other.flipV == flipV &&
      other.crop == crop &&
      other.adjust == adjust;

  @override
  int get hashCode => Object.hash(rotate, flipH, flipV, crop, adjust);
}

const noEdits = Edits();

bool isUnchanged(Edits e) =>
    e.rotate == 0 &&
    !e.flipH &&
    !e.flipV &&
    isNeutral(e.adjust) &&
    e.crop.x.abs() < 1e-6 &&
    e.crop.y.abs() < 1e-6 &&
    (e.crop.w - 1).abs() < 1e-6 &&
    (e.crop.h - 1).abs() < 1e-6;

/// Light and colour as a 5×4 colour matrix, exactly as the web applies them to pixels:
/// brightness scales, contrast spreads around mid-grey, saturation moves away from (or towards)
/// the grey of the same luminance.
List<double> adjustMatrix(Adjust a) {
  final b = 1 + a.brightness / 100;
  final c = 1 + a.contrast / 100;
  final s = a.grayscale ? 0.0 : 1 + a.saturation / 100;
  // After brightness and contrast: x' = x·b·c + 128(1 − c).
  final k = b * c, o = 128 * (1 - c);
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  // Saturation: out = l + (x' − l)·s = s·x' + (1 − s)·l, with l = lr·r' + lg·g' + lb·b'.
  List<double> row(int ch) {
    final w = [lr * (1 - s), lg * (1 - s), lb * (1 - s)];
    w[ch] += s;
    // The offset of every channel is o (so l's offset is o too): o·(sum of weights) = o.
    return [w[0] * k, w[1] * k, w[2] * k, 0, o];
  }

  return [...row(0), ...row(1), ...row(2), 0, 0, 0, 1, 0];
}

/// Size of the picture after turning (a quarter turn swaps width and height).
({int w, int h}) orientedSize(int w, int h, int rotate) => rotate % 180 != 0 ? (w: h, h: w) : (w: w, h: h);

double _round(double n) => (n * 1e6).round() / 1e6;
CropRect _clean(CropRect r) => CropRect(_round(r.x), _round(r.y), _round(r.w), _round(r.h));

/// Turn a quarter clockwise (+1) or anticlockwise (-1); the crop turns with the picture.
Edits rotateEdits(Edits e, int dir) {
  // The mirror is applied after the turn: with one mirror on, turning the source one way turns
  // what is on screen the other way.
  final turn = e.flipH != e.flipV ? -dir : dir;
  final rotate = ((e.rotate + turn * 90) % 360 + 360) % 360;
  final c = e.crop;
  // Clockwise: what was at the left edge is now at the top.
  final crop = dir == 1 ? CropRect(1 - c.y - c.h, c.x, c.h, c.w) : CropRect(c.y, 1 - c.x - c.w, c.h, c.w);
  return e.copyWith(rotate: rotate, crop: _clean(crop));
}

Edits flipEdits(Edits e, String axis) {
  final c = e.crop;
  return axis == 'h'
      ? e.copyWith(flipH: !e.flipH, crop: _clean(CropRect(1 - c.x - c.w, c.y, c.w, c.h)))
      : e.copyWith(flipV: !e.flipV, crop: _clean(CropRect(c.x, 1 - c.y - c.h, c.w, c.h)));
}

/// Keeps a rectangle inside the picture and at least [min] (fraction) on each side.
CropRect clampRect(CropRect r, [double min = 0.02]) {
  final w = math.min(1.0, math.max(min, r.w));
  final h = math.min(1.0, math.max(min, r.h));
  return _clean(CropRect(math.min(1 - w, math.max(0, r.x)), math.min(1 - h, math.max(0, r.y)), w, h));
}

/// The largest crop of the given shape (width ÷ height, in pixels) centred on the current one.
/// A null [aspect] is a free crop: the rectangle is kept.
CropRect cropToAspect(CropRect crop, double? aspect, ({int w, int h}) size) {
  if (aspect == null || aspect == 0) return crop;
  // In fractions, the shape is aspect × (picture height ÷ picture width).
  final r = aspect * (size.h / size.w);
  var w = 1.0;
  var h = w / r;
  if (h > 1) {
    h = 1;
    w = h * r;
  }
  final cx = crop.x + crop.w / 2, cy = crop.y + crop.h / 2;
  return clampRect(CropRect(cx - w / 2, cy - h / 2, w, h));
}

/// A handle of the crop frame: move, or an edge / corner (n, s, e, w, ne, nw, se, sw).
typedef Handle = String;

/// Drags a crop handle by (dx, dy) in fractions. With an aspect ratio, corners keep the shape;
/// edges then resize from the opposite side's centre.
CropRect dragCrop(CropRect start, Handle handle, double dx, double dy, double? aspect, ({int w, int h}) size,
    [double min = 0.03]) {
  if (handle == 'move') return clampRect(CropRect(start.x + dx, start.y + dy, start.w, start.h), min);
  var x = start.x, y = start.y, w = start.w, h = start.h;
  final right = x + w, bottom = y + h;
  if (handle.contains('w')) x = math.min(right - min, math.max(0, x + dx));
  if (handle.contains('e')) w = math.min(1 - x, math.max(min, w + dx));
  if (handle.contains('n')) y = math.min(bottom - min, math.max(0, y + dy));
  if (handle.contains('s')) h = math.min(1 - y, math.max(min, h + dy));
  if (handle.contains('w')) w = right - x;
  if (handle.contains('n')) h = bottom - y;
  if (aspect == null) return clampRect(CropRect(x, y, w, h), min);
  final r = aspect * (size.h / size.w);
  // Follow the side that moved most; the other side follows the shape.
  final horizontal = handle == 'e' || handle == 'w' || (handle.length == 2 && dx.abs() >= dy.abs());
  if (horizontal) {
    final nh = w / r;
    if (handle.contains('n')) {
      y = bottom - nh;
    } else if (handle == 'e' || handle == 'w') {
      y = start.y + start.h / 2 - nh / 2;
    }
    h = nh;
  } else {
    final nw = h * r;
    if (handle.contains('w')) {
      x = right - nw;
    } else if (handle == 'n' || handle == 's') {
      x = start.x + start.w / 2 - nw / 2;
    }
    w = nw;
  }
  // Too big for the picture: give up the drag rather than distort the shape.
  if (x < -1e-6 || y < -1e-6 || x + w > 1 + 1e-6 || y + h > 1 + 1e-6 || w < min || h < min) return start;
  return clampRect(CropRect(x, y, w, h), min);
}

/// The crop in pixels of the edited picture (whole pixels, at least 1×1).
({int x, int y, int w, int h}) cropPixels(Edits e, ({int w, int h}) src) {
  final o = orientedSize(src.w, src.h, e.rotate);
  final x = (e.crop.x * o.w).round();
  final y = (e.crop.y * o.h).round();
  return (
    x: x,
    y: y,
    w: math.max(1, math.min(o.w - x, (e.crop.w * o.w).round())),
    h: math.max(1, math.min(o.h - y, (e.crop.h * o.h).round())),
  );
}

/// Output type and file name: JPEG and PNG keep their format, anything else becomes JPEG (WebP
/// too: there is no WebP encoder here).
({String type, String name}) outputFor(String name, String? extension) {
  final dotAt = name.lastIndexOf('.');
  final ext = ((extension != null && extension.isNotEmpty) ? extension : (dotAt >= 0 ? name.substring(dotAt) : ''))
      .replaceFirst('.', '')
      .toLowerCase();
  final type = ext == 'png' ? 'image/png' : 'image/jpeg';
  final outExt = type == 'image/png' ? 'png' : 'jpg';
  final base = (dotAt > 0 ? name.substring(0, dotAt) : name).replaceFirst(RegExp(r' \(edited( \d+)?\)$'), '');
  return (type: type, name: '$base (edited).$outExt');
}

/// The crop shapes offered: id, label key, width ÷ height (null: free; -1: the picture's own).
const aspects = <(String, double?)>[
  ('free', null),
  ('original', -1),
  ('1:1', 1),
  ('4:5', 4 / 5),
  ('3:2', 3 / 2),
  ('16:9', 16 / 9),
  ('9:16', 9 / 16),
];

/// Photos the editor can work on: images the platform can decode.
bool isEditableImage(String type, String extension, String name) {
  if (type != 'Image') return false;
  final dot = name.lastIndexOf('.');
  final ext = (extension.isNotEmpty ? extension : (dot >= 0 ? name.substring(dot) : '')).replaceFirst('.', '').toLowerCase();
  return !const ['tif', 'tiff', 'psd', 'cr2', 'cr3', 'nef', 'arw', 'dng', 'raf', 'orf', 'rw2', 'exr', 'dpx', 'heic', 'heif']
      .contains(ext);
}
