import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_ask.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/lucide_icons.dart';
import '../../shared/ui/mam_button.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_asset_details.dart';
import 'ai_hooks.dart';
import 'ai_run.dart';
import 'ai_ui.dart';
import 'clip_source.dart';
import 'logic/extract.dart';
import 'logic/text.dart';

/// Tags the clip itself names: the people, places and terms its transcript, on-screen text
/// and markers keep coming back to, found at once on this device (as written, so nothing is
/// invented). With the on-device language model set up, "More" asks it for topics too (kept
/// only when the clip really says them). A chip adds one; "Add all" adds the rest with Undo.
class TagSuggestions extends ConsumerStatefulWidget {
  const TagSuggestions({super.key, required this.asset});
  final CloudAsset asset;

  @override
  ConsumerState<TagSuggestions> createState() => _TagSuggestionsState();
}

class _TagSuggestionsState extends ConsumerState<TagSuggestions> {
  ({List<String> list, bool ai})? _tags;
  bool _busy = false;

  int get _id => widget.asset.id;

  Future<void> _refresh() => ref.read(cloudAssetDetailsProvider(_id).notifier).loadTags();

  Future<void> _more(ClipSource source, List<String> existing) async {
    final what = context.l10n.aiCouldNotSuggestTags;
    setState(() => _busy = true);
    try {
      final run = ref.read(aiRunProvider);
      final list = await run.suggestTags(source.text, from: await source.language(), existing: existing);
      if (!mounted) return;
      setState(() => _tags = (list: {...?_tags?.list, ...list}.toList(), ai: true));
    } on Object catch (e) {
      if (mounted) aiError(context, e, what);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addOne(String tag) async {
    final what = context.l10n.aiCouldNotAddTag(tag);
    try {
      await ref.read(cloudApiProvider).askAddTag(_id, tag);
      await _refresh();
    } on Object catch (e) {
      if (mounted) aiError(context, e, what);
    }
  }

  /// Adds [tags] one at a time, then offers Undo (the web's bulk run with progress).
  Future<void> _addAll(List<String> tags) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final api = ref.read(cloudApiProvider);
    final added = <int>[];
    var count = 0;
    messenger?.showSnackBar(SnackBar(content: Text(l10n.aiAddingTags), duration: const Duration(minutes: 1)));
    Object? failure;
    for (final tag in tags) {
      try {
        final id = await api.askAddTag(_id, tag);
        count++;
        if (id != null && id > 0) added.add(id);
      } on Object catch (e) {
        failure ??= e;
      }
    }
    await _refresh();
    messenger?.hideCurrentSnackBar();
    if (failure != null && mounted) aiError(context, failure, l10n.aiCouldNotAddTag(tags.first));
    if (count == 0) return;
    messenger?.showSnackBar(
      SnackBar(
        content: Text(l10n.aiTagsAdded(count)),
        persist: false,
        duration: const Duration(seconds: 6),
        action: added.isEmpty
            ? null
            : SnackBarAction(
                label: l10n.aiUndo,
                onPressed: () => unawaited(() async {
                  for (final id in added) {
                    try {
                      await api.deleteTag(id);
                    } on Object {
                      // Already gone.
                    }
                  }
                  await _refresh();
                }()),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final model = ref.watch(aiReadyProvider(AiKind.model));
    final source = watchClipSource(ref, widget.asset);
    if (!source.enough) return const SizedBox.shrink();
    final existing = [for (final t in source.tags) t.value];
    final have = existing.map(foldText).toSet();
    final tags = _tags;
    final shown = [
      for (final t in tags?.list ?? const <String>[])
        if (!have.contains(foldText(t))) t,
    ];

    if (tags == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: MamButton(
          key: const ValueKey('tags-suggest'),
          size: MamButtonSize.xs,
          variant: MamButtonVariant.ghost,
          icon: LucideIcons.sparkles,
          label: l10n.aiSuggestTags,
          onPressed: () => setState(
            () => _tags = (list: keyPhrases(source.plain, count: 14).where((p) => p.length <= 40).toList(), ai: false),
          ),
        ),
      );
    }
    return Column(
      key: const ValueKey('tag-suggestions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (tags.ai) ...[const AiMark(), const SizedBox(width: 6)],
            Text(l10n.aiSuggested, style: MamType.label(context)),
            const Spacer(),
            if (model && !tags.ai)
              MamButton(
                key: const ValueKey('tags-ai'),
                size: MamButtonSize.xs,
                variant: MamButtonVariant.ghost,
                icon: _busy ? LucideIcons.loader2 : LucideIcons.sparkles,
                label: l10n.aiMore,
                tooltip: l10n.aiTopicsTip,
                onPressed: _busy ? null : () => unawaited(_more(source, existing)),
              ),
            if (shown.length > 1)
              MamButton(
                key: const ValueKey('tags-add-all'),
                size: MamButtonSize.xs,
                variant: MamButtonVariant.ghost,
                icon: LucideIcons.plus,
                label: l10n.aiAddAll,
                onPressed: () => unawaited(_addAll(shown)),
              ),
            MamButton.icon(
              icon: LucideIcons.x,
              tooltip: l10n.aiCloseSuggestions,
              variant: MamButtonVariant.ghost,
              size: MamButtonSize.xs,
              onPressed: () => setState(() => _tags = null),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (shown.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final tag in shown.take(12)) _Chip(tag: tag, onTap: () => unawaited(_addOne(tag)))],
          )
        else
          Text(
            l10n.aiNothingNew,
            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
          ),
      ],
    );
  }
}

/// A suggested tag: a dashed accent capsule with a plus; solid and tinted while hovered.
class _Chip extends StatefulWidget {
  const _Chip({required this.tag, required this.onTap});
  final String tag;
  final VoidCallback onTap;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final edge = c.accent.withValues(alpha: _hover ? 1 : 0.6);
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          key: const ValueKey('tag-suggestion'),
          onTap: widget.onTap,
          child: CustomPaint(
            painter: _CapsuleBorder(color: edge, dashed: !_hover),
            child: Container(
              height: usesDesktopSizes ? 24 : 30,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: _hover ? c.accent.withValues(alpha: 0.1) : null,
                borderRadius: BorderRadius.circular(MamRadius.capsule),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.plus, size: 12, color: c.accent),
                  const SizedBox(width: 4),
                  Text(
                    widget.tag,
                    style: TextStyle(fontSize: MamType.xs, color: c.fg.withValues(alpha: 0.9)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CapsuleBorder extends CustomPainter {
  const _CapsuleBorder({required this.color, required this.dashed});
  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2)).deflate(0.5);
    final path = Path()..addRRect(rrect);
    if (!dashed) {
      canvas.drawPath(path, paint);
      return;
    }
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 6) {
        canvas.drawPath(metric.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CapsuleBorder old) => old.color != color || old.dashed != dashed;
}
