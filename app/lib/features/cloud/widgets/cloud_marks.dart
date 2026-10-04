import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../domain/services/media_player.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/context_menu.dart';
import '../../../shared/widgets/native_menu.dart';
import '../cloud_asset_details.dart';

const _markerColor = Color(0xFFF59E0B);
const _trimColor = Color(0xFF3B82F6);

/// Non-drop timecode (HH:MM:SS:FF) of [seconds] at [fps], as the web app shows it.
String timecode(double seconds, double fps) {
  final nominal = math.max(1, fps.round());
  final frames = math.max(0, (seconds * fps).round());
  final s = frames ~/ nominal;
  return [s ~/ 3600, s ~/ 60 % 60, s % 60, frames % nominal].map((p) => '$p'.padLeft(2, '0')).join(':');
}

/// Seconds of "HH:MM:SS:FF", "HH:MM:SS(.mmm)" or plain seconds; null when unreadable.
double? parseTimecode(String text, double fps) {
  final t = text.trim();
  final parts = t.split(':');
  if (parts.length == 4) {
    final n = parts.map(int.tryParse).toList();
    if (n.contains(null) || n[3]! >= math.max(1, fps.round())) return null;
    return ((n[0]! * 3600 + n[1]! * 60 + n[2]!) * fps.round() + n[3]!) / fps;
  }
  if (parts.length == 3) {
    final n = parts.map(double.tryParse).toList();
    if (n.contains(null)) return null;
    return n[0]! * 3600 + n[1]! * 60 + n[2]!;
  }
  return double.tryParse(t);
}

double _snap(double seconds, double fps, double duration) =>
    (seconds * fps).round().clamp(0, (duration * fps).floor()) / fps;

/// Under the player: add a marker at the playhead, or Mark In then Mark Out for a trim,
/// with the marks laid out on a strip that seeks where it is tapped.
class MarkBar extends ConsumerStatefulWidget {
  const MarkBar({super.key, required this.assetId, required this.player, required this.fps, required this.duration});

  final int assetId;
  final MediaPlayer player;
  final double fps;
  final double duration;

  @override
  ConsumerState<MarkBar> createState() => _MarkBarState();
}

class _MarkBarState extends ConsumerState<MarkBar> {
  double? _in;
  StreamSubscription<Duration>? _position;

  double get _now => _snap(widget.player.position.inMilliseconds / 1000, widget.fps, _duration);
  double get _duration => widget.duration > 0 ? widget.duration : widget.player.duration.inMilliseconds / 1000;

  @override
  void initState() {
    super.initState();
    _position = widget.player.positionStream.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(_position?.cancel());
    super.dispose();
  }

  Future<void> _marker() async {
    unawaited(widget.player.pause());
    await editMark(
      context,
      ref,
      widget.assetId,
      CloudMark(id: 0, name: '', start: _now, marker: true),
      widget.fps,
      _duration,
      widget.player,
    );
  }

