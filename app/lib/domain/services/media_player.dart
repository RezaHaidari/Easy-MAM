import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

enum AudioLevelStatus { measured, reset, unavailable }

/// The peak level of each side of the decoded audio, in sample-peak dBFS, taken before the
/// volume and mute, like a desk's PFL, and folded to stereo (mono reads on both sides).
@immutable
class AudioLevels {
  const AudioLevels(this.left, this.right) : status = AudioLevelStatus.measured;
  const AudioLevels._empty(this.status) : left = double.negativeInfinity, right = double.negativeInfinity;

  final AudioLevelStatus status;
  final double left;
  final double right;

  static const reset = AudioLevels._empty(AudioLevelStatus.reset);
  static const unavailable = AudioLevels._empty(AudioLevelStatus.unavailable);
  static const silence = AudioLevels(double.negativeInfinity, double.negativeInfinity);
}

/// One of the media's audio tracks (a language, a mix).
@immutable
class PlayerAudioTrack {
  const PlayerAudioTrack(this.id, this.label);
  final String id;
  final String label;

  @override
  bool operator ==(Object other) => other is PlayerAudioTrack && other.id == id && other.label == label;
  @override
  int get hashCode => Object.hash(id, label);
}

/// A player that knows the size of its video's frames (to place drawings on the picture, as
/// the web reads `videoWidth` / `videoHeight`). Optional: players without it fall back to the
/// size the asset record gives.
abstract interface class VideoSizeSource {
  /// The decoded frame size, once known (null before, and for audio).
  ValueListenable<Size?> get videoSize;
}

/// Minimal video player abstraction so the UI does not depend on a specific
/// playback library (media_kit today) and widget tests can use a fake.
abstract interface class MediaPlayer {
  Future<void> open(String path);

  /// Streams [url] (an HLS playlist or a file on a server) with [headers] (the account's
  /// token for the cloud's media).
  Future<void> openUrl(String url, {Map<String, String> headers = const {}});
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();

  /// Seeks to [position]. [fast] lands on the nearest keyframe instead of the exact
  /// frame: much quicker on long-GOP video, used while scrubbing.
  Future<void> seek(Duration position, {bool fast = false});

  /// Shows the next (or previous) frame and pauses.
  Future<void> stepFrame({bool forward = true});

  /// Playback speed (1.0 = normal).
  Future<void> setRate(double rate);
  double get rate;

  /// Loudness from 0 (muted) to 1 (full).
  Future<void> setVolume(double volume);
  double get volume;

  Stream<Duration> get positionStream;
  Stream<bool> get playingStream;
  Duration get position;
  Duration get duration;
  bool get isPlaying;

  /// The media's length once it is read (may differ slightly from what the server said).
  Stream<Duration> get durationStream;

  /// True while playback waits for data (opening, seeking, a slow network).
  Stream<bool> get bufferingStream;

  /// How far the media is read ahead.
  Stream<Duration> get bufferStream;

  /// Why the media cannot be played (a message for the log; the page words it for people).
  Stream<String> get errorStream;

  /// The audio's peak levels, about 30 times a second while it plays (the stereo meter).
  Stream<AudioLevels> get levelsStream;

  /// The media's audio tracks (empty or one: nothing to choose).
  Stream<List<PlayerAudioTrack>> get audioTracksStream;
  List<PlayerAudioTrack> get audioTracks;
  String? get audioTrack;
  Future<void> setAudioTrack(String id);

  /// The frame on screen as a PNG (null when there is no picture yet).
  Future<Uint8List?> screenshot();

  /// The widget that renders the video.
  Widget buildView(BuildContext context);
  Future<void> dispose();
}
