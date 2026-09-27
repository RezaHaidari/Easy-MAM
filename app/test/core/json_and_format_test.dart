import 'package:easy_mam/core/formatters.dart';
import 'package:easy_mam/core/json.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deepMerge merges nested maps and removes nulls', () {
    final merged = deepMerge(
      {
        'a': 1,
        'b': {'c': 2, 'd': 3},
      },
      {
        'b': {'c': 20, 'e': 5},
        'a': null,
      },
    );
    expect(merged, {
      'b': {'c': 20, 'd': 3, 'e': 5},
    });
  });

  test('json paths read and write nested values', () {
    final m = withJsonPath(
      {
        'x': {'y': 1},
      },
      'x.z.w',
      true,
    );
    expect(jsonPath(m, 'x.z.w'), true);
    expect(jsonPath(m, 'x.y'), 1);
    expect(jsonPath(m, 'missing.path'), isNull);
  });

  test('formatters', () {
    expect(formatClock(65.4), '1:05');
    expect(formatClock(3725), '1:02:05');
    expect(formatVttTimestamp(3725.25), '01:02:05.250');
    expect(formatBytes(1500000000), '1.5 GB');
    expect(formatBytes(0), '—');
    expect(formatPercent(0.423), '42%');
  });
}
