import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_search.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/widgets/cloud_widgets.dart';
import 'actions.dart';
import 'runner.dart';
import 'tags_bulk.dart';

/// The tag tool — the web's `components/tags/tag-tool.tsx` (`TagTool`, `TagToolDialog`,
/// `TagsSection`) over `lib/tags-bulk.ts`.
///
/// Web callers: `TagToolDialog` ("Tag “x” everywhere", opened for a tag of an asset) and
/// `TagsSection` (Manage → Tags); in this web branch no screen imports them yet. In the app:
/// - [showTagTool] with the selected assets: the results' batch bar / selection menu ("Tags"
///   of the selection: find a tag among them, rename, merge or remove it on those assets).
/// - [showTagTool] with no assets and a [tag]: the web's `TagToolDialog` (whole library).
/// - [TagsSection]: the web's Manage → Tags page body.
///
/// Find a tag, then rename it (merging into a tag that already exists), or remove it from
/// every asset that has it. Each change has progress, Undo and Retry in the toast.
Future<void> showTagTool(BuildContext context, WidgetRef ref, List<CloudAsset> assets, {String? tag}) {
  final l10n = context.l10n;
  final selection = assets.isNotEmpty ? assets : null;
  final (title, description) = selection != null
      ? (l10n.bulkTagInSelection(selection.length), l10n.bulkTagInSelectionBody)
      : tag != null
      ? (l10n.bulkTagEverywhere(tag), l10n.bulkTagEverywhereBody)
      : (l10n.cloudTabTags, l10n.bulkTagsSectionIntro);
  return showMamDialog<void>(
    context,
    builder: (dialog) => MamDialog(
      title: title,
      icon: LucideIcons.tag,
      description: description,
      size: MamDialogSize.md,
      body: TagTool(initialTag: tag, within: selection, inDialog: true),
    ),
  );
}

/// Manage → Tags (the web's `TagsSection`).
class TagsSection extends StatelessWidget {
  const TagsSection({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 672),
      child: ListView(
        padding: const EdgeInsets.all(Gap.lg),
        children: [
          Text(
            context.l10n.bulkTagsSectionIntro,
            style: TextStyle(fontSize: MamType.sm, color: context.mam.fgMuted),
          ),
          const SizedBox(height: Gap.lg),
          const TagTool(),
        ],
      ),
    ),
  );
}

typedef _Scan = ({String tag, List<Tagged> found, bool truncated});

class TagTool extends ConsumerStatefulWidget {
  const TagTool({super.key, this.initialTag, this.within, this.onChanged, this.inDialog = false});

  /// Searched at once (opened for a tag).
  final String? initialTag;

  /// Only these assets (a selection) instead of the whole library.
  final List<CloudAsset>? within;
  final VoidCallback? onChanged;

  /// In a dialog: "Show them" closes it before going to the search.
  final bool inDialog;

  @override
  ConsumerState<TagTool> createState() => _TagToolState();
}

class _TagToolState extends ConsumerState<TagTool> {
  late final _tag = TextEditingController(text: widget.initialTag ?? '');
  final _to = TextEditingController();
  _Scan? _scan;

  /// Searching: (done, total); total 0 while the search itself runs.
  (int, int)? _progress;
  String? _error;

  /// The new name that turned out to exist already (renaming to it merges).
  String? _existing;
  BulkSignal? _signal;
  Timer? _hint;
  BulkSignal? _hintSignal;

  @override
  void initState() {
    super.initState();
    _tag.addListener(() => setState(() {}));
    _to.addListener(_toChanged);
    final initial = widget.initialTag;
    if (initial != null) {
      _progress = (0, 0);
      scheduleMicrotask(() => unawaited(_search(initial)));
    }
  }

  @override
  void dispose() {
    _signal?.abort();
    _hintSignal?.abort();
    _hint?.cancel();
    _tag.dispose();
    _to.dispose();
    super.dispose();
  }