  Future<void> _markOut() async {
    final start = _in!;
    final end = _now;
    if (end - start < 1 / widget.fps) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.markOutAfterIn)));
      return;
    }
    unawaited(widget.player.pause());
    setState(() => _in = null);
    await editMark(
      context,
      ref,
      widget.assetId,
      CloudMark(id: 0, name: '', start: start, end: end),
      widget.fps,
      _duration,
      widget.player,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final marks = ref.watch(cloudAssetDetailsProvider(widget.assetId).select((d) => d.marks.value)) ?? const [];
    final busy = ref.watch(cloudAssetDetailsProvider(widget.assetId).select((d) => d.busy));
    final pending = _in;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MarkStrip(
            marks: marks,
            duration: _duration,
            position: widget.player.position.inMilliseconds / 1000,
            pendingIn: pending,
            onSeek: (t) => unawaited(widget.player.seek(Duration(milliseconds: (t * 1000).round()))),
          ),
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              Text(
                timecode(widget.player.position.inMilliseconds / 1000, widget.fps),
                style: theme.textTheme.bodySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
              const Spacer(),
              if (pending == null) ...[
                _MarkButton(
                  icon: Icons.flag_rounded,
                  color: _markerColor,
                  label: l10n.markMarker,
                  onPressed: busy ? null : () => unawaited(_marker()),
                ),
                const SizedBox(width: Gap.sm),
                _MarkButton(
                  icon: Icons.content_cut_rounded,
                  color: _trimColor,
                  label: l10n.markIn,
                  onPressed: busy || _now >= _duration - 1 / widget.fps ? null : () => setState(() => _in = _now),
                ),
              ] else ...[
                Flexible(
                  child: Text(
                    l10n.markPending(timecode(pending, widget.fps)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: _trimColor, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                IconButton(
                  tooltip: l10n.cancel,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() => _in = null),
                ),
                _MarkButton(
                  icon: Icons.content_cut_rounded,
                  color: _trimColor,
                  label: l10n.markOut,
                  onPressed: () => unawaited(_markOut()),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MarkButton extends StatelessWidget {
  const _MarkButton({required this.icon, required this.color, required this.label, this.onPressed});
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    style: FilledButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    onPressed: onPressed,
    icon: Icon(icon, size: 16, color: onPressed == null ? null : color),
    label: Text(label),
  );
}

/// The marks across the length of the video: trims as bars, markers as flags, the playhead
/// and a pending In point; tapping or dragging seeks.
class MarkStrip extends StatelessWidget {
  const MarkStrip({
    super.key,
    required this.marks,
    required this.duration,
    required this.position,
    required this.onSeek,
    this.pendingIn,
  });

  final List<CloudMark> marks;
  final double duration;
  final double position;
  final double? pendingIn;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        double at(double dx) => duration <= 0 ? 0 : (dx / c.maxWidth).clamp(0.0, 1.0) * duration;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => onSeek(at(d.localPosition.dx)),
          onHorizontalDragUpdate: (d) => onSeek(at(d.localPosition.dx)),
          child: CustomPaint(
            size: Size(c.maxWidth, 30),
            painter: _StripPainter(
              marks: marks,
              duration: duration,
              position: position,
              pendingIn: pendingIn,
              track: scheme.surfaceContainerHighest,
              playhead: scheme.onSurface,
            ),
          ),
        );
      },
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter({
    required this.marks,
    required this.duration,
    required this.position,
    required this.pendingIn,
    required this.track,
    required this.playhead,
  });

  final List<CloudMark> marks;
  final double duration;
  final double position;
  final double? pendingIn;
  final Color track;
  final Color playhead;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double t) => duration <= 0 ? 0 : (t / duration).clamp(0.0, 1.0) * size.width;
    final rail = RRect.fromRectAndRadius(Rect.fromLTWH(0, 10, size.width, 12), const Radius.circular(4));
    canvas.drawRRect(rail, Paint()..color = track);
    for (final m in marks.where((m) => !m.marker)) {
      final r = Rect.fromLTRB(x(m.start), 10, math.max(x(m.end), x(m.start) + 2), 22);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(3)),
        Paint()..color = _trimColor.withValues(alpha: 0.75),
      );
    }
    for (final m in marks.where((m) => m.marker)) {
      final dx = x(m.start);
      canvas.drawLine(
        Offset(dx, 4),
        Offset(dx, 26),
        Paint()
          ..color = _markerColor
          ..strokeWidth = 2,
      );
      canvas.drawPath(
        Path()
          ..moveTo(dx, 4)
          ..lineTo(dx + 7, 7)
          ..lineTo(dx, 10)
          ..close(),
        Paint()..color = _markerColor,
      );
    }
    if (pendingIn != null) {
      final from = x(pendingIn!), to = x(position);
      canvas.drawRect(
        Rect.fromLTRB(math.min(from, to), 10, math.max(from, to), 22),
        Paint()..color = _trimColor.withValues(alpha: 0.35),
      );
      canvas.drawLine(
        Offset(from, 6),
        Offset(from, 26),
        Paint()
          ..color = _trimColor
          ..strokeWidth = 2,
      );
    }
    final p = x(position);
    canvas.drawLine(
      Offset(p, 2),
      Offset(p, 28),
      Paint()
        ..color = playhead
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.position != position || old.marks != marks || old.pendingIn != pendingIn || old.duration != duration;
}

enum _MarkFilter { all, markers, trims }

enum _MarkAction { go, edit, copy, newAsset, delete }

/// The markers and trims of a cloud video: found by name, note or timecode, filtered by kind;
/// a tap goes there (a trim plays its range), the menu edits, copies or deletes.
class MarksPanel extends ConsumerStatefulWidget {
  const MarksPanel({super.key, required this.assetId, required this.fps, required this.duration, this.player});

  final int assetId;
  final double fps;
  final double duration;
  final MediaPlayer? player;

  @override
  ConsumerState<MarksPanel> createState() => _MarksPanelState();
}

class _MarksPanelState extends ConsumerState<MarksPanel> {
  final _query = TextEditingController();
  var _filter = _MarkFilter.all;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _go(CloudMark m) {
    final player = widget.player;
    if (player == null) return;
    unawaited(player.seek(Duration(milliseconds: (m.start * 1000).round())));
    if (!m.marker) unawaited(player.play());
  }

  Future<void> _act(CloudMark m, _MarkAction action) async {
    final l10n = context.l10n;
    final details = ref.read(cloudAssetDetailsProvider(widget.assetId).notifier);
    final messenger = ScaffoldMessenger.of(context);
    switch (action) {
      case _MarkAction.go:
        _go(m);
      case _MarkAction.edit:
        await editMark(context, ref, widget.assetId, m, widget.fps, widget.duration, widget.player);
      case _MarkAction.copy:
        await Clipboard.setData(
          ClipboardData(
            text: m.marker
                ? timecode(m.start, widget.fps)
                : '${timecode(m.start, widget.fps)} – ${timecode(m.end, widget.fps)}',
          ),
        );
        messenger.showSnackBar(SnackBar(content: Text(l10n.copied), duration: const Duration(seconds: 1)));
      case _MarkAction.newAsset:
        final error = await details.assetFromTrim(m);
        messenger.showSnackBar(SnackBar(content: Text(error ?? l10n.markNewAssetStarted(m.name))));
      case _MarkAction.delete:
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l10n.markDeleteTitle(m.name)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.delete),
              ),
            ],
          ),
        );
        if (ok != true) return;
        final error = await details.deleteMark(m);
        if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final state = ref.watch(cloudAssetDetailsProvider(widget.assetId)).marks;
    final all = state.value ?? const <CloudMark>[];
    final q = _query.text.trim().toLowerCase();
    final shown = [
      for (final m in all)
        if ((_filter == _MarkFilter.all || (_filter == _MarkFilter.markers) == m.marker) &&
            (q.isEmpty ||
                m.name.toLowerCase().contains(q) ||
                m.description.toLowerCase().contains(q) ||
                timecode(m.start, widget.fps).contains(q)))
          m,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, Gap.sm),
          child: TextField(
            controller: _query,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search, size: 18),
              hintText: l10n.markSearchHint,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.md),
          child: SegmentedButton<_MarkFilter>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              ButtonSegment(value: _MarkFilter.all, label: Text(l10n.markFilterAll(all.length))),
              ButtonSegment(
                value: _MarkFilter.markers,
                icon: const Icon(Icons.flag_rounded, size: 16, color: _markerColor),
                label: Text('${all.where((m) => m.marker).length}'),
              ),
              ButtonSegment(
                value: _MarkFilter.trims,
                icon: const Icon(Icons.content_cut_rounded, size: 16, color: _trimColor),
                label: Text('${all.where((m) => !m.marker).length}'),
              ),
            ],
            selected: {_filter},
            onSelectionChanged: (s) => setState(() => _filter = s.first),
          ),
        ),
        const SizedBox(height: Gap.sm),
        Expanded(
          child: state.loading && all.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : state.error != null && all.isEmpty
              ? Center(child: Text(state.error!, textAlign: TextAlign.center))
              : shown.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.xl),
                    child: Text(
                      all.isEmpty ? l10n.markEmpty : l10n.markNoMatches,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: Gap.lg),
                  itemCount: shown.length,
                  itemBuilder: (context, i) => _row(shown[i]),
                ),
        ),
      ],
    );
  }

  Widget _row(CloudMark m) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    List<PopupMenuEntry<_MarkAction>> menu(BuildContext context) => [
      NativeMenuItem(
        value: _MarkAction.go,
        icon: m.marker ? Icons.my_location_rounded : Icons.play_arrow_rounded,
        label: m.marker ? l10n.markGoTo : l10n.markPlay,
      ),
      NativeMenuItem(value: _MarkAction.edit, icon: Icons.edit_outlined, label: l10n.markEdit),
      NativeMenuItem(value: _MarkAction.copy, icon: Icons.content_copy_rounded, label: l10n.copyTimecode),
      if (!m.marker)
        NativeMenuItem(value: _MarkAction.newAsset, icon: Icons.library_add_outlined, label: l10n.markNewAsset),
      NativeMenu.divider,
      NativeMenuItem(
        value: _MarkAction.delete,
        icon: Icons.delete_outline_rounded,
        destructive: true,
        label: l10n.delete,
      ),
    ];
    return ContextMenuRegion<_MarkAction>(
      items: menu,
      onSelected: (a) => unawaited(_act(m, a)),
      child: ListTile(
        dense: true,
        leading: Icon(
          m.marker ? Icons.flag_rounded : Icons.content_cut_rounded,
          color: m.marker ? _markerColor : _trimColor,
        ),
        title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            m.marker
                ? timecode(m.start, widget.fps)
                : '${timecode(m.start, widget.fps)} → ${timecode(m.end, widget.fps)}',
            if (!m.marker) timecode(m.duration, widget.fps),
            if (m.description.isNotEmpty) m.description,
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        onTap: () => _go(m),
        trailing: PopupMenuButton<_MarkAction>(
          tooltip: l10n.moreActions,
          icon: const Icon(Icons.more_horiz, size: 20),
          onSelected: (a) => unawaited(_act(m, a)),
          itemBuilder: menu,
        ),
      ),
    );
  }
}

