import 'dart:async';

import 'package:flutter/material.dart';


import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_api_vision.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/results/asset_card.dart' show resolutionClass;
import '../../../shared/ui/results/result_asset.dart' show kindMeta, resultKindOf;
import '../../../shared/ui/ui.dart';
import '../../../shared/widgets/menu_entries.dart';
import '../cloud_account.dart';
import '../cloud_asset_details.dart';
import '../cloud_clipboard.dart' show refreshCloudFrom;
import '../cloud_exports.dart';
import '../cloud_search.dart' show cloudSearchProvider;
import '../search/search_query.dart' show SearchState;
import 'asset_grid.dart';
import 'cloud_details_panels.dart' show MetadataPanel;
import 'cloud_publish.dart' show PublishedOn;
import '../cloud_asset_tabs.dart';
import '../../../shared/layout/compact_panel.dart';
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
    this.quiet = false,
  });
  final int id;
  final String name;
  final String description;
  final bool marker;
  final double inS;
  final double outS;

  /// Opened by picking it on the timeline: the form shows without taking the keyboard.
  final bool quiet;

  factory MarkDraft.of(CloudMark m, {bool quiet = false}) => MarkDraft(
    id: m.id,
    name: m.name,
    description: m.description,
    marker: m.marker,
    inS: m.start,
    outS: m.marker ? m.start : m.end,
    quiet: quiet,
  );

  MarkDraft copyWith({String? name, String? description, bool? marker, double? inS, double? outS}) => MarkDraft(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    marker: marker ?? this.marker,
    inS: inS ?? this.inS,
    outS: outS ?? this.outS,
    quiet: quiet,
  );
}

/// A toast as the web's: the title, and the reason under it.
void _toast(ScaffoldMessengerState messenger, String title, [String? description]) => messenger.showSnackBar(
  SnackBar(content: Text(description == null || description.isEmpty ? title : '$title\n$description')),
);

String _markName(BuildContext context, CloudMark m) => m.name.isEmpty ? context.l10n.pgPubUntitled : m.name;

/// Renames a marker or trim (F2, the menus' Rename): asks for the name and says how it went
/// (the web's `useMarkActions().rename`).
Future<void> renameMark(
  BuildContext context,
  WidgetRef ref, {
  required MarkOwner owner,
  required CloudMark mark,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final name = (await promptText(
    context,
    title: mark.marker ? l10n.markRenameMarker : l10n.markRenameTrim,
    label: l10n.gridName,
    initial: mark.name,
    confirmLabel: l10n.markRename,
  ))?.trim();
  if (name == null || name.isEmpty || name == mark.name) return;
  final error = await saveMarkOf(
    ref,
    owner,
    CloudMark(
      id: mark.id,
      name: name,
      start: mark.start,
      end: mark.end,
      description: mark.description,
      marker: mark.marker,
    ),
  );
  if (error == null) {
    _toast(messenger, l10n.assetPanelRenamedTo(name));
  } else {
    _toast(messenger, l10n.libCouldNotRename, error);
  }
}

/// Deletes markers and trims (Del, the menus' Delete) once confirmed, and says how it went;
/// true when every one is gone (the web's `useMarkActions().remove`).
Future<bool> removeMarks(
  BuildContext context,
  WidgetRef ref, {
  required MarkOwner owner,
  required List<CloudMark> marks,
}) async {
  if (marks.isEmpty) return false;
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final one = marks.length == 1;
  final name = _markName(context, marks.first);
  final ok = await confirmAction(
    context,
    title: one ? l10n.markDeleteTitle(name) : l10n.assetPanelDeleteNMarkers(marks.length),
    confirmLabel: l10n.delete,
    destructive: true,
  );
  if (!ok) return false;
  final errors = [
    for (final error in await Future.wait([for (final m in marks) deleteMarkOf(ref, owner, m)])) ?error,
  ];
  if (errors.isEmpty) {
    _toast(messenger, one ? l10n.assetPanelDeletedNamed(name) : l10n.assetPanelNDeleted(marks.length));
  } else {
    _toast(
      messenger,
      one ? l10n.libCouldNotDelete : l10n.assetPanelNNotDeleted(errors.length, marks.length),
      errors.first,
    );
  }
  return errors.isEmpty;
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
  final cloud = owner is CloudMarkOwner ? owner : null;
  return [
    MenuItem(label: l10n.timelinePlayFromHere, icon: LucideIcons.play, shortcut: 'Enter', onSelect: () => onPlay(m)),
    if (canEdit) ...[
      MenuItem(
        label: l10n.markRename,
        icon: LucideIcons.type,
        shortcut: 'F2',
        onSelect: () => unawaited(renameMark(context, ref, owner: owner, mark: m)),
      ),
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
        onSelect: () => unawaited(removeMarks(context, ref, owner: owner, marks: [m])),
      ),
    ],
  ];
}

