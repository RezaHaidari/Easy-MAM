import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';


import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../core/json.dart';
import '../../../data/cloud/cloud_api.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../domain/services/media_player.dart';
import '../../../shared/player/mam_player.dart' show PlayerCaption;
import '../../../shared/ui/lucide_glyph.dart';
import '../../../shared/ui/results/result_asset.dart' show kindMeta, resultKindOf;
import '../../../shared/ui/ui.dart';
import '../../../shared/widgets/menu_entries.dart';
import '../cloud_account.dart';
import '../cloud_downloads.dart';
import 'asset_grid.dart';
import '../../../shared/layout/compact_panel.dart';
import 'cloud_widgets.dart';

void _toast(ScaffoldMessengerState messenger, String title, [String? description]) => messenger.showSnackBar(
  SnackBar(content: Text(description == null || description.isEmpty ? title : '$title\n$description')),
);

/// The server's collection relations (`collection_type`).
abstract final class _Relation {
  static const related = 0, part = 1;
}

extension on CloudAsset {
  String get type => '${raw['type'] ?? ''}';
  bool get closedCaption => type == 'Closed_Caption';
  bool get captionFile => type == 'Subtitle' || type == 'Closed_Caption';
  String get language => '${raw['subtitle_language'] ?? ''}'.trim();
  int get relation => asIntOr(raw['collection_type'], _Relation.related);
  int get part => asIntOr(raw['partion_order'] ?? raw['partition_order'], 0);
  int get version => asIntOr(raw['version'], 0);
  String get createdBy => details.createdBy;
}

/// One caption line of a track.
typedef _Cue = ({int index, double start, double end, String text});

/// The Collection & CC tab (the web's `CollectionAndCaptions`): the files linked to the asset
/// (captions, subtitles, versions, parts) and, for media that plays ([player] given), the
/// lines of the chosen caption track below them, in sync with the video. The track shown is
/// [activeTrack]; picking one (or the first, once they load, when none is shown) reports it
/// and its lines through [onTrack].
class CollectionPanel extends ConsumerStatefulWidget {
  const CollectionPanel({
    super.key,
    required this.assetId,
    this.player,
    this.activeTrack,
    this.onTrack,
    this.fps = 25,
    this.name = '',
    this.canEdit = true,
    this.canDelete = true,
  });

  final int assetId;
  final MediaPlayer? player;
  final int? activeTrack;
  final void Function(int? trackId, List<PlayerCaption> cues)? onTrack;

  /// The asset's frame rate (the cues' timecodes) and name (the CSV's).
  final double fps;
  final String name;

  /// Change the files (captions, properties) / remove them (they go to the recycle bin).
  final bool canEdit;
  final bool canDelete;

  @override
  ConsumerState<CollectionPanel> createState() => _CollectionPanelState();
}

