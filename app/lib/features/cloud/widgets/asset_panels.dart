import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../../../shared/widgets/menu_entries.dart';
import '../cloud_account.dart';
import '../cloud_asset_details.dart';
import '../cloud_clipboard.dart' show refreshCloudFrom;
import '../cloud_exports.dart';
import 'asset_grid.dart';
import 'cloud_details_panels.dart' show MetadataPanel;
import 'cloud_publish.dart' show PublishedOn;
import 'mark_owner.dart';

/// A marker or trim being made or edited in the Markers tab's form.
@immutable
class MarkDraft {
  const MarkDraft({
    this.id = 0,
    required this.name,
    this.description = '',
    required this.marker,
    required this.inS,
    required this.outS,
  });
  final int id;
  final String name;
  final String description;
  final bool marker;
  final double inS;
  final double outS;

  factory MarkDraft.of(CloudMark m) => MarkDraft(
    id: m.id,
    name: m.name,
    description: m.description,
    marker: m.marker,
    inS: m.start,
    outS: m.marker ? m.start : m.end,
  );

  MarkDraft copyWith({String? name, String? description, bool? marker, double? inS, double? outS}) => MarkDraft(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    marker: marker ?? this.marker,
    inS: inS ?? this.inS,
    outS: outS ?? this.outS,
  );
}

