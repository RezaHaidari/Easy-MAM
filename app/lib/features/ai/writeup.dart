import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../shared/ui/lucide_icons.dart';
import '../../shared/ui/mam_button.dart';
import 'ai_hooks.dart';
import 'ai_run.dart';
import 'ai_ui.dart';
import 'clip_source.dart';
import 'logic/extract.dart';

/// A description in the clip's own words: its key moments, joined (instant, no model).
String instantDescription(ClipSource source) => describeFrom(keyMoments(source.lines, 3));

/// Writing help in the name & description form: a description drafted at once from the
/// clip's key moments (its own words), which the on-device AI can rewrite as prose when it
/// is already set up. Nothing is saved here: [onUse] takes it into the field, and the form's
/// own Save keeps it. [current] is the field's text now; [auto] drafts one at once.
class DescriptionAssist extends ConsumerStatefulWidget {
  const DescriptionAssist({
    super.key,
    required this.source,
    required this.current,
    required this.onUse,
    this.auto = false,
  });

  final ClipSource source;
  final String current;
  final ValueChanged<String> onUse;
  final bool auto;

  @override
  ConsumerState<DescriptionAssist> createState() => _DescriptionAssistState();
}

class _DescriptionAssistState extends ConsumerState<DescriptionAssist> {
  ({String text, bool ai})? _draft;
  bool _busy = false;
  AiAbort? _abort;

  @override
  void initState() {
    super.initState();
    _autoDraft();
  }

  @override
  void didUpdateWidget(DescriptionAssist old) {
    super.didUpdateWidget(old);
    _autoDraft();
  }

  /// With [DescriptionAssist.auto], the first draft once the clip says enough (its text may
  /// still be loading when the form opens).
  bool _autoDone = false;
  void _autoDraft() {
    if (_autoDone || !widget.auto || !widget.source.enough || widget.source.lines.isEmpty) return;
    _autoDone = true;
    _draft = (text: instantDescription(widget.source), ai: false);
  }

  @override
  void dispose() {
    _abort?.abort();
    super.dispose();
  }

  Future<void> _rewrite() async {
    _abort?.abort();
    final abort = _abort = AiAbort();
    final what = context.l10n.aiCouldNotDescribe;
    setState(() => _busy = true);
    try {
      final from = await widget.source.language();
      await ref
          .read(aiRunProvider)
          .suggestDescription(
            widget.source.text,
            from: from,
            abort: abort,
            onPartial: (text) {
              if (mounted && !abort.aborted) setState(() => _draft = (text: text, ai: true));
            },
          );
    } on Object catch (e) {
      if (mounted) aiError(context, e, what);
    } finally {
      if (mounted && _abort == abort) setState(() => _busy = false);
    }
  }

