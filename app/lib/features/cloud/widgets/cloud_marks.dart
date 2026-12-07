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
import '../cloud_asset_details.dart';
import 'mark_owner.dart';
import '../../workspace/playback_clock.dart';
import '../../../shared/player/mam_player.dart';

import '../../../core/formatters.dart' show timecode, parseTimecode;

export '../../../core/formatters.dart' show timecode, parseTimecode;
import 'mark_timeline.dart';
import '../../../shared/ui/ui.dart';
import '../cloud_exports.dart';

/// Markers are amber flags, trims blue bars (as on the web).
const markerColor = StatusPalette.warning;
const trimColor = Color(0xFF0A84FF);

double _snap(double seconds, double fps, double duration) =>
    (seconds * fps).round().clamp(0, (duration * fps).floor()) / fps;

/// A new marker at [at]: the editor opens for its name.
Future<void> newMarker(
  BuildContext context,
  WidgetRef ref,
  MarkOwner owner, {
  required double at,
  required double fps,
  required double duration,
  MediaPlayer? player,
}) async {
  unawaited(player?.pause());
  await editMark(
    context,
    ref,
    owner,
    CloudMark(id: 0, name: '', start: _snap(at, fps, duration), marker: true),
    fps,
    duration,
    player,
  );
}

/// A new trim from [start] to [end]: the editor opens for its name. False (and a word to
/// the user) when Out is not after In.
Future<bool> newTrim(
  BuildContext context,
  WidgetRef ref,
  MarkOwner owner, {
  required double start,
  required double end,
  required double fps,
  required double duration,
  MediaPlayer? player,
}) async {
  if (end - start < 1 / fps - 1e-6) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.markOutAfterIn)));
    return false;
  }
  unawaited(player?.pause());
  await editMark(
    context,
    ref,
    owner,
    CloudMark(id: 0, name: '', start: _snap(start, fps, duration), end: _snap(end, fps, duration)),
    fps,
    duration,
    player,
  );
  return true;
}

/// Under the cloud player: the control bar (with In / Out, Make trim and Marker), then the
/// timeline of markers and trims, which seeks where it is clicked.
class MarkBar extends ConsumerStatefulWidget {
  const MarkBar({
    super.key,
    required this.owner,
    required this.player,
    required this.fps,
    required this.duration,
    this.audio = false,
    this.fileName,
    this.onRetry,
  });

  final bool audio;
  final String? fileName;
  final Future<void> Function()? onRetry;
  final MarkOwner owner;
  final MediaPlayer player;
  final double fps;
  final double duration;

  @override
  ConsumerState<MarkBar> createState() => _MarkBarState();
}

class _MarkBarState extends ConsumerState<MarkBar> with SingleTickerProviderStateMixin {
  late final PlaybackClock _clock = PlaybackClock(widget.player, vsync: this, duration: _duration);
  double? _in;
  double? _out;

  double get _fps => widget.fps > 0 ? widget.fps : 25;
  double get _duration => widget.duration > 0 ? widget.duration : widget.player.duration.inMilliseconds / 1000;
  double get _now => _snap(_clock.position.value, _fps, _duration);

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  Future<void> _trim([double? out]) async {
    final start = _in ?? 0;
    final made = await newTrim(
      context,
      ref,
      widget.owner,
      start: start,
      end: out ?? _out ?? _now,
      fps: _fps,
      duration: _duration,
      player: widget.player,
    );
    if (made && mounted) setState(() => _in = _out = null);
  }

