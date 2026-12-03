import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import '../../platform/local_ai.dart';

/// The microphone, as voice requests need it: 16 kHz mono samples in -1..1, as they come.
abstract interface class MicCapture {
  /// Whether the app may use the microphone (asks the first time).
  Future<bool> allowed();

  /// Starts capturing; samples arrive on the stream until [stop].
  Future<Stream<Float32List>> start();

  Future<void> stop();
}

/// [MicCapture] through the `record` plugin (PCM 16-bit, 16 kHz, mono).
class RecordMicCapture implements MicCapture {
  AudioRecorder? _recorder;

  @override
  Future<bool> allowed() async {
    try {
      return await (_recorder ??= AudioRecorder()).hasPermission();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Stream<Float32List>> start() async {
    final recorder = _recorder ??= AudioRecorder();
    final bytes = await recorder.startStream(
      const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1),
    );
    return bytes.map(pcm16ToFloat);
  }

  @override
  Future<void> stop() async {
    final recorder = _recorder;
    _recorder = null;
    if (recorder == null) return;
    try {
      await recorder.stop();
    } finally {
      await recorder.dispose();
    }
  }
}

/// Little-endian 16-bit samples as floats in -1..1.
Float32List pcm16ToFloat(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final out = Float32List(bytes.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return out;
}

/// Loudness of a block of samples (root mean square).
double rms(Float32List samples) {
  if (samples.isEmpty) return 0;
  var sum = 0.0;
  for (final s in samples) {
    sum += s * s;
  }
  return math.sqrt(sum / samples.length);
}

/// Where dictation is: off, opening the microphone, or listening.
enum VoiceState { idle, starting, listening }

/// Voice requests, hands-free (the web's `useVoice`): one click starts listening, the words
/// appear as they are said (transcribed on this device every so often), and a short pause after
/// them sends them. Esc (or the ✕) cancels. The web's browser speech service is replaced by the
/// on-device speech model ([LocalAi.transcribe]).
class VoiceController extends ChangeNotifier {
  VoiceController({
    required this.ai,
    required this.onText,
    required this.onDone,
    this.onCancel,
    MicCapture? mic,
    this.messages = const VoiceMessages(),
  }) : _mic = mic ?? RecordMicCapture();

  final LocalAi ai;
  final MicCapture _mic;
  final VoiceMessages messages;

  /// The words so far, while speaking.
  void Function(String text) onText;

  /// The words, once the speaker pauses (or presses Enter).
  void Function(String text) onDone;
  VoidCallback? onCancel;

  /// After the last words, this much quiet sends them (as the web).
  static const pause = Duration(milliseconds: 1400);

  /// How often the words so far are transcribed while speaking.
  static const interim = Duration(milliseconds: 1500);

  /// Louder than this is speech.
  static const speechLevel = 0.02;

  var _state = VoiceState.idle;
  String? _error;
  var _speaking = false;
  DateTime _startedAt = DateTime.now();
  var _lang = '';
  var _words = '';
  final _samples = BytesBuilder(copy: false);
  var _count = 0;
  var _heard = false;
  StreamSubscription<Float32List>? _sub;
  Timer? _quiet;
  Timer? _interimTimer;
  var _transcribing = false;
  var _ending = false;
  var _disposed = false;

  VoiceState get state => _state;
  bool get listening => _state != VoiceState.idle;
  bool get ready => _state == VoiceState.listening;
  bool get speaking => _speaking;
  String? get error => _error;
  DateTime get startedAt => _startedAt;

  /// The language listened in (a full tag such as "tr-TR"; "" = automatic).
  String get lang => _lang;

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Starts listening in [language] ("" = whatever is spoken).
  Future<void> start(String language) async {
    if (listening) return;
    _lang = language;
    _error = null;
    _words = '';
    _heard = false;
    _ending = false;
    _samples.clear();
    _count = 0;
    _state = VoiceState.starting;
    _startedAt = DateTime.now();
    _notify();
    if (!await _mic.allowed()) {
      _state = VoiceState.idle;
      _error = messages.blocked;
      return _notify();
    }
    try {
      final stream = await _mic.start();
      if (_ending || _disposed) {
        await _mic.stop();
        return;
      }
      _state = VoiceState.listening;
      _notify();
      _sub = stream.listen(_onSamples, onError: (_) => _fail(messages.stopped));
      _interimTimer = Timer.periodic(interim, (_) => unawaited(_transcribeSoFar()));
    } catch (_) {
      _state = VoiceState.idle;
      _error = messages.noMicrophone;
      _notify();
    }
  }

  void _onSamples(Float32List block) {
    if (_ending) return;
    _samples.add(block.buffer.asUint8List(block.offsetInBytes, block.lengthInBytes));
    _count += block.length;
    final loud = rms(block) >= speechLevel;
    if (loud) {
      _heard = true;
      _quiet?.cancel();
      _quiet = null;
      if (!_speaking) {
        _speaking = true;
        _notify();
      }
    } else if (_speaking) {
      _speaking = false;
      _notify();
      // A pause after speech sends it.
      _quiet ??= Timer(pause, finish);
    }
  }

  Float32List get _audio {
    final bytes = _samples.toBytes();
    return bytes.buffer.asFloat32List(bytes.offsetInBytes, _count);
  }

  String get _speechLanguage => _lang.isEmpty ? 'auto' : _lang.split('-').first;

  Future<void> _transcribeSoFar() async {
    if (_transcribing || _ending || !_heard || _count < 8000) return;
    _transcribing = true;
    try {
      final t = await ai.transcribe(_audio, language: _speechLanguage);
      if (_ending) return;
      _words = _clean(t.segments.map((s) => s.text).join(' '));
      onText(_words);
    } catch (_) {
      // The final pass reports problems.
    } finally {
      _transcribing = false;
    }
  }

  static String _clean(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Sends what was said so far.
  Future<void> finish() async {
    if (!listening || _ending) return;
    _ending = true;
    await _close();
    if (!_heard) {
      _state = VoiceState.idle;
      _error = messages.nothingHeard;
      return _notify();
    }
    try {
      final t = await ai.transcribe(_audio, language: _speechLanguage);
      _words = _clean(t.segments.map((s) => s.text).join(' '));
    } catch (_) {
      // Keep the words of the last pass.
    }
    _state = VoiceState.idle;
    _speaking = false;
    _notify();
    if (_words.isNotEmpty) {
      onDone(_words);
    } else {
      _error = messages.noWords;
      _notify();
    }
  }

  /// Throws away what was said.
  Future<void> cancel() async {
    if (!listening) return;
    _ending = true;
    await _close();
    _state = VoiceState.idle;
    _speaking = false;
    _notify();
    onCancel?.call();
  }

  /// Listens again, at once, in another language.
  Future<void> switchLanguage(String code) async {
    if (!listening) return;
    _ending = true;
    await _close();
    _state = VoiceState.idle;
    onText('');
    await start(code);
  }

  void _fail(String message) {
    _ending = true;
    unawaited(_close());
    _state = VoiceState.idle;
    _error = message;
    _notify();
  }

  Future<void> _close() async {
    _quiet?.cancel();
    _quiet = null;
    _interimTimer?.cancel();
    _interimTimer = null;
    await _sub?.cancel();
    _sub = null;
    await _mic.stop();
  }

  @override
  void dispose() {
    _disposed = true;
    _ending = true;
    unawaited(_close());
    super.dispose();
  }
}

/// What dictation says when something goes wrong (from the app's strings).
class VoiceMessages {
  const VoiceMessages({
    this.blocked = 'Microphone access is blocked. Allow it in System Settings, then try again.',
    this.noMicrophone = 'No microphone was found, or another app is using it. Check it, then try again.',
    this.nothingHeard = 'Nothing was heard. Check the microphone, then try again.',
    this.noWords = 'No words were recognised. Try again, or choose the language you speak.',
    this.stopped = 'Voice search stopped. Try again.',
  });

  final String blocked;
  final String noMicrophone;
  final String nothingHeard;
  final String noWords;
  final String stopped;
}