/// The Markers tab (the web's `MarkersPanel`): the form of the mark being made or edited, then
/// the table of markers and trims (kind, name, in, out, duration, notes). While the marks load
/// the table says "Loading…" under its header; with none, how to drop one.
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
      if (!d.marker && d.outS <= d.inS) {
        _toast(messenger, l10n.assetPanelOutAfterIn);
        return;
      }
      final mark = CloudMark(
        id: d.id,
        name: d.name.trim().isEmpty ? (d.marker ? l10n.playerMarker : l10n.playerTrim) : d.name.trim(),
        description: d.description,
        start: d.inS,
        end: d.marker ? 0 : d.outS,
        marker: d.marker,
      );
      final error = await saveMarkOf(ref, owner, mark);
      if (error != null) {
        _toast(messenger, l10n.assetPanelCouldNotSave, error);
      } else {
        setDraft(null);
      }
    }

    CloudMark? current() => sorted.where((m) => m.id == selected).firstOrNull;
    String tc(double s) => timecode(s, fps);
    final grid = AssetGrid<CloudMark>(
      rows: sorted,
      rowId: (m) => '${m.id}',
      exportName: '$name-markers',
      selected: selected == null ? null : '$selected',
      onSelect: onSelect,
      onActivate: play,
      onDelete: canEdit ? (m) => unawaited(removeMarks(context, ref, owner: owner, marks: [m])) : null,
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
      // The web's DataGrid: "Loading…" under the header while the marks load, else the empty state.
      empty: state.loading && state.value == null
          ? const MamLoading()
          : MamEmpty(title: l10n.markNoneYet, body: canEdit ? l10n.markNoneYetHint : null),
      columns: [
        GridColumn(
          id: 'kind',
          header: '',
          width: 32,
          text: (m) => m.marker ? l10n.playerMarker : l10n.playerTrim,
          cell: (context, m) => Tooltip(
            message: m.marker ? l10n.playerMarker : l10n.playerTrim,
            child: Icon(
              m.marker ? LucideIcons.bookmark : LucideIcons.scissors,
              size: 14,
              color: m.marker ? c.warn : c.typeVideo,
            ),
          ),
        ),
        GridColumn(
          id: 'name',
          header: l10n.gridName,
          width: 150,
          text: (m) => _markName(context, m),
          cell: (context, m) => Text(
            _markName(context, m),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
          ),
        ),
        GridColumn(id: 'in', header: l10n.gridIn, width: 96, mono: true, text: (m) => tc(m.start)),
        GridColumn(id: 'out', header: l10n.gridOut, width: 96, mono: true, text: (m) => m.marker ? '' : tc(m.end)),
        GridColumn(
          id: 'dur',
          header: l10n.gridDuration,
          width: 96,
          mono: true,
          text: (m) => m.marker ? '' : tc(m.end - m.start),
        ),
        GridColumn(id: 'desc', header: l10n.gridNotes, width: 220, text: (m) => m.description),
      ],
    );
    final form = draft == null
        ? null
        : MarkForm(
            key: ValueKey(draft!.id),
            draft: draft!,
            fps: fps,
            busy: busy,
            playhead: playhead,
            onChange: setDraft,
            onCancel: () => setDraft(null),
            onSave: () => unawaited(save(draft!)),
          );
    if (form != null && CompactPanelHost.active(context)) return SingleChildScrollView(child: form);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?form,
        Expanded(
          // F2 renames the selected mark (the grid itself handles Enter and Delete).
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, e) {
              if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.f2 || !canEdit) {
                return KeyEventResult.ignored;
              }
              final m = current();
              if (m == null) return KeyEventResult.ignored;
              unawaited(renameMark(context, ref, owner: owner, mark: m));
              return KeyEventResult.handled;
            },
            child: grid,
          ),
        ),
      ],
    );
  }
}

