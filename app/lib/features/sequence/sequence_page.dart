import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/player/player_parts.dart';
import '../../shared/player/timecode.dart';
import '../../shared/ui/results/workspace.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_asset_viewers.dart' show imageSource, isPublicMediaUrl;
import 'sequence.dart';

/// What the sequence player shows when opened from a selection: handed over in memory by the
/// screen that opened it (the web's `useSequenceHandoff`).
final sequenceHandoffProvider = NotifierProvider<SequenceHandoff, ({String title, List<CloudAsset> assets})>(
  SequenceHandoff.new,
);

class SequenceHandoff extends Notifier<({String title, List<CloudAsset> assets})> {
  @override
  ({String title, List<CloudAsset> assets}) build() => (title: '', assets: const []);

  void set(String title, List<CloudAsset> assets) => state = (title: title, assets: assets);
}

/// Plays the image sequence(s) among these assets (a selection or the results on screen). Their
/// ids go in the address too, so the page can read them again without the handover.
void openSequence(BuildContext context, WidgetRef ref, String title, List<CloudAsset> assets) {
  final images = [for (final a in assets) if (a.isImage) a].take(maxSequenceFrames * 2).toList();
  ref.read(sequenceHandoffProvider.notifier).set(title, images);
  final ids = images.map((a) => a.id).join(',');
  unawaited(context.push(Uri(path: '/sequence', queryParameters: {'ids': ids}).toString()));
}

/// Plays numbered stills (a render, a time-lapse, a scanned reel) as one clip at a chosen frame
/// rate, from a folder (`/sequence?bin=12`) or a selection (`/sequence?ids=…`): the web's
/// `components/sequence/sequence-player.tsx`. Frames are decoded into memory, so stepping is
/// instant; a missing frame holds the one before it and is marked on the bar.
class SequencePage extends ConsumerStatefulWidget {
  const SequencePage({super.key, this.bin, this.ids = const []});

  final int? bin;
  final List<int> ids;

  @override
  ConsumerState<SequencePage> createState() => _SequencePageState();
}

class _SequencePageState extends ConsumerState<SequencePage> {
  /// The assets to look in; null while they are read.
  List<CloudAsset>? _assets;
  List<ImageSequence> _sequences = const [];
  String _title = '';
  String? _chosen;

  @override
  void initState() {
    super.initState();
    if (widget.bin == null) {
      // A selection handed over in memory (all of the ids in the address, or none asked for).
      final handed = ref.read(sequenceHandoffProvider);
      final have = {for (final a in handed.assets) a.id};
      if (widget.ids.every(have.contains)) {
        final want = widget.ids.toSet();
        _show([for (final a in handed.assets) if (want.isEmpty || want.contains(a.id)) a], handed.title);
        return;
      }
    }
    unawaited(Future.microtask(_load));
  }

  void _show(List<CloudAsset> assets, String title) {
    _assets = assets;
    _sequences = findSequences(assets);
    _title = title;
  }

