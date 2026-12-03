import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_api_search.dart';
import '../../data/cloud/cloud_models.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/export_file.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import 'csv.dart';
import 'runner.dart';

/// CSV export — the web's `components/export/csv-export.tsx` (`openCsvExport` +
/// `CsvExportDialog`) over `lib/csv.ts`.
///
/// Web callers (each `openCsvExport(title, assets)`):
/// - `components/results/results-view.tsx`: the batch bar's More menu "Export as CSV"
///   (`openCsvExport(t("Selection"), selectedList)`; title `l10n.bulkSelection`) and the
///   view menu "Export these {n} as CSV" (`openCsvExport(t("Results"), items)`; label
///   `l10n.bulkExportTheseNCsv(n)`, title `l10n.shortcutsResults`).
/// - `components/library/folder-actions.tsx`: a folder's menu "Export as CSV" (the folder's
///   assets, up to 5000; title: the folder's name).
/// - `components/shell/app-frame.tsx` mounts the dialog's host; here [openCsvExport] shows it.
///
/// Export a list of assets (a selection or the results) as a spreadsheet. The basic columns
/// come from the list itself; tags and metadata fields are read per asset, with progress.
Future<void> openCsvExport(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required List<CloudAsset> assets,
}) {
  final list = [
    for (final a in assets)
      if (a.raw['type'] != 'Bin') a,
  ];
  return showMamDialog<void>(context, builder: (_) => _CsvExportDialog(title: title, assets: list));
}

typedef _Basic = ({
  String id,
  String Function(AppLocalizations l) label,
  Object? Function(CloudAsset a, Map<int, String> folders) value,
});

String _str(CloudAsset a, String key) => switch (a.raw[key]) {
  null => '',
  final v => '$v',
};

num? _positive(Object? v) => switch (v) {
  final num n when n > 0 => n,
  final String s when (num.tryParse(s) ?? 0) > 0 => num.parse(s),
  _ => null,
};

final List<_Basic> _basic = [
  (id: 'name', label: (l) => l.libName, value: (a, _) => a.name),
  (id: 'id', label: (l) => l.libMediaId, value: (a, _) => _str(a, 'id').isNotEmpty ? _str(a, 'id') : '${a.id}'),
  (id: 'type', label: (l) => l.libType, value: (a, _) => _str(a, 'type')),
  (
    id: 'duration',
    label: (l) => l.libDuration,
    value: (a, _) => (a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio) && a.durationSec > 0
        ? timecode(a.durationSec, a.fps)
        : '',
  ),
  (id: 'width', label: (l) => l.searchChipWidth, value: (a, _) => a.width > 0 ? a.width : ''),
  (id: 'height', label: (l) => l.bulkHeight, value: (a, _) => a.height > 0 ? a.height : ''),
  (id: 'fps', label: (l) => l.libFrameRate, value: (a, _) => _positive(a.raw['fps']) ?? ''),
  (
    id: 'format',
    label: (l) => l.libFormat,
    value: (a, _) => _str(a, 'format').isNotEmpty
        ? _str(a, 'format')
        : a.extension.replaceFirst(RegExp(r'^\.'), '').toUpperCase(),
  ),
  (
    id: 'size',
    label: (l) => l.bulkSizeMb,
    value: (a, _) => a.size > 0 ? (a.size / 1048576 * 10).round() / 10 : '',
  ),
  (id: 'created', label: (l) => l.infoAdded, value: (a, _) => _str(a, 'createDate')),
  (id: 'createdby', label: (l) => l.bulkAddedBy, value: (a, _) => _str(a, 'createdby')),
  (id: 'updated', label: (l) => l.searchLastUpdated, value: (a, _) => _str(a, 'lastupdate')),
  (id: 'folder', label: (l) => l.libFolder, value: (a, folders) => folders[a.binId] ?? ''),
  (id: 'description', label: (l) => l.libDescription, value: (a, _) => a.description),
  (id: 'link', label: (l) => l.libLink, value: (a, _) => 'easymam://asset/${a.id}'),
];

