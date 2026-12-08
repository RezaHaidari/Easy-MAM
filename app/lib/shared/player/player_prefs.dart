import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/json.dart';
import '../../features/settings/settings_controller.dart';

/// What the user set on a player (mute, volume, speed, captions), kept on this device so the
/// next clip opens the same way (the web's `lib/media/player-prefs.ts`). Shuttle speeds (J / L)
/// are momentary and never kept. Stored with the workspace preferences (`workspace.player`).
@immutable
class PlayerPrefs {
  const PlayerPrefs({this.muted = false, this.volume = 1, this.rate = 1, this.captions = true});

  /// Keeps only values a player can use; anything else is the default.
  factory PlayerPrefs.clean(Object? raw) {
    final r = asJsonMap(raw);
    const d = PlayerPrefs();
    final volume = r['volume'];
    final rate = r['rate'];
    return PlayerPrefs(
      muted: r['muted'] is bool ? r['muted'] as bool : d.muted,
      volume: volume is num && volume >= 0 && volume <= 1 ? volume.toDouble() : d.volume,
      rate: rate is num && speeds.contains(rate.toDouble()) ? rate.toDouble() : d.rate,
      captions: r['captions'] is bool ? r['captions'] as bool : d.captions,
    );
  }

  /// The speeds of the Speed menu.
  static const speeds = [0.25, 0.5, 1.0, 1.5, 2.0];

  final bool muted;
  final double volume;
  final double rate;
  final bool captions;

  PlayerPrefs copyWith({bool? muted, double? volume, double? rate, bool? captions}) => PlayerPrefs.clean({
    'muted': muted ?? this.muted,
    'volume': volume ?? this.volume,
    'rate': rate ?? this.rate,
    'captions': captions ?? this.captions,
  });

  JsonMap toJson() => {'muted': muted, 'volume': volume, 'rate': rate, 'captions': captions};
}

/// The last values set, for players opened before the settings are written.
PlayerPrefs? _latest;
Timer? _write;

ProviderContainer? _container(BuildContext context) {
  try {
    return ProviderScope.containerOf(context, listen: false);
  } on StateError {
    return null; // a player outside the app (tests of the player alone)
  }
}

/// The player preferences kept on this device.
PlayerPrefs readPlayerPrefs(BuildContext context) {
  if (_latest case final p?) return p;
  final settings = _container(context)?.read(settingsProvider);
  return PlayerPrefs.clean(asJsonMap(settings?.extra['workspace'])['player']);
}

/// Keeps a change (written to the settings once the user stops changing it, so a volume drag
/// is one write).
void savePlayerPrefs(BuildContext context, {bool? muted, double? volume, double? rate, bool? captions}) {
  final next = readPlayerPrefs(context).copyWith(muted: muted, volume: volume, rate: rate, captions: captions);
  _latest = next;
  final container = _container(context);
  if (container == null) return;
  _write?.cancel();
  _write = Timer(const Duration(milliseconds: 300), () {
    _write = null;
    unawaited(
      container.read(settingsProvider.notifier).update((s) {
        final ws = asJsonMap(s.extra['workspace']);
        return s.copyWith(
          extra: {
            ...s.extra,
            'workspace': {...ws, 'player': next.toJson()},
          },
        );
      }),
    );
  });
}

/// Forgets the values held in memory (tests start from the stored settings).
@visibleForTesting
void resetPlayerPrefsMemory() {
  _write?.cancel();
  _write = null;
  _latest = null;
}
