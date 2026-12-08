import 'dart:async';

import 'package:media_kit/media_kit.dart';

import '../../domain/services/media_player.dart';
import 'pcm_peak_meter.dart';

/// Feeds a media_kit player's [MediaPlayer.levelsStream]: the selected track's sample peaks
/// (from a [PcmPeakMeter]), each reading covering exactly the audio heard since the last one.
/// mpv's `audio-pts` is the audible clock (output latency included), so the meter follows the
/// sound, not the decoder.
///
/// It works only while someone listens. The first listener starts it; the decoded audio is
/// kept a few seconds after the last one leaves, so a meter rebuilt in place (full screen)
/// does not decode it again.
class PcmLevelTap {
  PcmLevelTap(this._player);

  final Player _player;
  late final _out = StreamController<AudioLevels>.broadcast(onListen: _onListen, onCancel: _onCancel);

  Media? _media;
  PcmPeakMeter? _source;

  /// Ticks while audio plays.
  Timer? _clock;
  Timer? _release;

  /// The audible position of the last reading (null: start again from the next one).
  Duration? _cursor;

  /// Bumped at every discontinuity: a read begun in an older epoch is dropped.
  int _epoch = 0;
  int _seeks = 0;

  /// A seek was asked; readings wait until mpv says it landed.
  bool _settling = false;
  bool _opening = false;
  bool _busy = false;
  bool _closed = false;

  /// About one display frame: each reading covers what was heard since the last.
  static const period = Duration(milliseconds: 20);
  static const _maxGap = Duration(seconds: 2);
  static const _stall = Duration(milliseconds: 150);
  static const _linger = Duration(seconds: 5);

  Stream<AudioLevels> get stream => _out.stream;

  bool get _hasAudio => _player.state.tracks.audio.any((t) => t.id != 'no' && t.id != 'auto');
  bool get _active => !_closed && !_opening && _media != null && _out.hasListener;

  /// [media] is about to open: the last one's audio is forgotten.
  void opening(Media media) {
    _drop();
    _media = media;
    _settling = false;
    _opening = true;
  }

  /// [media] is open (or failed to open).
  void opened(Media media) {
    if (!identical(_media, media)) return;
    _opening = false;
    update();
  }

  /// A seek starts: what is shown goes, and readings wait for it to land.
  void seeking() {
    _seeks++;
    _settling = true;
    _restart();
  }

  /// The seek to [to] was sent. An [exact] one fetches that window at once.
  void seeked(Duration to, {required bool exact}) {
    _seeks--;
    if (exact && _seeks == 0) _source?.prepare(to, _player.state.duration);
  }

  /// One frame shown: nothing to meter.
  void stepped() => _restart();

  /// Another audio track plays: measure that one.
  void trackChanged() {
    _drop();
    update();
  }

  /// Playback started or stopped, or the tracks changed.
  void update() {
    if (!_active) return;
    if (_player.state.playing && _hasAudio) {
      _clock ??= Timer.periodic(period, (_) => unawaited(_read()));
    } else if (_clock != null) {
      _stop();
    }
    // Paused, this warms the window under the playhead.
    unawaited(_read());
  }

  void _stop() {
    _clock?.cancel();
    _clock = null;
    final cursor = _cursor, duration = _player.state.duration;
    if (_player.state.completed && cursor != null && duration > cursor && duration - cursor < _maxGap) {
      // The end can land between ticks, on a full-scale last sample too.
      final tail = _source?.between(cursor, duration, duration);
      _restart(emit: false);
      _emit(tail ?? AudioLevels.unavailable);
    } else {
      _restart();
    }
  }

  void _restart({bool emit = true}) {
    _epoch++;
    _cursor = null;
    if (emit) _emit(AudioLevels.reset);
  }

  /// Forgets the measured audio (another media or track).
  void _drop() {
    _clock?.cancel();
    _clock = null;
    _restart();
    _source?.close();
    _source = null;
  }

  void _emit(AudioLevels levels) {
    if (_out.hasListener && !_out.isClosed) _out.add(levels);
  }

  void _onListen() {
    _release?.cancel();
    _release = null;
    update();
  }

  void _onCancel() {
    if (_closed) return;
    _clock?.cancel();
    _clock = null;
    _restart(emit: false);
    _release = Timer(_linger, _drop);
  }

  Future<void> _read() async {
    final native = _player.platform, media = _media;
    // Loaded, and nothing to hear.
    final silent = _player.state.duration > Duration.zero && !_hasAudio;
    if (_busy || _seeks > 0 || native is! NativePlayer || media == null || !_active || silent) return;
    final epoch = _epoch;
    _busy = true;
    try {
      var source = _source;
      if (source == null) {
        // Until a track is chosen the reader takes the player's default ("auto", which mpv
        // resolves the same way), so it starts with the player instead of after it loaded.
        final chosen = _player.state.track.audio.id;
        if (chosen == 'no') return;
        source = _source = PcmPeakMeter(media, chosen);
      }
      final duration = _player.state.duration;
      if (_clock == null) {
        source.prepare(_player.state.position, duration);
        return;
      }
      if (_settling) {
        final seeking = await native.getProperty('seeking');
        if (epoch != _epoch || seeking == 'yes') return;
        _settling = false;
      }
      // The video position updates less often than this on low frame rates; audio-pts does not.
      final seconds = double.tryParse(await native.getProperty('audio-pts'));
      if (epoch != _epoch || seconds == null || !seconds.isFinite || seconds < 0) return;
      final now = Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round());
      final last = _cursor;
      if (last == null || now < last || now - last > _maxGap) {
        // The first reading, or a jump (a loop, a long stall): measure from here.
        if (last != null) _emit(AudioLevels.reset);
        _cursor = now;
        source.prepare(now, duration);
        return;
      }
      if (now == last) return;
      final peaks = source.between(last, now, duration);
      if (peaks != null) {
        _cursor = now;
        _emit(peaks);
      } else if (now - last > _stall) {
        // Not decoded yet (a slow network): say so, and never replay these peaks late.
        _cursor = now;
        _emit(AudioLevels.unavailable);
      }
    } catch (_) {
      // mpv has no answer yet (opening, closing): the next tick asks again.
    } finally {
      _busy = false;
    }
  }

  Future<void> dispose() async {
    _closed = true;
    _release?.cancel();
    _clock?.cancel();
    _clock = null;
    _source?.close();
    _source = null;
    await _out.close();
  }
}