const _defaultBasic = ['name', 'id', 'type', 'duration', 'width', 'height', 'format', 'size', 'created', 'folder', 'link'];

/// The choices, remembered for this run of the app (the web keeps them in local storage).
List<String> _savedBasic = _defaultBasic;
bool _savedTags = true;
List<String> _savedMeta = const [];

/// The CSV text of [assets] (the web dialog's `run` once everything is read), for tests and
/// for the dialog.
String buildAssetsCsv(
  AppLocalizations l10n,
  List<CloudAsset> assets, {
  required List<String> basic,
  required bool tags,
  required List<({String id, String label})> metaColumns,
  Map<int, String> folders = const {},
  Map<int, ({List<String> tags, Map<String, String> meta})> extra = const {},
}) {
  final cols = _basic.where((b) => basic.contains(b.id)).toList();
  final header = [
    for (final c in cols) c.label(l10n),
    if (tags) l10n.cloudTabTags,
    for (final f in metaColumns) f.label,
  ];
  final rows = [
    for (final a in assets)
      <Object?>[
        for (final c in cols) c.value(a, folders),
        if (tags) (extra[a.id]?.tags ?? const []).join(', '),
        for (final f in metaColumns) extra[a.id]?.meta[f.id] ?? '',
      ],
  ];
  return csvText(header, rows);
}

class _CsvExportDialog extends ConsumerStatefulWidget {
  const _CsvExportDialog({required this.title, required this.assets});

  final String title;
  final List<CloudAsset> assets;

  @override
  ConsumerState<_CsvExportDialog> createState() => _CsvExportDialogState();
}

typedef _MetaChoice = ({String id, String label, String group});

class _CsvExportDialogState extends ConsumerState<_CsvExportDialog> {
  late final Future<List<MetadataPage>> _schema = ref.read(cloudApiProvider).metadataSchema();
  List<_MetaChoice> _fields = const [];
  List<String> _basicOn = _savedBasic;
  bool _tags = _savedTags;
  List<String> _meta = _savedMeta;
  (int, int)? _progress;
  BulkSignal? _signal;

