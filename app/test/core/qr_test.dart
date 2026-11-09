import 'package:easy_mam/core/qr.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool finderAt(List<List<bool>> m, int x0, int y0) {
    for (var dy = 0; dy < 7; dy++) {
      for (var dx = 0; dx < 7; dx++) {
        final d = [dx, dy, 6 - dx, 6 - dy].reduce((a, b) => a < b ? a : b);
        if (m[y0 + dy][x0 + dx] != (d != 1)) return false;
      }
    }
    return true;
  }

  test('the smallest version that fits, with the three finder patterns', () {
    final small = encodeQr('HELLO');
    expect(small.length, 21); // version 1
    expect(finderAt(small, 0, 0), isTrue);
    expect(finderAt(small, 14, 0), isTrue);
    expect(finderAt(small, 0, 14), isTrue);
    // Timing pattern between the finders.
    expect([for (var x = 8; x < 13; x++) small[6][x]], [true, false, true, false, true]);

    final link = encodeQr('https://mamapi.easymediasuitecloud.com/share/aBcDeFgHiJkLmNoPqRsTuVwXyZ012345');
    expect(link.length, greaterThan(21));
    expect((link.length - 17) % 4, 0);
    expect(finderAt(link, link.length - 7, 0), isTrue);
  });

  test('the same text gives the same code; too much text is refused', () {
    expect(encodeQr('otpauth://totp/x?secret=ABC'), encodeQr('otpauth://totp/x?secret=ABC'));
    expect(() => encodeQr('x' * 3000), throwsRangeError);
  });
}