/// A one-line field 28 pt high on desktops (the web's `h-7` inputs), 32 pt on phones (so more
/// fits), touch-sized elsewhere.
double? _h7(BuildContext context) => usesDesktopSizes
    ? 28
    : assetPhone(context)
    ? 32
    : null;

/// The form of a mark (the web's `MarkForm`): kind, name, in (and out) with "set to playhead",
/// notes; Return in the name saves, Esc cancels.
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
  void didUpdateWidget(MarkForm old) {
    super.didUpdateWidget(old);
    if (widget.draft.name != _name.text) _name.text = widget.draft.name;
    if (widget.draft.description != _notes.text) _notes.text = widget.draft.description;
  }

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
        padding: EdgeInsets.all(assetPhone(context) ? 8 : 12),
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
                const SizedBox(width: 8),
                SizedBox(
                  width: 144,
                  height: _h7(context),
                  child: MamFormSelect<bool>(
                    value: d.marker,
                    options: [MamOption(true, l10n.playerMarker), MamOption(false, l10n.markFormTrimRange)],
                    onChanged: (v) => widget.onChange(d.copyWith(marker: v)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            MamInput(
              controller: _name,
              autofocus: !d.quiet,
              height: _h7(context),
              placeholder: l10n.markFormNameHint,
              onChanged: (v) => widget.onChange(d.copyWith(name: v)),
              onSubmitted: (_) => widget.onSave(),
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
            MamInput(
              controller: _notes,
              minLines: 2,
              maxLines: 2,
              placeholder: l10n.markFormNotes,
              onChanged: (v) => widget.onChange(d.copyWith(description: v)),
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
}

/// A timecode field with a button that takes the playhead (the web's `TcField`); Return or
/// leaving the field takes the typed timecode, a wrong one goes back.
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
    if ((old.value != widget.value || old.fps != widget.fps) && _text.text != shown) _text.text = shown;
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
        Text(
          widget.label,
          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: MamInput(
                controller: _text,
                focusNode: _focus,
                mono: true,
                height: _h7(context),
                onSubmitted: (_) => _commit(),
              ),
            ),
            const SizedBox(width: 4),
            MamButton.icon(
              icon: LucideIcons.check,
              tooltip: l10n.markSetToPlayhead,
              variant: MamButtonVariant.standard,
              size: assetPhone(context) ? MamButtonSize.sm : MamButtonSize.md,
              onPressed: () => widget.onChanged(widget.playhead()),
            ),
          ],
        ),
      ],
    );
  }
}

/// The Info tab (the web's `InfoPanel`): name and description (edited in place), the
/// technical facts, the streams of the file(s) and the history.
class AssetInfoPanel extends ConsumerStatefulWidget {
  const AssetInfoPanel({
    super.key,
    required this.asset,
    required this.canEdit,
    required this.onSaved,
    this.extra,
    this.top,
  });
  final CloudAsset asset;
  final bool canEdit;
  final VoidCallback onSaved;

  /// Shown first (on phones: the rating and the folder their one-row header leaves out).
  final Widget? top;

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

