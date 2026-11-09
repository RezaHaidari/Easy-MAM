import 'dart:convert';
import 'dart:math' as math;

/// A small QR code encoder (ISO/IEC 18004, byte mode, versions 1–40), the web app's
/// `lib/qr.ts`: it follows Project Nayuki's reference algorithm (MIT) — the smallest version
/// that fits, Reed–Solomon error correction, the mask with the lowest penalty. `true` in the
/// returned matrix is a dark module; rows are `matrix[y][x]`.
enum QrEcc { l, m, q, h }

const _eccFormat = {QrEcc.l: 1, QrEcc.m: 0, QrEcc.q: 3, QrEcc.h: 2};

const _eccCodewordsPerBlock = [
  [
    -1,
    7,
    10,
    15,
    20,
    26,
    18,
    20,
    24,
    30,
    18,
    20,
    24,
    26,
    30,
    22,
    24,
    28,
    30,
    28,
    28,
    28,
    28,
    30,
    30,
    26,
    28,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
  ],
  [
    -1,
    10,
    16,
    26,
    18,
    24,
    16,
    18,
    22,
    22,
    26,
    30,
    22,
    22,
    24,
    24,
    28,
    28,
    26,
    26,
    26,
    26,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
  ],
  [
    -1,
    13,
    22,
    18,
    26,
    18,
    24,
    18,
    22,
    20,
    24,
    28,
    26,
    24,
    20,
    30,
    24,
    28,
    28,
    26,
    30,
    28,
    30,
    30,
    30,
    30,
    28,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
  ],
  [
    -1,
    17,
    28,
    22,
    16,
    22,
    28,
    26,
    26,
    24,
    28,
    24,
    28,
    22,
    24,
    24,
    30,
    28,
    28,
    26,
    28,
    30,
    24,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
  ],
];
const _errorCorrectionBlocks = [
  [
    -1,
    1,
    1,
    1,
    1,
    1,
    2,
    2,
    2,
    2,
    4,
    4,
    4,
    4,
    4,
    6,
    6,
    6,
    6,
    7,
    8,
    8,
    9,
    9,
    10,
    12,
    12,
    12,
    13,
    14,
    15,
    16,
    17,
    18,
    19,
    19,
    20,
    21,
    22,
    24,
    25,
  ],
  [
    -1,
    1,
    1,
    1,
    2,
    2,
    4,
    4,
    4,
    5,
    5,
    5,
    8,
    9,
    9,
    10,
    10,
    11,
    13,
    14,
    16,
    17,
    17,
    18,
    20,
    21,
    23,
    25,
    26,
    28,
    29,
    31,
    33,
    35,
    37,
    38,
    40,
    43,
    45,
    47,
    49,
  ],
  [
    -1,
    1,
    1,
    2,
    2,
    4,
    4,
    6,
    6,
    8,
    8,
    8,
    10,
    12,
    16,
    12,
    17,
    16,
    18,
    21,
    20,
    23,
    23,
    25,
    27,
    29,
    34,
    34,
    35,
    38,
    40,
    43,
    45,
    48,
    51,
    53,
    56,
    59,
    62,
    65,
    68,
  ],
  [
    -1,
    1,
    1,
    2,
    4,
    4,
    4,
    5,
    6,
    8,
    8,
    11,
    11,
    16,
    16,
    18,
    16,
    19,
    21,
    25,
    25,
    25,
    34,
    30,
    32,
    35,
    37,
    40,
    42,
    45,
    48,
    51,
    54,
    57,
    60,
    63,
    66,
    70,
    74,
    77,
    81,
  ],
];

bool _bit(int x, int i) => ((x >> i) & 1) != 0;

int _rawDataModules(int ver) {
  var n = (16 * ver + 128) * ver + 64;
  if (ver >= 2) {
    final align = ver ~/ 7 + 2;
    n -= (25 * align - 10) * align - 55;
    if (ver >= 7) n -= 36;
  }
  return n;
}

int _dataCodewords(int ver, QrEcc ecc) =>
    _rawDataModules(ver) ~/ 8 - _eccCodewordsPerBlock[ecc.index][ver] * _errorCorrectionBlocks[ecc.index][ver];

int _countBits(int ver) => ver <= 9 ? 8 : 16;

int? _versionFor(int length, QrEcc ecc) {
  for (var v = 1; v <= 40; v++) {
    if (length < 1 << _countBits(v) && 4 + _countBits(v) + length * 8 <= _dataCodewords(v, ecc) * 8) return v;
  }
  return null;
}

int _gfMultiply(int x, int y) {
  var z = 0;
  for (var i = 7; i >= 0; i--) {
    z = ((z << 1) ^ ((z >> 7) * 0x11d)) & 0xff;
    z ^= ((y >> i) & 1) * x;
  }
  return z;
}