/// What can be done with markers and trims, the same everywhere they are listed (the Markers
/// tab, the timeline): play, rename, edit, copy the timecode, export, make a clip, delete
/// (the web's `useMarkActions`).
List<MenuEntry> markMenu(
  BuildContext context,
  WidgetRef ref, {
  required MarkOwner owner,
  required CloudMark mark,
  required double fps,
  required bool canEdit,
  required ValueChanged<CloudMark> onPlay,
  ValueChanged<CloudMark>? onEdit,
}) {
  final l10n = context.l10n;
  final m = mark;
  final messenger = ScaffoldMessenger.of(context);
  void say(String? error) {
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> rename() async {
    final name = await promptText(
      context,
      title: m.marker ? l10n.markRenameMarker : l10n.markRenameTrim,
      initial: m.name,
      confirmLabel: l10n.markRename,
    );
    if (name == null || name.isEmpty || name == m.name) return;
    say(
      await saveMarkOf(
        ref,
        owner,
        CloudMark(id: m.id, name: name, start: m.start, end: m.end, description: m.description, marker: m.marker),
      ),
    );
  }

  Future<void> remove() async {
    final ok = await confirmAction(
      context,
      title: l10n.markDeleteTitle(m.name),
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (ok) say(await deleteMarkOf(ref, owner, m));
  }

  final cloud = owner is CloudMarkOwner ? owner : null;
  return [
    MenuItem(label: l10n.timelinePlayFromHere, icon: LucideIcons.play, shortcut: 'Enter', onSelect: () => onPlay(m)),
    if (canEdit) ...[
      MenuItem(label: l10n.markRename, icon: LucideIcons.type, shortcut: 'F2', onSelect: () => unawaited(rename())),
      if (onEdit != null) MenuItem(label: l10n.markEditShort, icon: LucideIcons.pencil, onSelect: () => onEdit(m)),
    ],
    MenuItem(
      label: l10n.copyTimecode,
      icon: LucideIcons.copy,
      onSelect: () => unawaited(
        Clipboard.setData(
          ClipboardData(
            text: m.marker ? timecode(m.start, fps) : '${timecode(m.start, fps)} - ${timecode(m.end, fps)}',
          ),
        ),
      ),
    ),
    if (!m.marker && cloud != null) ...[
      const MenuSeparator(),
      MenuItem(
        label: l10n.markExportFile,
        icon: LucideIcons.download,
        onSelect: () => unawaited(exportTrim(context, ref, assetId: cloud.assetId, mark: m, asAsset: false)),
      ),
      if (canEdit) ...[
        MenuItem(
          label: l10n.markExportAsset,
          icon: LucideIcons.filePlus2,
          onSelect: () => unawaited(exportTrim(context, ref, assetId: cloud.assetId, mark: m, asAsset: true)),
        ),
        MenuItem(
          label: l10n.markSubClip,
          icon: LucideIcons.filePlus2,
          onSelect: () async {
            final error = await ref.read(cloudAssetDetailsProvider(cloud.assetId).notifier).assetFromTrim(m);
            messenger.showSnackBar(SnackBar(content: Text(error ?? l10n.markSubClipMade(m.name))));
          },
        ),
      ],
    ],
    if (canEdit) ...[
      const MenuSeparator(),
      MenuItem(
        label: l10n.delete,
        icon: LucideIcons.trash2,
        danger: true,
        shortcut: 'Del',
        onSelect: () => unawaited(remove()),
      ),
    ],
  ];
}

/// The Markers tab (the web's `MarkersPanel`): the form of the mark being made or edited, then
/// the table of markers and trims (kind, name, in, out, duration, notes).
class AssetMarksPanel extends ConsumerWidget {
  const AssetMarksPanel({
    super.key,
    required this.owner,
    required this.name,
    required this.fps,
    required this.canEdit,
    required this.selected,
    required this.onSelect,
    required this.onSeek,
    required this.draft,
    required this.setDraft,
    required this.playhead,
    this.onAddMarker,
    this.onAddTrim,
    this.onEdit,
  });

  final MarkOwner owner;

  /// The asset's name (the CSV's).
  final String name;
  final double fps;
  final bool canEdit;
  final int? selected;
  final ValueChanged<CloudMark> onSelect;
  final ValueChanged<double> onSeek;
  final MarkDraft? draft;
  final ValueChanged<MarkDraft?> setDraft;
  final double Function() playhead;

  /// Starts a marker / trim in the player's quick bar (the asset page); else the form here.
  final VoidCallback? onAddMarker;
  final VoidCallback? onAddTrim;
  final ValueChanged<CloudMark>? onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final state = watchMarks(ref, owner);
    final busy = watchMarksBusy(ref, owner);
    final sorted = [...?state.value]..sort((a, b) => a.start.compareTo(b.start));
    void play(CloudMark m) {
      onSelect(m);
      onSeek(m.start);
    }

    Future<void> save(MarkDraft d) async {
      final messenger = ScaffoldMessenger.of(context);
      final mark = CloudMark(
        id: d.id,
        name: d.name.trim().isEmpty ? (d.marker ? l10n.playerMarker : l10n.playerTrim) : d.name.trim(),
        description: d.description,
        start: d.inS,
        end: d.marker ? 0 : d.outS,
        marker: d.marker,
      );
      if (!d.marker && d.outS <= d.inS) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.markOutAfterIn)));
        return;
      }
      final error = await saveMarkOf(ref, owner, mark);
      if (error != null) {
        messenger.showSnackBar(SnackBar(content: Text(error)));
      } else {
        setDraft(null);
      }
    }

    Future<void> remove(CloudMark m) async {
      final ok = await confirmAction(
        context,
        title: l10n.markDeleteTitle(m.name),
        confirmLabel: l10n.delete,
        destructive: true,
      );
      if (!ok) return;
      final error = await deleteMarkOf(ref, owner, m);
      if (error != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }

    String tc(double s) => timecode(s, fps);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (draft != null)
          MarkForm(
            key: ValueKey(draft!.id),
            draft: draft!,
            fps: fps,
            busy: busy,
            playhead: playhead,
            onChange: setDraft,
            onCancel: () => setDraft(null),
            onSave: () => unawaited(save(draft!)),
          ),
        Expanded(
          child: AssetGrid<CloudMark>(
            rows: sorted,
            rowId: (m) => '${m.id}',
            loading: state.loading,
            exportName: '$name-markers',
            selected: selected == null ? null : '$selected',
            onSelect: onSelect,
            onActivate: play,
            onDelete: canEdit ? (m) => unawaited(remove(m)) : null,
            rowMenu: (m) => markMenu(
              context,
              ref,
              owner: owner,
              mark: m,
              fps: fps,
              canEdit: canEdit,
              onPlay: play,
              onEdit: (x) => setDraft(MarkDraft.of(x)),
            ),
            toolbarStart: [
              if (canEdit) ...[
                MamButton(
                  label: l10n.playerMarker,
                  icon: LucideIcons.bookmark,
                  size: MamButtonSize.xs,
                  tooltip: l10n.markAddAtPlayhead,
                  onPressed: () => onAddMarker != null
                      ? onAddMarker!()
                      : setDraft(MarkDraft(name: '', marker: true, inS: playhead(), outS: playhead())),
                ),
                MamButton(
                  label: l10n.playerTrim,
                  icon: LucideIcons.scissors,
                  size: MamButtonSize.xs,
                  tooltip: l10n.markTrimHint,
                  onPressed: () => onAddTrim != null
                      ? onAddTrim!()
                      : setDraft(MarkDraft(name: '', marker: false, inS: playhead(), outS: playhead() + 5)),
                ),
              ],
            ],
            empty: GridEmpty(title: l10n.markNoneYet, text: canEdit ? l10n.markNoneYetHint : null),
            columns: [
              GridColumn(
                id: 'kind',
                header: '',
                width: 32,
                text: (m) => m.marker ? l10n.playerMarker : l10n.playerTrim,
                cell: (context, m) => Icon(
                  m.marker ? LucideIcons.bookmark : LucideIcons.scissors,
                  size: 14,
                  color: m.marker ? c.warn : c.typeVideo,
                ),
              ),
              GridColumn(
                id: 'name',
                header: l10n.gridName,
                width: 150,
                text: (m) => m.name,
                cell: (context, m) => Text(
                  m.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.fg),
                ),
              ),
              GridColumn(id: 'in', header: l10n.gridIn, width: 96, mono: true, text: (m) => tc(m.start)),
              GridColumn(
                id: 'out',
                header: l10n.gridOut,
                width: 96,
                mono: true,
                text: (m) => m.marker ? '' : tc(m.end),
              ),
              GridColumn(
                id: 'dur',
                header: l10n.gridDuration,
                width: 96,
                mono: true,
                text: (m) => m.marker ? '' : tc(m.end - m.start),
              ),
              GridColumn(id: 'desc', header: l10n.gridNotes, width: 220, text: (m) => m.description),
            ],
          ),
        ),
      ],
    );
  }
}