/// Creates or edits a mark: its name, In (and Out) as timecodes that can take the
/// playhead, step a frame or go there, and a note. A sheet on phones, a dialog elsewhere.
Future<void> editMark(
  BuildContext context,
  WidgetRef ref,
  int assetId,
  CloudMark mark,
  double fps,
  double duration,
  MediaPlayer? player,
) async {
  final compact = WindowSize.of(context).isCompact;
  final editor = _MarkEditor(assetId: assetId, mark: mark, fps: fps, duration: duration, player: player);
  if (compact) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: editor,
      ),
    );
  } else {
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: editor),
      ),
    );
  }
}

class _MarkEditor extends ConsumerStatefulWidget {
  const _MarkEditor({
    required this.assetId,
    required this.mark,
    required this.fps,
    required this.duration,
    this.player,
  });

  final int assetId;
  final CloudMark mark;
  final double fps;
  final double duration;
  final MediaPlayer? player;

  @override
  ConsumerState<_MarkEditor> createState() => _MarkEditorState();
}

class _MarkEditorState extends ConsumerState<_MarkEditor> {
  late final _name = TextEditingController(text: widget.mark.name);
  late final _note = TextEditingController(text: widget.mark.description);
  late final _in = TextEditingController(text: timecode(widget.mark.start, widget.fps));
  late final _out = TextEditingController(text: timecode(widget.mark.end, widget.fps));
  String? _error;
  var _saving = false;

