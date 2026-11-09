import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_client.dart';
import '../../shared/ui/ui.dart';

enum FieldKind { text, email, password, number, bool, select, textarea }

/// One editable property of a record (the web's `FieldDef`).
class FieldDef {
  const FieldDef(
    this.key,
    this.label, {
    this.kind = FieldKind.text,
    this.options = const [],
    this.required = false,
    this.hint,
    this.createOnly = false,
    this.placeholder,
  });

  final String key;
  final String label;
  final FieldKind kind;
  final List<MamOption<String>> options;
  final bool required;
  final String? hint;

  /// Shown only when creating.
  final bool createOnly;
  final String? placeholder;
}

/// What a management list shows and does (the web's `ResourceConfig`).
class ResourceConfig<T> {
  const ResourceConfig({
    required this.title,
    this.description,
    required this.singular,
    required this.load,
    required this.idOf,
    required this.nameOf,
    required this.columns,
    this.fields,
    this.toRecord,
    this.create,
    this.update,
    this.remove,
    this.menu,
    this.searchText,
    this.detail,
    this.detailWidth,
    this.note,
    this.storageKey,
  });

  final String title;
  final String? description;

  /// "group", "field" … (New group, Delete group …).
  final String singular;
  final Future<List<T>> Function() load;
  final int Function(T row) idOf;
  final String Function(T row) nameOf;
  final List<MamGridColumn<T>> columns;

  /// The form fields; [toRecord] gives a row's values (an empty map: a new one).
  final List<FieldDef>? fields;
  final Map<String, Object?> Function(T? row)? toRecord;
  final Future<void> Function(Map<String, Object?> record)? create;
  final Future<void> Function(T row, Map<String, Object?> record)? update;
  final Future<void> Function(T row)? remove;

  /// More row-menu items.
  final List<MamMenuEntry> Function(T row)? menu;
  final String Function(T row)? searchText;

  /// Beside the grid for the selected row (memberships, list items …).
  final Widget Function(T row, VoidCallback changed)? detail;
  final double Function(double width)? detailWidth;

  /// A line under the header (e.g. how people join).
  final Widget? note;
  final String? storageKey;
}

/// A management list (the web's `ResourceSection`): a titled band with a filter and New, the
/// grid (double-click or Enter edits, ⌫ deletes after asking), a row menu (Edit, Duplicate,
/// Copy name, the list's own, Delete), and the selected row's detail beside it.
class ResourceSection<T> extends StatefulWidget {
  const ResourceSection({super.key, required this.config});

  final ResourceConfig<T> config;

  @override
  State<ResourceSection<T>> createState() => _ResourceSectionState<T>();
}

class _ResourceSectionState<T> extends State<ResourceSection<T>> {
  List<T>? _rows;
  String? _error;
  var _text = '';
  var _sel = <String>{};

