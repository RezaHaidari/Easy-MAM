import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../domain/services/media_player.dart';

/// The workspace's view of playback time.
///
/// The player reports its position only every few frames, so the playhead would
/// stutter if drawn from those reports. While playing, [position] is advanced on
/// every frame from the last report and the playback rate, and nudged towards
/// new reports. Seeks show the target at once, ignore reports from before the
/// seek, and are coalesced so that at most one is in flight: dragging the
/// playhead never queues up a backlog of seeks.
class PlaybackClock {
  PlaybackClock(this._player, {required TickerProvider vsync, this.duration = 0}) {
    _ticker = vsync.createTicker((_) => _tick());
    _subs = [_player.positionStream.listen(_onReport), _player.playingStream.listen(_onPlaying)];
  }

  final MediaPlayer _player;
  late final Ticker _ticker;
  late final List<StreamSubscription<Object>> _subs;
  final _clock = Stopwatch()..start();

  /// Video length in seconds (0 when unknown).
  double duration;

  /// Current time in seconds, updated every frame while playing.
  final position = ValueNotifier<double>(0);
  final playing = ValueNotifier<bool>(false);
  final rate = ValueNotifier<double>(1);

  /// Loudness, 0 (muted) to 1.
  final volume = ValueNotifier<double>(1);

  /// True while the user drags the playhead.
  final scrubbing = ValueNotifier<bool>(false);

  double _anchorPos = 0;
  int _anchorUs = 0;

  double? _seekTarget;
  int _seekAtUs = 0;
  bool _seekInFlight = false;
  (double, bool)? _pendingSeek;
  bool _resumeAfterScrub = false;

  int get _nowUs => _clock.elapsedMicroseconds;

  double _clamp(double t) => duration > 0 ? t.clamp(0, duration).toDouble() : (t < 0 ? 0 : t);

  void _anchor(double t) {
    _anchorPos = t;
    _anchorUs = _nowUs;
  }

  double _estimate() => _clamp(_anchorPos + (_nowUs - _anchorUs) / 1e6 * rate.value);

  void _tick() {
    if (!playing.value || scrubbing.value) return;
    position.value = _estimate();
  }

  void _onReport(Duration d) {
    if (scrubbing.value) return;
    final t = d.inMicroseconds / 1e6;
    final target = _seekTarget;
    if (target != null) {
      // Reports from before the seek arrive for a moment after it; they would make the playhead jump back.
      if ((t - target).abs() > 0.5 && _nowUs - _seekAtUs < 1500000) return;
      _seekTarget = null;
    }
    if (playing.value) {
      final estimate = _estimate();
      final drift = t - estimate;
      if (drift.abs() < 0.25) {
        // Converge gently instead of snapping, so the playhead never jitters.
        _anchor(estimate + drift * 0.3);
        return;
      }
    }
    _anchor(t);
    position.value = _clamp(t);
  }

  void _onPlaying(bool isPlaying) {
    if (isPlaying == playing.value) return;
    _anchor(position.value);
    playing.value = isPlaying;
    if (isPlaying) {
      if (!_ticker.isActive) _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  /// Moves to [seconds]. [fast] lands on a keyframe (for scrubbing).
  void seek(double seconds, {bool fast = false}) {
    final t = _clamp(seconds);
    position.value = t;
    _anchor(t);
    _seekTarget = t;
    _seekAtUs = _nowUs;
    _requestSeek(t, fast);
  }

  void _requestSeek(double t, bool fast) {
    if (_seekInFlight) {
      _pendingSeek = (t, fast);
      return;
    }
    _seekInFlight = true;
    unawaited(
      _player.seek(Duration(microseconds: (t * 1e6).round()), fast: fast).catchError((Object _) {}).whenComplete(() {
        _seekInFlight = false;
        final next = _pendingSeek;
        _pendingSeek = null;
        if (next != null) _requestSeek(next.$1, next.$2);
      }),
    );
  }

  /// Starts dragging the playhead: playback pauses and resumes when the drag ends.
  void beginScrub() {
    if (scrubbing.value) return;
    _resumeAfterScrub = playing.value;
    scrubbing.value = true;
    if (_resumeAfterScrub) unawaited(_player.pause());
  }

  void scrubTo(double seconds) => seek(seconds, fast: true);

  /// Ends the drag with an exact seek to where it stopped.
  void endScrub() {
    if (!scrubbing.value) return;
    scrubbing.value = false;
    seek(position.value);
    if (_resumeAfterScrub) unawaited(_player.play());
    _resumeAfterScrub = false;
  }

  Future<void> togglePlay() async {
    if (!playing.value && duration > 0 && position.value >= duration - 0.05) seek(0);
    await _player.playOrPause();
  }

  Future<void> pause() => _player.pause();

  /// One frame forward or back (pauses first).
  Future<void> stepFrame({bool forward = true}) async {
    if (playing.value) await _player.pause();
    _seekTarget = null;
    await _player.stepFrame(forward: forward);
  }

  Future<void> setRate(double value) async {
    _anchor(position.value);
    rate.value = value;
    await _player.setRate(value);
  }

  Future<void> setVolume(double value) async {
    volume.value = value.clamp(0, 1).toDouble();
    await _player.setVolume(volume.value);
  }

  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _ticker.dispose();
    position.dispose();
    playing.dispose();
    rate.dispose();
    volume.dispose();
    scrubbing.dispose();
  }
}
