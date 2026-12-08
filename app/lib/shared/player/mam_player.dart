import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../l10n/app_localizations.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_models.dart' show CloudMark;
import '../../domain/services/media_player.dart';
import '../../features/workspace/playback_clock.dart';
import '../../platform/export_file.dart' show saveBytesAs;
import '../ui/lucide_glyph.dart';
import '../ui/lucide_icons.dart';
import '../widgets/menu_entries.dart';
import '../widgets/native_menu.dart';
import 'audio_meter.dart';
import 'player_parts.dart';
import 'player_prefs.dart';
import 'timecode.dart';

/// Where the player's keys work: anywhere on the page (the asset page) or only while the
/// player has focus (the preview panel).
enum PlayerKeys { window, focus }

/// A caption on the picture.
@immutable
class PlayerCaption {
  const PlayerCaption(this.start, this.end, this.text);
  final double start;
  final double end;
  final String text;
}

/// One layer over the picture that can be switched on and off (face boxes, text boxes, the
/// transcript as captions): listed in the player's Overlays menu and its right-click menu.
@immutable
class PlayerOverlayOption {
  const PlayerOverlayOption({
    required this.id,
    required this.label,
    required this.icon,
    required this.on,
    required this.onToggle,
  });
  final String id;
  final String label;
  final IconData icon;
  final bool on;
  final VoidCallback onToggle;
}

/// Frame-accurate preview player, as the web's `MediaPlayer` (components/media/player.tsx):
/// the picture, the scrubber (buffered range, in / out range,
/// trims, markers, hover timecode) and the 40 px control bar (frame steps, SMPTE timecode,
/// IN / OUT, Trim, Marker, captions, audio track, speed, volume, full screen); J / K / L
/// shuttle (also backwards), ← / → frames, I / O marks and the picture's right-click menu.
class MamPlayer extends StatefulWidget {
  const MamPlayer({
    super.key,
    required this.player,
    required this.clock,
    required this.duration,
    required this.fps,
    this.marks = const [],
    this.inPoint,
    this.outPoint,
    this.onMarkIn,
    this.onMarkOut,
    this.onAddMarker,
    this.onAddTrim,
    this.onClearMarks,
    this.overlay,
    this.captions,
    this.keys = PlayerKeys.focus,
    this.extra = const [],
    this.meter = true,
    this.menu,
    this.audio = false,
    this.poster,
    this.unavailable,
    this.onRetry,
    this.onDuration,
    this.autofocus = false,
    this.fileName,
    this.overlays = const [],
    this.frameOverlay,
    this.pictureSize,
  });

  final MediaPlayer player;
  final PlaybackClock clock;

  /// Seconds, as the asset record says (the media's own length replaces it once read).
  final double duration;
  final double fps;
  final List<CloudMark> marks;
  final double? inPoint;
  final double? outPoint;
  final ValueChanged<double>? onMarkIn;
  final ValueChanged<double>? onMarkOut;
  final ValueChanged<double>? onAddMarker;

  /// Turn the in / out marks into a trim (T).
  final ValueChanged<double>? onAddTrim;

  /// Clear the in and out marks (X).
  final VoidCallback? onClearMarks;

  /// Drawn over the bottom of the picture (the quick logging bar).
  final Widget? overlay;
  final List<PlayerCaption>? captions;
  final PlayerKeys keys;

  /// Extra controls at the end of the control bar.
  final List<Widget> extra;

  /// The stereo peak meter beside the picture (slim on narrow players and phones).
  final bool meter;

  /// More entries for the picture's right-click menu (given the time), from the page.
  final List<MenuEntry> Function(double seconds)? menu;

  /// An audio file: its picture (the [poster]) shows instead of the video.
  final bool audio;
  final Widget? poster;

  /// Why there is nothing to play (no proxy yet): shown over the [poster] instead of a player.
  final String? unavailable;

  /// Opens the media again after an error (a fresh signed address).
  final Future<void> Function()? onRetry;

  /// The media's real duration once known.
  final ValueChanged<double>? onDuration;
  final bool autofocus;

  /// For "Save frame as PNG": the file's name.
  final String? fileName;

  /// What can be shown over the picture: one Overlays menu in the control bar switches each
  /// on or off, as does the right-click menu.
  final List<PlayerOverlayOption> overlays;

  /// Drawn over the picture, sized to the stage; [picture] = where the video frame sits
  /// (the video's size fitted in the stage, letterbox excluded), [time] = playhead seconds.
  /// Taps fall through to the picture (play / pause) unless the drawing handles them.
  final Widget Function(BuildContext context, Rect picture, double time)? frameOverlay;

  /// The video's frame size when the player cannot tell it (from the asset record).
  final Size? pictureSize;

  static const shuttleSpeeds = [1.0, 2.0, 4.0, 8.0];
  static const speeds = PlayerPrefs.speeds;

  @override
  State<MamPlayer> createState() => MamPlayerState();
}

/// Slower, normal or faster, at a glance in the speed menus (the web's snail / gauge / rabbit;
/// the bundled icon font has neither animal).
IconData _speedIcon(double rate) => rate < 1
    ? LucideIcons.rewind
    : rate > 1
    ? LucideIcons.fastForward
    : LucideIcons.gauge;

String _rateText(double r) => '${r == r.roundToDouble() ? r.toStringAsFixed(0) : r}×';

class MamPlayerState extends State<MamPlayer> with SingleTickerProviderStateMixin {
  final _focus = FocusNode(debugLabel: 'player');
  final _content = GlobalKey(debugLabel: 'player content');
  late final Ticker _reverse = createTicker(_reverseTick);
  final List<StreamSubscription<Object?>> _subs = [];

  late double _duration = widget.duration;
  double _buffered = 0;
  late bool _waiting = widget.player.duration == Duration.zero;
  String? _error;
  bool _muted = false;
  double _volume = 1;