  ResourceConfig<T> get c => widget.config;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final rows = await c.load();
      if (mounted) {
        setState(() {
          _rows = rows;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  bool get _canEdit => c.fields != null && c.update != null;
  bool get _canCreate => c.fields != null && c.create != null;

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _delete(T row) async {
    final l10n = context.l10n;
    if (c.remove == null) return;
    final ok = await confirmAction(
      context,
      title: l10n.pgRsDeleteTitle(c.singular, c.nameOf(row)),
      message: l10n.pgRsCannotUndo,
      confirmLabel: l10n.pgRsDelete,
      destructive: true,
    );
    if (!ok) return;
    try {
      await c.remove!(row);
      if (mounted) _say(l10n.pgRsDeleted(c.nameOf(row)));
    } on CloudException catch (e) {
      if (mounted) _say('${l10n.pgRsCouldNotDelete}: ${e.message}');
    }
    await _load();
  }

  Future<void> _edit(T? row, {bool duplicate = false}) async {
    final l10n = context.l10n;
    final isNew = row == null || duplicate;
    final initial = {...?c.toRecord?.call(row)};
    if (duplicate && initial['name'] is String) initial['name'] = l10n.pgRsCopyOf(initial['name']! as String);
    final saved = await showMamDialog<Map<String, Object?>>(
      context,
      builder: (_) => RecordDialog(
        title: isNew ? l10n.pgRsNew(c.singular) : l10n.pgRsEditName(c.nameOf(row as T)),
        fields: [
          for (final f in c.fields!)
            if (isNew || !f.createOnly) f,
        ],
        initial: initial,
        isNew: isNew,
        onSave: (record) => isNew ? c.create!(record) : c.update!(row as T, record),
      ),
    );
    if (saved == null || !mounted) return;
    final name = '${saved['name'] ?? saved['groupName'] ?? saved['title'] ?? saved['format'] ?? ''}';
    _say(isNew ? l10n.pgRsCreated(name) : l10n.pgRsSaved(name));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = context.mam;
    final q = _text.trim().toLowerCase();
    final rows = [
      for (final r in _rows ?? <T>[])
        if (q.isEmpty || (c.searchText?.call(r) ?? c.nameOf(r)).toLowerCase().contains(q)) r,
    ];
    final selected = rows.where((r) => _sel.contains('${c.idOf(r)}')).firstOrNull;
    final grid = MamPageGrid<T>(
      storageKey: c.storageKey,
      exportName: c.title,
      toolbar: false,
      data: rows,
      loading: _rows == null,
      columns: c.columns,
      rowHeight: 28,
      multiSelect: false,
      rowId: (r) => '${c.idOf(r)}',
      selection: _sel,
      onSelectionChanged: (ids) => setState(() => _sel = ids),
      onActivate: _canEdit ? (r) => unawaited(_edit(r)) : null,
      onDeleteKey: c.remove == null ? null : (list) => unawaited(_delete(list.first)),
      rowMenu: (row, _) => [
        if (_canEdit)
          MamMenuItem(
            label: l10n.pgRsEdit,
            icon: LucideIcons.pencil,
            shortcut: '↩',
            onSelect: () => unawaited(_edit(row)),
          ),
        if (_canCreate)
          MamMenuItem(
            label: l10n.pgRsDuplicate,
            icon: LucideIcons.copyPlus,
            onSelect: () => unawaited(_edit(row, duplicate: true)),
          ),
        MamMenuItem(
          label: l10n.pgRsCopyName,
          icon: LucideIcons.copy,
          onSelect: () async {
            await Clipboard.setData(ClipboardData(text: c.nameOf(row)));
            if (mounted) _say(l10n.pgRsCopied);
          },
        ),
        ...?c.menu?.call(row),
        if (c.remove != null) ...[
          const MamMenuSeparator(),
          MamMenuItem(
            label: l10n.pgRsDelete,
            icon: LucideIcons.trash2,
            danger: true,
            shortcut: '⌫',
            onSelect: () => unawaited(_delete(row)),
          ),
        ],
      ],
      emptyMenu: () => [
        if (_canCreate)
          MamMenuItem(label: l10n.pgRsNew(c.singular), icon: LucideIcons.plus, onSelect: () => unawaited(_edit(null))),
        MamMenuItem(label: l10n.pgRsRefresh, icon: LucideIcons.refreshCw, onSelect: () => unawaited(_load())),
      ],
      empty: MamEmpty(title: q.isNotEmpty ? l10n.pgRsNothingMatches : l10n.pgRsNoneYet(c.title.toLowerCase())),
      footer: Text(
        '${rows.length}',
        style: MamType.mono(size: MamType.xs, color: m.fgFaint),
      ),
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 320),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: m.surface1,
        borderRadius: BorderRadius.circular(MamRadius.card),
        border: Border.all(color: m.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: m.surface2,
              border: Border(bottom: BorderSide(color: m.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.title,
                        style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: m.fg),
                      ),
                      if (c.description != null)
                        Text(
                          c.description!,
                          style: TextStyle(fontSize: MamType.xs, color: m.fgFaint),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                MamFilterInput(placeholder: l10n.pgRsFilter, onChanged: (v) => setState(() => _text = v)),
                if (_canCreate) ...[
                  const SizedBox(width: 8),
                  MamButton.primary(
                    label: l10n.pgRsNew(c.singular),
                    icon: LucideIcons.plus,
                    onPressed: () => unawaited(_edit(null)),
                  ),
                ],
              ],
            ),
          ),
          if (c.note != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: m.line)),
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(fontSize: MamType.xs, color: m.fgFaint),
                child: c.note!,
              ),
            ),
          Expanded(
            child: _error != null
                ? MamErrorState(message: _error!, what: c.title.toLowerCase(), onRetry: () => unawaited(_load()))
                : LayoutBuilder(
                    builder: (context, box) => Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: grid),
                        if (c.detail != null && selected != null)
                          Container(
                            width: c.detailWidth?.call(box.maxWidth) ?? (box.maxWidth * 0.36).clamp(320.0, 520.0),
                            decoration: BoxDecoration(
                              border: Border(left: BorderSide(color: m.line)),
                            ),
                            child: c.detail!(selected, () => unawaited(_load())),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// A form for one record (the web's `RecordDialog`): a field per property, Create or Save.
class RecordDialog extends StatefulWidget {
  const RecordDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.initial,
    required this.isNew,
    required this.onSave,
  });

  final String title;
  final List<FieldDef> fields;
  final Map<String, Object?> initial;
  final bool isNew;
  final Future<void> Function(Map<String, Object?> record) onSave;

  @override
  State<RecordDialog> createState() => _RecordDialogState();
}

class _RecordDialogState extends State<RecordDialog> {
  late final _draft = {...widget.initial};
  late final _controllers = {
    for (final f in widget.fields)
      if (f.kind != FieldKind.bool && f.kind != FieldKind.select)
        f.key: TextEditingController(text: widget.initial[f.key] == null ? '' : '${widget.initial[f.key]}'),
  };
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    for (final f in widget.fields) {
      final c = _controllers[f.key];
      if (c == null) continue;
      _draft[f.key] = f.kind == FieldKind.number ? int.tryParse(c.text.trim()) : c.text;
      if (f.required && c.text.trim().isEmpty) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave(_draft);
      if (mounted) Navigator.pop(context, _draft);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return MamDialog(
      title: widget.title,
      size: MamDialogSize.md,
      actions: [
        MamButton(label: l10n.cancel, onPressed: () => Navigator.pop(context)),
        MamButton.primary(
          label: _busy ? l10n.pgRsSaving : (widget.isNew ? l10n.pgRsCreate : l10n.pgRsSave),
          onPressed: _busy ? null : () => unawaited(_submit()),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, f) in widget.fields.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            MamField(
              label: f.label,
              required: f.required,
              hint: f.hint,
              child: switch (f.kind) {
                FieldKind.bool => Align(
                  alignment: Alignment.centerLeft,
                  child: MamSwitch(value: _draft[f.key] == true, onChanged: (v) => setState(() => _draft[f.key] = v)),
                ),
                FieldKind.select => MamFormSelect<String>(
                  value: _draft[f.key]?.toString(),
                  options: f.options,
                  semanticLabel: f.label,
                  onChanged: (v) => setState(() => _draft[f.key] = v),
                ),
                FieldKind.textarea => MamInput(
                  controller: _controllers[f.key],
                  maxLines: 10,
                  minLines: 8,
                  mono: true,
                  fontSize: MamType.xs,
                  placeholder: f.placeholder,
                ),
                _ => MamInput(
                  controller: _controllers[f.key],
                  autofocus: i == 0,
                  obscure: f.kind == FieldKind.password,
                  keyboardType: switch (f.kind) {
                    FieldKind.email => TextInputType.emailAddress,
                    FieldKind.number => TextInputType.number,
                    _ => null,
                  },
                  placeholder: f.placeholder,
                  semanticLabel: f.label,
                  onSubmitted: (_) => unawaited(_submit()),
                ),
              },
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(fontSize: MamType.sm, color: c.danger),
            ),
          ],
        ],
      ),
    );
  }
}