  @override
  Widget build(BuildContext context) {
    final marks = watchMarks(ref, widget.owner).value ?? const [];
    final busy = watchMarksBusy(ref, widget.owner);
    if (widget.duration > 0) _clock.duration = widget.duration;
    return LayoutBuilder(
      builder: (context, bounds) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MamPlayer(
              player: widget.player,
              clock: _clock,
              duration: _duration,
              fps: _fps,
              audio: widget.audio,
              fileName: widget.fileName,
              onRetry: widget.onRetry,
              marks: marks,
              inPoint: _in,
              outPoint: _out,
              onMarkIn: busy
                  ? null
                  : (t) => setState(() {
                      _in = t;
                      _out = null;
                    }),
              onMarkOut: busy
                  ? null
                  : (t) {
                      setState(() => _out = t);
                      unawaited(_trim(t));
                    },
              onClearMarks: () => setState(() => _in = _out = null),
              onAddTrim: busy ? null : (_) => unawaited(_trim()),
              onAddMarker: busy
                  ? null
                  : (t) => unawaited(
                      newMarker(
                        context,
                        ref,
                        widget.owner,
                        at: t,
                        fps: _fps,
                        duration: _duration,
                        player: widget.player,
                      ),
                    ),
            ),
          ),
          if (bounds.maxHeight >= 220 && marks.isNotEmpty)
            ValueListenableBuilder<double>(
              valueListenable: _clock.position,
              builder: (context, position, _) => MarkTimeline(
                owner: widget.owner,
                marks: marks,
                duration: _duration,
                position: position,
                fps: _fps,
                player: widget.player,
                pendingIn: _in,
                outPoint: _out,
                onSeek: _clock.seek,
                onMarkIn: busy ? null : (t) => setState(() => _in = t),
                onMarkOut: busy ? null : (t) => unawaited(_trim(t)),
                onMarker: busy
                    ? null
                    : (t) => unawaited(
                        newMarker(
                          context,
                          ref,
                          widget.owner,
                          at: t,
                          fps: _fps,
                          duration: _duration,
                          player: widget.player,
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Does [action] to [mark] (from the list's menu or the timeline's).
Future<void> runMarkAction(
  BuildContext context,
  WidgetRef ref, {
  required MarkOwner owner,
  required CloudMark mark,
  required MarkAction action,
  required double fps,
  required double duration,
  MediaPlayer? player,
}) async {
  final m = mark;
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  switch (action) {
    case MarkAction.go:
      if (player == null) return;
      unawaited(player.seek(Duration(milliseconds: (m.start * 1000).round())));
      if (!m.marker) unawaited(player.play());
    case MarkAction.goOut:
      if (player == null) return;
      unawaited(player.pause());
      unawaited(player.seek(Duration(milliseconds: (m.end * 1000).round())));
    case MarkAction.edit:
      await editMark(context, ref, owner, m, fps, duration, player);
    case MarkAction.copy:
      await Clipboard.setData(
        ClipboardData(text: m.marker ? timecode(m.start, fps) : '${timecode(m.start, fps)} – ${timecode(m.end, fps)}'),
      );
      messenger.showSnackBar(SnackBar(content: Text(l10n.copied), duration: const Duration(seconds: 1)));
    case MarkAction.newAsset:
      if (owner is! CloudMarkOwner) return;
      final error = await ref.read(cloudAssetDetailsProvider(owner.assetId).notifier).assetFromTrim(m);
      messenger.showSnackBar(SnackBar(content: Text(error ?? l10n.markNewAssetStarted(m.name))));
    case MarkAction.exportFile || MarkAction.exportAsset:
      if (!context.mounted || owner is! CloudMarkOwner) return;
      unawaited(exportTrim(context, ref, assetId: owner.assetId, mark: m, asAsset: action == MarkAction.exportAsset));
    case MarkAction.delete:
      if (!context.mounted) return;
      final ok = await confirmAction(
        context,
        title: l10n.markDeleteTitle(m.name),
        confirmLabel: l10n.delete,
        destructive: true,
      );
      if (ok != true) return;
      final error = await deleteMarkOf(ref, owner, m);
      if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }
}

enum _MarkFilter { all, markers, trims }

/// What can be done with a marker or trim (the list's menu, the timeline's).
enum MarkAction { go, goOut, edit, copy, newAsset, exportFile, exportAsset, delete }

/// The markers and trims of a cloud video: found by name, note or timecode, filtered by kind;
/// a tap goes there (a trim plays its range), the menu edits, copies or deletes.
class MarksPanel extends ConsumerStatefulWidget {
  const MarksPanel({super.key, required this.owner, required this.fps, required this.duration, this.player});

  final MarkOwner owner;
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

  Future<void> _act(CloudMark m, MarkAction action) => runMarkAction(
    context,
    ref,
    owner: widget.owner,
    mark: m,
    action: action,
    fps: widget.fps,
    duration: widget.duration,
    player: widget.player,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final state = watchMarks(ref, widget.owner);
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
          child: MamSegmented<_MarkFilter>(
            segments: [
              MamSegment(value: _MarkFilter.all, label: l10n.markFilterAll(all.length)),
              MamSegment(
                value: _MarkFilter.markers,
                icon: Icons.flag_rounded,
                label: '${all.where((m) => m.marker).length}',
              ),
              MamSegment(
                value: _MarkFilter.trims,
                icon: Icons.content_cut_rounded,
                label: '${all.where((m) => !m.marker).length}',
              ),
            ],
            selected: _filter,
            onChanged: (s) => setState(() => _filter = s),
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
    List<PopupMenuEntry<MarkAction>> menu(BuildContext context) => [
      NativeMenuItem(
        value: MarkAction.go,
        icon: m.marker ? Icons.my_location_rounded : Icons.play_arrow_rounded,
        label: m.marker ? l10n.markGoTo : l10n.markPlay,
      ),
      NativeMenuItem(value: MarkAction.edit, icon: Icons.edit_outlined, label: l10n.markEdit),
      NativeMenuItem(value: MarkAction.copy, icon: Icons.content_copy_rounded, label: l10n.copyTimecode),
      if (!m.marker && widget.owner.inCloud) ...[
        NativeMenuItem(value: MarkAction.newAsset, icon: Icons.library_add_outlined, label: l10n.markNewAsset),
        NativeMenuItem(value: MarkAction.exportFile, icon: Icons.file_download_outlined, label: l10n.exportAsFile),
        NativeMenuItem(value: MarkAction.exportAsset, icon: Icons.movie_creation_outlined, label: l10n.exportAsAsset),
      ],
      NativeMenu.divider,
      NativeMenuItem(
        value: MarkAction.delete,
        icon: Icons.delete_outline_rounded,
        destructive: true,
        label: l10n.delete,
      ),
    ];
    return ContextMenuRegion<MarkAction>(
      items: menu,
      onSelected: (a) => unawaited(_act(m, a)),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          dense: true,
          leading: Icon(
            m.marker ? Icons.flag_rounded : Icons.content_cut_rounded,
            color: m.marker ? markerColor : trimColor,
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
          trailing: PopupMenuButton<MarkAction>(
            tooltip: l10n.moreActions,
            icon: const Icon(Icons.more_horiz, size: 20),
            onSelected: (a) => unawaited(_act(m, a)),
            itemBuilder: menu,
          ),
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
  MarkOwner owner,
  CloudMark mark,
  double fps,
  double duration,
  MediaPlayer? player,
) async {
  final compact = WindowSize.of(context).isCompact;
  final editor = _MarkEditor(owner: owner, mark: mark, fps: fps, duration: duration, player: player);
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
  const _MarkEditor({required this.owner, required this.mark, required this.fps, required this.duration, this.player});

  final MarkOwner owner;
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
    final failed = await saveMarkOf(ref, widget.owner, mark);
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
              Icon(_marker ? Icons.flag_rounded : Icons.content_cut_rounded, color: _marker ? markerColor : trimColor),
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