/// The form of a mark (the web's `MarkForm`): kind, name, in (and out) with "set to playhead",
/// notes; Esc cancels.
class MarkForm extends StatefulWidget {
  const MarkForm({
    super.key,
    required this.draft,
    required this.fps,
    required this.busy,
    required this.playhead,
    required this.onChange,
    required this.onCancel,
    required this.onSave,
  });
  final MarkDraft draft;
  final double fps;
  final bool busy;
  final double Function() playhead;
  final ValueChanged<MarkDraft> onChange;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  State<MarkForm> createState() => _MarkFormState();
}

class _MarkFormState extends State<MarkForm> {
  late final _name = TextEditingController(text: widget.draft.name);
  late final _notes = TextEditingController(text: widget.draft.description);

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final d = widget.draft;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel},
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border(bottom: BorderSide(color: c.accent.withValues(alpha: 0.5))),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${d.id > 0 ? l10n.markFormEdit : l10n.markFormNew} ${d.marker ? l10n.markFormMarker : l10n.markFormTrim}',
                    style: MamType.label(context),
                  ),
                ),
                SizedBox(
                  width: 144,
                  child: MamSegmented<bool>(
                    segments: [
                      MamSegment(value: true, label: l10n.playerMarker),
                      MamSegment(value: false, label: l10n.markFormTrimRange),
                    ],
                    selected: d.marker,
                    onChanged: (v) => widget.onChange(d.copyWith(marker: v)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _field(
              TextField(
                controller: _name,
                autofocus: true,
                onChanged: (v) => widget.onChange(d.copyWith(name: v)),
                onSubmitted: (_) => widget.onSave(),
                style: const TextStyle(fontSize: 12),
                decoration: _deco(context, l10n.markFormNameHint),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _TcField(
                    label: d.marker ? l10n.markFormAt : l10n.gridIn,
                    value: d.inS,
                    fps: widget.fps,
                    playhead: widget.playhead,
                    onChanged: (s) => widget.onChange(d.copyWith(inS: s)),
                  ),
                ),
                if (!d.marker) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TcField(
                      label: l10n.gridOut,
                      value: d.outS,
                      fps: widget.fps,
                      playhead: widget.playhead,
                      onChanged: (s) => widget.onChange(d.copyWith(outS: s)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 2,
              onChanged: (v) => widget.onChange(d.copyWith(description: v)),
              style: const TextStyle(fontSize: 12),
              decoration: _deco(context, l10n.markFormNotes),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                MamButton(label: l10n.cancel, size: MamButtonSize.sm, onPressed: widget.onCancel),
                const SizedBox(width: 6),
                MamButton.primary(
                  label: l10n.save,
                  icon: LucideIcons.save,
                  size: MamButtonSize.sm,
                  onPressed: widget.busy ? null : widget.onSave,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Widget _field(Widget child) => SizedBox(height: 28, child: child);
}

InputDecoration _deco(BuildContext context, String hint) {
  final c = context.mam;
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: c.surface3,
    hintText: hint,
    hintStyle: TextStyle(fontSize: 12, color: c.fgFaint),
    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: c.lineStrong),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: c.accent),
    ),
  );
}

/// A timecode field with a button that takes the playhead.
class _TcField extends StatefulWidget {
  const _TcField({
    required this.label,
    required this.value,
    required this.fps,
    required this.playhead,
    required this.onChanged,
  });
  final String label;
  final double value;
  final double fps;
  final double Function() playhead;
  final ValueChanged<double> onChanged;

  @override
  State<_TcField> createState() => _TcFieldState();
}

class _TcFieldState extends State<_TcField> {
  late final _text = TextEditingController(text: timecode(widget.value, widget.fps));
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_TcField old) {
    super.didUpdateWidget(old);
    final shown = timecode(widget.value, widget.fps);
    if (old.value != widget.value && _text.text != shown) _text.text = shown;
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final s = parseTimecode(_text.text, widget.fps);
    if (s == null) {
      _text.text = timecode(widget.value, widget.fps);
    } else {
      widget.onChanged(s);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: TextStyle(fontSize: 11, color: c.fgFaint)),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 28,
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  onSubmitted: (_) => _commit(),
                  style: MamType.mono(size: 12, color: c.fg),
                  decoration: _deco(context, ''),
                ),
              ),
            ),
            const SizedBox(width: 4),
            MamButton.icon(
              icon: LucideIcons.check,
              tooltip: l10n.markSetToPlayhead,
              variant: MamButtonVariant.standard,
              onPressed: () => widget.onChanged(widget.playhead()),
            ),
          ],
        ),
      ],
    );
  }
}

