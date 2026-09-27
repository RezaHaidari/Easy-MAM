import 'package:easy_mam/features/workspace/widgets/timeline_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps time to pixels and back', () {
    final g = TimelineGeometry(duration: 100, width: 1000);
    expect(g.timeToX(25), 250);
    expect(g.xToTime(500), 50);
    expect(g.xToTime(5000), 100); // clamped
  });

  test('ticks are spaced for readability', () {
    final ticks = TimelineGeometry(duration: 600, width: 1200).ticks();
    expect(ticks.first, 0);
    expect(ticks[1] - ticks[0], 60); // 2 px/s -> one-minute ticks
  });

  test('zoom keeps the anchor under the cursor and pan stays in range', () {
    final g = TimelineGeometry(duration: 100, width: 1000);
    final (s, e) = g.zoom(2, 500);
    expect(e - s, 50);
    expect(TimelineGeometry(duration: 100, width: 1000, viewStart: s, viewEnd: e).xToTime(500), closeTo(50, 1e-9));
    final (ps, pe) = TimelineGeometry(duration: 100, width: 1000, viewStart: s, viewEnd: e).pan(10000);
    expect(pe, 100);
    expect(pe - ps, 50);
  });
}
