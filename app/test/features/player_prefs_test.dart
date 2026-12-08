import 'package:easy_mam/shared/player/player_prefs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('player prefs keep only values a player can use', () {
    final p = PlayerPrefs.clean({'muted': true, 'volume': 0.4, 'rate': 1.5, 'captions': false});
    expect((p.muted, p.volume, p.rate, p.captions), (true, 0.4, 1.5, false));
    final bad = PlayerPrefs.clean({'muted': 'yes', 'volume': 3, 'rate': 4, 'captions': null});
    expect((bad.muted, bad.volume, bad.rate, bad.captions), (false, 1.0, 1.0, true));
    expect(PlayerPrefs.clean(null).toJson(), {'muted': false, 'volume': 1.0, 'rate': 1.0, 'captions': true});
    // A speed outside the Speed menu (a J / L shuttle) is never kept.
    expect(p.copyWith(rate: 8).rate, 1);
  });
}