List<int> _rsDivisor(int degree) {
  final out = List.filled(degree, 0)..[degree - 1] = 1;
  var root = 1;
  for (var i = 0; i < degree; i++) {
    for (var j = 0; j < out.length; j++) {
      out[j] = _gfMultiply(out[j], root);
      if (j + 1 < out.length) out[j] ^= out[j + 1];
    }
    root = _gfMultiply(root, 0x02);
  }
  return out;
}

List<int> _rsRemainder(List<int> data, List<int> divisor) {
  final out = List.filled(divisor.length, 0, growable: true);
  for (final b in data) {
    final factor = b ^ out.removeAt(0);
    out.add(0);
    for (var i = 0; i < divisor.length; i++) {
      out[i] ^= _gfMultiply(divisor[i], factor);
    }
  }
  return out;
}

List<int> _dataBytes(List<int> bytes, int ver, QrEcc ecc) {
  final bits = <int>[];
  void push(int value, int len) {
    for (var i = len - 1; i >= 0; i--) {
      bits.add((value >> i) & 1);
    }
  }

  push(4, 4);
  push(bytes.length, _countBits(ver));
  for (final b in bytes) {
    push(b, 8);
  }
  final capacity = _dataCodewords(ver, ecc) * 8;
  push(0, math.min(4, capacity - bits.length));
  push(0, (8 - bits.length % 8) % 8);
  for (var pad = 0xec; bits.length < capacity; pad ^= 0xec ^ 0x11) {
    push(pad, 8);
  }
  return [for (var i = 0; i < bits.length; i += 8) bits.sublist(i, i + 8).fold(0, (n, b) => (n << 1) | b)];
}

List<int> _withErrorCorrection(List<int> data, int ver, QrEcc ecc) {
  final blocks = _errorCorrectionBlocks[ecc.index][ver];
  final eccLen = _eccCodewordsPerBlock[ecc.index][ver];
  final raw = _rawDataModules(ver) ~/ 8;
  final shortBlocks = blocks - raw % blocks;
  final shortLen = raw ~/ blocks;
  final divisor = _rsDivisor(eccLen);
  final all = <List<int>>[];
  for (var i = 0, k = 0; i < blocks; i++) {
    final dat = data.sublist(k, k + shortLen - eccLen + (i < shortBlocks ? 0 : 1));
    k += dat.length;
    final tail = _rsRemainder(dat, divisor);
    if (i < shortBlocks) dat.add(0);
    all.add([...dat, ...tail]);
  }
  final out = <int>[];
  for (var i = 0; i < all[0].length; i++) {
    for (var j = 0; j < all.length; j++) {
      if (i != shortLen - eccLen || j >= shortBlocks) out.add(all[j][i]);
    }
  }
  return out;
}

List<int> _alignmentPositions(int ver, int size) {
  if (ver == 1) return [];
  final count = ver ~/ 7 + 2;
  final step = ver == 32 ? 26 : ((ver * 4 + 4) / (count * 2 - 2)).ceil() * 2;
  final out = [6];
  for (var pos = size - 7; out.length < count; pos -= step) {
    out.insert(1, pos);
  }
  return out;
}

final _masks = <bool Function(int x, int y)>[
  (x, y) => (x + y) % 2 == 0,
  (x, y) => y % 2 == 0,
  (x, y) => x % 3 == 0,
  (x, y) => (x + y) % 3 == 0,
  (x, y) => (x ~/ 3 + y ~/ 2) % 2 == 0,
  (x, y) => (x * y) % 2 + (x * y) % 3 == 0,
  (x, y) => ((x * y) % 2 + (x * y) % 3) % 2 == 0,
  (x, y) => ((x + y) % 2 + (x * y) % 3) % 2 == 0,
];

