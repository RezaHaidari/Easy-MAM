import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_client.dart';
import '../../shared/ui/ui.dart';
import 'manage_phone.dart';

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
    this.shortTitle,
    this.subtitle,
    this.badge,
    this.facts,
    this.monoName = false,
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

  // On phones (a full-width list, each item on a page of its own):

  /// The list's title in its one-row header ("Presets" for "Transcode presets").
  final String? shortTitle;

  /// The line under a row's name.
  final String Function(T row)? subtitle;

  /// At the end of a row (a status).
  final Widget? Function(BuildContext context, T row)? badge;

  /// What the item's page shows about it (label, value); the columns' values when null.
  final List<(String, String)> Function(T row)? facts;

  /// The name in the mono face (file extensions).
  final bool monoName;
}

/// A management list (the web's `ResourceSection`): a titled band with a filter and New, the
/// grid (double-click or Enter edits, ⌫ deletes after asking), a row menu (Edit, Duplicate,
/// Copy name, the list's own, Delete), and the selected row's detail beside it.
class ResourceSection<T> extends StatefulWidget {
  const ResourceSection({super.key, required this.config, this.phoneTitle = true});

  final ResourceConfig<T> config;

  /// On a phone, the list's title and count in its header (off under tabs that name it).
  final bool phoneTitle;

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

  /// True when it was deleted.
  Future<bool> _delete(T row) async {
    final l10n = context.l10n;
    if (c.remove == null) return false;
    final ok = await confirmAction(
      context,
      title: l10n.pgRsDeleteTitle(c.singular, c.nameOf(row)),
      message: l10n.pgRsCannotUndo,
      confirmLabel: l10n.pgRsDelete,
      destructive: true,
    );
    if (!ok) return false;
    var deleted = false;
    try {
      await c.remove!(row);
      deleted = true;
      if (mounted) _say(l10n.pgRsDeleted(c.nameOf(row)));
    } on CloudException catch (e) {
      if (mounted) _say('${l10n.pgRsCouldNotDelete}: ${e.message}');
    }
    await _load();
    return deleted;
  }

  /// [row] as the server has it now (after a change on its page).
  Future<T?> _fresh(T row) async {
    await _load();
    return _rows?.where((r) => c.idOf(r) == c.idOf(row)).firstOrNull;
  }

  /// On a phone: the item's page (a new one when [row] is null, a copy when [duplicate]).
  Future<void> _openPage(T? row, {bool duplicate = false}) async {
    final l10n = context.l10n;
    final saved = await pushPhonePage<Map<String, Object?>>(
      context,
      (_) => _PhoneRecordPage<T>(
        config: c,
        row: row,
        duplicate: duplicate,
        fresh: _fresh,
        delete: _delete,
        duplicateOf: (r) => unawaited(_openPage(r, duplicate: true)),
      ),
    );
    if (saved == null || !mounted) return;
    _say(l10n.pgRsCreated(_nameIn(saved)));
    await _load();
  }

  static String _nameIn(Map<String, Object?> saved) =>
      '${saved['name'] ?? saved['groupName'] ?? saved['title'] ?? saved['format'] ?? ''}';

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
    final name = _nameIn(saved);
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
    if (isManagePhone(context)) return _phone(context, rows, q);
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

