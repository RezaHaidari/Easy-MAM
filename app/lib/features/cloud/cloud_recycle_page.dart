import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../shared/ui/ui.dart';
import 'cloud_account.dart';
import 'widgets/cloud_widgets.dart';
import 'widgets/mfa_dialog.dart';

export 'widgets/mfa_dialog.dart' show approveWithAuthenticator;

/// The label of a server asset type (the web's `typeMeta(type).label`).
String assetTypeLabel(BuildContext context, String type) {
  final l10n = context.l10n;
  return switch (type) {
    'Video' => l10n.pgTypeVideo,
    'Image' => l10n.pgTypeImage,
    'Audio' => l10n.pgTypeAudio,
    'Document' => l10n.pgTypeDocument,
    'CG_Item' || 'VGX' || 'VMY' => l10n.pgTypeGraphics,
    'Subtitle' => l10n.pgTypeSubtitle,
    'Closed_Caption' => l10n.pgTypeCaptions,
    'Bin' => l10n.pgTypeFolder,
    _ => l10n.pgTypeFile,
  };
}

/// Deleted assets and folders (the web's Recycle bin page): restore them, or delete them for
/// good (approved with an authenticator code when the server asks).
class CloudRecyclePage extends ConsumerStatefulWidget {
  const CloudRecyclePage({super.key});

  @override
  ConsumerState<CloudRecyclePage> createState() => _CloudRecyclePageState();
}

