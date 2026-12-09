import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/metadata_scope.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../cloud_account.dart';
import '../cloud_asset_tabs.dart' show assetPhone;
import '../cloud_asset_details.dart';
import '../metadata_copy.dart';
import 'metadata_scope_ui.dart';
import 'paste_metadata_dialog.dart';
import '../../../shared/ui/ui.dart';

/// A cloud file's tags: added with Return, removed with their ✕.
class TagsPanel extends ConsumerStatefulWidget {
  const TagsPanel({super.key, required this.assetId});
  final int assetId;

  @override
  ConsumerState<TagsPanel> createState() => _TagsPanelState();
}

class _TagsPanelState extends ConsumerState<TagsPanel> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final tag = _text.text.trim();
    if (tag.isEmpty) return;
    final error = await ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).addTag(tag);
    if (!mounted) return;
    setState(() => _error = error);
    if (error == null) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final details = ref.watch(cloudAssetDetailsProvider(widget.assetId));
    final tags = details.tags.value ?? const <CloudTag>[];
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        TextField(
          controller: _text,
          enabled: !details.busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_add()),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.sell_outlined, size: 18),
            hintText: l10n.tagAddHint,
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: l10n.tagAdd,
              icon: const Icon(Icons.add_rounded),
              onPressed: () => unawaited(_add()),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: Gap.sm),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: Gap.lg),
        if (details.tags.loading && tags.isEmpty)
          const Center(child: CircularProgressIndicator())
        else if (details.tags.error != null && tags.isEmpty)
          Text(details.tags.error!)
        else if (tags.isEmpty)
          Text(l10n.tagNone, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant))
        else
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              for (final t in tags)
                InputChip(
                  label: Text(t.value),
                  onDeleted: details.busy
                      ? null
                      : () async {
                          final error = await ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).deleteTag(t);
                          if (mounted) setState(() => _error = error);
                        },
                  deleteButtonTooltipMessage: l10n.tagRemove,
                ),
            ],
          ),
      ],
    );
  }
}

/// A cloud file's metadata, group by group (the web's `MetadataPanel`): each group a bordered
/// form with its title band, its fields edited by kind; Revert and Save show once something
/// changed. "Loading…", "Could not load the metadata" (Retry) or "No metadata fields" otherwise.
/// Not [scrollable]: laid out in full for a scrolling parent.
class MetadataPanel extends ConsumerWidget {
  const MetadataPanel({super.key, required this.assetId, this.asset, this.canEdit = true, this.scrollable = true});
  final int assetId;

  /// The asset, when known: its type keeps groups made for other media types out of the way
  /// (hidden when empty, folded when filled), and Copy and Paste metadata show above the groups
/// (on phones they are in the page's ⋯ menu only).
  final CloudAsset? asset;
  final bool canEdit;
  final bool scrollable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final metadata = ref.watch(cloudAssetDetailsProvider(assetId).select((d) => d.metadata));
    final copied = ref.watch(copiedMetadataProvider);
    final pages = metadata.value;
    Widget state(Widget child) => scrollable ? child : SizedBox(height: 176, child: child);
    if (pages == null && metadata.error != null) {
      return state(
        MamErrorState(
          message: metadata.error!,
          what: l10n.assetPanelTheMetadata,
          onRetry: () => unawaited(ref.read(cloudAssetDetailsProvider(assetId).notifier).loadMetadata()),
        ),
      );
    }
    if (pages == null) return state(const MamLoading());
    if (pages.isEmpty) {
      return state(MamEmpty(title: l10n.assetPanelNoMetadataFields, body: l10n.assetPanelNoMetadataFieldsBody));
    }
    final asset = this.asset;
    // Groups made for other media types stay out of the way: hidden when empty, folded when filled.
    final type = asset?.assetType;
    final own = asset == null ? pages : pages.where((p) => groupApplies(p.mediaTypes, type)).toList();
    final other = asset == null
        ? const <MetadataPage>[]
        : pages.where((p) => !groupApplies(p.mediaTypes, type) && p.fields.any(filled)).toList();
    final noun = scopeNoun(l10n, scopeOf(type));
    Widget groupOf(MetadataPage p) =>
        _MetadataGroup(key: ValueKey(p.id), assetId: assetId, page: p, canEdit: canEdit && p.canEdit);
    final phone = assetPhone(context);
    final gap = SizedBox(height: phone ? 10 : 16);
    final groups = [
      if (asset != null && !phone) ...[
        Row(
          children: [
            Expanded(
              child: own.length < pages.length
                  ? Text(l10n.msGroupsFor(noun), style: TextStyle(fontSize: MamType.xs, color: c.fgFaint))
                  : const SizedBox.shrink(),
            ),
            MamButton(
              label: l10n.libCopyMetadata,
              icon: LucideIcons.clipboardCopy,
              size: MamButtonSize.xs,
              variant: MamButtonVariant.ghost,
              tooltip: l10n.msCopyHint,
              onPressed: () => unawaited(copyMetadataOf(ScaffoldMessenger.of(context), ref, asset)),
            ),
            if (canEdit)
              MamButton(
                label: l10n.libPasteMetadata,
                icon: LucideIcons.clipboardPaste,
                size: MamButtonSize.xs,
                variant: MamButtonVariant.ghost,
                tooltip: copied == null
                    ? l10n.libCopyMetadataFromAnAssetFirst
                    : l10n.msChooseFieldsCopiedFrom(copied.source),
                onPressed: copied == null ? null : () => unawaited(showPasteMetadata(context, ref, targets: [asset])),
              ),
          ],
        ),
        const SizedBox(height: 16),
      ],
      for (final (i, p) in own.indexed) ...[if (i > 0) gap, groupOf(p)],
      if (own.isEmpty) MamEmpty(title: l10n.msNoGroupsFor(noun), body: l10n.msNoGroupsForBody),
      if (other.isNotEmpty) ...[
        gap,
        _OffTypeGroups(
          title: l10n.msNotUsuallyUsedFor(noun, other.length),
          groups: [for (final p in other) groupOf(p)],
        ),
      ],
    ];
    final edge = EdgeInsets.all(phone ? 10 : 12);
    if (!scrollable) {
      return Padding(
        padding: edge,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: groups),
      );
    }
    return ListView(padding: edge, children: groups);
  }
}