  /// Searches; the caller has already cleared the previous result.
  Future<void> _search(String value) async {
    _signal?.abort();
    final signal = _signal = BulkSignal();
    try {
      final result = await findTagged(
        ref.read(cloudApiProvider),
        value,
        within: widget.within,
        signal: signal,
        onProgress: (done, total) {
          if (mounted && !signal.aborted) setState(() => _progress = (done, total));
        },
      );
      if (!signal.aborted && mounted) {
        setState(() => _scan = (tag: value.trim(), found: result.found, truncated: result.truncated));
        _to.text = value.trim();
      }
    } on BulkCancelled {
      // A newer search took over.
    } catch (e) {
      if (!signal.aborted && mounted) setState(() => _error = bulkErrorMessage(e));
    } finally {
      if (!signal.aborted && mounted) setState(() => _progress = null);
    }
  }

  void _find() {
    final value = _tag.text;
    if (value.trim().length < 2) return;
    setState(() {
      _error = null;
      _scan = null;
      _progress = (0, 0);
    });
    unawaited(_search(value));
  }

  // Does the new name already exist somewhere? Then renaming merges the two tags.
  void _toChanged() {
    setState(() {});
    _hint?.cancel();
    _hintSignal?.abort();
    final next = _to.text.trim();
    final scan = _scan;
    if (scan == null || next.length < 2 || sameTag(next, scan.tag)) return;
    final signal = _hintSignal = BulkSignal();
    _hint = Timer(const Duration(milliseconds: 400), () async {
      try {
        final api = ref.read(cloudApiProvider);
        final page = await api.searchStructured({'tag': next}, index: 0, limit: 10);
        for (final a in page.items.take(10)) {
          if (signal.aborted) return;
          if ((await api.tags(a.id)).any((x) => sameTag(x.value, next))) {
            if (!signal.aborted && mounted) setState(() => _existing = next);
            return;
          }
        }
      } catch (_) {
        // Only a hint.
      }
    });
  }