  /// Each file's streams, collection parts included (null until read, or when it failed).
  List<AssetFileStreams>? _files;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFiles());
  }

  Future<void> _loadFiles() async {
    try {
      final files = await ref.read(cloudApiProvider).assetFiles(widget.asset.id);
      if (mounted) setState(() => _files = files);
    } on CloudException {
      // The asset's own streams stay.
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _cancel() => setState(() {
    _editing = false;
    _name.text = widget.asset.name;
    _desc.text = widget.asset.description;
  });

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
      _toast(messenger, l10n.cloudSaved);
      refreshCloudFrom(ref);
      widget.onSaved();
    } on CloudException catch (e) {
      _toast(messenger, l10n.assetPanelCouldNotSave, e.message);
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
    final hasFps = a.raw['fps'] is num && (a.raw['fps'] as num) > 0;
    final caps = MamType.label(context);
    final mono = MamType.mono(size: MamType.sm, color: c.fg);
    Widget value(String text, {bool tc = false}) =>
        Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: tc ? mono : null);
    String by(DateTime? at, String who) => '${formatDateTime(at, seconds: false)}${who.isNotEmpty ? ' · $who' : ''}';

    final nameSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
          MamInput(
            controller: _name,
            autofocus: true,
            height: _h7(context),
            semanticLabel: l10n.gridName,
            onSubmitted: (_) {
              if (!_busy) unawaited(_save());
            },
          ),
          const SizedBox(height: 8),
          CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
            child: MamInput(controller: _desc, minLines: 4, maxLines: 4, semanticLabel: l10n.cloudDescription),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              MamButton(label: l10n.cancel, size: MamButtonSize.sm, onPressed: _cancel),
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
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
          ),
          const SizedBox(height: 8),
          a.description.isEmpty
              ? Text(
                  l10n.infoNoDescription,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                )
              : SelectableText(
                  a.description,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                ),
        ],
      ],
    );

    final technical = [
      (l10n.infoMediaId, value(f.mediaId.isNotEmpty ? f.mediaId : '${a.id}', tc: true)),
      (l10n.infoType, value(kindMeta(resultKindOf('${a.raw['type'] ?? ''}')).label)),
      if (playable) (l10n.gridDuration, value(timecode(a.durationSec, a.fps), tc: true)),
      if (a.width > 0 && a.height > 0)
        (l10n.infoFrameSize, value('${a.width}×${a.height} ${resolutionClass(a.width, a.height)}', tc: true)),
      if (f.aspect.isNotEmpty) (l10n.infoAspect, value(f.aspect)),
      if (hasFps) (l10n.infoFrameRate, value('${fpsLabel(a.fps)} fps', tc: true)),
      if (f.audioChannels > 0) (l10n.infoAudioChannels, value('${f.audioChannels}')),
      (l10n.infoFormat, value([f.format, a.extension].where((x) => x.isNotEmpty).join(' · ').ifEmpty('—'))),
      // The asset's own bitrate is kb/s.
      if (f.bitrate > 0) (l10n.infoBitrate, value(formatBitrate(f.bitrate * 1000))),
      (l10n.infoFileSize, value(formatBytes(a.size))),
      if (f.qcRate.isNotEmpty) (l10n.assetPanelQc, value(f.qcRate)),
      (l10n.infoVersion, value(f.version > 0 ? '${f.version}' : '—')),
    ];
    final groups = streamGroups(a.raw, _files);

    final sections = <Widget>[
      ?widget.top,
      nameSection,
      ?widget.extra,
      if (a.isVideo) PublishedOn(key: ValueKey('posts ${a.id}'), assetId: a.id),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.infoTechnical, style: caps),
          const SizedBox(height: 6),
          SelectionArea(child: PropertyList(labelWidth: 110, items: technical)),
        ],
      ),
      if (groups.isNotEmpty) _MediaStreams(groups: groups),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.infoHistory, style: caps),
          const SizedBox(height: 6),
          SelectionArea(
            child: PropertyList(
              labelWidth: 110,
              items: [
                (l10n.infoCreated, value(by(a.created, f.createdBy))),
                (l10n.infoUpdated, value(by(f.updated, f.updatedBy))),
              ],
            ),
          ),
        ],
      ),
    ];
    final phone = assetPhone(context);
    return ListView(
      padding: EdgeInsets.all(phone ? 10 : 12),
      children: [
        for (final (i, s) in sections.indexed) ...[if (i > 0) SizedBox(height: phone ? 12 : 16), s],
      ],
    );
  }
}