  /// The speed shown (negative while shuttling backwards).
  double _rate = 1;

  /// The speed picked in the Speed menu: play resumes at it, also after a J / L shuttle.
  double _chosenRate = 1;

  /// The page keeps this player muted (a small match preview): its mute is not kept for the
  /// next clip.
  bool _forcedMute = false;
  double _reverseSpeed = 0;
  Duration _reverseLast = Duration.zero;
  bool _showCaptions = true;
  List<PlayerAudioTrack> _tracks = const [];
  String? _track;
  OverlayEntry? _fullscreen;

  MediaPlayer get _p => widget.player;
  PlaybackClock get _clock => widget.clock;
  double get _now => _clock.position.value;
  double get _fps => widget.fps > 0 ? widget.fps : 25;

  @override
  void initState() {
    super.initState();
    _listen();
    _restorePrefs();
    if (widget.keys == PlayerKeys.window) HardwareKeyboard.instance.addHandler(_windowKey);
  }

  /// Mute, volume, speed and captions carry over from the last clip.
  void _restorePrefs() {
    final prefs = readPlayerPrefs(context);
    _forcedMute = _p.volume <= 0;
    _chosenRate = prefs.rate;
    _showCaptions = prefs.captions;
    if (!_forcedMute) {
      _volume = prefs.volume > 0 ? prefs.volume : 1;
      _muted = prefs.muted || prefs.volume == 0;
      unawaited(_p.setVolume(_muted ? 0 : _volume));
    }
    if (_chosenRate != _p.rate) {
      _rate = _chosenRate;
      unawaited(_clock.setRate(_chosenRate));
    }
  }