/// Encodes [text] (as UTF-8) into a QR code; throws a [RangeError] when it is too long.
List<List<bool>> encodeQr(String text, {QrEcc ecc = QrEcc.m}) {
  final bytes = utf8.encode(text);
  final ver = _versionFor(bytes.length, ecc);
  if (ver == null) throw RangeError('Text too long for a QR code');
  final size = ver * 4 + 17;
  final modules = List.generate(size, (_) => List.filled(size, false));
  final fixed = List.generate(size, (_) => List.filled(size, false));
  void set(int x, int y, bool dark) {
    modules[y][x] = dark;
    fixed[y][x] = true;
  }

  for (var i = 0; i < size; i++) {
    set(6, i, i % 2 == 0);
    set(i, 6, i % 2 == 0);
  }
  for (final (cx, cy) in [(3, 3), (size - 4, 3), (3, size - 4)]) {
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        final x = cx + dx, y = cy + dy;
        final d = math.max(dx.abs(), dy.abs());
        if (x >= 0 && x < size && y >= 0 && y < size) set(x, y, d != 2 && d != 4);
      }
    }
  }
  final align = _alignmentPositions(ver, size);
  for (var i = 0; i < align.length; i++) {
    for (var j = 0; j < align.length; j++) {
      if ((i == 0 && j == 0) || (i == 0 && j == align.length - 1) || (i == align.length - 1 && j == 0)) continue;
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          set(align[i] + dx, align[j] + dy, math.max(dx.abs(), dy.abs()) != 1);
        }
      }
    }
  }
  void drawFormat(int mask) {
    final data = (_eccFormat[ecc]! << 3) | mask;
    var rem = data;
    for (var i = 0; i < 10; i++) {
      rem = (rem << 1) ^ ((rem >> 9) * 0x537);
    }
    final bits = ((data << 10) | rem) ^ 0x5412;
    for (var i = 0; i <= 5; i++) {
      set(8, i, _bit(bits, i));
    }
    set(8, 7, _bit(bits, 6));
    set(8, 8, _bit(bits, 7));
    set(7, 8, _bit(bits, 8));
    for (var i = 9; i < 15; i++) {
      set(14 - i, 8, _bit(bits, i));
    }
    for (var i = 0; i < 8; i++) {
      set(size - 1 - i, 8, _bit(bits, i));
    }
    for (var i = 8; i < 15; i++) {
      set(8, size - 15 + i, _bit(bits, i));
    }
    set(8, size - 8, true);
  }

  drawFormat(0);
  if (ver >= 7) {
    var rem = ver;
    for (var i = 0; i < 12; i++) {
      rem = (rem << 1) ^ ((rem >> 11) * 0x1f25);
    }
    final bits = (ver << 12) | rem;
    for (var i = 0; i < 18; i++) {
      final a = size - 11 + i % 3, b = i ~/ 3;
      set(a, b, _bit(bits, i));
      set(b, a, _bit(bits, i));
    }
  }

  final codewords = _withErrorCorrection(_dataBytes(bytes, ver, ecc), ver, ecc);
  var i = 0;
  for (var right = size - 1; right >= 1; right -= 2) {
    if (right == 6) right = 5;
    for (var vert = 0; vert < size; vert++) {
      for (var j = 0; j < 2; j++) {
        final x = right - j;
        final y = ((right + 1) & 2) == 0 ? size - 1 - vert : vert;
        if (!fixed[y][x] && i < codewords.length * 8) {
          modules[y][x] = _bit(codewords[i >> 3], 7 - (i & 7));
          i++;
        }
      }
    }
  }

  void applyMask(int mask) {
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (!fixed[y][x] && _masks[mask](x, y)) modules[y][x] = !modules[y][x];
      }
    }
  }

  var best = 0;
  var lowest = 1 << 62;
  for (var mask = 0; mask < 8; mask++) {
    applyMask(mask);
    drawFormat(mask);
    final score = _penalty(modules);
    if (score < lowest) {
      best = mask;
      lowest = score;
    }
    applyMask(mask);
  }
  applyMask(best);
  drawFormat(best);
  return modules;
}

int _penalty(List<List<bool>> m) {
  final size = m.length;
  var score = 0;
  void addHistory(int run, List<int> history) {
    if (history[0] == 0) run += size;
    history
      ..removeLast()
      ..insert(0, run);
  }

  int countPatterns(List<int> h) {
    final n = h[1];
    final core = n > 0 && h[2] == n && h[3] == n * 3 && h[4] == n && h[5] == n;
    return (core && h[0] >= n * 4 && h[6] >= n ? 1 : 0) + (core && h[6] >= n * 4 && h[0] >= n ? 1 : 0);
  }

  void line(bool Function(int i) at) {
    var color = false;
    var run = 0;
    final history = List.filled(7, 0, growable: true);
    for (var i = 0; i < size; i++) {
      if (at(i) == color) {
        run++;
        if (run == 5) {
          score += 3;
        } else if (run > 5) {
          score++;
        }
      } else {
        addHistory(run, history);
        if (!color) score += countPatterns(history) * 40;
        color = at(i);
        run = 1;
      }
    }
    if (color) {
      addHistory(run, history);
      run = 0;
    }
    addHistory(run + size, history);
    score += countPatterns(history) * 40;
  }

  for (var y = 0; y < size; y++) {
    line((x) => m[y][x]);
  }
  for (var x = 0; x < size; x++) {
    line((y) => m[y][x]);
  }
  for (var y = 0; y < size - 1; y++) {
    for (var x = 0; x < size - 1; x++) {
      final c = m[y][x];
      if (c == m[y][x + 1] && c == m[y + 1][x] && c == m[y + 1][x + 1]) score += 3;
    }
  }
  final dark = m.fold<int>(0, (n, row) => n + row.where((b) => b).length);
  final total = size * size;
  score += (((dark * 20 - total * 10).abs()) / total).ceil() * 10 - 10;
  return score;
}