  /// The phone layout: a one-row header (title, count, filter, New) over the full-width list;
  /// a row opens the item's page.
  Widget _phone(BuildContext context, List<T> rows, String q) {
    final l10n = context.l10n;
    final m = context.mam;
    String subtitle(T r) {
      if (c.subtitle != null) return c.subtitle!(r);
      return [
        for (final col in c.columns.skip(1))
          if (col.value?.call(r) case final String v when v.trim().isNotEmpty) v.trim(),
      ].join(' · ');
    }

    return ColoredBox(
      color: m.surface0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhoneListHeader(
            title: widget.phoneTitle ? c.shortTitle ?? c.title : null,
            count: _rows == null || !widget.phoneTitle ? null : rows.length,
            filterHint: l10n.pgRsFilter,
            onFilter: (v) => setState(() => _text = v),
            newTooltip: l10n.pgRsNew(c.singular),
            onNew: _canCreate ? () => unawaited(_openPage(null)) : null,
          ),
          if (c.note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.sm),
              child: DefaultTextStyle.merge(
                style: TextStyle(fontSize: MamType.xs, color: m.fgFaint),
                child: c.note!,
              ),
            ),
          Expanded(
            child: _error != null
                ? MamErrorState(message: _error!, what: c.title.toLowerCase(), onRetry: () => unawaited(_load()))
                : _rows == null
                ? const MamLoading()
                : rows.isEmpty
                ? MamEmpty(title: q.isNotEmpty ? l10n.pgRsNothingMatches : l10n.pgRsNoneYet(c.title.toLowerCase()))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: Gap.xl),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final r = rows[i];
                      return PhoneListRow(
                        title: c.nameOf(r),
                        mono: c.monoName,
                        subtitle: subtitle(r),
                        badge: c.badge?.call(context, r),
                        onTap: () => unawaited(_openPage(r)),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// One item on a phone: its fields to edit (or what is known about it), the list's own part
/// (members, choices …) and Delete. A new item: its fields and Create.
class _PhoneRecordPage<T> extends StatefulWidget {
  const _PhoneRecordPage({
    super.key,
    required this.config,
    required this.row,
    required this.duplicate,
    required this.fresh,
    required this.delete,
    required this.duplicateOf,
  });

  final ResourceConfig<T> config;
  final T? row;
  final bool duplicate;
  final Future<T?> Function(T row) fresh;
  final Future<bool> Function(T row) delete;
  final ValueChanged<T> duplicateOf;

  @override
  State<_PhoneRecordPage<T>> createState() => _PhoneRecordPageState<T>();
}

class _PhoneRecordPageState<T> extends State<_PhoneRecordPage<T>> {
  late T? _row = widget.row;
  late final bool _isNew = widget.row == null || widget.duplicate;
  late final Map<String, Object?> _draft = {...?c.toRecord?.call(widget.row)};
  late final List<FieldDef> _fields = [
    for (final f in c.fields ?? const <FieldDef>[])
      if (_isNew || !f.createOnly) f,
  ];
  final _controllers = <String, TextEditingController>{};
  final _invalid = <String>{};
  String? _error;
  var _busy = false;

  ResourceConfig<T> get c => widget.config;

  bool get _canSave => c.fields != null && (_isNew ? c.create != null : c.update != null);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controllers.isNotEmpty || _fields.isEmpty) return;
    if (widget.duplicate && _draft['name'] is String) {
      _draft['name'] = context.l10n.pgRsCopyOf(_draft['name']! as String);
    }
    for (final f in _fields) {
      if (f.kind == FieldKind.bool || f.kind == FieldKind.select) continue;
      _controllers[f.key] = TextEditingController(text: _draft[f.key] == null ? '' : '${_draft[f.key]}');
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    _invalid.clear();
    for (final f in _fields) {
      final ctl = _controllers[f.key];
      if (ctl == null) continue;
      _draft[f.key] = f.kind == FieldKind.number ? int.tryParse(ctl.text.trim()) : ctl.text;
      if (f.required && ctl.text.trim().isEmpty) _invalid.add(f.key);
    }
    if (_invalid.isNotEmpty) {
      setState(() {});
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_isNew) {
        await c.create!(_draft);
        if (mounted) Navigator.pop(context, _draft);
        return;
      }
      await c.update!(_row as T, _draft);
      final fresh = await widget.fresh(_row as T);
      if (!mounted) return;
      setState(() => _row = fresh ?? _row);
      messenger.showSnackBar(SnackBar(content: Text(l10n.pgRsSaved(c.nameOf(_row as T)))));
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changed() async {
    final fresh = await widget.fresh(_row as T);
    if (mounted && fresh != null) setState(() => _row = fresh);
  }

  Widget _field(FieldDef f, int i) {
    final m = context.mam;
    if (f.kind == FieldKind.bool) {
      return SizedBox(
        height: 36,
        child: Row(
          children: [
            Expanded(
              child: Text(f.label, style: TextStyle(fontSize: MamType.sm, color: m.fg)),
            ),
            MamSwitch(value: _draft[f.key] == true, onChanged: (v) => setState(() => _draft[f.key] = v)),
          ],
        ),
      );
    }
    return MamField(
      label: f.label,
      required: f.required,
      hint: f.hint,
      stacked: true,
      child: switch (f.kind) {
        FieldKind.select => PhoneSelect<String>(
          value: _draft[f.key]?.toString(),
          options: f.options,
          placeholder: f.label,
          onChanged: (v) => setState(() => _draft[f.key] = v),
        ),
        FieldKind.textarea => MamInput(
          controller: _controllers[f.key],
          maxLines: 12,
          minLines: 8,
          mono: true,
          fontSize: MamType.xs,
          placeholder: f.placeholder,
          semanticLabel: f.label,
        ),
        _ => MamInput(
          controller: _controllers[f.key],
          autofocus: _isNew && i == 0,
          height: kPhoneControl,
          fontSize: MamType.sm,
          invalid: _invalid.contains(f.key),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = context.mam;
    final row = _row;
    final facts = row == null || _isNew
        ? const <(String, String)>[]
        : c.facts?.call(row) ??
              (_canSave
                  ? const <(String, String)>[]
                  : [
                      for (final col in c.columns)
                        if (col.value?.call(row) case final Object v)
                          (col.header, v is bool ? (v ? l10n.pgRsYes : l10n.pgRsNo) : '$v'),
                    ]);
    return PhonePage(
      title: _isNew ? l10n.pgRsNew(c.singular) : c.nameOf(row as T),
      menu: _isNew
          ? null
          : () => [
              if (c.fields != null && c.create != null)
                MamMenuItem(
                  label: l10n.pgRsDuplicate,
                  icon: LucideIcons.copyPlus,
                  onSelect: () => widget.duplicateOf(row as T),
                ),
              MamMenuItem(
                label: l10n.pgRsCopyName,
                icon: LucideIcons.copy,
                onSelect: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: c.nameOf(row as T)));
                  messenger.showSnackBar(SnackBar(content: Text(l10n.pgRsCopied)));
                },
              ),
              ...?c.menu?.call(row as T),
            ],
      action: _canSave
          ? MamButton.primary(
              label: _busy ? l10n.pgRsSaving : (_isNew ? l10n.pgRsCreate : l10n.pgRsSave),
              size: MamButtonSize.sm,
              onPressed: _busy ? null : () => unawaited(_submit()),
            )
          : null,
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + Gap.xl),
        children: [
          if (_canSave) ...[
            PhoneSectionLabel(l10n.mpDetails),
            PhoneGroup(
              padding: const EdgeInsets.all(Gap.md),
              children: [
                for (final (i, f) in _fields.indexed) ...[if (i > 0) const SizedBox(height: Gap.md), _field(f, i)],
              ],
            ),
          ],
          if (facts.isNotEmpty) ...[
            if (_canSave) const SizedBox(height: Gap.md) else PhoneSectionLabel(l10n.mpDetails),
            PhoneGroup(
              children: [
                for (final (i, (label, value)) in facts.indexed)
                  PhoneFactRow(label: label, value: value, last: i == facts.length - 1),
              ],
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, 0),
              child: Text(_error!, style: TextStyle(fontSize: MamType.sm, color: m.danger)),
            ),
          if (!_isNew && row != null && c.detail != null) c.detail!(row, () => unawaited(_changed())),
          if (!_isNew && row != null && c.remove != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xl, Gap.md, 0),
              child: MamButton(
                label: l10n.mpDeleteWhat(c.singular),
                icon: LucideIcons.trash2,
                variant: MamButtonVariant.danger,
                size: MamButtonSize.sm,
                expand: true,
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  if (await widget.delete(row)) navigator.pop();
                },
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