/// The Info tab (the web's `InfoPanel`): name and description (edited in place), the
/// technical facts and the history.
class AssetInfoPanel extends ConsumerStatefulWidget {
  const AssetInfoPanel({super.key, required this.asset, required this.canEdit, required this.onSaved, this.extra});
  final CloudAsset asset;
  final bool canEdit;
  final VoidCallback onSaved;

  /// More sections after the name (where the file is also on this device …).
  final Widget? extra;

  @override
  ConsumerState<AssetInfoPanel> createState() => _AssetInfoPanelState();
}

class _AssetInfoPanelState extends ConsumerState<AssetInfoPanel> {
  bool _editing = false;
  bool _busy = false;
  late final _name = TextEditingController(text: widget.asset.name);
  late final _desc = TextEditingController(text: widget.asset.description);

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref
          .read(cloudApiProvider)
          .renameAsset(
            widget.asset.id,
            _name.text.trim().isEmpty ? widget.asset.name : _name.text.trim(),
            description: _desc.text,
          );
      if (!mounted) return;
      setState(() => _editing = false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.cloudSaved)));
      refreshCloudFrom(ref);
      widget.onSaved();
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final a = widget.asset;
    final f = a.details;
    final playable = a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio;
    final dateFormat = MaterialLocalizations.of(context);
    String when(DateTime? d) {
      if (d == null) return '—';
      final local = d.toLocal();
      return '${dateFormat.formatMediumDate(local)} ${dateFormat.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true)}';
    }

    final caps = MamType.label(context);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.infoNameAndDescription, style: caps)),
            if (widget.canEdit && !_editing)
              MamButton(
                label: l10n.markEditShort,
                icon: LucideIcons.pencil,
                size: MamButtonSize.xs,
                variant: MamButtonVariant.ghost,
                onPressed: () => setState(() => _editing = true),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_editing) ...[
          SizedBox(
            height: 28,
            child: TextField(
              controller: _name,
              style: const TextStyle(fontSize: 12),
              decoration: _deco(context, l10n.gridName),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _desc,
            minLines: 4,
            maxLines: 4,
            style: const TextStyle(fontSize: 12),
            decoration: _deco(context, l10n.cloudDescription),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              MamButton(
                label: l10n.cancel,
                size: MamButtonSize.sm,
                onPressed: () => setState(() {
                  _editing = false;
                  _name.text = a.name;
                  _desc.text = a.description;
                }),
              ),
              const SizedBox(width: 6),
              MamButton.primary(
                label: l10n.save,
                size: MamButtonSize.sm,
                onPressed: _busy ? null : () => unawaited(_save()),
              ),
            ],
          ),
        ] else ...[
          SelectableText(
            a.name,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.fg),
          ),
          const SizedBox(height: 8),
          a.description.isEmpty
              ? Text(l10n.infoNoDescription, style: TextStyle(fontSize: 12, color: c.fgFaint))
              : SelectableText(a.description, style: TextStyle(fontSize: 12, color: c.fgMuted)),
        ],
        if (widget.extra != null) ...[const SizedBox(height: 16), widget.extra!],
        if (a.isVideo) PublishedOn(key: ValueKey('posts ${a.id}'), assetId: a.id),
        const SizedBox(height: 16),
        Text(l10n.infoTechnical, style: caps),
        const SizedBox(height: 6),
        PropertyList(
          items: [
            (
              l10n.infoMediaId,
              Text(f.mediaId.isNotEmpty ? f.mediaId : '${a.id}', style: MamType.mono(size: 12, color: c.fg)),
            ),
            (l10n.infoType, Text(assetTypeLabel(context, a.kind))),
            if (playable)
              (l10n.gridDuration, Text(timecode(a.durationSec, a.fps), style: MamType.mono(size: 12, color: c.fg))),
            if (a.width > 0 && a.height > 0)
              (
                l10n.infoFrameSize,
                Text(
                  '${a.width}×${a.height} ${resolutionClass(a.width, a.height)}',
                  style: MamType.mono(size: 12, color: c.fg),
                ),
              ),
            if (f.aspect.isNotEmpty) (l10n.infoAspect, Text(f.aspect)),
            if (a.isVideo)
              (l10n.infoFrameRate, Text('${fpsLabel(a.fps)} fps', style: MamType.mono(size: 12, color: c.fg))),
            if (f.audioChannels > 0) (l10n.infoAudioChannels, Text('${f.audioChannels}')),
            (l10n.infoFormat, Text([f.format, a.extension].where((x) => x.isNotEmpty).join(' · ').ifEmpty('—'))),
            if (f.bitrate > 0) (l10n.infoBitrate, Text(formatBitrate(f.bitrate))),
            (l10n.infoFileSize, Text(a.size > 0 ? formatBytes(a.size) : '—')),
            if (f.qcRate.isNotEmpty) ('QC', Text(f.qcRate)),
            (l10n.infoVersion, Text(f.version > 0 ? '${f.version}' : '—')),
          ],
        ),
        const SizedBox(height: 16),
        Text(l10n.infoHistory, style: caps),
        const SizedBox(height: 6),
        PropertyList(
          items: [
            (l10n.infoCreated, Text('${when(a.created)}${f.createdBy.isNotEmpty ? ' · ${f.createdBy}' : ''}')),
            (l10n.infoUpdated, Text('${when(f.updated)}${f.updatedBy.isNotEmpty ? ' · ${f.updatedBy}' : ''}')),
          ],
        ),
      ],
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// "Video", "Image", "Audio", "File".
String assetTypeLabel(BuildContext context, CloudMediaKind kind) => switch (kind) {
  CloudMediaKind.video => context.l10n.kindVideo,
  CloudMediaKind.image => context.l10n.kindImage,
  CloudMediaKind.audio => context.l10n.kindAudio,
  CloudMediaKind.other => context.l10n.kindFile,
};

