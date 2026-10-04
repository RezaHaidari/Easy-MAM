import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../cloud_account.dart';
import '../cloud_asset_details.dart';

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

/// A cloud file's metadata, page by page, each field edited by its kind; a page saves with
/// its own button once something changed.
class MetadataPanel extends ConsumerWidget {
  const MetadataPanel({super.key, required this.assetId});
  final int assetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final metadata = ref.watch(cloudAssetDetailsProvider(assetId).select((d) => d.metadata));
    final pages = metadata.value ?? const <MetadataPage>[];
    if (metadata.loading && pages.isEmpty) return const Center(child: CircularProgressIndicator());
    if (metadata.error != null && pages.isEmpty) {
      return Center(
        child: Padding(padding: const EdgeInsets.all(Gap.xl), child: Text(metadata.error!)),
      );
    }
    if (pages.every((p) => p.fields.isEmpty)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Text(
            l10n.metadataNone,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        for (final p in pages)
          if (p.fields.isNotEmpty) _MetadataPageForm(key: ValueKey(p.id), assetId: assetId, page: p),
      ],
    );
  }
}

class _MetadataPageForm extends ConsumerStatefulWidget {
  const _MetadataPageForm({super.key, required this.assetId, required this.page});
  final int assetId;
  final MetadataPage page;

  @override
  ConsumerState<_MetadataPageForm> createState() => _MetadataPageFormState();
}

class _MetadataPageFormState extends ConsumerState<_MetadataPageForm> {
  late Map<String, String> _values = {for (final f in widget.page.fields) f.metadataId: f.value};
  String? _message;
  var _ok = false;

  bool get _dirty => widget.page.fields.any((f) => (_values[f.metadataId] ?? '') != f.value);

  @override
  void didUpdateWidget(_MetadataPageForm old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _values = {for (final f in widget.page.fields) f.metadataId: f.value};
  }

  Future<void> _save() async {
    final error = await ref.read(cloudAssetDetailsProvider(widget.assetId).notifier).saveMetadata(widget.page, _values);
    if (!mounted) return;
    setState(() {
      _ok = error == null;
      _message = error ?? context.l10n.metadataSaved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final busy = ref.watch(cloudAssetDetailsProvider(widget.assetId).select((d) => d.busy));
    final editable = widget.page.canEdit;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.page.title, style: theme.textTheme.titleSmall),
          const SizedBox(height: Gap.md),
          for (final f in widget.page.fields)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.md),
              child: _MetadataFieldInput(
                field: f,
                value: _values[f.metadataId] ?? '',
                enabled: editable && !f.readOnly && !busy,
                onChanged: (v) => setState(() {
                  _values[f.metadataId] = v;
                  _message = null;
                }),
              ),
            ),
          if (editable)
            Row(
              children: [
                if (_message != null)
                  Expanded(
                    child: Text(
                      _message!,
                      style: theme.textTheme.bodySmall?.copyWith(color: _ok ? null : theme.colorScheme.error),
                    ),
                  )
                else
                  const Spacer(),
                if (_dirty)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => setState(() => _values = {for (final f in widget.page.fields) f.metadataId: f.value}),
                    child: Text(l10n.revert),
                  ),
                FilledButton(onPressed: busy || !_dirty ? null : () => unawaited(_save()), child: Text(l10n.save)),
              ],
            ),
        ],
      ),
    );
  }
}

class _MetadataFieldInput extends ConsumerStatefulWidget {
  const _MetadataFieldInput({required this.field, required this.value, required this.enabled, required this.onChanged});

  final MetadataField field;
  final String value;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  ConsumerState<_MetadataFieldInput> createState() => _MetadataFieldInputState();
}

class _MetadataFieldInputState extends ConsumerState<_MetadataFieldInput> {
  late final _text = TextEditingController(text: widget.value);
  List<String>? _options;

  @override
  void initState() {
    super.initState();
    if (widget.field.isList) {
      _options = widget.field.options.isEmpty ? null : widget.field.options;
      if (_options == null) unawaited(_loadOptions());
    }
  }

  Future<void> _loadOptions() async {
    try {
      final options = await ref.read(cloudApiProvider).metadataOptions(widget.field.metadataId);
      if (mounted) setState(() => _options = options);
    } on CloudException {
      if (mounted) setState(() => _options = const []);
    }
  }

  @override
  void didUpdateWidget(_MetadataFieldInput old) {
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
    final f = widget.field;
    final theme = Theme.of(context);
    final decoration = InputDecoration(labelText: f.name, isDense: true, border: const OutlineInputBorder());
    switch (f.type) {
      case MetaType.check:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(f.name),
          value: widget.value.toLowerCase() == 'true',
          onChanged: widget.enabled ? (v) => widget.onChanged('$v') : null,
        );
      case MetaType.list || MetaType.relationalList:
        final options = _options;
        if (options == null) return InputDecorator(decoration: decoration, child: const LinearProgressIndicator());
        final items = {...options, if (widget.value.isNotEmpty) widget.value}.toList();
        return DropdownButtonFormField<String>(
          initialValue: widget.value.isEmpty ? null : widget.value,
          isExpanded: true,
          decoration: decoration,
          items: [
            for (final o in items)
              DropdownMenuItem(
                value: o,
                child: Text(o, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: widget.enabled ? (v) => widget.onChanged(v ?? '') : null,
        );
      case MetaType.date || MetaType.time || MetaType.dateTime:
        return InkWell(
          onTap: widget.enabled ? () => unawaited(_pick()) : null,
          child: InputDecorator(
            decoration: decoration.copyWith(suffixIcon: const Icon(Icons.calendar_month_outlined, size: 18)),
            child: Text(widget.value.isEmpty ? '—' : widget.value, style: theme.textTheme.bodyMedium),
          ),
        );
      case MetaType.staticText:
        return InputDecorator(decoration: decoration, child: Text(widget.value.isEmpty ? '—' : widget.value));
      default:
        final number = f.type == MetaType.integer || f.type == MetaType.decimal;
        return TextField(
          controller: _text,
          enabled: widget.enabled,
          minLines: f.type == MetaType.multiline ? 3 : 1,
          maxLines: f.type == MetaType.multiline ? 6 : 1,
          keyboardType: number ? TextInputType.numberWithOptions(decimal: f.type == MetaType.decimal) : null,
          decoration: decoration,
          onChanged: widget.onChanged,
        );
    }
  }
}