class _CloudRecyclePageState extends ConsumerState<CloudRecyclePage> {
  List<RecycleItem>? _items;
  String? _error;
  var _forbidden = false;
  var _sel = <String>{};
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final items = await ref.read(cloudApiProvider).recycleItems();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
        _sel = {
          for (final id in _sel)
            if (items.any((a) => '${a.id}' == id)) id,
        };
      });
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _forbidden = e.status == 403;
        });
      }
    }
  }

  List<RecycleItem> get _selected => [
    for (final a in _items ?? const <RecycleItem>[])
      if (_sel.contains('${a.id}')) a,
  ];

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  (List<int>, List<int>) _split(List<RecycleItem> list) => (
    [
      for (final a in list)
        if (!a.isFolder) a.id,
    ],
    [
      for (final a in list)
        if (a.isFolder) a.id,
    ],
  );

  Future<void> _restore(List<RecycleItem> list) async {
    final l10n = context.l10n;
    final (assets, bins) = _split(list);
    setState(() => _busy = true);
    try {
      await ref.read(cloudApiProvider).restore(assets, bins: bins);
      if (mounted) {
        _say(l10n.pgRecycleRestored(list.length));
        setState(() => _sel = {});
      }
    } on CloudException catch (e) {
      if (mounted) _say('${l10n.pgRecycleCouldNotRestore}: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  Future<void> _purge(List<RecycleItem> list) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.pgRecycleAskTitle(list.length),
      message: l10n.pgRecycleAskBody,
      confirmLabel: l10n.pgRecycleDeletePermanently,
      destructive: true,
      typeToConfirm: list.length > 5 ? 'DELETE' : null,
    );
    if (!ok || !mounted) return;
    final api = ref.read(cloudApiProvider);
    final (assets, bins) = _split(list);
    setState(() => _busy = true);
    try {
      try {
        await api.purge(assets, bins: bins);
      } on CloudException catch (e) {
        if (!e.mfaRequired || e.scope == null || !mounted) rethrow;
        // The server wants approval: set up or ask for a code, then send once more with the proof.
        final setUp = e.code == 'mfa_setup_required' || !await api.mfaEnabled().catchError((_) => true);
        if (!mounted) return;
        final proof = await approveWithAuthenticator(
          context,
          api,
          scope: e.scope!,
          setUp: setUp,
          itemCount: list.length,
        );
        if (proof == null) return;
        await api.purge(assets, bins: bins, proof: proof);
      }
      if (mounted) {
        _say(l10n.pgRecycleDeleted(list.length));
        setState(() => _sel = {});
      }
    } on CloudException catch (e) {
      if (mounted) _say('${l10n.pgRecycleCouldNotDelete}: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    ref.listen(cloudAccountProvider.select((a) => a.project?.id), (_, _) => unawaited(_load()));
    final selected = _selected;
    final columns = <MamGridColumn<RecycleItem>>[
      MamGridColumn(
        id: 'thumb',
        header: '',
        label: 'Thumbnail',
        width: 72,
        sortable: false,
        cell: (context, a) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(MamRadius.button),
            child: SizedBox(
              width: 60,
              height: 34,
              child: a.isFolder
                  ? ColoredBox(
                      color: c.mediaBg,
                      child: Icon(LucideIcons.folder, size: 16, color: c.warn),
                    )
                  : ColoredBox(
                      color: c.mediaBg,
                      child: CloudThumbnail(asset: a.asset, width: 160, fit: BoxFit.contain),
                    ),
            ),
          ),
        ),
      ),
      MamGridColumn(id: 'name', header: l10n.pgColName, width: 340, value: (a) => a.asset.name),
      MamGridColumn(id: 'type', header: l10n.pgColType, width: 110, value: (a) => assetTypeLabel(context, a.type)),
      MamGridColumn(
        id: 'size',
        header: l10n.pgColSize,
        width: 90,
        mono: true,
        align: TextAlign.right,
        value: (a) => a.asset.size,
        cell: (context, a) => Text(
          a.isFolder ? '' : formatBytes(a.asset.size),
          style: MamType.mono(size: MamType.sm, color: c.fg),
        ),
      ),
      MamGridColumn(
        id: 'updated',
        header: l10n.pgColDeleted,
        width: 160,
        mono: true,
        value: (a) => a.deletedAt,
        cell: (context, a) => Text(
          formatDateTime(a.deletedAt, seconds: false),
          style: MamType.mono(size: MamType.sm, color: c.fg),
        ),
      ),
      MamGridColumn(id: 'by', header: l10n.pgColBy, width: 120, value: (a) => a.deletedBy),
    ];

    return ColoredBox(
      color: c.surface0,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MamPageBar(
              title: l10n.pgRecycleTitle,
              icon: LucideIcons.trash2,
              actions: [
                MamButton(
                  label: l10n.pgRecycleRestore,
                  icon: LucideIcons.rotateCcw,
                  onPressed: selected.isEmpty || _busy ? null : () => unawaited(_restore(selected)),
                ),
                MamButton(
                  label: l10n.pgRecycleDeletePermanently,
                  icon: LucideIcons.trash2,
                  variant: MamButtonVariant.danger,
                  onPressed: selected.isEmpty || _busy ? null : () => unawaited(_purge(selected)),
                ),
              ],
            ),
            Expanded(
              child: _error != null
                  ? MamErrorState(
                      message: _error!,
                      what: l10n.pgRecycleWhat,
                      forbidden: _forbidden,
                      onRetry: () => unawaited(_load()),
                    )
                  : MamPageGrid<RecycleItem>(
                      exportName: 'recycle-bin',
                      data: _items ?? const [],
                      loading: _items == null,
                      columns: columns,
                      rowHeight: 38,
                      rowId: (a) => '${a.id}',
                      selection: _sel,
                      onSelectionChanged: (ids) => setState(() => _sel = ids),
                      rowMenu: (row, list) => [
                        MamMenuItem(
                          label: l10n.pgRecycleRestore,
                          icon: LucideIcons.rotateCcw,
                          onSelect: () => unawaited(_restore(list.isEmpty ? [row] : list)),
                        ),
                        const MamMenuSeparator(),
                        MamMenuItem(
                          label: l10n.pgRecycleDeletePermanently,
                          icon: LucideIcons.trash2,
                          danger: true,
                          onSelect: () => unawaited(_purge(list.isEmpty ? [row] : list)),
                        ),
                      ],
                      empty: MamEmpty(title: l10n.pgRecycleEmpty),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