class _CollectionPanelState extends ConsumerState<CollectionPanel> {
  List<CloudAsset>? _files;
  String? _filesError;
  List<CaptionTrack>? _tracks;
  String? _tracksError;
  bool _picked = false;
  StreamSubscription<Duration>? _position;
  double _now = 0;
  String? _selectedFile;
  String? _selectedCue;

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_loadFiles());
    unawaited(_loadTracks());
    _position = widget.player?.positionStream.listen((p) {
      final t = p.inMilliseconds / 1000;
      if (mounted && (t - _now).abs() > 0.1) setState(() => _now = t);
    });
  }

  @override
  void dispose() {
    unawaited(_position?.cancel());
    super.dispose();
  }

  Future<void> _loadFiles() async {
    try {
      final files = await _api.collection(widget.assetId);
      if (mounted) {
        setState(() {
          _files = files;
          _filesError = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _filesError = e.message);
    }
  }

  Future<void> _loadTracks() async {
    try {
      final tracks = await _api.captions(widget.assetId);
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _tracksError = null;
      });
      // The first track shows once they load, unless one already does.
      final usable = _usable;
      if (!_picked && widget.activeTrack == null && usable.isNotEmpty) _pick(usable.first);
      _picked = true;
    } on CloudException catch (e) {
      if (mounted) setState(() => _tracksError = e.message);
    }
  }

  Future<void> _refresh() => Future.wait([_loadFiles(), _loadTracks()]);

  List<CaptionTrack> get _usable => [...?_tracks?.where((t) => t.cues.isNotEmpty)];

  void _pick(CaptionTrack t) =>
      widget.onTrack?.call(t.asset, [for (final c in t.cues) PlayerCaption(c.start, c.end, c.text)]);

  void _seek(double s) => unawaited(widget.player?.seek(Duration(milliseconds: (s * 1000).round())));

  void _open(CloudAsset a) => unawaited(context.push('/asset?id=${a.id}', extra: a));

  /// Runs a change, says how it went and reads the collection again.
  Future<void> _act(String failure, Future<void> Function() job, String success) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await job();
      _toast(messenger, success);
      await _refresh();
    } on CloudException catch (e) {
      _toast(messenger, failure, e.status == 409 ? l10n.assetPanelClosedCaptionExists : e.message);
    }
  }

  Future<void> _remove(List<CloudAsset> items) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.assetPanelRemoveFromCollectionTitle(items.first.name),
      message: l10n.assetPanelToRecycleBin,
      confirmLabel: l10n.remove,
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _act(
      l10n.assetPanelCouldNotRemove,
      () => _api.deleteAssets([for (final a in items) a.id]),
      l10n.assetPanelRemovedFromCollection,
    );
  }

  Future<void> _download(CloudAsset a) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(cloudDownloadsProvider.notifier);
    final path = await notifier.download(a);
    if (path == null && notifier.running(a.id) == null) {
      final failed = ref.read(cloudDownloadsProvider).where((d) => d.assetId == a.id).lastOrNull;
      _toast(messenger, l10n.assetPanelDownloadFailed, failed?.error);
    }
  }

  Future<void> _properties(CloudAsset file) async {
    final l10n = context.l10n;
    final props = await showMamDialog<({int type, int part, String? language})>(
      context,
      builder: (_) => _CollectionPropertiesDialog(file: file),
    );
    if (props == null || !mounted) return;
    await _act(
      l10n.assetPanelCouldNotSave,
      () => _api.editCollectionProperties(file.id, type: props.type, part: props.part, language: props.language),
      l10n.cloudSaved,
    );
  }

  List<MenuEntry> _fileMenu(CloudAsset a) {
    final l10n = context.l10n;
    return [
      MenuItem(label: l10n.open, icon: LucideIcons.externalLink, onSelect: () => _open(a)),
      MenuItem(label: l10n.download, icon: LucideIcons.download, onSelect: () => unawaited(_download(a))),
      if (widget.canEdit) ...[
        const MenuSeparator(),
        if (a.captionFile)
          a.closedCaption
              ? MenuItem(
                  label: l10n.assetPanelConvertToSubtitle,
                  icon: LucideIcons.subtitles,
                  onSelect: () => unawaited(
                    _act(
                      l10n.assetPanelCouldNotConvert,
                      () => _api.setClosedCaption(a.id, false),
                      l10n.assetPanelNowSubtitle(a.name),
                    ),
                  ),
                )
              : MenuItem(
                  label: l10n.assetPanelMakeClosedCaption,
                  icon: LucideIcons.subtitles,
                  onSelect: () => unawaited(
                    _act(
                      l10n.assetPanelCouldNotConvert,
                      () => _api.setClosedCaption(a.id, true),
                      l10n.assetPanelNowClosedCaption(a.name),
                    ),
                  ),
                ),
        MenuItem(
          label: l10n.assetPanelCollectionProperties,
          icon: LucideIcons.pencil,
          onSelect: () => unawaited(_properties(a)),
        ),
      ],
      if (widget.canDelete) ...[
        if (!widget.canEdit) const MenuSeparator(),
        MenuItem(
          label: l10n.assetPanelRemoveFromCollection,
          icon: LucideIcons.trash2,
          danger: true,
          shortcut: 'Del',
          onSelect: () => unawaited(_remove([a])),
        ),
      ],
    ];
  }

  Widget _collection(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    if (_filesError != null && _files == null) {
      return MamErrorState(
        message: _filesError!,
        what: l10n.assetPanelTheCollection,
        onRetry: () {
          setState(() => _filesError = null);
          unawaited(_loadFiles());
        },
      );
    }
    final files = _files ?? const <CloudAsset>[];
    return AssetGrid<CloudAsset>(
      rows: files,
      rowId: (a) => '${a.id}',
      rowHeight: 34,
      selected: _selectedFile,
      onSelect: (a) => setState(() => _selectedFile = '${a.id}'),
      onActivate: _open,
      onDelete: widget.canDelete ? (a) => unawaited(_remove([a])) : null,
      rowMenu: _fileMenu,
      empty: _files == null
          ? const MamLoading()
          : MamEmpty(
              title: l10n.assetPanelNoLinkedFiles,
              body: widget.canEdit ? l10n.assetPanelNoLinkedFilesEdit : l10n.assetPanelNoLinkedFilesView,
            ),
      columns: [
        GridColumn(
          id: 'thumb',
          header: '',
          width: 64,
          text: (_) => '',
          cell: (context, a) => ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(width: 52, height: 30, child: CloudThumbnail(asset: a, width: 120)),
          ),
        ),
        GridColumn(
          id: 'name',
          header: l10n.gridName,
          width: 200,
          text: (a) => a.name,
          cell: (context, a) => Text(
            a.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
          ),
        ),
        GridColumn(
          id: 'type',
          header: l10n.infoType,
          width: 130,
          text: (a) => a.closedCaption ? l10n.collectionClosedCaption : kindMeta(resultKindOf(a.type)).label,
          cell: (context, a) {
            if (a.closedCaption) {
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: Pill(label: 'CC', icon: LucideIcons.subtitles, color: c.ready),
              );
            }
            final meta = kindMeta(resultKindOf(a.type));
            return Row(
              children: [
                Icon(meta.icon, size: 14, color: meta.color(c)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    meta.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                  ),
                ),
              ],
            );
          },
        ),
        GridColumn(id: 'lang', header: l10n.assetPanelLanguage, width: 80, mono: true, text: (a) => a.language),
        GridColumn(
          id: 'relation',
          header: l10n.assetPanelRelation,
          width: 110,
          text: (a) => a.relation == _Relation.part ? l10n.assetPanelPartOfAsset : l10n.assetPanelRelated,
        ),
        GridColumn(
          id: 'order',
          header: l10n.assetPanelPart,
          width: 56,
          mono: true,
          alignEnd: true,
          text: (a) => '${a.part}',
        ),
        GridColumn(
          id: 'size',
          header: l10n.infoSize,
          width: 80,
          mono: true,
          alignEnd: true,
          text: (a) => formatBytes(a.size),
        ),
      ],
    );
  }

  Widget _captions(BuildContext context) {
    final l10n = context.l10n;
    final fps = widget.fps;
    if (_tracksError != null && _tracks == null) {
      return MamErrorState(
        message: _tracksError!,
        what: l10n.assetPanelTheCaptions,
        onRetry: () {
          setState(() => _tracksError = null);
          unawaited(_loadTracks());
        },
      );
    }
    final tracks = _usable;
    if (_tracks != null && tracks.isEmpty) {
      return MamEmpty(title: l10n.assetPanelNoCaptions, body: l10n.assetPanelNoCaptionsBody);
    }
    final track = tracks.where((t) => t.asset == widget.activeTrack).firstOrNull ?? tracks.firstOrNull;
    final names = {for (final a in _files ?? const <CloudAsset>[]) a.id: a};
    final cues = <_Cue>[
      for (final (i, cue) in (track?.cues ?? const []).indexed)
        (index: i + 1, start: cue.start, end: cue.end, text: cue.text),
    ];
    String tc(double s) => timecode(s, fps);
    return AssetGrid<_Cue>(
      rows: cues,
      rowId: (q) => '${q.index}',
      rowHeight: 26,
      exportName: '${widget.name}-captions',
      selected: _selectedCue,
      onSelect: (q) => setState(() => _selectedCue = '${q.index}'),
      onActivate: (q) => _seek(q.start),
      highlight: (q) => q.start <= _now && _now < q.end,
      rowMenu: (q) => [
        MenuItem(
          label: l10n.assetPanelPlayThisLine,
          icon: LucideIcons.play,
          shortcut: 'Enter',
          onSelect: () => _seek(q.start),
        ),
        MenuItem(
          label: l10n.copyText,
          icon: LucideIcons.copy,
          onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: q.text))),
        ),
        MenuItem(
          label: l10n.searchCopyTimecodes,
          icon: LucideIcons.copy,
          onSelect: () => unawaited(Clipboard.setData(ClipboardData(text: '${tc(q.start)} --> ${tc(q.end)}'))),
        ),
      ],
      toolbarStart: [
        if (tracks.isNotEmpty)
          SizedBox(
            width: 176,
            child: MamFormSelect<int>(
              value: track?.asset,
              semanticLabel: l10n.assetPanelCaptionTrack,
              options: [
                for (final t in tracks)
                  MamOption(t.asset, switch (names[t.asset]) {
                    final a? => a.language.isEmpty ? a.name : '${a.name} · ${a.language}',
                    null => l10n.assetPanelTrackN('${t.asset}'),
                  }, hint: l10n.assetPanelNLines(t.cues.length)),
              ],
              onChanged: (id) {
                final next = tracks.where((t) => t.asset == id).firstOrNull;
                if (next != null) _pick(next);
              },
            ),
          ),
      ],
      empty: const MamLoading(),
      columns: [
        GridColumn(id: 'index', header: '#', width: 44, mono: true, alignEnd: true, text: (q) => '${q.index}'),
        GridColumn(id: 'in', header: l10n.gridIn, width: 96, mono: true, text: (q) => tc(q.start)),
        GridColumn(id: 'out', header: l10n.gridOut, width: 96, mono: true, text: (q) => tc(q.end)),
        GridColumn(id: 'text', header: l10n.metaText, width: 320, text: (q) => q.text),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    if (widget.player == null) return _collection(context);
    // The file list takes the room its rows need (within limits); the caption lines the rest.
    final rows = _files?.length ?? 0;
    return LayoutBuilder(
      builder: (context, box) {
        final height = CompactPanelHost.active(context)
            ? (box.maxHeight - 28).clamp(0, double.infinity) / 2
            : math.min(272, 96 + math.max(2, rows) * 34).toDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: height,
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: _collection(context),
            ),
            Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  LucideIcon(LucideGlyph.captions, size: 12, color: c.fgFaint),
                  const SizedBox(width: 6),
                  Text(l10n.collectionCaptions, style: MamType.label(context)),
                ],
              ),
            ),
            Expanded(child: _captions(context)),
          ],
        );
      },
    );
  }
}

