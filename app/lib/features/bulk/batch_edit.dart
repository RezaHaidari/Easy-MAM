import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_search.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/results/rating.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import 'actions.dart';
import 'edit_plan.dart';
import 'meta_input.dart';

/// Batch edit — the web's `components/bulk/batch-edit.tsx` (`BatchEditSheet`).
///
/// Web caller: `components/results/results-view.tsx`, the batch bar's Edit button
/// (`onEdit={() => setBatchEdit(true)}` → `<BatchEditSheet assets={selectedList} />`). Wire
/// [showBatchEdit] to the results' selection bar "Edit" action with the selected assets.
///
/// Edit many assets at once: tags, one metadata field, the star rating, or names by a
/// pattern. Each change runs asset by asset with progress, and can be undone from its toast.
Future<void> showBatchEdit(BuildContext context, WidgetRef ref, List<CloudAsset> assets) {
  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: context.l10n.close,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: MamMotion.of(context, MamMotion.slide),
    pageBuilder: (sheet, _, _) => _SidePanel(
      title: context.l10n.bulkEditNAssets(assets.length),
      child: BatchEditPanel(assets: assets, launcher: context),
    ),
    transitionBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0.06, 0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOut)).animate(animation),
        child: child,
      ),
    ),
  );
}

/// The web's `Sheet side="end"` at `w-[min(480px,95vw)]`: a 40-pt header (title, close) over
/// the body, from the end edge of the window.
class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = MediaQuery.sizeOf(context);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SizedBox(
        width: math.min(480, size.width * 0.95),
        height: size.height,
        child: Material(
          color: c.surface1,
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: c.lineStrong)),
              boxShadow: c.shadowPop,
            ),
            child: SafeArea(
              left: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 40,
                    padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
                    decoration: BoxDecoration(
                      color: c.surface2,
                      border: Border(bottom: BorderSide(color: c.line)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                          ),
                        ),
                        IconButton(
                          tooltip: context.l10n.close,
                          iconSize: 16,
                          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                          padding: EdgeInsets.zero,
                          color: c.fgFaint,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(LucideIcons.x),
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Tab { tags, metadata, rating, rename }

/// The sheet's body: the tabs and the chosen one. [launcher]: the context that opened it (its
/// toasts and providers outlive the sheet).
class BatchEditPanel extends ConsumerStatefulWidget {
  const BatchEditPanel({super.key, required this.assets, required this.launcher});

  final List<CloudAsset> assets;
  final BuildContext launcher;

  @override
  ConsumerState<BatchEditPanel> createState() => _BatchEditPanelState();
}

class _BatchEditPanelState extends ConsumerState<BatchEditPanel> {
  late final Future<List<MetadataPage>> _schema = ref.read(cloudApiProvider).metadataSchema();
  List<MetadataPage>? _pages;
  _Tab _tab = _Tab.tags;

  @override
  void initState() {
    super.initState();
    _schema.then((p) {
      if (mounted) setState(() => _pages = p);
    }, onError: (_) {});
  }

  void _apply(Future<void> Function(ScaffoldMessengerState messenger, Future<void> Function() settled) run) {
    final messenger = ScaffoldMessenger.of(widget.launcher);
    final container = ProviderScope.containerOf(widget.launcher, listen: false);
    Navigator.of(context).pop();
    unawaited(run(messenger, () => refreshAfterBulk(container)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    final assets = widget.assets;
    final ratingField = findRatingField(_pages);
    final tabs = [_Tab.tags, _Tab.metadata, if (ratingField != null) _Tab.rating, _Tab.rename];
    final tab = tabs.contains(_tab) ? _tab : _Tab.tags;
    final content = switch (tab) {
      _Tab.tags => _TagsTab(
        count: assets.length,
        onApply: (add, remove) =>
            _apply((m, settled) => editTagsMany(m, api, assets, add, remove, settled)),
      ),
      _Tab.metadata => _MetadataTab(
        count: assets.length,
        schema: _schema,
        onApply: (field, value) =>
            _apply((m, settled) => setFieldMany(m, api, assets, field, value, settled)),
      ),
      _Tab.rating => _RatingTab(
        count: assets.length,
        onApply: (rating) =>
            _apply(
              (m, settled) => rateMany(
                m,
                api,
                assets,
                ratingField!,
                rating,
                settled,
                store: ProviderScope.containerOf(widget.launcher, listen: false).read(ratingStoreProvider.notifier),
              ),
            ),
      ),
      _Tab.rename => _RenameTab(
        assets: assets,
        onApply: (plan) => _apply((m, settled) => renameMany(m, api, assets, plan, settled)),
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MamTabs(
          tabs: [
            for (final t in tabs)
              MamTab(
                label: switch (t) {
                  _Tab.tags => l10n.cloudTabTags,
                  _Tab.metadata => l10n.cloudTabMetadata,
                  _Tab.rating => l10n.bulkRating,
                  _Tab.rename => l10n.libRename,
                },
              ),
          ],
          selected: tabs.indexOf(tab),
          onSelected: (i) => setState(() => _tab = tabs[i]),
        ),
        Expanded(
          child: SingleChildScrollView(padding: const EdgeInsets.all(Gap.lg), child: content),
        ),
      ],
    );
  }
}

/// The full-width primary button at the end of each tab (the web's `Apply`).
class _Apply extends StatelessWidget {
  const _Apply({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) =>
      MamButton.primary(label: label, icon: LucideIcons.check, expand: true, onPressed: onPressed);
}

Widget _note(BuildContext context, String text) => Text(
  text,
  style: TextStyle(fontSize: MamType.sm, color: context.mam.fgMuted),
);

List<Widget> _gap(List<Widget> children) => [
  for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: Gap.lg), w],
];

// ---------------------------------------------------------------------------------- tags

class _TagsTab extends StatefulWidget {
  const _TagsTab({required this.count, required this.onApply});

  final int count;
  final void Function(List<String> add, List<String> remove) onApply;

  @override
  State<_TagsTab> createState() => _TagsTabState();
}

class _TagsTabState extends State<_TagsTab> {
  var _add = '';
  var _remove = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final adding = parseTags(_add).tags;
    final removing = parseTags(_remove).tags;
    String quoted(List<String> tags) => tags.map((x) => '“$x”').join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _gap([
        MamField(
          label: l10n.bulkAddTags,
          hint: l10n.bulkSeparatedByCommas,
          stacked: true,
          child: MamInput(
            placeholder: l10n.bulkAddTagsPlaceholder,
            semanticLabel: l10n.bulkTagsToAdd,
            onChanged: (v) => setState(() => _add = v),
          ),
        ),
        MamField(
          label: l10n.bulkRemoveTags,
          hint: l10n.bulkSeparatedAnyCase,
          stacked: true,
          child: MamInput(
            placeholder: l10n.bulkRemoveTagsPlaceholder,
            semanticLabel: l10n.bulkTagsToRemove,
            onChanged: (v) => setState(() => _remove = v),
          ),
        ),
        if (adding.isNotEmpty || removing.isNotEmpty)
          _note(
            context,
            '${[if (adding.isNotEmpty) l10n.bulkAddsTags(quoted(adding)), if (removing.isNotEmpty) l10n.bulkRemovesTags(quoted(removing))].join(l10n.bulkAnd)} '
            '${l10n.bulkOnNAssetsMatch(widget.count)}',
          ),
        _Apply(
          label: l10n.bulkUpdateNAssets(widget.count),
          onPressed: adding.isEmpty && removing.isEmpty ? null : () => widget.onApply(adding, removing),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------------------ metadata

class _MetadataTab extends StatefulWidget {
  const _MetadataTab({required this.count, required this.schema, required this.onApply});

  final int count;
  final Future<List<MetadataPage>> schema;
  final void Function(BulkField field, String? value) onApply;

  @override
  State<_MetadataTab> createState() => _MetadataTabState();
}

class _MetadataTabState extends State<_MetadataTab> {
  int? _chosen;
  var _value = '';
  var _clear = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder(
      future: widget.schema,
      builder: (context, snap) {
        final pages = snap.data ?? const <MetadataPage>[];
        final fields = [
          for (final p in pages)
            for (final f in p.fields)
              if (f.type != MetaType.staticText && f.type != -1) (f: f, page: p),
        ];
        final pick = fields.where((x) => x.f.relationId == _chosen).firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _gap([
            MamField(
              label: l10n.pgColField,
              stacked: true,
              child: MamFormSelect<int>(
                value: _chosen,
                semanticLabel: l10n.pgColField,
                placeholder: snap.connectionState != ConnectionState.done ? l10n.libLoading : l10n.bulkChooseField,
                options: [for (final x in fields) MamOption(x.f.relationId, '${x.page.title} · ${x.f.name}')],
                onChanged: (v) => setState(() {
                  _chosen = v;
                  _value = '';
                }),
              ),
            ),
            if (pick != null) ...[
              Semantics(
                label: l10n.bulkChange,
                child: Wrap(
                  spacing: 12,
                  children: [
                    _Radio(label: l10n.bulkSetTo, on: !_clear, onTap: () => setState(() => _clear = false)),
                    _Radio(label: l10n.clear, on: _clear, onTap: () => setState(() => _clear = true)),
                  ],
                ),
              ),
              if (!_clear)
                BulkMetaInput(
                  key: ValueKey(pick.f.relationId),
                  field: pick.f,
                  value: _value,
                  onChanged: (v) => setState(() => _value = v),
                ),
              _note(
                context,
                _clear ? l10n.bulkEmptiesField(pick.f.name, widget.count) : l10n.bulkSetsField(pick.f.name, widget.count),
              ),
            ],
            _Apply(
              label: l10n.bulkUpdateNAssets(widget.count),
              onPressed: pick == null || (!_clear && _value.trim().isEmpty)
                  ? null
                  : () => widget.onApply((
                      relation: pick.f.relationId,
                      group: pick.page.id,
                      name: pick.f.name,
                    ), _clear ? null : _value),
            ),
          ]),
        );
      },
    );
  }
}

/// A radio button with its label (the web's `<input type="radio">`).
class _Radio extends StatelessWidget {
  const _Radio({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = usesDesktopSizes ? 14.0 : 20.0;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? c.accent : c.surface3,
                boxShadow: on ? null : c.controlEdge,
              ),
              child: on
                  ? Center(
                      child: Container(
                        width: size * 0.4,
                        height: size * 0.4,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: MamType.sm, color: c.fg)),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------------------- rating

class _RatingTab extends StatefulWidget {
  const _RatingTab({required this.count, required this.onApply});

  final int count;
  final void Function(int? rating) onApply;

  @override
  State<_RatingTab> createState() => _RatingTabState();
}

class _RatingTabState extends State<_RatingTab> {
  int? _rating;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final rating = _rating;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _gap([
        Row(
          children: [
            Semantics(
              label: l10n.bulkRatingToGive,
              child: RatingStars(value: rating, onChanged: (v) => setState(() => _rating = v)),
            ),
            const SizedBox(width: 12),
            Text(
              rating != null ? l10n.bulkNOf5(rating) : l10n.ratingNone,
              style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
            ),
          ],
        ),
        _note(context, rating != null ? l10n.bulkRatesN(widget.count, rating) : l10n.bulkClearsRatingN(widget.count)),
        _Apply(
          label: rating != null ? l10n.bulkRateN(widget.count) : l10n.bulkClearNRatings(widget.count),
          onPressed: () => widget.onApply(rating),
        ),
      ]),
    );
  }
}

// -------------------------------------------------------------------------------- rename

class _RenameTab extends StatefulWidget {
  const _RenameTab({required this.assets, required this.onApply});

  final List<CloudAsset> assets;
  final void Function(List<Renamed> plan) onApply;

  @override
  State<_RenameTab> createState() => _RenameTabState();
}

class _RenameTabState extends State<_RenameTab> {
  final _pattern = TextEditingController(text: '{name}');
  final _start = TextEditingController(text: '1');
  final _padding = TextEditingController(text: '3');
  late final _items = [for (final a in widget.assets) RenameItem.of(a)];
  var _startAt = 1;
  var _digits = 3;

  @override
  void initState() {
    super.initState();
    _pattern.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _pattern.dispose();
    _start.dispose();
    _padding.dispose();
    super.dispose();
  }

  void _insert(String token) {
    _pattern.value = TextEditingValue(
      text: _pattern.text + token,
      selection: TextSelection.collapsed(offset: _pattern.text.length + token.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final pattern = _pattern.text;
    final plan = renamePreview(_items, pattern, start: _startAt, padding: _digits);
    final changes = plan.where((r) => !r.unchanged && !r.empty).length;
    final problems = plan.where((r) => r.duplicate || r.empty).toList();
    final digitsOnly = [FilteringTextInputFormatter.digitsOnly];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _gap([
        MamField(
          label: l10n.bulkNewName,
          stacked: true,
          child: MamInput(controller: _pattern, semanticLabel: l10n.bulkNamePattern, mono: true),
        ),
        Semantics(
          label: l10n.bulkInsert,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [for (final tok in renameTokens) _TokenChip(token: tok, onTap: () => _insert(tok))],
          ),
        ),
        if (pattern.contains('{n}'))
          Row(
            children: [
              Expanded(
                child: MamField(
                  label: l10n.bulkStartAt,
                  stacked: true,
                  child: MamInput(
                    controller: _start,
                    keyboardType: TextInputType.number,
                    inputFormatters: digitsOnly,
                    onChanged: (v) => setState(() => _startAt = math.max(0, int.tryParse(v) ?? 0)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: MamField(
                  label: l10n.bulkDigits,
                  stacked: true,
                  child: MamInput(
                    controller: _padding,
                    keyboardType: TextInputType.number,
                    inputFormatters: digitsOnly,
                    onChanged: (v) => setState(() => _digits = math.min(6, math.max(1, int.tryParse(v) ?? 1))),
                  ),
                ),
              ),
            ],
          ),
        Semantics(
          label: l10n.libPreview,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 288),
            decoration: BoxDecoration(
              border: Border.all(color: c.line),
              borderRadius: BorderRadius.circular(MamRadius.checkbox),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final (i, r) in plan.take(100).indexed)
                  _PreviewRow(row: r, last: i == math.min(plan.length, 100) - 1 && plan.length <= 100),
                if (plan.length > 100)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      l10n.bulkAndNMore(plan.length - 100),
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (problems.isNotEmpty)
          Text(
            problems.any((r) => r.empty) ? l10n.bulkSomeNamesEmpty : l10n.bulkSomeNamesSame('{n}'),
            style: TextStyle(fontSize: MamType.xs, color: c.danger),
          ),
        _Apply(
          label: l10n.bulkRenameNAssets(changes),
          onPressed: changes == 0 || problems.isNotEmpty ? null : () => widget.onApply(plan),
        ),
      ]),
    );
  }
}

class _TokenChip extends StatefulWidget {
  const _TokenChip({required this.token, required this.onTap});

  final String token;
  final VoidCallback onTap;

  @override
  State<_TokenChip> createState() => _TokenChipState();
}

class _TokenChipState extends State<_TokenChip> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      label: widget.token,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            height: usesDesktopSizes ? 24 : 32,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surface3,
              border: Border.all(color: c.lineStrong),
              borderRadius: BorderRadius.circular(MamRadius.checkbox),
            ),
            child: Text(
              widget.token,
              style: MamType.mono(size: MamType.xs, color: _hover ? c.fg : c.fgMuted),
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.row, required this.last});

  final Renamed row;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final bad = row.duplicate || row.empty;
    final small = TextStyle(fontSize: MamType.xs, color: c.fgFaint);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bad ? c.danger.withValues(alpha: 0.1) : null,
        border: last ? null : Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: row.from,
              child: Text(row.from, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
            ),
          ),
          const SizedBox(width: 6),
          Icon(LucideIcons.arrowRight, size: 12, color: c.fgFaint),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: row.to,
              child: Text(
                row.empty ? l10n.bulkEmptyNameShown : row.to,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: row.unchanged
                    ? small
                    : TextStyle(fontSize: MamType.xs, color: c.fg, fontWeight: FontWeight.w500),
              ),
            ),
          ),
          if (bad) ...[
            const SizedBox(width: 6),
            Semantics(
              label: row.empty ? l10n.bulkEmptyName : l10n.bulkSameNameAsAnother,
              child: Icon(LucideIcons.alertTriangle, size: 12, color: c.danger),
            ),
          ],
        ],
      ),
    );
  }
}