/// "UHD", "FHD", "HD", "SD" from the picture height (or the short side for portrait media).
String resolutionClass(int width, int height) {
  final shorter = [width, height].where((x) => x > 0).fold<int>(0, (a, b) => a == 0 ? b : (a < b ? a : b));
  final h = shorter > 0 ? shorter : height;
  if (h <= 0) return '';
  if (h >= 2160) return width >= 7680 || height >= 7680 ? '8K' : 'UHD';
  if (h >= 1080) return 'FHD';
  if (h >= 720) return 'HD';
  return 'SD';
}

/// A frame rate as people write it: 25, 29.97, 23.976.
String fpsLabel(double fps) {
  const common = [23.976, 24.0, 25.0, 29.97, 30.0, 50.0, 59.94, 60.0];
  final near = common.where((r) => (r - fps).abs() < 0.01).firstOrNull ?? fps;
  if (near == near.roundToDouble()) return near.toStringAsFixed(0);
  return near.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
}

/// "8.2 Mb/s".
String formatBitrate(int bps) {
  if (bps >= 1000000) return '${(bps / 1000000).toStringAsFixed(1)} Mb/s';
  if (bps >= 1000) return '${(bps / 1000).round()} kb/s';
  return '$bps b/s';
}

/// The web's `PropertyList` (label width 110): muted labels, values that can be selected.
class PropertyList extends StatelessWidget {
  const PropertyList({super.key, required this.items, this.labelWidth = 110});
  final List<(String, Widget)> items;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: 12, color: c.fg, fontFeatures: const [FontFeature.tabularFigures()]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (k, v) in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: labelWidth,
                    child: Text(
                      k,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.fgMuted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: SelectionArea(child: v)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Tags and metadata fields in one tab (the web's `MetadataAndTags`): the quick labels first,
/// then the project's fields.
class AssetMetadataAndTags extends StatelessWidget {
  const AssetMetadataAndTags({super.key, required this.assetId, required this.canEdit});
  final int assetId;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final caps = MamType.label(context);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Text(l10n.cloudTabTags, style: caps),
                ),
                _TagsSection(assetId: assetId, canEdit: canEdit),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Text(l10n.cloudTabMetadata, style: caps),
          ),
        ),
        SliverFillRemaining(hasScrollBody: true, child: MetadataPanel(assetId: assetId)),
      ],
    );
  }
}