  void _use(String text) {
    widget.onUse(text);
    setState(() => _draft = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final source = widget.source;
    final canRewrite = ref.watch(aiReadyProvider(AiKind.summarizer));
    if (!source.enough || source.lines.isEmpty) return const SizedBox.shrink();
    final draft = _draft;
    final current = widget.current.trim();
    if (draft == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: MamButton(
          key: const ValueKey('describe-suggest'),
          size: MamButtonSize.xs,
          variant: MamButtonVariant.ghost,
          icon: LucideIcons.sparkles,
          label: current.isNotEmpty ? l10n.aiSuggestAnotherDescription : l10n.aiSuggestDescription,
          onPressed: () => setState(() => _draft = (text: instantDescription(source), ai: false)),
        ),
      );
    }
    return Container(
      key: const ValueKey('describe-suggestion'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: c.accent.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(MamRadius.control),
        border: Border.all(color: c.accent.withValues(alpha: 0.4)),
      ),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (draft.ai) ...[
                  const Padding(padding: EdgeInsets.only(top: 3), child: AiMark()),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: draft.text.isNotEmpty
                      ? Text(
                          draft.text,
                          style: TextStyle(fontSize: MamType.sm, color: c.fg.withValues(alpha: 0.9)),
                        )
                      : Text(
                          l10n.aiWriting,
                          style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                        ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              draft.ai ? l10n.aiWrittenNote : l10n.aiKeyLinesNote,
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 4,
              children: [
                if (canRewrite && !draft.ai)
                  MamButton(
                    key: const ValueKey('describe-rewrite'),
                    size: MamButtonSize.xs,
                    variant: MamButtonVariant.ghost,
                    icon: _busy ? LucideIcons.loader2 : LucideIcons.sparkles,
                    label: l10n.aiRewriteAsProse,
                    onPressed: _busy ? null : () => unawaited(_rewrite()),
                  ),
                MamButton(
                  size: MamButtonSize.xs,
                  variant: MamButtonVariant.ghost,
                  icon: LucideIcons.x,
                  label: l10n.aiDiscard,
                  onPressed: () {
                    _abort?.abort();
                    setState(() => _draft = null);
                  },
                ),
                if (current.isNotEmpty)
                  MamButton(
                    size: MamButtonSize.xs,
                    icon: LucideIcons.plus,
                    label: l10n.aiAddToIt,
                    onPressed: _busy || draft.text.isEmpty ? null : () => _use('$current\n\n${draft.text}'),
                  ),
                MamButton.primary(
                  key: const ValueKey('describe-use'),
                  size: MamButtonSize.xs,
                  icon: LucideIcons.check,
                  label: current.isNotEmpty ? l10n.aiReplace : l10n.aiUse,
                  onPressed: _busy || draft.text.isEmpty ? null : () => _use(draft.text),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Title ideas as chips (the clip's key terms, at once; better ones from the on-device
/// language model when it is set up). [onPick] takes one into the name field.
class TitleAssist extends ConsumerStatefulWidget {
  const TitleAssist({super.key, required this.source, required this.onPick});

  final ClipSource source;
  final ValueChanged<String> onPick;

  @override
  ConsumerState<TitleAssist> createState() => _TitleAssistState();
}

class _TitleAssistState extends ConsumerState<TitleAssist> {
  ({List<String> list, bool ai})? _titles;
  bool _busy = false;

  Future<void> _better() async {
    final what = context.l10n.aiCouldNotSuggestTitle;
    setState(() => _busy = true);
    try {
      final from = await widget.source.language();
      final list = await ref.read(aiRunProvider).suggestTitles(widget.source.text, from: from, useModel: true);
      if (mounted && list.isNotEmpty) setState(() => _titles = (list: list, ai: true));
    } on Object catch (e) {
      if (mounted) aiError(context, e, what);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final model = ref.watch(aiReadyProvider(AiKind.model));
    final source = widget.source;
    if (!source.enough) return const SizedBox.shrink();
    final titles = _titles;
    if (titles == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: MamButton(
          key: const ValueKey('title-suggest'),
          size: MamButtonSize.xs,
          variant: MamButtonVariant.ghost,
          icon: LucideIcons.sparkles,
          label: l10n.aiSuggestTitle,
          onPressed: () => setState(() => _titles = (list: titleIdeas(source.plain), ai: false)),
        ),
      );
    }
    return Wrap(
      key: const ValueKey('title-suggestions'),
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (titles.ai) const AiMark(),
        for (final title in titles.list) _TitleChip(title: title, onTap: () => widget.onPick(title)),
        if (model && !titles.ai)
          MamButton(
            key: const ValueKey('title-ai'),
            size: MamButtonSize.xs,
            variant: MamButtonVariant.ghost,
            icon: _busy ? LucideIcons.loader2 : LucideIcons.sparkles,
            label: l10n.aiBetterTitles,
            onPressed: _busy ? null : () => unawaited(_better()),
          ),
        MamButton.icon(
          icon: LucideIcons.x,
          tooltip: l10n.aiClose,
          variant: MamButtonVariant.ghost,
          size: MamButtonSize.xs,
          onPressed: () => setState(() => _titles = null),
        ),
      ],
    );
  }
}

/// A title idea: a capsule that takes the accent edge while hovered.
class _TitleChip extends StatefulWidget {
  const _TitleChip({required this.title, required this.onTap});
  final String title;
  final VoidCallback onTap;

  @override
  State<_TitleChip> createState() => _TitleChipState();
}

class _TitleChipState extends State<_TitleChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Tooltip(
      message: widget.title,
      waitDuration: MamMotion.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: c.surface3,
              borderRadius: BorderRadius.circular(MamRadius.capsule),
              border: Border.all(color: _hover ? c.accent : c.lineStrong),
            ),
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: MamType.xs, color: _hover ? c.fg : c.fg.withValues(alpha: 0.9)),
            ),
          ),
        ),
      ),
    );
  }
}