  Future<void> _rename(bool merge) async {
    final scan = _scan;
    if (scan == null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(cloudApiProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final next = _to.text.trim();
    final ok = await confirmAction(
      context,
      title: merge ? l10n.bulkMergeQuestion(scan.tag, next) : l10n.bulkRenameQuestion(scan.tag, next),
      message: l10n.bulkChangesNAssets(scan.found.length),
      confirmLabel: merge ? l10n.bulkMergeTags : l10n.bulkRenameTag,
    );
    if (!ok) return;
    await renameTag(messenger, api, scan.found, scan.tag, next, () async {
      await refreshAfterBulk(container);
      widget.onChanged?.call();
    });
    if (!mounted) return;
    setState(() => _scan = null);
    _tag.text = next;
  }

  Future<void> _remove() async {
    final scan = _scan;
    if (scan == null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(cloudApiProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final ok = await confirmAction(
      context,
      title: l10n.bulkRemoveFromNQuestion(scan.tag, scan.found.length),
      message: l10n.bulkRemoveTagBody,
      confirmLabel: l10n.tagRemove,
      destructive: true,
    );
    if (!ok || !mounted) return;
    await removeTag(messenger, api, scan.found, scan.tag, () async {
      await refreshAfterBulk(container);
      widget.onChanged?.call();
    });
    if (mounted) setState(() => _scan = null);
  }

  void _showThem(String tag) {
    final router = GoRouter.maybeOf(context);
    if (widget.inDialog) Navigator.of(context).pop();
    router?.go(Uri(path: '/search', queryParameters: {'tag': tag}).toString());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final scan = _scan;
    final progress = _progress;
    final next = _to.text.trim();
    final merge = _existing != null && _existing == next;
    final unchanged = scan == null || next.length < 2 || next == scan.tag;
    final children = <Widget>[
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: MamField(
              label: l10n.filterTag,
              child: MamInput(
                controller: _tag,
                placeholder: l10n.bulkTagPlaceholder,
                semanticLabel: l10n.bulkTagToFind,
                autofocus: widget.initialTag == null,
                onSubmitted: (_) => _find(),
              ),
            ),
          ),
          const SizedBox(width: Gap.sm),
          MamButton(
            label: l10n.menuFind,
            icon: progress != null ? LucideIcons.loader2 : LucideIcons.search,
            onPressed: _tag.text.trim().length < 2 || progress != null ? null : _find,
          ),
        ],
      ),
      if (progress != null)
        Semantics(
          liveRegion: true,
          child: Text(
            progress.$2 > 0 ? l10n.bulkCheckingNofM(progress.$1, progress.$2) : l10n.cloudSearching,
            style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
          ),
        ),
      if (_error != null)
        Text(
          _error!,
          style: TextStyle(fontSize: MamType.sm, color: c.danger),
        ),
      if (scan != null && scan.found.isEmpty)
        Text(
          l10n.bulkNoAssetHasTag(scan.tag),
          style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
        ),
      if (scan != null && scan.found.isNotEmpty) ...[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(LucideIcons.tag, size: 16, color: c.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    scan.found.length == 1
                        ? l10n.bulkTagOnOne(scan.tag)
                        : l10n.bulkTagOnN(scan.tag, scan.found.length),
                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                  ),
                ),
                GestureDetector(
                  onTap: () => _showThem(scan.tag),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Text(
                      l10n.bulkShowThem,
                      style: TextStyle(fontSize: MamType.xs, color: c.accent),
                    ),
                  ),
                ),
              ],
            ),
            if (scan.truncated) ...[
              const SizedBox(height: Gap.sm),
              Text(
                l10n.bulkOnlyFirstN(tagScanLimit),
                style: TextStyle(fontSize: MamType.xs, color: c.warn),
              ),
            ],
            const SizedBox(height: Gap.sm),
            Semantics(
              label: l10n.bulkAssetsWithTag,
              child: Container(
                constraints: const BoxConstraints(maxHeight: 192),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  border: Border.all(color: c.line),
                  borderRadius: BorderRadius.circular(MamRadius.checkbox),
                ),
                child: ListView(
                  shrinkWrap: true,
                  children: [for (final x in scan.found) _FoundRow(item: x, tag: scan.tag)],
                ),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: c.line),
            borderRadius: BorderRadius.circular(MamRadius.checkbox),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MamField(
                label: l10n.bulkNewName,
                child: MamInput(controller: _to, semanticLabel: l10n.bulkNewTagName),
              ),
              if (merge) ...[
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Icon(LucideIcons.merge, size: 14, color: c.info),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l10n.bulkAlreadyExistsMerge(next),
                        style: TextStyle(fontSize: MamType.xs, color: c.info),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: Gap.sm),
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MamButton.primary(
                    label: merge ? l10n.bulkMergeOnN(scan.found.length) : l10n.bulkRenameOnN(scan.found.length),
                    icon: merge ? LucideIcons.merge : LucideIcons.pencil,
                    onPressed: unchanged ? null : () => unawaited(_rename(merge)),
                  ),
                  MamButton(
                    label: l10n.bulkRemoveFromAll,
                    icon: LucideIcons.trash2,
                    variant: MamButtonVariant.danger,
                    onPressed: () => unawaited(_remove()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: Gap.lg), w],
      ],
    );
  }
}

class _FoundRow extends StatelessWidget {
  const _FoundRow({required this.item, required this.tag});

  final Tagged item;
  final String tag;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final spellings = [
      for (final g in item.tags)
        if (sameTag(g.value, tag)) g.value,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(MamRadius.checkbox),
            child: SizedBox(
              width: 40,
              height: 24,
              child: item.asset.hasThumbnail
                  ? CloudThumbnail(asset: item.asset, width: 80)
                  : ColoredBox(
                      color: c.surface3,
                      child: Icon(CloudThumbnail.iconFor(item.asset.kind), size: 12, color: c.fgFaint),
                    ),
            ),
          ),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              item.asset.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: MamType.sm, color: c.fg),
            ),
          ),
          if (spellings.any((v) => v != tag))
            Text(
              spellings.join(', '),
              style: TextStyle(fontSize: 10, color: c.fgFaint),
            ),
        ],
      ),
    );
  }
}