/// The relation, part number and (for captions) language of a file in a collection (the web's
/// `CollectionPropertiesDialog`); pops what was chosen.
class _CollectionPropertiesDialog extends StatefulWidget {
  const _CollectionPropertiesDialog({required this.file});
  final CloudAsset file;

  @override
  State<_CollectionPropertiesDialog> createState() => _CollectionPropertiesDialogState();
}

class _CollectionPropertiesDialogState extends State<_CollectionPropertiesDialog> {
  late int _type = widget.file.relation;
  late final _order = TextEditingController(text: '${widget.file.part}');
  late final _language = TextEditingController(text: widget.file.language);

  @override
  void dispose() {
    _order.dispose();
    _language.dispose();
    super.dispose();
  }

  void _save() {
    final language = _language.text.trim();
    Navigator.pop(context, (
      type: _type,
      part: int.tryParse(_order.text.trim()) ?? 0,
      language: language.isEmpty ? null : language,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return MamDialog(
      title: l10n.assetPanelCollectionProperties,
      icon: LucideIcons.pencil,
      actions: [
        MamButton(label: l10n.cancel, onPressed: () => Navigator.pop(context)),
        MamButton.primary(label: l10n.save, icon: LucideIcons.save, onPressed: _save),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.file.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
          ),
          const SizedBox(height: 12),
          MamField(
            label: l10n.assetPanelRelation,
            stacked: true,
            child: MamFormSelect<int>(
              value: _type,
              semanticLabel: l10n.assetPanelRelation,
              options: [
                MamOption(_Relation.related, l10n.assetPanelRelatedToAsset),
                MamOption(_Relation.part, l10n.assetPanelPartOfTheAsset),
              ],
              onChanged: (v) => setState(() => _type = v),
            ),
          ),
          const SizedBox(height: 12),
          MamField(
            label: l10n.assetPanelPartNumber,
            hint: l10n.assetPanelPartNumberHint,
            stacked: true,
            child: MamInput(
              controller: _order,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onSubmitted: (_) => _save(),
            ),
          ),
          if (widget.file.captionFile) ...[
            const SizedBox(height: 12),
            MamField(
              label: l10n.assetPanelLanguage,
              hint: l10n.assetPanelLanguageHint,
              stacked: true,
              child: MamInput(controller: _language, maxLength: 10, onSubmitted: (_) => _save()),
            ),
          ],
        ],
      ),
    );
  }
}