/// The web's `TagsPanel`: an input with Add, then the tags as bordered chips with ✕.
class _TagsSection extends ConsumerStatefulWidget {
  const _TagsSection({required this.assetId, required this.canEdit});
  final int assetId;
  final bool canEdit;

  @override
  ConsumerState<_TagsSection> createState() => _TagsSectionState();
}

class _TagsSectionState extends ConsumerState<_TagsSection> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final tag = _text.text.trim();
    if (tag.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final error = await ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).addTag(tag);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.tagCouldNotAdd} $error')));
    } else {
      _text.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final details = ref.watch(cloudAssetDetailsProvider(widget.assetId));
    final tags = details.tags.value ?? const <CloudTag>[];
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.canEdit) ...[
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 28,
                    child: ListenableBuilder(
                      listenable: _text,
                      builder: (context, _) => TextField(
                        controller: _text,
                        onSubmitted: (_) => unawaited(_add()),
                        style: const TextStyle(fontSize: 12),
                        decoration: _deco(context, l10n.tagAddEnter),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ListenableBuilder(
                  listenable: _text,
                  builder: (context, _) => MamButton(
                    label: l10n.tagAddShort,
                    icon: LucideIcons.plus,
                    onPressed: _text.text.trim().isEmpty || details.busy ? null : () => unawaited(_add()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (details.tags.loading && tags.isEmpty)
            const Center(child: CircularProgressIndicator.adaptive())
          else if (tags.isEmpty)
            Text(l10n.tagNoneYet, style: TextStyle(fontSize: 12, color: c.fgFaint))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in tags)
                  Container(
                    height: 28,
                    padding: EdgeInsets.only(left: 8, right: widget.canEdit ? 2 : 8),
                    decoration: BoxDecoration(
                      color: c.surface3,
                      border: Border.all(color: c.lineStrong),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(t.value, style: TextStyle(fontSize: 12, color: c.fg)),
                        if (widget.canEdit)
                          Tooltip(
                            message: l10n.tagRemove,
                            child: InkWell(
                              onTap: () =>
                                  unawaited(ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).deleteTag(t)),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: Icon(LucideIcons.x, size: 12, color: c.fgFaint),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