  /// The assets of the folder (not its subfolders), or of the ids in the address.
  Future<void> _load() async {
    final api = ref.read(cloudApiProvider);
    final selection = context.l10n.browseSelection;
    final bin = widget.bin;
    final out = <CloudAsset>[];
    var title = '';
    try {
      if (bin != null) {
        for (var page = 0; out.length < maxSequenceFrames * 2; page++) {
          final p = await api.assets(bin, page: page);
          out.addAll(p.assets);
          if (p.assets.isEmpty || out.length >= p.total) break;
        }
        final bins = await api.binsById([bin]).catchError((Object _) => <CloudBin>[]);
        title = bins.firstOrNull?.name ?? '';
      } else {
        final ids = widget.ids.take(maxSequenceFrames * 2).toList();
        for (var i = 0; i < ids.length && mounted; i += 6) {
          final batch = await Future.wait([
            for (final id in ids.skip(i).take(6))
              api.asset(id).then<CloudAsset?>((a) => a, onError: (Object _) => null),
          ]);
          out.addAll(batch.nonNulls);
        }
        title = selection;
      }
    } on CloudException catch (_) {
      // What was read so far is looked through.
    }
    if (mounted) setState(() => _show(out, title));
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(widget.bin != null ? '/library?bin=${widget.bin}' : '/library');
    }
  }

  static String _rateLabel(double r) => r == r.roundToDouble() ? '${r.round()}' : '$r';

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final ws = ref.watch(workspaceProvider);
    final rate = double.tryParse(ws.value('sequence.rate') ?? '') ?? 25;
    final loop = ws.flag('sequence.loop');

    if (_assets == null) return const MamLoading();
    final seq = _sequences.where((s) => s.key == _chosen).firstOrNull ?? _sequences.firstOrNull;
    if (seq == null) {
      return MamEmpty(
        title: l.seqNothingHere,
        body: l.seqNothingHereBody,
        action: MamButton(label: l.back, icon: LucideIcons.arrowLeft, onPressed: _back),
      );
    }
    // Stills the app cannot decode (EXR, DPX, TIFF…) always play from their thumbnails.
    final allDecodable = seq.frames.every((f) => decodableStill(f.asset));
    final full = allDecodable && ws.value('sequence.quality') != 'draft';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
          child: LayoutBuilder(
            builder: (context, box) {
              final heading = Text(
                l.seqTitle,
                style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
              );
              final title = Text(
                _title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
              );
              final back = MamButton(
                label: l.back,
                icon: LucideIcons.arrowLeft,
                size: MamButtonSize.sm,
                variant: MamButtonVariant.ghost,
                onPressed: _back,
              );
              final right = [
                if (_sequences.length > 1)
                  MamSelect<String>(
                    value: seq.key,
                    width: 256,
                    tooltip: l.seqSequence,
                    options: [for (final s in _sequences) (s.key, '${s.pattern} (${s.first}–${s.last})')],
                    onChanged: (v) => setState(() => _chosen = v),
                  )
                else
                  Text(
                    seq.pattern,
                    key: const ValueKey('sequence-pattern'),
                    style: MamType.mono(size: MamType.sm, color: c.fg),
                  ),
                MamSelect<double>(
                  value: sequenceRates.contains(rate) ? rate : 25,
                  width: 112,
                  tooltip: l.infoFrameRate,
                  options: [
                    for (final r in sequenceRates)
                      (r, r < 1 ? l.seqSecondsPerFrame('${(1 / r).round()}') : l.fpsShort(_rateLabel(r))),
                  ],
                  onChanged: (v) => unawaited(ref.setPagePref('sequence.rate', '$v')),
                ),
                Tooltip(
                  message: allDecodable ? l.seqFullImagesTip : l.seqThumbnailsOnlyTip,
                  waitDuration: MamMotion.tooltip,
                  child: Semantics(
                    label: l.proxyQuality,
                    container: true,
                    child: MamSegmented<bool>(
                      selected: full,
                      dense: true,
                      onChanged: allDecodable
                          ? (v) => unawaited(ref.setPagePref('sequence.quality', v ? 'full' : 'draft'))
                          : null,
                      segments: [
                        MamSegment(value: true, label: l.seqFullImages),
                        MamSegment(value: false, label: l.libOptThumbnails),
                      ],
                    ),
                  ),
                ),
              ];
              // One row with the controls at the end, else wrapped as the web's flex-wrap does.
              if (box.maxWidth >= 760) {
                return Row(
                  children: [
                    back,
                    const SizedBox(width: 12),
                    heading,
                    if (_title.isNotEmpty) ...[const SizedBox(width: 12), Flexible(child: title)],
                    const Spacer(),
                    for (final (i, w) in right.indexed) ...[if (i > 0) const SizedBox(width: 12), w],
                  ],
                );
              }
              return Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [back, heading, if (_title.isNotEmpty) title, ...right],
              );
            },
          ),
        ),
        Expanded(
          child: SequencePlayer(
            key: ValueKey('${seq.key}:$full'),
            seq: seq,
            full: full,
            rate: rate,
            loop: loop,
            onLoop: () => unawaited(ref.setPagePref('sequence.loop', !loop)),
          ),
        ),
      ],
    );
  }
}

/// The flipbook: the frame at the playhead drawn from memory, the frame bar, and the controls.
class SequencePlayer extends ConsumerStatefulWidget {
  const SequencePlayer({
    super.key,
    required this.seq,
    required this.full,
    required this.rate,
    required this.loop,
    required this.onLoop,
  });

  final ImageSequence seq;

  /// Full images, else the thumbnails.
  final bool full;
  final double rate;
  final bool loop;
  final VoidCallback onLoop;

  @override
  ConsumerState<SequencePlayer> createState() => _SequencePlayerState();
}

class _SequencePlayerState extends ConsumerState<SequencePlayer> with SingleTickerProviderStateMixin {
  /// Images read at once while a sequence loads.
  static const _loaders = 6;