/// Earlier and later versions of the asset (re-ingests and replacements of the same media),
/// as the web's `VersionsPanel`: newest first, this one in accent; a double-click opens one.
class VersionsPanel extends ConsumerStatefulWidget {
  const VersionsPanel({super.key, required this.assetId});

  final int assetId;

  @override
  ConsumerState<VersionsPanel> createState() => _VersionsPanelState();
}

class _VersionsPanelState extends ConsumerState<VersionsPanel> {
  List<CloudAsset>? _versions;
  String? _error;
  String? _selected;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final v = await ref.read(cloudApiProvider).versions(widget.assetId);
      v.sort((a, b) => b.version.compareTo(a.version));
      if (mounted) {
        setState(() {
          _versions = v;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _open(CloudAsset v) {
    if (v.id != widget.assetId) unawaited(context.push('/asset?id=${v.id}', extra: v));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    if (_error != null && _versions == null) {
      return MamErrorState(
        message: _error!,
        what: l10n.assetPanelTheVersions,
        onRetry: () {
          setState(() => _error = null);
          unawaited(_load());
        },
      );
    }
    return AssetGrid<CloudAsset>(
      rows: _versions ?? const [],
      rowId: (v) => '${v.id}',
      rowHeight: 30,
      selected: _selected,
      onSelect: (v) => setState(() => _selected = '${v.id}'),
      onActivate: _open,
      rowMenu: (v) {
        final current = v.id == widget.assetId;
        return [
          MenuItem(
            label: current ? l10n.versionCurrent : l10n.assetPanelOpenThisVersion,
            icon: LucideIcons.gitCompare,
            enabled: !current,
            onSelect: () => _open(v),
          ),
          MenuItem(
            label: l10n.assetCopyMediaId,
            icon: LucideIcons.hash,
            onSelect: () => unawaited(
              Clipboard.setData(ClipboardData(text: v.details.mediaId.isNotEmpty ? v.details.mediaId : '${v.id}')),
            ),
          ),
        ];
      },
      empty: _versions == null
          ? const MamLoading()
          : MamEmpty(title: l10n.assetPanelOnlyOneVersion, body: l10n.assetPanelOnlyOneVersionBody),
      columns: [
        GridColumn(
          id: 'version',
          header: l10n.infoVersion,
          width: 70,
          mono: true,
          alignEnd: true,
          text: (v) => 'v${v.version > 0 ? v.version : '?'}',
          cell: (context, v) {
            final current = v.id == widget.assetId;
            return Text(
              'v${v.version > 0 ? v.version : '?'}',
              maxLines: 1,
              style: MamType.mono(
                size: MamType.sm,
                color: current ? c.accent : c.fg,
                weight: current ? FontWeight.w600 : null,
              ),
            );
          },
        ),
        GridColumn(id: 'name', header: l10n.gridName, width: 200, text: (v) => v.name),
        GridColumn(
          id: 'created',
          header: l10n.infoCreated,
          width: 140,
          mono: true,
          text: (v) => formatDateTime(v.created, seconds: false),
        ),
        GridColumn(id: 'by', header: l10n.pgColBy, width: 100, text: (v) => v.createdBy),
        GridColumn(
          id: 'duration',
          header: l10n.gridDuration,
          width: 100,
          mono: true,
          text: (v) => timecode(v.durationSec, v.fps),
        ),
        GridColumn(
          id: 'size',
          header: l10n.infoSize,
          width: 80,
          mono: true,
          alignEnd: true,
          text: (v) => formatBytes(v.size),
        ),
      ],
    );
  }
}