/// The streams of the original file(s) (the web's `MediaStreams`): every video, audio, image
/// and subtitle stream on its own row, in the server's order; with collection parts, each
/// file under its name.
class _MediaStreams extends StatelessWidget {
  const _MediaStreams({required this.groups});
  final List<AssetFileStreams> groups;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.assetPanelStreams, style: MamType.label(context)),
        const SizedBox(height: 6),
        for (final (i, g) in groups.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          if (groups.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: SelectableText(
                g.name,
                maxLines: 1,
                style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.fg),
              ),
            ),
          _streamList(context, g.streams),
        ],
      ],
    );
  }

  Widget _streamList(BuildContext context, List<MediaStreamInfo>? streams) {
    final c = context.mam;
    final l10n = context.l10n;
    // Probing can finish after the file is visible: an empty list is "not yet", not "no audio".
    if (streams == null || streams.isEmpty) {
      return Text(
        l10n.assetPanelNoStreamDetails,
        style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
      );
    }
    final titles = _streamTitles(context, streams);
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, s) in streams.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 96,
                    child: Row(
                      children: [
                        Icon(_streamIcon(s.type), size: 14, color: c.fgMuted),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            titles[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Wraps rather than truncates: the panel is narrow and every value matters.
                  Expanded(
                    child: Text(
                      _streamFacts(s).join(' · ').ifEmpty('—'),
                      style: TextStyle(
                        fontSize: MamType.sm,
                        color: c.fg,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

IconData _streamIcon(String type) => switch (type.trim().toLowerCase()) {
  'video' => LucideIcons.film,
  'audio' => LucideIcons.music,
  'image' => LucideIcons.image,
  'text' => LucideIcons.subtitles,
  _ => LucideIcons.box,
};

/// "Video", "Audio", "Image", "Subtitle"; an unknown type as it comes ("Data").
String _streamLabel(BuildContext context, String type) {
  final l10n = context.l10n;
  final key = type.trim().toLowerCase();
  return switch (key) {
    'video' => l10n.kindVideo,
    'audio' => l10n.kindAudio,
    'image' => l10n.kindImage,
    'text' => l10n.libSubtitle,
    '' => l10n.assetPanelStream,
    _ => '${key[0].toUpperCase()}${key.substring(1)}',
  };
}

/// The row titles: "Audio 2" when a file has several streams of a type, else just "Audio".
List<String> _streamTitles(BuildContext context, List<MediaStreamInfo> streams) {
  final labels = [for (final s in streams) _streamLabel(context, s.type)];
  final counts = <String, int>{};
  for (final l in labels) {
    counts[l] = (counts[l] ?? 0) + 1;
  }
  final seen = <String, int>{};
  return [for (final l in labels) (counts[l] ?? 0) > 1 ? '$l ${seen[l] = (seen[l] ?? 0) + 1}' : l];
}

/// What is known about a stream, in reading order; unknown values are left out (the web's
/// `streamFacts`).
List<String> _streamFacts(MediaStreamInfo s) {
  String? codec() {
    final format = s.format, codec = s.codec;
    if (format != null && codec != null && format.toLowerCase() != codec.toLowerCase()) return '$format ($codec)';
    return format ?? codec;
  }

  final frame = s.width != null && s.height != null ? '${s.width}×${s.height}' : null;
  final rate = s.fps != null ? '${fpsLabel(s.fps!)} fps' : null;
  final channels = s.audioChannels != null ? '${s.audioChannels} ch' : null;
  final bits = s.bitrate != null ? formatBitrate(s.bitrate!) : null;
  final facts = switch (s.type.trim().toLowerCase()) {
    'video' => [codec(), frame, s.aspect, rate, bits, s.language],
    'audio' => [codec(), channels, s.language, bits],
    'text' => [s.language, codec()],
    'image' => [codec(), frame, s.aspect],
    _ => [codec(), frame, s.aspect, rate, channels, s.language, bits],
  };
  return [...facts.nonNulls];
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

/// A frame rate as people write it: 25, 29.97, 23.976.
String fpsLabel(double fps) {
  const common = [23.976, 24.0, 25.0, 29.97, 30.0, 50.0, 59.94, 60.0];
  final near = common.where((r) => (r - fps).abs() < 0.01).firstOrNull ?? fps;
  if (near == near.roundToDouble()) return near.toStringAsFixed(0);
  return near.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
}

/// "12.5 Mb/s", "320 kb/s" from bits a second (the web's `formatBitrate`).
String formatBitrate(int bps) {
  if (bps >= 1000000) {
    return '${(bps / 1000000).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} Mb/s';
  }
  if (bps >= 1000) return '${(bps / 1000).round()} kb/s';
  return '$bps b/s';
}

/// Tags and metadata fields in one tab (the web's `MetadataAndTags`): the quick labels first,
/// then the project's fields.
class AssetMetadataAndTags extends StatelessWidget {
  const AssetMetadataAndTags({super.key, required this.assetId, required this.canEdit, this.asset});
  final int assetId;
  final bool canEdit;

  /// The asset, for the groups of its media type (see [MetadataPanel.asset]).
  final CloudAsset? asset;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final caps = MamType.label(context);
    final edge = assetPhone(context) ? 10.0 : 12.0;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(edge, edge, edge, 0),
                child: Text(l10n.cloudTabTags, style: caps),
              ),
              _TagsSection(assetId: assetId, canEdit: canEdit),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(edge, edge, edge, 0),
          child: Text(l10n.cloudTabMetadata, style: caps),
        ),
        MetadataPanel(assetId: assetId, asset: asset, canEdit: canEdit, scrollable: false),
      ],
    );
  }
}

/// "news, sport, News" → ["news", "sport"]: comma-separated, trimmed, at least two characters,
/// none twice (ignoring case, tags the asset already has included). The web's `parseTags`.
({List<String> tags, List<String> skipped}) parseTags(String input, [List<String> existing = const []]) {
  final seen = {for (final t in existing) t.trim().toLowerCase()};
  final tags = <String>[], skipped = <String>[];
  for (final raw in input.split(',')) {
    final tag = raw.trim();
    if (tag.isEmpty) continue;
    if (tag.length < 2 || !seen.add(tag.toLowerCase())) {
      skipped.add(tag);
      continue;
    }
    tags.add(tag);
  }
  return (tags: tags, skipped: skipped);
}

/// The web's `TagsPanel`: an input with Add (several tags, comma-separated), then the tags as
/// chips that search, rename and remove.
class _TagsSection extends ConsumerStatefulWidget {
  const _TagsSection({required this.assetId, required this.canEdit});
  final int assetId;
  final bool canEdit;

  @override
  ConsumerState<_TagsSection> createState() => _TagsSectionState();
}

class _TagsSectionState extends ConsumerState<_TagsSection> {
  final _text = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final have = ref.read(cloudAssetDetailsProvider(widget.assetId)).tags.value ?? const <CloudTag>[];
    final (:tags, :skipped) = parseTags(_text.text, [for (final t in have) t.value]);
    if (tags.isEmpty) {
      if (skipped.isNotEmpty) _toast(messenger, l10n.assetPanelNothingToAdd, l10n.assetPanelTagRule);
      return;
    }
    setState(() => _adding = true);
    final failed = <String>[];
    final details = ref.read(cloudAssetDetailsProvider(widget.assetId).notifier);
    // One at a time, in the order typed.
    for (final tag in tags) {
      final error = await details.addTag(tag);
      if (error != null) {
        failed.add(tag);
        _toast(messenger, l10n.assetPanelCouldNotAddTag(tag), error);
      }
    }
    if (!mounted) return;
    setState(() => _adding = false);
    _text.text = failed.join(', ');
    if (skipped.isNotEmpty) _toast(messenger, l10n.assetPanelSkippedTags(skipped.join(', ')), l10n.assetPanelTagRule);
  }

  void _search(String tag) {
    unawaited(ref.read(cloudSearchProvider.notifier).go(SearchState(tag: tag)));
    context.go('/search');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final details = ref.watch(cloudAssetDetailsProvider(widget.assetId));
    final tags = details.tags.value ?? const <CloudTag>[];
    final phone = assetPhone(context);
    return Padding(
      padding: EdgeInsets.all(phone ? 10 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.canEdit && AssetTabTools.visibleOf(context)) ...[
            Row(
              children: [
                Expanded(
                  child: MamInput(
                    controller: _text,
                    height: _h7(context),
                    placeholder: l10n.assetPanelAddTagsHint,
                    semanticLabel: l10n.assetPanelNewTags,
                    onSubmitted: (_) => unawaited(_add()),
                  ),
                ),
                const SizedBox(width: 6),
                ListenableBuilder(
                  listenable: _text,
                  builder: (context, _) => MamButton(
                    label: l10n.tagAddShort,
                    icon: LucideIcons.plus,
                    size: phone ? MamButtonSize.sm : MamButtonSize.md,
                    onPressed: _text.text.trim().isEmpty || _adding ? null : () => unawaited(_add()),
                  ),
                ),
              ],
            ),
            SizedBox(height: phone ? 8 : 12),
          ],
          if (details.tags.loading && details.tags.value == null)
            const SizedBox(height: 128, child: MamLoading())
          else if (tags.isEmpty)
            Text(
              l10n.tagNoneYet,
              style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in tags)
                  _TagChip(
                    key: ValueKey(t.id),
                    assetId: widget.assetId,
                    tag: t,
                    others: [
                      for (final o in tags)
                        if (o.id != t.id) o.value,
                    ],
                    canEdit: widget.canEdit,
                    onSearch: () => _search(t.value),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// One tag of an asset (the web's `TagChip`): its name (click: every asset with it), a pencil
/// to change it here and a cross to remove it. The server cannot edit a tag, so a change adds
/// the new one and then removes the old one (which stays if adding fails).
class _TagChip extends ConsumerStatefulWidget {
  const _TagChip({
    super.key,
    required this.assetId,
    required this.tag,
    required this.others,
    required this.canEdit,
    required this.onSearch,
  });
  final int assetId;
  final CloudTag tag;
  final List<String> others;
  final bool canEdit;
  final VoidCallback onSearch;

  @override
  ConsumerState<_TagChip> createState() => _TagChipState();
}

class _TagChipState extends ConsumerState<_TagChip> {
  bool _editing = false;
  bool _busy = false;
  bool _hover = false;
  late final _value = TextEditingController(text: widget.tag.value);

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _cancel() => setState(() {
    _value.text = widget.tag.value;
    _editing = false;
  });

  Future<void> _save() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final tag = widget.tag;
    final next = _value.text.trim();
    if (next == tag.value) return _cancel();
    if (next.length < 2) return _toast(messenger, l10n.assetPanelTagTooShort);
    // The asset already has the new name: the old one simply goes.
    final exists = widget.others.any((o) => o.toLowerCase() == next.toLowerCase());
    final details = ref.read(cloudAssetDetailsProvider(widget.assetId).notifier);
    setState(() => _busy = true);
    final error = (exists ? null : await details.addTag(next)) ?? await details.deleteTag(tag);
    if (mounted) {
      setState(() {
        _busy = false;
        if (error == null) _editing = false;
      });
    }
    if (error == null) {
      _toast(messenger, exists ? l10n.assetPanelTagMerged(tag.value, next) : l10n.assetPanelTagChanged(next));
    } else {
      _toast(messenger, l10n.assetPanelCouldNotChangeTag(tag.value), error);
    }
  }

  Future<void> _remove() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final error = await ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).deleteTag(widget.tag);
    if (error != null) _toast(messenger, l10n.assetPanelCouldNotRemoveTag(widget.tag.value), error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final tag = widget.tag;
    final height = usesDesktopSizes ? 28.0 : 32.0;
    if (_editing) {
      return Container(
        height: height,
        padding: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          color: c.surface3,
          border: Border.all(color: c.accent),
          borderRadius: BorderRadius.circular(MamRadius.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListenableBuilder(
              listenable: _value,
              builder: (context, _) => ConstrainedBox(
                constraints: BoxConstraints(minWidth: 64, maxWidth: (_value.text.length + 2) * 7.5 + 12),
                child: CallbackShortcuts(
                  // Only the edit is cancelled, not the panel or dialog around it.
                  bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
                  child: Semantics(
                    label: l10n.assetPanelNewNameForTag(tag.value),
                    textField: true,
                    child: TextField(
                      controller: _value,
                      autofocus: true,
                      enabled: !_busy,
                      onSubmitted: (_) => unawaited(_save()),
                      style: TextStyle(fontSize: MamType.sm, color: c.fg),
                      decoration: const InputDecoration.collapsed(hintText: '')
                          .copyWith(contentPadding: const EdgeInsets.symmetric(horizontal: 6)),
                    ),
                  ),
                ),
              ),
            ),
            _ChipButton(
              icon: LucideIcons.check,
              tooltip: l10n.assetPanelSaveTag,
              hover: c.accent,
              busy: _busy,
              onTap: _busy ? null : () => unawaited(_save()),
            ),
            _ChipButton(icon: LucideIcons.x, tooltip: l10n.cancel, hover: c.fg, onTap: _busy ? null : _cancel),
          ],
        ),
      );
    }
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: c.surface3,
        border: Border.all(color: c.lineStrong),
        borderRadius: BorderRadius.circular(MamRadius.control),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: l10n.assetPanelShowAllWithTag,
            waitDuration: const Duration(milliseconds: 600),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: GestureDetector(
                onTap: widget.onSearch,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    tag.value,
                    style: TextStyle(fontSize: MamType.sm, color: _hover ? c.accent : c.fg),
                  ),
                ),
              ),
            ),
          ),
          if (widget.canEdit) ...[
            _ChipButton(
              icon: LucideIcons.pencil,
              tooltip: l10n.assetPanelEditTag(tag.value),
              hover: c.accent,
              onTap: () => setState(() => _editing = true),
            ),
            _ChipButton(
              icon: LucideIcons.x,
              tooltip: l10n.assetPanelRemoveTag(tag.value),
              hover: c.danger,
              onTap: () => unawaited(_remove()),
            ),
          ],
        ],
      ),
    );
  }
}

/// A 20-pt icon button in a tag chip: faint, [hover] coloured under the pointer.
class _ChipButton extends StatefulWidget {
  const _ChipButton({required this.icon, required this.tooltip, required this.hover, this.onTap, this.busy = false});
  final IconData icon;
  final String tooltip;
  final Color hover;
  final VoidCallback? onTap;
  final bool busy;

  @override
  State<_ChipButton> createState() => _ChipButtonState();
}

class _ChipButtonState extends State<_ChipButton> {
  bool _on = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = usesDesktopSizes ? 20.0 : 28.0;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _on = true),
          onExit: (_) => setState(() => _on = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Center(
                child: widget.busy
                    ? const MamSpinner(size: 12)
                    : Icon(widget.icon, size: 12, color: _on && widget.onTap != null ? widget.hover : c.fgFaint),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