/// Groups made for other media types that this asset has values in: folded away at the bottom
/// (the web's `<details data-testid="off-type-metadata">`).
class _OffTypeGroups extends StatefulWidget {
  const _OffTypeGroups({required this.title, required this.groups});
  final String title;
  final List<Widget> groups;

  @override
  State<_OffTypeGroups> createState() => _OffTypeGroupsState();
}

class _OffTypeGroupsState extends State<_OffTypeGroups> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(MamRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: SizedBox(
                height: 32,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Icon(_open ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 12, color: c.fgMuted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(widget.title, style: TextStyle(fontSize: MamType.xs, color: c.fgMuted)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.msOtherTypesHaveValues,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                  ),
                  for (final g in widget.groups) ...[const SizedBox(height: 16), g],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MetadataGroup extends ConsumerStatefulWidget {
  const _MetadataGroup({super.key, required this.assetId, required this.page, required this.canEdit});
  final int assetId;
  final MetadataPage page;
  final bool canEdit;

  @override
  ConsumerState<_MetadataGroup> createState() => _MetadataGroupState();
}

class _MetadataGroupState extends ConsumerState<_MetadataGroup> {
  late Map<String, String> _values = _of(widget.page);
  bool _busy = false;

  static Map<String, String> _of(MetadataPage p) => {for (final f in p.fields) f.metadataId: f.value};

  bool get _dirty => widget.page.fields.any((f) => (_values[f.metadataId] ?? '') != f.value);

  @override
  void didUpdateWidget(_MetadataGroup old) {
    super.didUpdateWidget(old);
    // A reread group replaces the form's baseline (and any edits, which were just saved).
    if (old.page != widget.page) _values = _of(widget.page);
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final error = await ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).saveMetadata(widget.page, _values);
    if (mounted) setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? l10n.pgRsSaved(widget.page.title)
              : '${l10n.assetPanelCouldNotSaveMetadata}\n${l10n.assetPanelChangesStillHere(error)}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final page = widget.page;
    final phone = assetPhone(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(MamRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 32,
            padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    page.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MamType.label(context).copyWith(color: c.fgMuted),
                  ),
                ),
                if (widget.canEdit && _dirty) ...[
                  MamButton(
                    label: l10n.revert,
                    size: MamButtonSize.xs,
                    onPressed: () => setState(() => _values = _of(page)),
                  ),
                  const SizedBox(width: 8),
                  MamButton.primary(
                    label: l10n.save,
                    icon: LucideIcons.save,
                    size: MamButtonSize.xs,
                    onPressed: _busy ? null : () => unawaited(_save()),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.all(phone ? 8 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, f) in page.fields.indexed) ...[
                  if (i > 0) SizedBox(height: phone ? 8 : 10),
                  MetaInput(
                    key: ValueKey(f.metadataId),
                    field: f,
                    value: _values[f.metadataId] ?? '',
                    readOnly: !widget.canEdit,
                    onChanged: (v) => setState(() => _values = {..._values, f.metadataId: v}),
                    onSubmit: _dirty && !_busy ? () => unawaited(_save()) : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One metadata field (the web's `MetaInput`): its name in small faint type over the control
/// its kind needs; read-only fields (and static text) show the value as text.
class MetaInput extends ConsumerStatefulWidget {
  const MetaInput({
    super.key,
    required this.field,
    required this.value,
    required this.onChanged,
    required this.readOnly,
    this.onSubmit,
  });

  final MetadataField field;
  final String value;
  final ValueChanged<String> onChanged;
  final bool readOnly;

  /// Return in a one-line field (the web's form submit).
  final VoidCallback? onSubmit;

  @override
  ConsumerState<MetaInput> createState() => _MetaInputState();
}

class _MetaInputState extends ConsumerState<MetaInput> {
  late final _text = TextEditingController(text: widget.value);
  late List<String> _options = widget.field.options;

  @override
  void initState() {
    super.initState();
    if (widget.field.isList && widget.field.options.isEmpty && !widget.readOnly) unawaited(_loadOptions());
  }

  Future<void> _loadOptions() async {
    try {
      final options = await ref.read(cloudApiProvider).metadataOptions(widget.field.metadataId);
      if (mounted) setState(() => _options = options);
    } on CloudException {
      // The current value stays choosable.
    }
  }

  @override
  void didUpdateWidget(MetaInput old) {
    super.didUpdateWidget(old);
    if (widget.value != _text.text) _text.text = widget.value;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final f = widget.field;
    final current = DateTime.tryParse(widget.value) ?? DateTime.now();
    var d = current;
    var t = TimeOfDay.fromDateTime(current);
    if (f.type != MetaType.time) {
      final date = await showDatePicker(
        context: context,
        initialDate: current,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200),
      );
      if (date == null || !mounted) return;
      d = date;
    }
    if (f.type != MetaType.date) {
      final time = await showTimePicker(context: context, initialTime: t);
      if (time == null || !mounted) return;
      t = time;
    }
    String two(int n) => '$n'.padLeft(2, '0');
    widget.onChanged(switch (f.type) {
      MetaType.date => '${d.year}-${two(d.month)}-${two(d.day)}',
      MetaType.time => '${two(t.hour)}:${two(t.minute)}:00',
      _ => '${d.year}-${two(d.month)}-${two(d.day)}T${two(t.hour)}:${two(t.minute)}:00',
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final f = widget.field;
    final v = widget.value;
    final label = Text(f.name, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint));
    // 28 pt on desktops (the web's `h-7`), 32 pt on phones so more fits, touch-sized elsewhere.
    final h7 = usesDesktopSizes
        ? 28.0
        : assetPhone(context)
        ? 32.0
        : null;
    Widget labelled(Widget control) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [label, const SizedBox(height: 2), control],
    );
    final checked = v == 'true' || v == '1';
    if (f.type == MetaType.staticText || f.type < 0 || widget.readOnly) {
      final shown = f.type == MetaType.check ? (checked ? l10n.filterYes : (v.isNotEmpty ? l10n.filterNo : '—')) : v;
      return labelled(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 20),
          child: SelectableText(shown.isEmpty ? '—' : shown, style: TextStyle(fontSize: MamType.sm, color: c.fg)),
        ),
      );
    }
    switch (f.type) {
      case MetaType.check:
        return Row(
          children: [
            Expanded(child: label),
            const SizedBox(width: 8),
            MamCheckbox(value: checked, onChanged: (on) => widget.onChanged('$on')),
          ],
        );
      case MetaType.list || MetaType.relationalList:
        final options = {if (v.isNotEmpty) v, ..._options}.where((o) => o.isNotEmpty);
        return labelled(
          SizedBox(
            height: h7,
            child: MamFormSelect<String>(
              value: v,
              semanticLabel: f.name,
              options: [
                const MamOption('', '—'),
                for (final o in options) MamOption(o, o),
              ],
              onChanged: widget.onChanged,
            ),
          ),
        );
      case MetaType.multiline:
        return labelled(MamInput(controller: _text, minLines: 3, maxLines: 3, onChanged: widget.onChanged));
      case MetaType.date || MetaType.time || MetaType.dateTime:
        return labelled(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(_pick()),
            child: Container(
              height: h7 ?? 36,
              padding: EdgeInsets.symmetric(horizontal: usesDesktopSizes ? 6 : 10),
              decoration: mamControlDecoration(c),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      v.isEmpty ? '—' : v.replaceFirst('T', ' '),
                      maxLines: 1,
                      style: MamType.mono(size: MamType.sm, color: v.isEmpty ? c.fgFaint : c.fg),
                    ),
                  ),
                  Icon(
                    f.type == MetaType.time ? LucideIcons.clock : LucideIcons.calendar,
                    size: 12,
                    color: c.fgFaint,
                  ),
                ],
              ),
            ),
          ),
        );
      default:
        final number = f.type == MetaType.integer || f.type == MetaType.decimal;
        return labelled(
          MamInput(
            controller: _text,
            height: h7,
            keyboardType: number ? TextInputType.numberWithOptions(decimal: f.type == MetaType.decimal, signed: true) : null,
            onChanged: widget.onChanged,
            onSubmitted: (_) => widget.onSubmit?.call(),
          ),
        );
    }
  }
}