  bool get _marker => widget.mark.marker;

  @override
  void dispose() {
    for (final c in [_name, _note, _in, _out]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final fps = widget.fps;
    final start = parseTimecode(_in.text, fps);
    final end = _marker ? start : parseTimecode(_out.text, fps);
    String? error;
    if (_name.text.trim().isEmpty) {
      error = l10n.markNameNeeded;
    } else if (start == null || end == null) {
      error = l10n.markTimecodeInvalid(math.max(1, fps.round()) - 1);
    } else if (start < 0 || end > widget.duration + 0.001 || start > widget.duration + 0.001) {
      error = l10n.markOutOfRange(timecode(widget.duration, fps));
    } else if (!_marker && end - start < 1 / fps - 1e-6) {
      error = l10n.markOutAfterIn;
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final mark = CloudMark(
      id: widget.mark.id,
      name: _name.text.trim(),
      description: _note.text.trim(),
      start: _snap(start!, fps, widget.duration),
      end: _marker ? 0 : _snap(end!, fps, widget.duration),
      marker: _marker,
    );
    final failed = await ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).saveMark(mark);
    if (!mounted) return;
    if (failed != null) {
      setState(() {
        _saving = false;
        _error = failed;
      });
    } else {
      Navigator.pop(context);
    }
  }

  Widget _point(String label, TextEditingController c) {
    final l10n = context.l10n;
    final player = widget.player;
    double? value() => parseTimecode(c.text, widget.fps);
    void step(int frames) {
      final v = value();
      if (v == null) return;
      setState(() => c.text = timecode(_snap(v + frames / widget.fps, widget.fps, widget.duration), widget.fps));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: c,
              keyboardType: TextInputType.datetime,
              style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
              decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
          ),
          IconButton(
            tooltip: l10n.markFrameBack,
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => step(-1),
          ),
          IconButton(
            tooltip: l10n.markFrameForward,
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => step(1),
          ),
          if (player != null) ...[
            IconButton(
              tooltip: l10n.markUsePlayhead,
              icon: const Icon(Icons.vertical_align_center_rounded),
              onPressed: () => setState(
                () => c.text = timecode(
                  _snap(player.position.inMilliseconds / 1000, widget.fps, widget.duration),
                  widget.fps,
                ),
              ),
            ),
            IconButton(
              tooltip: l10n.markGoTo,
              icon: const Icon(Icons.my_location_rounded),
              onPressed: () {
                final v = value();
                if (v != null) unawaited(player.seek(Duration(milliseconds: (v * 1000).round())));
              },
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final start = parseTimecode(_in.text, widget.fps);
    final end = parseTimecode(_out.text, widget.fps);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                _marker ? Icons.flag_rounded : Icons.content_cut_rounded,
                color: _marker ? _markerColor : _trimColor,
              ),
              const SizedBox(width: Gap.sm),
              Text(
                widget.mark.id > 0
                    ? (_marker ? l10n.markEditMarker : l10n.markEditTrim)
                    : (_marker ? l10n.markNewMarker : l10n.markNewTrim),
                style: theme.textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          TextField(
            controller: _name,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => unawaited(_save()),
            decoration: InputDecoration(
              labelText: l10n.markName,
              hintText: _marker ? l10n.markNameMarkerHint : l10n.markNameTrimHint,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: Gap.md),
          _point(_marker ? l10n.markAt : l10n.markInPoint, _in),
          if (!_marker) ...[
            _point(l10n.markOutPoint, _out),
            if (start != null && end != null && end > start)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.md),
                child: Text(
                  l10n.markDuration(timecode(end - start, widget.fps)),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
          ],
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(labelText: l10n.markNote, isDense: true, border: const OutlineInputBorder()),
          ),
          if (_error != null) ...[
            const SizedBox(height: Gap.md),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: Gap.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: Text(l10n.cancel)),
              const SizedBox(width: Gap.sm),
              FilledButton(
                onPressed: _saving ? null : () => unawaited(_save()),
                child: _saving
                    ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(l10n.save),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