  /// Full images are decoded at most this wide (every frame is held in memory).
  static const _maxWidth = 1920;

  late final List<FrameSlot> _slots = frameSlots(widget.seq);
  late final List<ui.Image?> _images = List.filled(widget.seq.frames.length, null);

  /// Frames read or given up on (a failed one is not waited for).
  late final List<bool> _settled = List.filled(widget.seq.frames.length, false);
  var _loaded = 0;
  var _failed = 0;
  var _cancelled = false;

  /// The last frame drawn, kept on screen while the one at the playhead loads.
  ui.Image? _drawn;
  var _pos = 0;
  var _playing = false;
  var _waiting = false;
  late final Ticker _ticker = createTicker(_tick);
  var _from = 0;
  var _start = Duration.zero;
  var _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_windowKey);
    unawaited(Future.microtask(_load));
  }

  @override
  void didUpdateWidget(SequencePlayer old) {
    super.didUpdateWidget(old);
    // A new rate goes on from the frame on screen.
    if (old.rate != widget.rate) {
      _from = _pos;
      _start = _elapsed;
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    HardwareKeyboard.instance.removeHandler(_windowKey);
    _ticker.dispose();
    for (final image in _images) {
      image?.dispose();
    }
    super.dispose();
  }

  // ---- loading -----------------------------------------------------------------------------

  /// Reads every frame into memory, a few at a time and in order, so playback can start early.
  Future<void> _load() async {
    if (_cancelled) return;
    final client = ref.read(cloudClientProvider);
    final objectStorage = ref.read(cloudAccountProvider).project?.objectStorage ?? true;
    final frames = widget.seq.frames;
    var next = 0;
    Future<void> worker() async {
      while (!_cancelled && next < frames.length) {
        final i = next++;
        final a = frames[i].asset;
        final raw = widget.full ? imageSource(a, objectStorage: objectStorage) : a.thumbnailUrl;
        ui.Image? image;
        if (raw != null && raw.isNotEmpty && a.ready && isPublicMediaUrl(raw, client.server)) {
          try {
            image = await CloudClient.io(() => _decode(client, raw));
          } on Object catch (_) {
            // Counted as unreadable below.
          }
        }
        if (_cancelled) {
          image?.dispose();
          return;
        }
        setState(() {
          _images[i] = image;
          _settled[i] = true;
          if (image == null) _failed++;
          _loaded++;
        });
      }
    }

    await Future.wait([for (var k = 0; k < _loaders; k++) worker()]);
  }

  static Future<ui.Image> _decode(CloudClient client, String url) async {
    final bytes = await client.bytes(url);
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) =>
          w > _maxWidth ? const ui.TargetImageSize(width: _maxWidth) : ui.TargetImageSize(width: w, height: h),
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  // ---- playback ----------------------------------------------------------------------------

  /// The playhead follows the clock; it waits on a frame that has not loaded yet.
  void _tick(Duration elapsed) {
    _elapsed = elapsed;
    var p = _from + ((elapsed - _start).inMicroseconds * widget.rate / Duration.microsecondsPerSecond).floor();
    if (p >= _slots.length) {
      if (!widget.loop) {
        _ticker.stop();
        setState(() {
          _pos = _slots.length - 1;
          _playing = false;
          _waiting = false;
        });
        return;
      }
      _from = 0;
      _start = elapsed;
      p = 0;
    }
    if (!_settled[_slots[p].frame]) {
      if (!_waiting) setState(() => _waiting = true);
      _from = _pos;
      _start = elapsed;
    } else if (_waiting || p != _pos) {
      setState(() {
        _waiting = false;
        _pos = p;
      });
    }
  }

  void _go(int p) {
    if (_playing) _ticker.stop();
    setState(() {
      _playing = false;
      _waiting = false;
      _pos = p.clamp(0, _slots.length - 1);
    });
  }

  void _toggle() {
    if (_playing) {
      _ticker.stop();
      setState(() {
        _playing = false;
        _waiting = false;
      });
      return;
    }
    setState(() {
      if (_pos >= _slots.length - 1) _pos = 0;
      _playing = true;
    });
    _from = _pos;
    _start = _elapsed = Duration.zero;
    _ticker.start();
  }

  /// Keys while the page is in front (as the player's): not while typing, nor with a dialog or
  /// menu over it. Space/K, ←/→ (Shift: 10 frames), Home/End.
  bool _windowKey(KeyEvent e) {
    if (!mounted || e is KeyUpEvent) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        (focused.widget is EditableText || focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return false;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) return false;
    final k = e.logicalKey;
    final step = keys.isShiftPressed ? 10 : 1;
    if (e is KeyRepeatEvent && k != LogicalKeyboardKey.arrowLeft && k != LogicalKeyboardKey.arrowRight) return true;
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      _toggle();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _go(_pos - step);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _go(_pos + step);
    } else if (k == LogicalKeyboardKey.home) {
      _go(0);
    } else if (k == LogicalKeyboardKey.end) {
      _go(_slots.length - 1);
    } else {
      return false;
    }
    return true;
  }

  // ---- view --------------------------------------------------------------------------------

  Widget _badge(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
    child: Text(text, style: MamType.mono(size: MamType.xs, color: Colors.white, weight: FontWeight.w600)),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final seq = widget.seq;
    final slot = _slots[_pos];
    final image = _images[slot.frame];
    if (image != null) _drawn = image;
    final drawn = _drawn;
    final frameAsset = seq.frames[slot.frame].asset;
    final total = seq.frames.length;
    final stats = [
      l.seqNFrames(total),
      if (seq.missing.isNotEmpty) l.seqNMissing(seq.missing.length),
      if (_failed > 0) l.seqNUnreadable(_failed),
      if (_loaded < total) l.seqLoadingNOfTotal(_loaded, total),
    ].join(' · ');
    const white45 = Color(0x73FFFFFF), white60 = Color(0x99FFFFFF), white70 = Color(0xB3FFFFFF);

    return ColoredBox(
      color: c.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: drawn != null
                        ? SequenceFrameView(
                            key: const ValueKey('sequence-canvas'),
                            number: slot.number,
                            image: drawn,
                            label: l.seqFrameN(slot.number),
                          )
                        : _loaded < total
                        ? const Center(child: PlayerSpinner())
                        : null,
                  ),
                  Positioned(top: 12, left: 12, child: _badge('${slot.number}', const Color(0xB3000000))),
                  if (slot.missing)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Semantics(liveRegion: true, child: _badge(l.seqFrameMissing(slot.number), c.danger)),
                    ),
                  if (_waiting) const Center(child: PlayerSpinner()),
                  if (_loaded < total)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 2,
                      child: Semantics(
                        label: l.seqLoadingFrames,
                        value: '$_loaded / $total',
                        child: LinearProgressIndicator(
                          value: _loaded / total,
                          minHeight: 2,
                          color: c.accent,
                          backgroundColor: PlayerChrome.white10,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // The bar: one step per frame slot; red ticks where a frame is missing.
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            decoration: const BoxDecoration(
              color: PlayerChrome.bar,
              border: Border(top: BorderSide(color: PlayerChrome.white10)),
            ),
            child: _FrameBar(
              count: _slots.length,
              pos: _pos,
              missing: [for (final n in seq.missing) n - seq.first],
              label: l.libFrame,
              first: seq.first,
              onChanged: _go,
            ),
          ),
          Container(
            height: 40,
            color: PlayerChrome.bar,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: LayoutBuilder(
              builder: (context, box) => ClipRow(
                children: [
                  PlayerCtl(label: l.seqFirstFrame, onTap: () => _go(0), child: const Icon(LucideIcons.skipBack)),
                  PlayerCtl(
                    label: l.playerPreviousFrame,
                    onTap: () => _go(_pos - 1),
                    child: const Icon(LucideIcons.stepBack),
                  ),
                  PlayerCtl(
                    label: _playing ? l.playerPauseKey : l.playerPlayKey,
                    onTap: _toggle,
                    child: Icon(_playing ? LucideIcons.pause : LucideIcons.play),
                  ),
                  PlayerCtl(
                    label: l.playerNextFrame,
                    onTap: () => _go(_pos + 1),
                    child: const Icon(LucideIcons.stepForward),
                  ),
                  PlayerCtl(
                    label: l.seqLastFrame,
                    onTap: () => _go(_slots.length - 1),
                    child: const Icon(LucideIcons.skipForward),
                  ),
                  const SizedBox(width: 8),
                  Text.rich(
                    key: const ValueKey('sequence-position'),
                    TextSpan(
                      children: [
                        TextSpan(text: '${slot.number}', style: const TextStyle(color: Colors.white)),
                        TextSpan(text: ' / ${seq.first}–${seq.last}', style: const TextStyle(color: white45)),
                      ],
                    ),
                    style: MamType.mono(size: MamType.sm),
                  ),
                  if (box.maxWidth >= 640) ...[
                    const SizedBox(width: 12),
                    Text(
                      toTimecode(_pos / widget.rate, widget.rate < 1 ? 1 : widget.rate),
                      style: MamType.mono(size: MamType.sm, color: white70),
                    ),
                  ],
                  const Spacer(),
                  if (box.maxWidth >= 768) ...[
                    Text(stats, style: TextStyle(fontSize: MamType.xs, color: white60)),
                    const SizedBox(width: 4),
                  ],
                  PlayerCtl(
                    label: widget.loop ? l.seqLoopOn : l.seqLoopOff,
                    active: widget.loop,
                    onTap: widget.onLoop,
                    child: const Icon(LucideIcons.repeat),
                  ),
                  _OpenFrame(asset: frameAsset, label: l.seqOpenThisFrame),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The frame at the playhead, drawn from its decoded image.
class SequenceFrameView extends StatelessWidget {
  const SequenceFrameView({super.key, required this.number, required this.image, required this.label});

  /// The frame number shown (a missing one shows the image of the frame before it).
  final int number;
  final ui.Image image;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: label,
    child: RawImage(image: image, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
  );
}

/// "Open this frame": the asset of the frame on screen, with its name.
class _OpenFrame extends StatelessWidget {
  const _OpenFrame({required this.asset, required this.label});
  final CloudAsset asset;
  final String label;

  @override
  Widget build(BuildContext context) => PlayerTip(
    message: label,
    child: Semantics(
      link: true,
      label: label,
      child: Hoverable(
        onTap: () => unawaited(context.push('/asset?id=${asset.id}', extra: asset)),
        builder: (context, hover) => Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: hover ? PlayerChrome.white10 : null, borderRadius: BorderRadius.circular(4)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.externalLink, size: 16, color: PlayerChrome.text),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 192),
                child: Text(
                  asset.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.xs, color: PlayerChrome.text),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The frame bar: a step per slot, the accent up to the playhead, and a red tick on each
/// missing frame ([missing] are slot indexes; slot i is frame [first] + i).
class _FrameBar extends StatelessWidget {
  const _FrameBar({
    required this.count,
    required this.pos,
    required this.missing,
    required this.label,
    required this.first,
    required this.onChanged,
  });

  final int count;
  final int pos;
  final List<int> missing;
  final String label;
  final int first;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        int at(double x) => count <= 1 ? 0 : ((x / w).clamp(0.0, 1.0) * (count - 1)).round();
        return Semantics(
          slider: true,
          label: label,
          value: '${first + pos}',
          increasedValue: '${first + math.min(pos + 1, count - 1)}',
          decreasedValue: '${first + math.max(pos - 1, 0)}',
          onIncrease: () => onChanged(pos + 1),
          onDecrease: () => onChanged(pos - 1),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => onChanged(at(d.localPosition.dx)),
              onHorizontalDragUpdate: (d) => onChanged(at(d.localPosition.dx)),
              child: CustomPaint(
                size: Size(w, 12),
                painter: _FrameBarPainter(
                  progress: count > 1 ? pos / (count - 1) : 0,
                  ticks: [for (final m in missing) count > 1 ? m / (count - 1) : 0],
                  on: c.accent,
                  danger: c.danger,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FrameBarPainter extends CustomPainter {
  _FrameBarPainter({required this.progress, required this.ticks, required this.on, required this.danger});
  final double progress;
  final List<double> ticks;
  final Color on, danger;

  @override
  void paint(Canvas canvas, Size size) {
    final top = (size.height - 6) / 2;
    final x = size.width * progress;
    canvas
      ..drawRect(Rect.fromLTWH(0, top, x, 6), Paint()..color = on)
      ..drawRect(Rect.fromLTWH(x, top, size.width - x, 6), Paint()..color = PlayerChrome.white15);
    final tick = Paint()..color = danger;
    for (final t in ticks) {
      canvas.drawRect(Rect.fromLTWH(math.min(size.width * t, size.width - 2), top, 2, 6), tick);
    }
    final tx = math.min(math.max(x - 2, 0.0), size.width - 4);
    canvas.drawRect(Rect.fromLTWH(tx, top - 3, 4, 12), Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_FrameBarPainter old) =>
      old.progress != progress || old.ticks.length != ticks.length || old.on != on || old.danger != danger;
}