  void _listen() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs
      ..clear()
      ..addAll([
        _p.durationStream.listen((d) {
          final s = d.inMicroseconds / 1e6;
          if (s <= 0) return;
          setState(() {
            _duration = s;
            _waiting = false;
            _error = null;
          });
          _clock.duration = s;
          widget.onDuration?.call(s);
        }),
        _p.bufferingStream.listen((b) => setState(() => _waiting = b)),
        _p.bufferStream.listen((b) => setState(() => _buffered = b.inMicroseconds / 1e6)),
        _p.errorStream.listen((e) {
          // Errors after the media opened (a dropped segment) do not stop playback.
          if (_p.duration > Duration.zero) return;
          setState(() => _error = context.l10n.playerCouldNotPlay);
        }),
        _p.audioTracksStream.listen(
          (t) => setState(() {
            _tracks = t;
            _track = _p.audioTrack;
          }),
        ),
        _p.playingStream.listen((playing) {
          if (playing) setState(() => _waiting = false);
        }),
      ]);
    _tracks = _p.audioTracks;
    _track = _p.audioTrack;
    _muted = _p.volume <= 0;
    _volume = _muted ? 1 : _p.volume;
    _rate = _p.rate;
  }

  @override
  void didUpdateWidget(MamPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.player != widget.player) {
      _error = null;
      _listen();
      _restorePrefs();
    }
    if (old.duration != widget.duration && widget.duration > 0 && _p.duration == Duration.zero) {
      _duration = widget.duration;
    }
    if (old.keys != widget.keys) {
      HardwareKeyboard.instance.removeHandler(_windowKey);
      if (widget.keys == PlayerKeys.window) HardwareKeyboard.instance.addHandler(_windowKey);
    }
    _fullscreen?.markNeedsBuild();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_windowKey);
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _reverse.dispose();
    _focus.dispose();
    _fullscreen?.remove();
    _fullscreen = null;
    super.dispose();
  }

  // ---- playback ----------------------------------------------------------------------------

  void seek(double s) => _clock.seek(s.clamp(0, _duration > 0 ? _duration : s).toDouble());

  void _stopReverse() {
    if (_reverse.isActive) _reverse.stop();
    _reverseSpeed = 0;
  }

  void play() {
    _stopReverse();
    unawaited(_clock.setRate(_chosenRate));
    setState(() => _rate = _chosenRate);
    unawaited(_p.play());
  }

  void pause() {
    final wasReverse = _reverseSpeed != 0;
    _stopReverse();
    if (wasReverse) setState(() => _rate = _chosenRate);
    unawaited(_p.pause());
  }

  bool get _playing => _clock.playing.value || _reverseSpeed != 0;

  void toggle() => !_clock.playing.value && _reverseSpeed == 0 ? play() : pause();

  void _step(int frames) {
    pause();
    seek(((_now * _fps).round() + frames) / _fps);
  }

  /// J / L shuttle: each press doubles the speed in that direction; K stops.
  void _shuttle(int dir) {
    const steps = MamPlayer.shuttleSpeeds;
    if (dir > 0) {
      _stopReverse();
      final i = steps.indexOf(_p.rate);
      final next = _clock.playing.value && _p.rate >= 1 ? steps[math.min(steps.length - 1, i + 1)] : 1.0;
      unawaited(_clock.setRate(next));
      setState(() => _rate = next);
      unawaited(_p.play());
      return;
    }
    // libmpv plays backwards poorly, so reverse shuttle moves the playhead each frame.
    final speed = _reverseSpeed != 0 ? steps[math.min(steps.length - 1, steps.indexOf(_reverseSpeed) + 1)] : 1.0;
    unawaited(_p.pause());
    _stopReverse();
    _reverseSpeed = speed;
    _reverseLast = Duration.zero;
    setState(() => _rate = -speed);
    unawaited(_reverse.start());
  }

  void _reverseTick(Duration elapsed) {
    final dt = (elapsed - _reverseLast).inMicroseconds / 1e6;
    _reverseLast = elapsed;
    final next = math.max(0.0, _now - dt * _reverseSpeed);
    _clock.seek(next, fast: true);
    if (next <= 0) {
      _stopReverse();
      setState(() => _rate = _chosenRate);
    }
  }

  void _setSpeed(double s) {
    _stopReverse();
    _chosenRate = s;
    savePlayerPrefs(context, rate: s);
    unawaited(_clock.setRate(s));
    setState(() => _rate = s);
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    unawaited(_p.setVolume(_muted ? 0 : _volume));
    // A player the page keeps muted does not mute the next clip.
    if (!_forcedMute) savePlayerPrefs(context, muted: _muted, volume: _volume);
  }

  void _setVolume(double v) {
    setState(() {
      if (v > 0) _volume = v;
      _muted = v == 0;
    });
    unawaited(_p.setVolume(v));
    savePlayerPrefs(context, volume: _volume, muted: _forcedMute ? null : _muted);
  }

  void _toggleCaptions() {
    setState(() => _showCaptions = !_showCaptions);
    savePlayerPrefs(context, captions: _showCaptions);
  }

  Future<void> _selectTrack(String id) async {
    await _p.setAudioTrack(id);
    if (mounted) setState(() => _track = id);
  }

  // ---- full screen -------------------------------------------------------------------------

  bool get fullscreen => _fullscreen != null;

  /// The player fills the window (and, on a Mac, the window fills the screen).
  void toggleFullscreen() {
    if (_fullscreen != null) {
      _fullscreen!.remove();
      _fullscreen = null;
      setState(() {});
      unawaited(_windowFullScreen());
      return;
    }
    _fullscreen = OverlayEntry(builder: (context) => Positioned.fill(child: _player(context)));
    Overlay.of(context, rootOverlay: true).insert(_fullscreen!);
    setState(() {});
    unawaited(_windowFullScreen());
  }

  static const _platform = MethodChannel('easymam/platform');

  Future<void> _windowFullScreen() async {
    if (kIsWeb || !Platform.isMacOS) return;
    try {
      final on = await _platform.invokeMethod<bool>('isFullScreen') ?? false;
      if (on != fullscreen) await _platform.invokeMethod<void>('toggleFullScreen');
    } on Object {
      // An older shell without the call: the player still fills the window.
    }
  }

  // ---- keys --------------------------------------------------------------------------------

  /// Keys while the page is in front: not while typing, nor with a dialog or menu open.
  bool _windowKey(KeyEvent e) {
    if (!mounted || e is KeyUpEvent) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        (focused.widget is EditableText || focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return false;
    }
    return _onKey(e);
  }

  bool _onKey(KeyEvent e) {
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) return false;
    final shift = keys.isShiftPressed;
    final k = e.logicalKey;
    final repeat = e is KeyRepeatEvent;
    if (repeat && k != LogicalKeyboardKey.arrowLeft && k != LogicalKeyboardKey.arrowRight) return true;
    final inP = widget.inPoint, outP = widget.outPoint;
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      toggle();
    } else if (k == LogicalKeyboardKey.keyJ) {
      _shuttle(-1);
    } else if (k == LogicalKeyboardKey.keyL) {
      _shuttle(1);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      shift ? seek(_now - 1) : _step(-1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      shift ? seek(_now + 1) : _step(1);
    } else if (k == LogicalKeyboardKey.home) {
      seek(0);
    } else if (k == LogicalKeyboardKey.end) {
      seek(_duration);
    } else if (k == LogicalKeyboardKey.keyI && shift && inP != null) {
      seek(inP);
    } else if (k == LogicalKeyboardKey.keyO && shift && outP != null) {
      seek(outP);
    } else if (k == LogicalKeyboardKey.keyI && widget.onMarkIn != null) {
      widget.onMarkIn!(_now);
    } else if (k == LogicalKeyboardKey.keyO && widget.onMarkOut != null) {
      widget.onMarkOut!(_now);
    } else if (k == LogicalKeyboardKey.keyM && widget.onAddMarker != null) {
      widget.onAddMarker!(_now);
    } else if (k == LogicalKeyboardKey.keyT && widget.onAddTrim != null) {
      widget.onAddTrim!(_now);
    } else if (k == LogicalKeyboardKey.keyX && widget.onClearMarks != null) {
      widget.onClearMarks!();
    } else if (k == LogicalKeyboardKey.keyF) {
      toggleFullscreen();
    } else if (k == LogicalKeyboardKey.escape && fullscreen) {
      toggleFullscreen();
    } else if (_digits.containsKey(k)) {
      seek(_digits[k]! / 10 * _duration);
    } else {
      return false;
    }
    return true;
  }

  static final _digits = {
    for (final (i, k) in [
      LogicalKeyboardKey.digit0,
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ].indexed)
      k: i,
  };

  // ---- the picture's menu ------------------------------------------------------------------

  void _toast(String text) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  }

  Future<void> _copyFrame() async {
    final l10n = context.l10n;
    final png = await _p.screenshot();
    if (png == null) return _toast(l10n.playerNoPicture);
    try {
      final ok = await _platform.invokeMethod<bool>('copyImage', {'png': png}) ?? false;
      _toast(ok ? l10n.playerFrameCopied : l10n.playerCouldNotCopyFrame);
    } on Object {
      _toast(l10n.playerCouldNotCopyFrame);
    }
  }

  Future<void> _saveFrame() async {
    final l10n = context.l10n;
    final png = await _p.screenshot();
    if (png == null) return _toast(l10n.playerNoPicture);
    final base = (widget.fileName ?? 'frame').replaceFirst(RegExp(r'\.[a-z0-9]{2,4}$', caseSensitive: false), '');
    final name = '$base ${toTimecode(_now, _fps).replaceAll(':', '-')}.png';
    if (!mounted) return;
    try {
      await saveBytesAs(context, name, png);
    } on Object {
      _toast(l10n.playerCouldNotSaveFrame);
    }
  }

  /// Right-click on the picture: playback, logging at this frame, the frame itself, and view options.
  List<MenuEntry> _pictureMenu() {
    final l10n = context.l10n;
    final now = _now;
    final paused = !_playing;
    final tc = toTimecode(now, _fps);
    final w = widget;
    return [
      MenuHeading(tc),
      MenuItem(
        label: paused ? l10n.playerPlay : l10n.playerPause,
        icon: paused ? LucideIcons.play : LucideIcons.pause,
        shortcut: 'Space',
        onSelect: toggle,
      ),
      if (w.onMarkIn != null || w.onAddMarker != null) ...[
        const MenuSeparator(),
        if (w.onMarkIn != null)
          MenuItem(
            label: l10n.playerMarkInHere,
            icon: LucideIcons.arrowRightSquare,
            shortcut: 'I',
            onSelect: () => w.onMarkIn!(now),
          ),
        if (w.onMarkOut != null)
          MenuItem(
            label: l10n.playerMarkOutHere,
            icon: LucideIcons.arrowLeftSquare,
            shortcut: 'O',
            onSelect: () => w.onMarkOut!(now),
          ),
        if (w.onAddMarker != null)
          MenuItem(
            label: l10n.playerAddMarkerHere,
            icon: LucideIcons.bookmark,
            shortcut: 'M',
            onSelect: () => w.onAddMarker!(now),
          ),
        if (w.onAddTrim != null && w.inPoint != null)
          MenuItem(
            label: l10n.playerMakeTrim,
            icon: LucideIcons.scissors,
            shortcut: 'T',
            onSelect: () => w.onAddTrim!(now),
          ),
        if (w.onClearMarks != null && (w.inPoint != null || w.outPoint != null))
          MenuItem(label: l10n.playerClearInOut, icon: LucideIcons.eraser, shortcut: 'X', onSelect: w.onClearMarks),
      ],
      const MenuSeparator(),
      MenuItem(
        label: l10n.copyTimecode,
        icon: LucideIcons.copy,
        onSelect: () async {
          await Clipboard.setData(ClipboardData(text: tc));
          _toast(l10n.playerCopiedTimecode(tc));
        },
      ),
      if (!w.audio) ...[
        MenuItem(label: l10n.playerCopyFrame, icon: LucideIcons.image, onSelect: () => unawaited(_copyFrame())),
        MenuItem(label: l10n.playerSaveFrame, icon: LucideIcons.download, onSelect: () => unawaited(_saveFrame())),
      ],
      if (w.menu != null) ...[const MenuSeparator(), ...w.menu!(now)],
      const MenuSeparator(),
      if (w.overlays.isNotEmpty)
        MenuSub(
          label: l10n.playerOverlays,
          icon: LucideIcons.layers,
          items: [
            for (final o in w.overlays) MenuItem(label: o.label, icon: o.icon, checked: o.on, onSelect: o.onToggle),
          ],
        ),
      MenuSub(
        label: l10n.playerSpeed,
        icon: LucideIcons.gauge,
        items: [
          for (final s in MamPlayer.speeds)
            MenuItem(label: _rateText(s), icon: _speedIcon(s), checked: s == _rate, onSelect: () => _setSpeed(s)),
        ],
      ),
      if (_tracks.length > 1)
        MenuSub(
          label: l10n.playerAudioTrack,
          icon: LucideIcons.music,
          items: [
            for (final t in _tracks)
              MenuItem(
                label: t.label,
                icon: LucideIcons.music,
                checked: t.id == _track,
                onSelect: () => unawaited(_selectTrack(t.id)),
              ),
          ],
        ),
      if (w.captions?.isNotEmpty ?? false)
        MenuItem(
          label: l10n.playerShowCaptions,
          icon: LucideIcons.subtitles,
          checked: _showCaptions,
          onSelect: _toggleCaptions,
        ),
      MenuItem(
        label: _muted ? l10n.playerUnmute : l10n.playerMute,
        icon: _muted ? LucideIcons.volume2 : LucideIcons.volumeX,
        onSelect: _toggleMute,
      ),
      const MenuSeparator(),
      MenuItem(
        label: fullscreen ? l10n.exitFullScreen : l10n.fullScreen,
        icon: LucideIcons.expand,
        shortcut: 'F',
        onSelect: toggleFullscreen,
      ),
    ];
  }

  // ---- building ----------------------------------------------------------------------------

  DateTime _lastTap = DateTime(0);

  /// A click plays or pauses at once; a second one soon after also goes full screen (the
  /// web's click and double-click).
  void _pictureTap() {
    final now = DateTime.now();
    final double = now.difference(_lastTap) < kDoubleTapTimeout;
    _lastTap = double ? DateTime(0) : now;
    toggle();
    if (double) toggleFullscreen();
    if (widget.keys == PlayerKeys.focus) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    if (widget.unavailable != null) return PlayerUnavailable(message: widget.unavailable!, poster: widget.poster);
    // While full screen the player is drawn over the window; its place keeps the stage colour.
    if (fullscreen) return ColoredBox(color: c.stage);
    return _player(context);
  }

  Widget _player(BuildContext context) {
    final player = KeyedSubtree(
      key: _content,
      child: LayoutBuilder(
        builder: (context, box) => PlayerScope(width: box.maxWidth, child: _layout(context, box.maxWidth)),
      ),
    );
    return Focus(
      focusNode: _focus,
      autofocus: widget.autofocus,
      onKeyEvent: widget.keys == PlayerKeys.focus
          ? (_, e) => _onKey(e) ? KeyEventResult.handled : KeyEventResult.ignored
          : null,
      child: Semantics(label: context.l10n.playerLabel, container: true, child: player),
    );
  }

  Widget _layout(BuildContext context, double width) {
    final c = context.mam;
    final l10n = context.l10n;
    final picture = MenuEntriesRegion(
      entries: _pictureMenu,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _pictureTap,
        child: ClipRect(child: _picture(context, width)),
      ),
    );
    return ColoredBox(
      color: c.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: picture),
                if (widget.meter) AudioMeter(levels: _p.levelsStream, slim: width < 480),
              ],
            ),
          ),
          _Scrubber(
            clock: _clock,
            duration: _duration,
            buffered: _buffered,
            fps: _fps,
            marks: widget.marks,
            inPoint: widget.inPoint,
            outPoint: widget.outPoint,
          ),
          _controlBar(context, l10n, width),
        ],
      ),
    );
  }

  Widget _picture(BuildContext context, double width) {
    final rate = _rate;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.audio && widget.poster != null) Opacity(opacity: 0.6, child: widget.poster),
        Opacity(opacity: widget.audio ? 0 : 1, child: _p.buildView(context)),
        if (widget.captions?.isNotEmpty ?? false)
          ValueListenableBuilder<double>(
            valueListenable: _clock.position,
            builder: (context, t, _) {
              final cue = _showCaptions ? widget.captions!.where((x) => x.start <= t && t < x.end).firstOrNull : null;
              if (cue == null || cue.text.isEmpty) return const SizedBox.shrink();
              final size = (width * 0.022).clamp(13.0, 22.0);
              return Positioned(
                left: 24,
                right: 24,
                bottom: 16,
                child: IgnorePointer(
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: 0.85,
                      child: Center(
                        child: Container(
                          color: const Color(0xCC000000),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          child: Text(
                            cue.text,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: size, height: 1.375, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        if (_waiting && _error == null) const IgnorePointer(child: Center(child: PlayerSpinner())),
        if (_error != null) _errorView(context),
        if (widget.frameOverlay != null && !widget.audio) Positioned.fill(child: _frameOverlay()),
        ?widget.overlay,
        if (rate != 1)
          Positioned(
            top: 8,
            left: 8,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(6)),
                child: Text(
                  '${rate < 0 ? '◀◀' : '▶▶'} ${_rateText(rate.abs())}',
                  style: MamType.mono(size: MamType.xs, weight: FontWeight.w600, color: Colors.white),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// The page's drawing over the picture: the stage's size, told where the frame sits.
  Widget _frameOverlay() {
    final draw = widget.frameOverlay!;
    final source = widget.player is VideoSizeSource ? (widget.player as VideoSizeSource).videoSize : null;
    Widget at(Size? natural) {
      final size = natural ?? widget.pictureSize;
      if (size == null || size.isEmpty) return const SizedBox.shrink();
      return LayoutBuilder(
        builder: (context, box) {
          final picture = fittedRect(box.biggest, size);
          return ValueListenableBuilder<double>(
            valueListenable: _clock.position,
            builder: (context, t, _) => draw(context, picture, t),
          );
        },
      );
    }

    if (source == null) return at(null);
    return ValueListenableBuilder<Size?>(valueListenable: source, builder: (context, natural, _) => at(natural));
  }

  Widget _errorView(BuildContext context) {
    final l10n = context.l10n;
    return GestureDetector(
      onTap: () {},
      child: ColoredBox(
        color: const Color(0xB3000000),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _error!,
              style: TextStyle(fontSize: MamType.sm, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Hoverable(
              onTap: () async {
                setState(() {
                  _error = null;
                  _waiting = true;
                });
                try {
                  await widget.onRetry?.call();
                } catch (_) {
                  if (mounted) {
                    setState(() {
                      _waiting = false;
                      _error = context.l10n.playerCouldNotPlay;
                    });
                  }
                }
              },
              builder: (context, hover) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hover ? PlayerChrome.white10 : null,
                  border: Border.all(color: const Color(0x4DFFFFFF)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.refreshCw, size: 12, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      l10n.retry,
                      style: TextStyle(fontSize: MamType.xs, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controlBar(BuildContext context, AppLocalizations l10n, double width) {
    final w = widget;
    final inP = w.inPoint, outP = w.outPoint;
    double now() => _now;
    const gap = SizedBox(width: 2);
    final compact = width < 960;
    final play = ValueListenableBuilder<bool>(
      valueListenable: _clock.playing,
      builder: (context, playing, _) {
        final on = playing || _reverseSpeed != 0;
        return PlayerCtl(
          label: on ? l10n.playerPauseKey : l10n.playerPlayKey,
          onTap: toggle,
          child: Icon(on ? LucideIcons.pause : LucideIcons.play),
        );
      },
    );
    final stamp = ValueListenableBuilder<double>(
      valueListenable: _clock.position,
      builder: (context, t, _) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: toTimecode(t, _fps),
                style: const TextStyle(color: Colors.white),
              ),
              TextSpan(
                text: '${width < 520 ? "\n" : " / "}${toTimecode(_duration, _fps)}',
                style: const TextStyle(color: Colors.white60),
              ),
            ],
          ),
          style: MamType.mono(size: compact ? 11 : MamType.sm),
        ),
      ),
    );
    final edits = <Widget>[
      if (w.onMarkIn != null) ...[
        _MarkButton(
          out: false,
          value: inP,
          fps: _fps,
          width: width,
          onMark: () => w.onMarkIn!(now()),
          onGo: () => inP != null ? seek(inP) : null,
        ),
        const SizedBox(width: 4),
        _MarkButton(
          out: true,
          value: outP,
          fps: _fps,
          width: width,
          onMark: () => w.onMarkOut?.call(now()),
          onGo: () => outP != null ? seek(outP) : null,
        ),
        // The out point also names and saves the trim: no Trim button.
        if (w.onAddMarker != null) ...[
          const SizedBox(width: 4),
          _LogButton(
            label: l10n.playerAddMarkerKey,
            text: l10n.playerMarker,
            trim: false,
            wide: width >= 720,
            onTap: () => w.onAddMarker!(now()),
            icon: LucideIcons.bookmark,
          ),
        ],
        if (!compact && w.onClearMarks != null && (inP != null || outP != null)) ...[
          const SizedBox(width: 4),
          PlayerCtl(label: l10n.playerClearInOutKey, onTap: w.onClearMarks!, child: const Icon(LucideIcons.eraser)),
        ],
      ],
    ];
    final speed = _BarMenu(
      label: l10n.playbackSpeed,
      entries: () => [
        MenuHeading(l10n.playerSpeed),
        for (final s in MamPlayer.speeds)
          MenuItem(label: _rateText(s), icon: _speedIcon(s), checked: s == _rate, onSelect: () => _setSpeed(s)),
      ],
      children: [
        const Icon(LucideIcons.gauge, size: 16, color: PlayerChrome.text),
        const SizedBox(width: 4),
        Text(
          _rateText(_rate.abs()),
          style: MamType.mono(size: MamType.xs, color: PlayerChrome.text),
        ),
      ],
    );
    final mute = PlayerCtl(
      label: _muted ? l10n.playerUnmute : l10n.playerMute,
      onTap: _toggleMute,
      child: Icon(_muted || _volume == 0 ? LucideIcons.volumeX : LucideIcons.volume2),
    );
    final full = PlayerCtl(
      label: fullscreen ? l10n.exitFullScreen : l10n.playerFullScreenKey,
      onTap: toggleFullscreen,
      child: const Icon(LucideIcons.expand),
    );
    final actions = <Widget>[
      if (!compact) ...[
        if (w.captions?.isNotEmpty ?? false) ...[
          PlayerCtl(
            label: _showCaptions ? l10n.playerHideCaptions : l10n.playerShowCaptions,
            active: _showCaptions,
            onTap: _toggleCaptions,
            child: const LucideIcon(LucideGlyph.captions),
          ),
          gap,
        ],
        if (_tracks.length > 1) ...[
          _BarMenu(
            label: l10n.playerAudioTrack,
            entries: () => [
              MenuHeading(l10n.playerAudioTrack),
              for (final t in _tracks)
                MenuItem(
                  label: t.label,
                  icon: LucideIcons.music,
                  checked: t.id == _track,
                  onSelect: () => unawaited(_selectTrack(t.id)),
                ),
            ],
            children: [
              const AudioLinesGlyph(color: PlayerChrome.text),
              if (width >= 1120) ...[
                const SizedBox(width: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: Text(
                    _tracks.where((t) => t.id == _track).firstOrNull?.label ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.xs, color: PlayerChrome.text),
                  ),
                ),
              ],
            ],
          ),
          gap,
        ],
        if (w.overlays.isNotEmpty) ...[_OverlaysButton(overlays: w.overlays), gap],
      ],
      speed,
      gap,
      mute,
      if (width >= 640) ...[
        gap,
        ScrubRange(value: _muted ? 0 : _volume, onChanged: _setVolume, label: l10n.playerVolume),
      ],
      for (final x in w.extra) ...[gap, x],
      if (compact)
        _BarMenu(
          label: l10n.assetMore,
          entries: _pictureMenu,
          children: const [Icon(LucideIcons.moreHorizontal, size: 15, color: PlayerChrome.text)],
        ),
      full,
    ];
    final stacked = width < 340 || (w.extra.isNotEmpty && width < 440);
    return ColoredBox(
      color: PlayerChrome.bar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: compact ? 34 : 40,
              child: Row(
                children: [
                  play,
                  if (width >= 520) ...[
                    gap,
                    PlayerCtl(
                      label: l10n.playerPreviousFrame,
                      onTap: () => _step(-1),
                      child: const Icon(LucideIcons.stepBack),
                    ),
                    gap,
                    PlayerCtl(
                      label: l10n.playerNextFrame,
                      onTap: () => _step(1),
                      child: const Icon(LucideIcons.stepForward),
                    ),
                  ],
                  gap,
                  Expanded(child: stamp),
                  ...edits,
                  if (!compact) const Spacer(),
                  if (!stacked) ...actions,
                ],
              ),
            ),
            if (stacked)
              SizedBox(
                height: 28,
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
              ),
          ],
        ),
      ),
    );
  }
}

/// The Overlays menu of the control bar, as plain as the speed button: the icon turns the
/// accent colour and shows how many are on; the menu stays open so several can be switched in
/// one go.
class _OverlaysButton extends StatelessWidget {
  const _OverlaysButton({required this.overlays});
  final List<PlayerOverlayOption> overlays;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final on = overlays.where((o) => o.on).length;
    final color = on > 0 ? c.accent : PlayerChrome.text;
    return PlayerTip(
      message: l10n.playerOverlays,
      child: Semantics(
        button: true,
        label: l10n.playerOverlays,
        child: Builder(
          builder: (anchor) => Hoverable(
            onTap: () => unawaited(_open(anchor)),
            builder: (context, hover) => Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: hover ? PlayerChrome.white10 : null,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.layers, size: 16, color: color),
                  if (on > 0) ...[
                    const SizedBox(width: 4),
                    Text(
                      '$on',
                      style: MamType.mono(size: MamType.xs, color: color),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Above the button, its right edge on the button's.
  Future<void> _open(BuildContext anchor) async {
    final overlay = Overlay.of(anchor).context.findRenderObject()! as RenderBox;
    final box = anchor.findRenderObject()! as RenderBox;
    final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    await showMenu<void>(
      context: anchor,
      position: RelativeRect.fromLTRB(
        rect.right - 1,
        rect.top - 2,
        overlay.size.width - rect.right,
        overlay.size.height - rect.top + 2,
      ),
      constraints: const BoxConstraints(minWidth: 192),
      items: [_OverlaysHeading(anchor.l10n.playerShowOnPicture), for (final o in overlays) _OverlayEntry(o)],
    );
  }
}

class _OverlaysHeading extends PopupMenuEntry<void> {
  const _OverlaysHeading(this.label);
  final String label;

  @override
  double get height => 22;
  @override
  bool represents(void value) => false;
  @override
  State<_OverlaysHeading> createState() => _OverlaysHeadingState();
}

class _OverlaysHeadingState extends State<_OverlaysHeading> {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
    child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: MamType.label(context)),
  );
}

/// One overlay in the menu: icon, label and a check when on. Choosing it switches it and
/// leaves the menu open (the web's `keepOpen`).
class _OverlayEntry extends PopupMenuEntry<void> {
  const _OverlayEntry(this.option);
  final PlayerOverlayOption option;

  @override
  double get height => NativeMenu.itemHeight;
  @override
  bool represents(void value) => false;
  @override
  State<_OverlayEntry> createState() => _OverlayEntryState();
}

class _OverlayEntryState extends State<_OverlayEntry> {
  late bool _on = widget.option.on;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final desktop = NativeMenu.desktop;
    final fg = _hover && desktop ? Colors.white : c.fg;
    return Semantics(
      checked: _on,
      label: widget.option.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            widget.option.onToggle();
            setState(() => _on = !_on);
          },
          child: Container(
            height: NativeMenu.itemHeight,
            padding: EdgeInsets.symmetric(horizontal: desktop ? 8 : 14),
            decoration: BoxDecoration(
              color: _hover && desktop ? c.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.menuItem),
            ),
            child: Row(
              children: [
                Icon(widget.option.icon, size: desktop ? 14 : 20, color: _hover && desktop ? Colors.white : c.fgMuted),
                SizedBox(width: desktop ? 7 : 12),
                Expanded(
                  child: Text(
                    widget.option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: desktop ? 13 : 16),
                  ),
                ),
                if (_on) ...[
                  const SizedBox(width: 12),
                  Icon(
                    Icons.check_rounded,
                    size: desktop ? 13 : 18,
                    color: _hover && desktop ? Colors.white : c.accent,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// IN / OUT in the control bar: a click sets the mark at the playhead; the timecode shown once
/// set jumps back to it (as Shift+I / Shift+O do).
class _MarkButton extends StatelessWidget {
  const _MarkButton({
    required this.out,
    required this.value,
    required this.fps,
    required this.width,
    required this.onMark,
    required this.onGo,
  });
  final bool out;
  final double? value;
  final double fps;
  final double width;
  final VoidCallback onMark;
  final VoidCallback onGo;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final set = value != null;
    final label = out ? l10n.playerMarkOutKey : l10n.playerMarkInKey;
    // The out point also names and saves the trim.
    final tip = '${out ? l10n.playerMarkOutSaveKey : l10n.playerMarkInKey}${set ? ' · ${toTimecode(value, fps)}' : ''}';
    final color = set ? c.cued : const Color(0xCCFFFFFF);
    return Container(
      height: 28,
      decoration: BoxDecoration(
        color: set ? c.cued.withValues(alpha: 0.1) : null,
        border: Border.all(color: set ? c.cued.withValues(alpha: 0.6) : PlayerChrome.white15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PlayerTip(
              message: tip,
              child: Semantics(
                button: true,
                label: label,
                child: Hoverable(
                  onTap: onMark,
                  builder: (context, hover) => Container(
                    color: hover ? PlayerChrome.white10 : null,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MarkGlyph(out: out, color: color),
                        if (width >= 400) ...[
                          const SizedBox(width: 4),
                          Text(
                            out ? 'OUT' : 'IN',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.275,
                              color: color,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (set && width >= 1160)
              PlayerTip(
                message: out ? l10n.playerGoToOut : l10n.playerGoToIn,
                child: Hoverable(
                  onTap: onGo,
                  builder: (context, hover) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: hover ? PlayerChrome.white10 : null,
                      border: Border(left: BorderSide(color: c.cued.withValues(alpha: 0.3))),
                    ),
                    child: Text(
                      toTimecode(value!, fps),
                      style: MamType.mono(size: MamType.xs, color: c.cued),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Trim and Marker in the control bar: bordered, in the trim's (video) or the marker's colour.
class _LogButton extends StatelessWidget {
  const _LogButton({
    required this.label,
    required this.text,
    required this.trim,
    required this.wide,
    required this.onTap,
    required this.icon,
  });
  final String label;
  final String text;
  final bool trim;
  final bool wide;
  final VoidCallback? onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final tone = trim ? c.typeVideo : c.warn;
    return PlayerTip(
      message: label,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        child: Opacity(
          opacity: onTap == null ? 0.35 : 1,
          child: Hoverable(
            onTap: onTap,
            builder: (context, hover) => Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: hover ? tone.withValues(alpha: 0.15) : null,
                border: Border.all(color: tone.withValues(alpha: 0.5)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14, color: tone),
                  if (wide) ...[
                    const SizedBox(width: 4),
                    Text(
                      text,
                      style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: tone),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A control-bar menu button (audio track, speed): h 28, opens above, aligned to its end.
class _BarMenu extends StatelessWidget {
  const _BarMenu({required this.label, required this.entries, required this.children});
  final String label;
  final List<MenuEntry> Function() entries;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Builder(
      builder: (anchor) => Hoverable(
        onTap: () => unawaited(showMenuEntriesAt(anchor, entries(), above: true)),
        builder: (context, hover) => Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: hover ? PlayerChrome.white10 : null, borderRadius: BorderRadius.circular(6)),
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    ),
  );
}

/// Scrub bar with the buffered range, the in / out range, trims and markers, and a hover
/// timecode (the track is inset so the knob never hangs outside the player).
class _Scrubber extends StatefulWidget {
  const _Scrubber({
    required this.clock,
    required this.duration,
    required this.buffered,
    required this.fps,
    required this.marks,
    required this.inPoint,
    required this.outPoint,
  });
  final PlaybackClock clock;
  final double duration;
  final double buffered;
  final double fps;
  final List<CloudMark> marks;
  final double? inPoint;
  final double? outPoint;

  @override
  State<_Scrubber> createState() => _ScrubberState();
}

class _ScrubberState extends State<_Scrubber> {
  double? _hover;
  bool _over = false;
  double _width = 1;

  double _at(double x) => (x / _width).clamp(0.0, 1.0) * widget.duration;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final clock = widget.clock;
    return Semantics(
      slider: true,
      label: context.l10n.playerPosition,
      child: Container(
        height: 20,
        color: PlayerChrome.bar,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: LayoutBuilder(
          builder: (context, box) {
            _width = math.max(1, box.maxWidth);
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _over = true),
              onHover: (e) => setState(() => _hover = _at(e.localPosition.dx)),
              onExit: (_) => setState(() {
                _over = false;
                _hover = null;
              }),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => clock.seek(_at(d.localPosition.dx)),
                onHorizontalDragStart: (d) {
                  clock.beginScrub();
                  clock.scrubTo(_at(d.localPosition.dx));
                },
                onHorizontalDragUpdate: (d) {
                  setState(() => _hover = _at(d.localPosition.dx));
                  clock.scrubTo(_at(d.localPosition.dx));
                },
                onHorizontalDragEnd: (_) => clock.endScrub(),
                onHorizontalDragCancel: clock.endScrub,
                child: ValueListenableBuilder<double>(
                  valueListenable: clock.position,
                  builder: (context, t, _) => CustomPaint(
                    size: Size(_width, 20),
                    painter: _ScrubPainter(
                      time: t,
                      duration: widget.duration,
                      buffered: widget.buffered,
                      marks: widget.marks,
                      inPoint: widget.inPoint,
                      outPoint: widget.outPoint,
                      hover: _over,
                      colors: c,
                    ),
                    child: _hover == null
                        ? null
                        : Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                // Kept inside the bar at both ends.
                                left: (widget.duration > 0 ? _hover! / widget.duration * _width : 0.0).clamp(
                                  math.min(40.0, _width / 2),
                                  math.max(_width - 40, _width / 2),
                                ),
                                bottom: 20 + 4,
                                child: FractionalTranslation(
                                  translation: const Offset(-0.5, 0),
                                  child: IgnorePointer(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xD9000000),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        toTimecode(_hover!, widget.fps),
                                        style: MamType.mono(size: MamType.xs2, color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ScrubPainter extends CustomPainter {
  _ScrubPainter({
    required this.time,
    required this.duration,
    required this.buffered,
    required this.marks,
    required this.inPoint,
    required this.outPoint,
    required this.hover,
    required this.colors,
  });
  final double time;
  final double duration;
  final double buffered;
  final List<CloudMark> marks;
  final double? inPoint;
  final double? outPoint;
  final bool hover;
  final MamColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = colors;
    final w = size.width, mid = size.height / 2;
    double x(double s) => duration > 0 ? (s / duration).clamp(0.0, 1.0) * w : 0;
    // Trims: a slim band under the track.
    for (final m in marks.where((m) => !m.marker)) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x(m.start), size.height - 2 - 3, x(m.end), size.height - 2),
          const Radius.circular(2),
        ),
        Paint()..color = c.typeVideo.withValues(alpha: 0.9),
      );
    }
    final th = hover ? 6.0 : 4.0;
    final track = RRect.fromRectAndRadius(Rect.fromLTWH(0, mid - th / 2, w, th), Radius.circular(th / 2));
    canvas
      ..save()
      ..clipRRect(track)
      ..drawRect(track.outerRect, Paint()..color = const Color(0x26FFFFFF))
      ..drawRect(Rect.fromLTRB(0, track.top, x(buffered), track.bottom), Paint()..color = const Color(0x33FFFFFF));
    if (inPoint != null) {
      final a = x(inPoint!);
      final b = outPoint != null && outPoint! > inPoint! ? x(outPoint!) : a + 2;
      canvas.drawRect(Rect.fromLTRB(a, track.top, b, track.bottom), Paint()..color = c.cued.withValues(alpha: 0.6));
    }
    canvas
      ..drawRect(Rect.fromLTRB(0, track.top, x(time), track.bottom), Paint()..color = c.accent)
      ..restore();
    // In / out edges and markers sit on the track.
    for (final p in [inPoint, outPoint]) {
      if (p == null) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x(p), mid), width: 2, height: 12),
          const Radius.circular(1),
        ),
        Paint()..color = c.cued,
      );
    }
    for (final m in marks.where((m) => m.marker)) {
      canvas
        ..save()
        ..translate(x(m.start), mid)
        ..rotate(math.pi / 4);
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 8, height: 8),
        const Radius.circular(1),
      );
      canvas
        ..drawRRect(r, Paint()..color = c.warn)
        ..drawRRect(
          r.deflate(0.5),
          Paint()
            ..color = const Color(0x66000000)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        )
        ..restore();
    }
    // The knob: white with a dark ring (a little larger on hover).
    final k = hover ? 6.25 : 5.0;
    final at = Offset(x(time), mid);
    canvas
      ..drawCircle(at, k + 2 * (hover ? 1.25 : 1), Paint()..color = const Color(0x73000000))
      ..drawCircle(at, k, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_ScrubPainter old) =>
      old.time != time ||
      old.duration != duration ||
      old.buffered != buffered ||
      old.marks != marks ||
      old.inPoint != inPoint ||
      old.outPoint != outPoint ||
      old.hover != hover ||
      old.colors != colors;
}

/// Nothing to play yet (no proxy): the poster faded, with why over it.
class PlayerUnavailable extends StatelessWidget {
  const PlayerUnavailable({super.key, required this.message, this.poster});
  final String message;
  final Widget? poster;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.mam.stage,
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (poster != null) Opacity(opacity: 0.4, child: poster),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(4)),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.sm, color: const Color(0xE6FFFFFF)),
            ),
          ),
        ),
      ],
    ),
  );
}
