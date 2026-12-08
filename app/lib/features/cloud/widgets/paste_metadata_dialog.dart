import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/metadata_scope.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/results/result_asset.dart';
import '../../../shared/ui/ui.dart';
import '../../bulk/actions.dart' show refreshAfterBulk;
import '../cloud_account.dart';
import '../metadata_copy.dart';
import 'metadata_scope_ui.dart';

/// "Paste metadata" (the web's `components/metadata/paste-metadata-dialog.tsx`): what was
/// copied, field by field, onto one asset, a selection or a folder's assets. People tick the
/// fields to paste, choose whether they replace values or only fill empty fields, and see which
/// assets a group is not for (a "Director" is not pasted onto documents). Nothing changes until
/// Paste; then it runs with progress, Undo and Retry.
///
/// [targets], or [load] for a folder's assets (counted first) with the folder's name.
Future<void> showPasteMetadata(
  BuildContext context,
  WidgetRef ref, {
  List<CloudAsset>? targets,
  Future<List<CloudAsset>> Function()? load,
  String? folder,
}) async {
  final copied = ref.read(copiedMetadataProvider);
  if (copied == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final api = ref.read(cloudApiProvider);
  final go = await showMamDialog<({List<CloudAsset> targets, PasteOptions options})>(
    context,
    builder: (_) => PasteMetadataDialog(copied: copied, targets: targets, load: load, folder: folder),
  );
  if (go == null) return;
  await pasteMetadataOnto(messenger, api, copied, go.targets, go.options, () => refreshAfterBulk(container));
}

class PasteMetadataDialog extends StatefulWidget {
  const PasteMetadataDialog({super.key, required this.copied, this.targets, this.load, this.folder});

  final CopiedMetadata copied;
  final List<CloudAsset>? targets;
  final Future<List<CloudAsset>> Function()? load;
  final String? folder;

  @override
  State<PasteMetadataDialog> createState() => _PasteMetadataDialogState();
}

class _PasteMetadataDialogState extends State<PasteMetadataDialog> {
  late List<CloudAsset>? _targets = widget.targets;
  String? _error;
  var _includeOffType = false;
  Set<int>? _picked;
  var _mode = PasteMode.replace;

  @override
  void initState() {
    super.initState();
    if (_targets == null) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final list = await widget.load!();
      if (mounted) setState(() => _targets = list);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  List<MetadataPage> get _groups => widget.copied.pages;

  /// How many of the targets [g] is for.
  int _reach(MetadataPage g) =>
      (_targets ?? const <CloudAsset>[]).where((a) => groupApplies(g.mediaTypes, a.assetType)).length;

  bool _usable(MetadataPage g) => _includeOffType || _reach(g) > 0;

  /// Until people change it: every field of the groups that reach at least one target.
  Set<int> get _selected =>
      _picked ??
      {
        for (final g in _groups)
          if (_targets == null || _reach(g) > 0) ...g.fields.map((f) => f.relationId),
      };

  void _set(Iterable<int> ids, bool on) {
    final next = {..._selected};
    on ? next.addAll(ids) : next.removeAll(ids);
    setState(() => _picked = next);
  }

  /// A field's value as the list shows it.
  String _preview(BuildContext context, MetadataField f) {
    if (f.type != MetaType.check) return f.value;
    return f.value == 'true' || f.value == '1' ? context.l10n.pgRsYes : context.l10n.pgRsNo;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final targets = _targets;
    final n = targets?.length ?? 0;
    final selected = _selected;
    final chosen = [
      for (final g in _groups)
        if (_usable(g))
          for (final f in g.fields)
            if (selected.contains(f.relationId)) f,
    ];
    final allIds = [
      for (final g in _groups)
        if (_usable(g)) ...g.fields.map((f) => f.relationId),
    ];
    final someOffType = targets != null && _groups.any((g) => _reach(g) < n);
    final mix = countByScope([for (final a in targets ?? const <CloudAsset>[]) a.assetType]);
    final source = widget.copied.sourceType == null ? null : kindMeta(resultKindOf(widget.copied.sourceType!));
    final howMany = chosen.length == 1 ? l10n.msOneField : l10n.msNFields(chosen.length);
    final folder = widget.folder;
    final onto = targets == null
        ? l10n.msCountingAssets
        : n == 0
        ? (folder != null ? l10n.libNHasNoAssets(folder) : l10n.msNoAssetsToPasteOnto)
        : n == 1
        ? l10n.msOnto(targets.single.name)
        : folder != null
        ? l10n.msOntoFolder(n, folder)
        : l10n.msOntoN(n);
    final faint = TextStyle(fontSize: MamType.xs, color: c.fgFaint);
    final link = TextStyle(fontSize: MamType.xs, color: c.accent);

    Widget group(MetadataPage g) {
      final ids = [for (final f in g.fields) f.relationId];
      final on = ids.where(selected.contains).length;
      final r = _reach(g);
      final ok = _usable(g);
      final missed = targets == null
          ? const <MediaScope>[]
          : [
              for (final s in MediaScope.values)
                if (targets.any((a) => !groupApplies(g.mediaTypes, a.assetType) && scopeOf(a.assetType) == s)) s,
            ];
      final note = targets == null || r == n
          ? null
          : r == 0
          ? (_includeOffType ? l10n.msNotUsuallyUsedForThese : l10n.msNotUsedForThese)
          : _includeOffType
          ? l10n.msAlsoOnto(scopeNouns(l10n, missed))
          : l10n.msReachSkips(r, n, scopeNouns(l10n, missed));
      final title = g.title.isEmpty ? l10n.libGroup : g.title;
      return Semantics(
        container: true,
        label: title,
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Opacity(
                opacity: ok ? 1 : 0.6,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: c.surface2,
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: MamCheckbox(
                            value: !ok || on == 0 ? false : (on == ids.length ? true : null),
                            onChanged: ok ? (v) => _set(ids, v) : null,
                            label: title,
                            labelWidget: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ScopePills(types: g.mediaTypes),
                    ],
                  ),
                ),
              ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
                  child: Text(
                    note,
                    style: TextStyle(fontSize: MamType.xs2, color: r == 0 && !_includeOffType ? c.fgFaint : c.warn),
                  ),
                ),
              Opacity(
                opacity: ok ? 1 : 0.5,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    children: [
                      for (final f in g.fields)
                        SizedBox(
                          height: 28,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(start: 24, end: 8),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 160,
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: MamCheckbox(
                                      value: ok && selected.contains(f.relationId),
                                      onChanged: ok ? (v) => _set([f.relationId], v) : null,
                                      label: f.name,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Tooltip(
                                    message: _preview(context, f),
                                    child: Text(
                                      _preview(context, f),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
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

    final box = BoxDecoration(
      border: Border.all(color: c.line),
      borderRadius: BorderRadius.circular(MamRadius.button),
    );
    return MamDialog(
      title: l10n.libPasteMetadata,
      icon: LucideIcons.clipboardPaste,
      description: l10n.msPasteDescription,
      size: MamDialogSize.md,
      actions: [
        MamButton(label: l10n.cancel, onPressed: () => Navigator.pop(context)),
        MamButton.primary(
          label: targets == null || n < 1
              ? l10n.cloudPaste
              : n == 1
              ? l10n.msPasteFields(howMany)
              : l10n.msPasteFieldsOntoN(howMany, n),
          onPressed: targets == null || n == 0 || chosen.isEmpty
              ? null
              : () => Navigator.pop(context, (
                  targets: targets,
                  options: PasteOptions(
                    relations: {for (final f in chosen) f.relationId},
                    mode: _mode,
                    includeOffType: _includeOffType,
                  ),
                )),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // From where, onto what.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: box.copyWith(color: c.surface2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(l10n.pgFrom, style: TextStyle(fontSize: MamType.sm, color: c.fgFaint)),
                    const SizedBox(width: 6),
                    if (source != null) ...[
                      Icon(source.icon, size: 14, color: source.color(c)),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        widget.copied.source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (targets == null && _error == null) const MamSpinner(size: 12),
                    Text(onto, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
                    if (n > 1 && mix.length > 1)
                      Text(
                        '(${mix.map((m) => '${m.n} ${scopeNoun(l10n, m.scope)}').join(', ')})',
                        style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (_error != null)
            SizedBox(
              height: 180,
              child: MamErrorState(
                message: _error!,
                what: l10n.msTheFoldersAssets,
                onRetry: () {
                  setState(() => _error = null);
                  unawaited(_load());
                },
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text(l10n.pgMetaTabFields, style: MamType.label(context))),
              GestureDetector(onTap: () => _set(allIds, true), child: Text(l10n.selectAll, style: link)),
              const SizedBox(width: 12),
              GestureDetector(onTap: () => setState(() => _picked = {}), child: Text(l10n.cloudColorNone, style: link)),
            ],
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.46),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: box,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final g in _groups) group(g)],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l10n.msTheirValues, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
              Semantics(
                label: l10n.msTheirValues,
                child: MamSegmented<PasteMode>(
                  selected: _mode,
                  onChanged: (m) => setState(() => _mode = m),
                  segments: [
                    MamSegment(value: PasteMode.replace, label: l10n.aiReplace, tooltip: l10n.msReplaceHint),
                    MamSegment(value: PasteMode.fill, label: l10n.msOnlyFillEmpty, tooltip: l10n.msOnlyFillEmptyHint),
                  ],
                ),
              ),
            ],
          ),
          if (someOffType) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                MamSwitch(value: _includeOffType, onChanged: (v) => setState(() => _includeOffType = v)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l10n.msAlsoPasteOffType, style: TextStyle(fontSize: MamType.sm, color: c.fg)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(_mode == PasteMode.fill ? l10n.msFillNote : l10n.msReplaceNote, style: faint),
        ],
      ),
    );
  }
}