  bool get _perAsset => _tags || _meta.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _schema.then((pages) {
      if (!mounted) return;
      setState(
        () => _fields = [
          for (final p in pages)
            for (final f in p.fields)
              if (f.type != MetaType.staticText && f.type != -1) (id: '${f.relationId}', label: f.name, group: p.title),
        ],
      );
    }, onError: (_) {});
  }

  List<String> _toggle(List<String> list, String id, bool on) =>
      on ? [...list, id] : [for (final x in list) if (x != id) x];

  void _close() {
    _signal?.abort();
    Navigator.of(context).pop();
  }

  Future<void> _run() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(cloudApiProvider);
    final assets = widget.assets;
    _savedBasic = _basicOn;
    _savedTags = _tags;
    _savedMeta = _meta;
    final signal = _signal = BulkSignal();
    try {
      final folderIds = {
        for (final a in assets)
          if ((a.binId ?? 0) > 0) a.binId!,
      }.toList();
      final folders = <int, String>{};
      if (_basicOn.contains('folder') && folderIds.isNotEmpty) {
        try {
          for (final b in await api.binsById(folderIds)) {
            folders[b.id] = b.name;
          }
        } catch (_) {
          // The folder cells stay empty.
        }
      }
      final extra = <int, ({List<String> tags, Map<String, String> meta})>{};
      if (_perAsset) {
        final tags = _tags;
        final meta = _meta.toSet();
        setState(() => _progress = (0, assets.length));
        final result = await runBulk(assets, (a, ctx) async {
          final (tagList, pages) = await (
            tags ? api.tags(a.id) : Future.value(const <CloudTag>[]),
            meta.isNotEmpty ? api.metadata(a.id) : Future.value(const <MetadataPage>[]),
          ).wait;
          final values = <String, String>{
            for (final p in pages)
              for (final f in p.fields)
                if (meta.contains('${f.relationId}')) '${f.relationId}': f.value,
          };
          extra[a.id] = (tags: [for (final t in tagList) t.value], meta: values);
          return null;
        }, concurrency: 6, signal: signal, onProgress: (done, total) {
          if (mounted) setState(() => _progress = (done, total));
        });
        if (result.cancelled || signal.aborted) return;
        if (result.failed.isNotEmpty) {
          messenger.showSnackBar(
            SnackBar(
              content: Text('${l10n.bulkNCouldNotBeRead(result.failed.length)}. ${l10n.bulkCellsEmpty}'),
            ),
          );
        }
      }
      final metaColumns = [
        for (final f in _fields)
          if (_meta.contains(f.id)) (id: f.id, label: f.label),
      ];
      final text = buildAssetsCsv(
        l10n,
        assets,
        basic: _basicOn,
        tags: _tags,
        metaColumns: metaColumns,
        folders: folders,
        extra: extra,
      );
      final name = csvFileName(widget.title);
      if (!mounted) return;
      // A save dialog on desktops (it says where the file went), the share sheet on phones.
      await exportTextFile(context, name, text);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!signal.aborted) {
        messenger.showSnackBar(SnackBar(content: Text('${l10n.bulkCouldNotExport}: ${bulkErrorMessage(e)}')));
      }
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Widget _legend(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: MamType.label(context)),
  );

  List<Widget> _spaced(List<Widget> items) => [
    for (final (i, w) in items.indexed) ...[if (i > 0) const SizedBox(height: 6), w],
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final progress = _progress;
    final columns = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _legend(l10n.pgGridColumns),
        ..._spaced([
          for (final b in _basic)
            MamCheckbox(
              value: _basicOn.contains(b.id),
              label: b.label(l10n),
              onChanged: (on) => setState(() => _basicOn = _toggle(_basicOn, b.id, on)),
            ),
        ]),
      ],
    );
    final perAsset = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _legend(l10n.bulkReadForEach),
        MamCheckbox(value: _tags, label: l10n.cloudTabTags, onChanged: (on) => setState(() => _tags = on)),
        if (_fields.isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          _legend(l10n.pgMetaFields),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 288),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _spaced([
                  for (final f in _fields)
                    MamCheckbox(
                      value: _meta.contains(f.id),
                      label: f.label,
                      labelWidget: Text.rich(
                        TextSpan(
                          text: f.label,
                          children: [
                            TextSpan(
                              text: ' · ${f.group}',
                              style: TextStyle(color: c.fgFaint),
                            ),
                          ],
                        ),
                        style: TextStyle(fontSize: MamType.sm, color: c.fg),
                      ),
                      onChanged: (on) => setState(() => _meta = _toggle(_meta, f.id, on)),
                    ),
                ]),
              ),
            ),
          ),
        ],
      ],
    );
    return MamDialog(
      title: l10n.bulkExportNCsv(widget.assets.length),
      icon: LucideIcons.fileSpreadsheet,
      size: MamDialogSize.lg,
      onClose: _close,
      footerLeading: progress != null
          ? Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  const MamSpinner(),
                  const SizedBox(width: Gap.sm),
                  Flexible(
                    child: Text(
                      l10n.bulkReadingNofM(progress.$1, progress.$2),
                      style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Semantics(
                    label: l10n.pgColProgress,
                    child: SizedBox(
                      width: 128,
                      child: MamMeter(value: progress.$1.toDouble(), max: progress.$2.toDouble()),
                    ),
                  ),
                ],
              ),
            )
          : Text(
              _perAsset ? l10n.bulkReadsPerAsset : l10n.bulkOpensIn,
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            ),
      actions: [
        MamButton(label: progress != null ? l10n.bulkStop : l10n.cancel, onPressed: _close),
        MamButton.primary(
          label: l10n.export,
          icon: LucideIcons.fileSpreadsheet,
          onPressed: progress != null || (_basicOn.isEmpty && !_tags && _meta.isEmpty) ? null : () => unawaited(_run()),
        ),
      ],
      body: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 640
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: columns),
                  const SizedBox(width: 24),
                  Expanded(child: perAsset),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [columns, const SizedBox(height: 24), perAsset],
              ),
      ),
    );
  }
}
