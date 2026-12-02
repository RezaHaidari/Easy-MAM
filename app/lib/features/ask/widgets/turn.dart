import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../../ai/ai_hooks.dart';
import '../../ai/ai_run.dart' show languageName;
import '../../ai/ai_ui.dart' show AiMark;
import '../../cloud/search/search_query.dart' show MediaTab;
import '../../ai/ai_run.dart' show AiKind;
import '../ask_run.dart';
import '../ask_state.dart';
import '../find_tabs.dart';
import '../logic/command.dart';
import '../logic/media.dart';
import '../logic/query.dart';
import '../logic/reply.dart';
import '../logic/run.dart';
import '../logic/session.dart';
import '../logic/topics.dart';
import '../logic/work.dart';
import 'action_card.dart';
import 'ask_kit.dart';
import 'assist_card.dart';
import 'person_avatar.dart';
import 'results.dart';

/// Results shown at first, and how many more each "Show more" adds (twice this).
const _first = 24;

/// What a turn's action card was given when its message was sent (the page's picks, the open one).
class CardScope {
  const CardScope({this.selected = const [], this.open});
  final List<AskHit> selected;
  final OpenResult? open;
}

/// How the page asks a turn to act (open a result, switch tabs, send a follow-up).
class TurnHooks {
  const TurnHooks({
    required this.onSelect,
    required this.onFollowUp,
    required this.onExact,
    required this.onMode,
    required this.onOpenAsset,
    required this.menu,
    required this.onAttachAgain,
    required this.onOpenMediaResults,
  });

  final void Function(String key, AskHit hit, AskQuery query, {double? at}) onSelect;
  final ValueChanged<String> onFollowUp;
  final ValueChanged<String> onExact;
  final ValueChanged<FindMode> onMode;
  final void Function(CloudAsset asset, double? at) onOpenAsset;
  final AssetMenu menu;
  final void Function(AskMedia media, VoidCallback done) onAttachAgain;
  final void Function(AskMedia media, List<AskHit> hits)? onOpenMediaResults;
}

/// One message and its answer (`Turn`): the message as sent, what it was understood as (chips
/// that can be removed), the results, and for an action its card.
class AskTurnView extends ConsumerStatefulWidget {
  const AskTurnView({
    super.key,
    required this.topic,
    required this.turn,
    required this.people,
    required this.selected,
    required this.scope,
    required this.mode,
    required this.hooks,
  });

  final AskTopic topic;
  final AskTurn turn;
  final List<AskPerson> people;
  final String? selected;
  final CardScope? scope;
  final FindMode mode;
  final TurnHooks hooks;

  @override
  ConsumerState<AskTurnView> createState() => _AskTurnViewState();
}

class _AskTurnViewState extends ConsumerState<AskTurnView> {
  var _shown = _first;
  late var _moments = widget.turn.query.said != null || widget.turn.query.onScreen != null;

  AskTurn get turn => widget.turn;

  void _removeChip(AskChipKey key) {
    setState(() => _shown = _first);
    ref.read(askTopicsProvider.notifier).updateTurn(widget.topic.id, turn.id, withoutChip(turn.query, key));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final say = sayIn(turn.lang);
    final query = turn.query;
    final command = turn.command;
    final empty = isEmptyAsk(query);
    final rereading = ref.watch(readingTurnsProvider.select((s) => s.contains(turn.id)));
    final work = widget.mode == FindMode.work;
    final asked = !empty && !rereading;
    final result = asked ? ref.watch(askAnswerProvider(query)) : null;
    final hits = result?.value?.hits ?? const <AskHit>[];
    final picked = ref.watch(findSessionProvider.select((s) => s.picked));
    final pickedHere = hits.where((h) => picked.containsKey('${turn.id}:${h.asset.id}')).length;
    final hasMoments = hits.any(
      (h) => h.evidence.any(
        (e) =>
            (e.kind == EvidenceKind.transcript || e.kind == EvidenceKind.ocr || e.kind == EvidenceKind.marker) &&
            e.text.isNotEmpty,
      ),
    );
    // An action acts on its own search's results, or on the answer before it.
    final source = command != null && command.search == null
        ? widget.topic.turns.where((u) => u.id == turn.source).firstOrNull
        : null;
    final sourceAsked = source != null && !isEmptyAsk(source.query);
    final sourceAnswer = sourceAsked ? ref.watch(askAnswerProvider(source.query)) : null;
    final cardResults = command?.search != null ? hits : (sourceAnswer?.value?.hits ?? const <AskHit>[]);
    final cardReady = command?.search != null
        ? (result?.hasValue ?? false)
        : (!sourceAsked || (sourceAnswer?.hasValue ?? false));
    final cardScope = widget.scope ?? _scopeFromIds();
    void select(AskHit h, {double? at}) => widget.hooks.onSelect('${turn.id}:${h.asset.id}', h, query, at: at);

    final children = <Widget>[
      // The message, as sent.
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (turn.media != null) ...[_SentMedia(media: turn.media!), SizedBox(height: tw(6))],
          if (turn.prompt.isNotEmpty)
            FractionallySizedBox(
              widthFactor: 0.8,
              alignment: Alignment.centerRight,
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: tw(14), vertical: tw(8)),
                  decoration: BoxDecoration(
                    color: c.surface3,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(tw(16)),
                      topRight: Radius.circular(tw(16)),
                      bottomLeft: Radius.circular(tw(16)),
                      bottomRight: const Radius.circular(10),
                    ),
                  ),
                  child: SelectableText(turn.prompt, style: askText(MamType.sm, color: c.fg)),
                ),
              ),
            ),
          if (command != null && turn.readAs != null) ...[
            SizedBox(height: tw(6)),
            _Note(
              children: [
                const AiMark(),
                Text(say('Read as:'), style: askText(MamType.xs2, color: c.fgFaint)),
                Text(turn.readAs!, style: askText(MamType.xs2, color: c.fg)),
              ],
            ),
          ],
          if (turn.movedToWork == true && work) ...[
            SizedBox(height: tw(6)),
            _Note(
              children: [
                Icon(LucideIcons.wand2, size: tw(12), color: c.fgFaint),
                Text(say('An action, so it moved to Work.'), style: askText(MamType.xs2, color: c.fgFaint)),
                _Link(say('Back to Find'), size: MamType.xs2, onTap: () => widget.hooks.onMode(FindMode.find)),
              ],
            ),
          ],
        ],
      ),
    ];

    if (command == null || command.search != null) {
      final chips = askChips(query);
      children.add(
        Semantics(
          label: l10n.askUnderstoodAs,
          container: true,
          child: Wrap(
            spacing: tw(6),
            runSpacing: tw(6),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (turn.refined)
                Tooltip(
                  message: say('Builds on the answer before it'),
                  child: Padding(
                    padding: EdgeInsets.only(right: tw(4)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.cornerDownRight, size: tw(12), color: c.fgFaint),
                        SizedBox(width: tw(4)),
                        Text(say('Refined:'), style: askText(MamType.xs, color: c.fgFaint)),
                      ],
                    ),
                  ),
                ),
              for (final chip in chips)
                _QueryChip(
                  chip: chip,
                  avatar: chip.key == AskChipKey.person && query.person != null
                      ? PersonAvatar(
                          id: query.person!.id,
                          name: query.person!.name,
                          thumbnailFaceId: widget.people
                              .where((p) => p.id == query.person!.id)
                              .firstOrNull
                              ?.thumbnailFaceId,
                          size: tw(20),
                        )
                      : null,
                  removeLabel: l10n.askRemoveWhat(chip.label),
                  onRemove: () => _removeChip(chip.key),
                ),
              if (rereading)
                SpinLine(say('Reading your request more closely…'), size: MamType.sm, color: c.accent, gap: tw(6)),
              if (empty && !rereading)
                work && command == null
                    ? _NotSure(text: turn.prompt, say: say, onSearch: () => widget.hooks.onExact(turn.prompt))
                    : _NotUnderstood(say: say),
            ],
          ),
        ),
      );
      if (work && command == null && !empty) children.add(_NotSure(text: turn.prompt, say: say, searched: true));
      // Another language, or a second reading by on-device AI: said plainly, with a way back.
      if (turn.translated != null || turn.readAs != null) {
        children.add(
          _Note(
            start: true,
            children: [
              const AiMark(),
              if (turn.readAs != null) ...[
                Text(say('Read as:'), style: askText(MamType.xs, color: c.fgFaint)),
                Text(turn.readAs!, style: askText(MamType.xs, color: c.fg)),
              ] else ...[
                Text(
                  say('Translated from {{lang}}:', {'lang': languageName(turn.translated!.from)}),
                  style: askText(MamType.xs, color: c.fgFaint),
                ),
                Text(turn.translated!.text, style: askText(MamType.xs, color: c.fg)),
              ],
              if (command == null && (turn.corrections?.isEmpty ?? true))
                _Link(say('Search exactly as typed'), onTap: () => widget.hooks.onExact(turn.prompt)),
            ],
          ),
        );
      }
      // Typos fixed before searching: said plainly, with a way back to the words as typed.
      final corrections = turn.corrections ?? const [];
      if (corrections.isNotEmpty) {
        children.add(
          _Note(
            start: true,
            children: [
              Icon(LucideIcons.checkCheck, size: tw(14), color: c.accent),
              Text.rich(
                TextSpan(
                  style: askText(MamType.xs, color: c.fgFaint),
                  children: [
                    TextSpan(text: '${say('Corrected:')} '),
                    for (final (i, x) in corrections.indexed) ...[
                      if (i > 0) const TextSpan(text: ', '),
                      TextSpan(
                        text: x.from,
                        style: const TextStyle(decoration: TextDecoration.lineThrough),
                      ),
                      const TextSpan(text: ' → '),
                      TextSpan(
                        text: x.to,
                        style: TextStyle(color: c.fg),
                      ),
                    ],
                  ],
                ),
              ),
              if (command == null)
                _Link(say('Search exactly as typed'), onTap: () => widget.hooks.onExact(turn.prompt)),
            ],
          ),
        );
      }
      if (result != null) children.add(_answer(result, hits, pickedHere, hasMoments, query, say, select));
    }

    if (command != null) {
      if (!work) {
        children.add(_WorkStub(turn: turn, say: say, onOpen: () => widget.hooks.onMode(FindMode.work)));
      } else if (assistKinds.contains(command.action.kind)) {
        if (cardReady) {
          children.add(
            AssistCard(
              topicId: widget.topic.id,
              turn: turn,
              results: cardResults,
              scope: cardScope,
              sourceTurn: command.search != null ? turn.id : source?.id,
            ),
          );
        }
      } else {
        children.add(
          ActionCard(
            topicId: widget.topic.id,
            turn: turn,
            results: cardResults,
            resultsReady: cardReady,
            scope: cardScope,
            sourceTurn: command.search != null ? turn.id : source?.id,
          ),
        );
      }
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, w) in children.indexed) ...[if (i > 0) SizedBox(height: tw(12)), w],
        ],
      ),
    );
  }

  /// What was picked and open when it was sent, found again in the answers of the topic.
  CardScope _scopeFromIds() {
    final ids = turn.scope;
    if (ids == null) return const CardScope();
    final known = <String, AskHit>{};
    for (final u in widget.topic.turns) {
      if (isEmptyAsk(u.query)) continue;
      final answer = ref.read(askAnswerProvider(u.query)).value;
      for (final h in answer?.hits ?? const <AskHit>[]) {
        known.putIfAbsent(h.asset.id.toString(), () => h);
      }
    }
    final open = ids.open == null ? null : known[ids.open!.id];
    return CardScope(
      selected: [for (final id in ids.selected) ?known[id]],
      open: open == null
          ? null
          : OpenResult(
              key: '${turn.source ?? turn.id}:${open.asset.id}',
              hit: open,
              query: turn.query,
              time: ids.open!.time,
            ),
    );
  }

  Widget _answer(
    AsyncValue<AskResult> result,
    List<AskHit> hits,
    int pickedHere,
    bool hasMoments,
    AskQuery query,
    Say say,
    void Function(AskHit h, {double? at}) select,
  ) {
    final c = context.mam;
    final work = widget.mode == FindMode.work;
    final media = query.media;
    if (result.isLoading && !result.hasValue) {
      if (media != null) return _MediaProgressCard(media: media, progress: ref.watch(askProgressProvider(query)));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SpinLine(
            say('Searching {{what}}…', {'what': sourcesText(plannedSources(query, ref.read(askEnginesProvider)), say)}),
          ),
          SizedBox(height: tw(8)),
          const AskGridSkeleton(),
        ],
      );
    }
    if (result.hasError && !result.hasValue) {
      final error = result.error;
      if (error is MissingMediaError && media != null) {
        return _AttachAgain(
          media: media,
          onAttach: () => widget.hooks.onAttachAgain(media, () => ref.invalidate(askAnswerProvider(query))),
        );
      }
      return Wrap(
        spacing: tw(8),
        runSpacing: tw(8),
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            liveRegion: true,
            child: Text('$error', style: askText(MamType.sm, color: c.danger)),
          ),
          AskButton(
            icon: LucideIcons.refreshCw,
            label: say('Try again'),
            height: tw(24),
            padding: EdgeInsets.symmetric(horizontal: tw(8)),
            onPressed: () => ref.invalidate(askAnswerProvider(query)),
          ),
        ],
      );
    }
    final data = result.requireValue;
    final fetching = result.isLoading;
    final summaryRow = Wrap(
      spacing: tw(12),
      runSpacing: tw(4),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          hits.isNotEmpty ? summary(hits.length, query, say) : say('No matches'),
          style: askText(MamType.sm, weight: FontWeight.w500, color: c.fg),
        ),
        Text(
          say('Searched {{what}}', {'what': sourcesText(data.used, say)}),
          style: askText(MamType.xs, color: c.fgFaint),
        ),
        if (data.failed.isNotEmpty)
          Text(
            say('Not available now: {{list}}', {'list': sourcesText(data.failed, say)}),
            style: askText(MamType.xs, color: c.warn),
          ),
      ],
    );
    final tools = Wrap(
      spacing: tw(8),
      runSpacing: tw(4),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (hits.isNotEmpty && !work)
          AskButton(
            icon: LucideIcons.wand2,
            label: pickedHere > 0 ? say('Work on {{n}} picked', {'n': pickedHere}) : say('Work on these'),
            variant: AskVariant.ghost,
            height: tw(24),
            radius: 999,
            fontSize: MamType.xs,
            padding: EdgeInsets.symmetric(horizontal: tw(8)),
            foreground: c.accent,
            onPressed: () => widget.hooks.onMode(FindMode.work),
          ),
        if (hits.isNotEmpty && media == null)
          _Quiet(
            icon: pickedHere == hits.length ? LucideIcons.checkSquare : LucideIcons.square,
            label: pickedHere == hits.length ? say('Unselect all') : say('Select all'),
            onTap: () => ref.read(findSessionProvider.notifier).pickMany([
              for (final h in hits) ('${turn.id}:${h.asset.id}', h),
            ], pickedHere < hits.length),
          ),
        if (hasMoments && media == null && !work)
          MamSegmented<bool>(
            dense: true,
            segments: [
              MamSegment(value: false, label: say('Grid')),
              MamSegment(value: true, label: say('Moments')),
            ],
            selected: _moments,
            onChanged: (v) => setState(() => _moments = v),
          ),
        _Quiet(
          icon: LucideIcons.refreshCw,
          iconSize: tw(12),
          spinning: fetching,
          label: fetching
              ? say('Updating')
              : say('Updated {{time}}', {'time': DateFormat.Hm().format(DateTime.fromMillisecondsSinceEpoch(data.at))}),
          semanticLabel: say('Search again'),
          onTap: fetching ? null : () => ref.invalidate(askAnswerProvider(query)),
        ),
      ],
    );
    final body = <Widget>[
      LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 640
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(child: summaryRow),
                  SizedBox(width: tw(12)),
                  tools,
                ],
              )
            : Wrap(spacing: tw(12), runSpacing: tw(4), children: [summaryRow, tools]),
      ),
      SizedBox(height: tw(12)),
    ];
    if (hits.isEmpty) {
      body.add(_NoMatches(query: query, unfiltered: data.unfiltered, onRemove: _removeChip, say: say));
    } else if (media != null) {
      body.add(
        MediaMatches(
          hits: hits,
          turnId: turn.id,
          selected: widget.selected,
          onSelect: (h) => select(h),
          onOpenAt: (h, at) => widget.hooks.onOpenAsset(h.asset, at),
          menu: widget.hooks.menu,
          onOpenResults: mediaFile(media.ref) != null && widget.hooks.onOpenMediaResults != null
              ? () => widget.hooks.onOpenMediaResults!(media, hits)
              : null,
        ),
      );
    } else if (work) {
      body.add(
        AskStrip(
          hits: hits,
          turnId: turn.id,
          selected: widget.selected,
          onSelect: (h) => select(h),
          onOpen: (h) => widget.hooks.onOpenAsset(h.asset, h.at),
          onMore: () => widget.hooks.onMode(FindMode.find),
          menu: widget.hooks.menu,
          say: say,
        ),
      );
    } else {
      final shown = hits.take(_shown).toList();
      body.add(
        _moments && hasMoments
            ? MomentList(
                hits: shown,
                query: query,
                turnId: turn.id,
                selected: widget.selected,
                say: say,
                onSelect: (h, at) => select(h, at: at),
              )
            : AskGrid(
                children: [
                  for (final h in shown)
                    AskTile(
                      hit: h,
                      active: widget.selected == '${turn.id}:${h.asset.id}',
                      picked: ref.watch(
                        findSessionProvider.select((s) => s.picked.containsKey('${turn.id}:${h.asset.id}')),
                      ),
                      picking: pickedHere > 0,
                      onPick: () => ref.read(findSessionProvider.notifier).toggle('${turn.id}:${h.asset.id}', h),
                      onSelect: () => select(h),
                      onOpen: () => widget.hooks.onOpenAsset(h.asset, h.at),
                      menu: widget.hooks.menu,
                      say: say,
                    ),
                ],
              ),
      );
      if (hits.length > _shown) {
        body
          ..add(SizedBox(height: tw(12)))
          ..add(
            Align(
              alignment: Alignment.centerLeft,
              child: AskButton(
                label: say('Show {{n}} more', {'n': (hits.length - _shown).clamp(0, _first * 2)}),
                onPressed: () => setState(() => _shown += _first * 2),
              ),
            ),
          );
      }
      if (turn.command == null) {
        body
          ..add(SizedBox(height: tw(12)))
          ..add(_Suggestions(query: query, lang: turn.lang, say: say, onPick: widget.hooks.onFollowUp));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body);
  }
}

/// A line of small notes (`flex flex-wrap items-center gap-x-2 gap-y-1 text-xs text-faint`).
class _Note extends StatelessWidget {
  const _Note({required this.children, this.start = false});

  final List<Widget> children;
  final bool start;

  @override
  Widget build(BuildContext context) => Align(
    alignment: start ? Alignment.centerLeft : Alignment.centerRight,
    child: Wrap(spacing: tw(6), runSpacing: tw(4), crossAxisAlignment: WrapCrossAlignment.center, children: children),
  );
}

/// An accent text button that underlines on hover.
class _Link extends StatelessWidget {
  const _Link(this.text, {required this.onTap, this.size});

  final String text;
  final VoidCallback onTap;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      child: Hover(
        onTap: onTap,
        builder: (context, hover) => Text(
          text,
          style: askText(size ?? MamType.xs, color: c.accent, decoration: hover ? TextDecoration.underline : null),
        ),
      ),
    );
  }
}

/// A quiet text button with an icon (`text-xs text-faint hover:text-fg`).
class _Quiet extends StatelessWidget {
  const _Quiet({
    required this.icon,
    required this.label,
    required this.onTap,
    this.semanticLabel,
    this.iconSize = 14,
    this.spinning = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final double iconSize;
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      child: Hover(
        onTap: onTap,
        builder: (context, hover) {
          final fg = hover && onTap != null ? c.fg : c.fgFaint;
          return Opacity(
            opacity: onTap == null && !spinning ? 0.6 : 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (spinning) Spin(size: iconSize, color: fg) else Icon(icon, size: iconSize, color: fg),
                SizedBox(width: tw(4)),
                ExcludeSemantics(
                  child: Text(label, style: askText(MamType.xs, color: fg)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A part of the query as a removable chip (`h-6 rounded-full border bg-surface-1 ps-2.5 pe-1`).
class _QueryChip extends StatelessWidget {
  const _QueryChip({required this.chip, required this.onRemove, required this.removeLabel, this.avatar});

  final AskChip chip;
  final VoidCallback onRemove;
  final String removeLabel;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: tw(24),
      padding: EdgeInsets.only(left: avatar != null ? tw(2) : tw(10), right: tw(4)),
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (avatar != null) ...[avatar!, SizedBox(width: tw(4))],
          Text(chip.label, style: askText(MamType.xs, color: avatar != null ? c.fg : c.fgMuted, height: 1.2)),
          SizedBox(width: tw(4)),
          Semantics(
            button: true,
            label: removeLabel,
            child: Hover(
              onTap: onRemove,
              builder: (context, hover) => Container(
                width: tw(16),
                height: tw(16),
                decoration: BoxDecoration(color: hover ? c.surface4 : null, shape: BoxShape.circle),
                child: Icon(LucideIcons.x, size: tw(12), color: hover ? c.fg : c.fgFaint),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Find: an action in the conversation, as one line; its card and tools are in Work.
class _WorkStub extends StatelessWidget {
  const _WorkStub({required this.turn, required this.say, required this.onOpen});

  final AskTurn turn;
  final Say say;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final o = turn.outcome;
    final state = o == null
        ? say('Waiting')
        : switch (o.status) {
            OutcomeStatus.done => say('Done'),
            OutcomeStatus.partial => say('Partly done'),
            OutcomeStatus.failed => say('Failed'),
            OutcomeStatus.undone => say('Undone'),
            OutcomeStatus.cancelled => say('Cancelled'),
          };
    final pill = o == null
        ? (bg: c.accent.withValues(alpha: 0.15), fg: c.accent)
        : o.status == OutcomeStatus.done
        ? (bg: c.ready.withValues(alpha: 0.15), fg: c.ready)
        : (bg: c.surface3, fg: c.fgFaint);
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: tw(768)),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: tw(10), vertical: tw(6)),
          decoration: BoxDecoration(
            color: c.surface1,
            borderRadius: BorderRadius.circular(tw(8)),
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.wand2, size: tw(14), color: c.accent),
              SizedBox(width: tw(8)),
              Expanded(
                child: Text(
                  o?.text ?? say('Ready to check and run in Work.'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: askText(MamType.xs, color: c.fgMuted),
                ),
              ),
              SizedBox(width: tw(8)),
              Container(
                padding: EdgeInsets.symmetric(horizontal: tw(8), vertical: tw(2)),
                decoration: BoxDecoration(color: pill.bg, borderRadius: BorderRadius.circular(999)),
                child: Text(state, style: askText(MamType.xs2, color: pill.fg)),
              ),
              SizedBox(width: tw(8)),
              Semantics(
                button: true,
                child: Hover(
                  onTap: onOpen,
                  builder: (context, hover) => Text(
                    say('Open in Work'),
                    style: askText(
                      MamType.xs,
                      weight: FontWeight.w500,
                      color: c.accent,
                      decoration: hover ? TextDecoration.underline : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Work: a message that was not read as an action. With nothing to search for, the nearest
/// actions; searched, but with action words in it, the same offer above the answer.
class _NotSure extends ConsumerWidget {
  const _NotSure({required this.text, required this.say, this.searched = false, this.onSearch});

  final String text;
  final Say say;
  final bool searched;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final list = nearestActions(text, onlyNamed: searched);
    if (list.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            searched
                ? say('I searched for it. Did you mean to do one of these?')
                : say('I am not sure what to do with that. Did you mean one of these?'),
            style: askText(MamType.sm, color: c.fgMuted),
          ),
          SizedBox(height: tw(8)),
          Wrap(
            spacing: tw(6),
            runSpacing: tw(6),
            children: [
              for (final x in list)
                AskPill(
                  label: x.draft.replaceFirst('|', '').trim(),
                  height: tw(28),
                  padding: tw(12),
                  onTap: () => ref.read(composerDraftProvider.notifier).put(x.draft),
                ),
              if (onSearch != null)
                AskButton(
                  icon: LucideIcons.search,
                  label: say('Search for it instead'),
                  variant: AskVariant.ghost,
                  height: tw(28),
                  radius: 999,
                  fontSize: MamType.xs,
                  padding: EdgeInsets.symmetric(horizontal: tw(8)),
                  foreground: c.accent,
                  onPressed: onSearch,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NotUnderstood extends StatelessWidget {
  const _NotUnderstood({required this.say});

  final Say say;

  @override
  Widget build(BuildContext context) => Text(
    say(
      'I could not find anything to search for in that. Describe what is in the picture, who is in it, what is said or written, or the format. You can also act on results, like “tag these as archive”.',
    ),
    style: askText(MamType.sm, color: context.mam.fgMuted),
  );
}

/// Searching with a file: sending it (with a percentage), then matching it.
class _MediaProgressCard extends StatelessWidget {
  const _MediaProgressCard({required this.media, required this.progress});

  final AskMedia media;
  final MediaProgress? progress;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final uploading = progress == null || progress!.phase == MediaPhase.uploading;
    final percent = ((progress?.fraction ?? 0) * 100).round();
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: tw(448)),
        child: Semantics(
          liveRegion: true,
          child: Container(
            padding: EdgeInsets.all(tw(10)),
            decoration: BoxDecoration(
              color: c.surface1,
              borderRadius: BorderRadius.circular(tw(12)),
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: [
                _MediaThumb(media: media, size: tw(48)),
                SizedBox(width: tw(12)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              uploading ? l10n.askUploading : l10n.askFindingMatches,
                              style: askText(MamType.sm, color: c.fg),
                            ),
                          ),
                          if (uploading) Text('$percent%', style: askMono(MamType.xs, color: c.fgFaint)),
                        ],
                      ),
                      SizedBox(height: tw(6)),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: tw(4),
                          child: LinearProgressIndicator(
                            value: uploading ? (percent < 2 ? 0.02 : percent / 100) : null,
                            backgroundColor: c.surface3,
                            color: c.accent,
                          ),
                        ),
                      ),
                      SizedBox(height: tw(6)),
                      Text(
                        media.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: askText(MamType.xs2, color: c.fgFaint),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The small preview a request keeps of its file (a data URL), else the sound icon.
class _MediaThumb extends StatelessWidget {
  const _MediaThumb({required this.media, required this.size});

  final AskMedia media;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final thumb = media.thumb;
    Widget child = Icon(LucideIcons.music, size: tw(20), color: c.fgFaint);
    if (thumb != null && thumb.startsWith('data:')) {
      try {
        child = Image.memory(
          base64Decode(thumb.substring(thumb.indexOf(',') + 1)),
          fit: BoxFit.cover,
          width: size,
          height: size,
        );
      } catch (_) {}
    }
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.stage, borderRadius: BorderRadius.circular(tw(8))),
      child: Center(child: child),
    );
  }
}

/// The file a message searched with, as sent.
class _SentMedia extends StatelessWidget {
  const _SentMedia({required this.media});

  final AskMedia media;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return FractionallySizedBox(
      widthFactor: 0.8,
      alignment: Alignment.centerRight,
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: EdgeInsets.fromLTRB(tw(6), tw(6), tw(12), tw(6)),
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border.all(color: c.line),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(tw(16)),
              topRight: Radius.circular(tw(16)),
              bottomLeft: Radius.circular(tw(16)),
              bottomRight: const Radius.circular(10),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MediaThumb(media: media, size: tw(40)),
              SizedBox(width: tw(8)),
              Flexible(
                child: Text(
                  media.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: askText(MamType.sm, color: c.fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A restarted app no longer has the file a request searched with: ask for it once more.
class _AttachAgain extends StatelessWidget {
  const _AttachAgain({required this.media, required this.onAttach});

  final AskMedia media;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return CustomPaint(
      foregroundPainter: DashedCapsule(c.line, radius: tw(8)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tw(16), vertical: tw(12)),
        child: Wrap(
          spacing: tw(8),
          runSpacing: tw(8),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.askAttachAgainHint(media.name), style: askText(MamType.sm, color: c.fgMuted)),
            AskButton(
              icon: LucideIcons.paperclip,
              label: l10n.askAttachAgain,
              height: tw(24),
              padding: EdgeInsets.symmetric(horizontal: tw(8)),
              onPressed: onAttach,
            ),
          ],
        ),
      ),
    );
  }
}

/// Find: ways to narrow the answer, in the language of the request (acting on it is Work's).
class _Suggestions extends ConsumerWidget {
  const _Suggestions({required this.query, required this.lang, required this.say, required this.onPick});

  final AskQuery query;
  final String? lang;
  final Say say;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final tr = lang == 'tr';
    final type = query.type;
    final ideas = [
      if (query.res == null && type != MediaTab.audio && type != MediaTab.document) tr ? 'sadece 4K' : 'only 4K',
      if (query.aspect == null && (type == MediaTab.video || type == MediaTab.all))
        tr ? 'sadece dikey' : 'only vertical',
      if (query.dur == null && type != MediaTab.image) tr ? '1 dakikadan kısa' : 'shorter than 1 minute',
      if (query.created == null) tr ? 'bu yıl' : 'from this year',
      if (type == MediaTab.all) tr ? 'sadece videolar' : 'only videos',
      if (type == MediaTab.all) tr ? 'sadece fotoğraflar' : 'only photos',
    ];
    // Said or written in another language than English: the same words in English, one click away.
    final words = query.said ?? query.onScreen ?? '';
    final crossLang = words.isNotEmpty && lang != null && lang != 'en';
    final canTranslate = ref.watch(aiUsableProvider(AiKind.translator));
    final english = crossLang && canTranslate ? ref.watch(translatedProvider((words, lang!, 'en'))).value : null;
    final alsoEnglish = english != null && english.trim().toLowerCase() != words.trim().toLowerCase()
        ? (query.said != null ? 'says "${english.trim()}"' : 'text "${english.trim()}"')
        : null;
    Widget row(String label, List<Widget> items) => Wrap(
      spacing: tw(6),
      runSpacing: tw(6),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: tw(80)),
          child: Text(label, style: askText(MamType.xs, color: c.fgFaint)),
        ),
        ...items,
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (alsoEnglish != null) ...[
          row(say('In English:'), [
            AskPill(label: alsoEnglish, dashed: true, icon: LucideIcons.languages, onTap: () => onPick(alsoEnglish)),
          ]),
          SizedBox(height: tw(6)),
        ],
        if (ideas.isNotEmpty)
          row(say('Narrow it:'), [
            for (final idea in ideas.take(4)) AskPill(label: idea, dashed: true, onTap: () => onPick(idea)),
          ]),
      ],
    );
  }
}

class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.query, required this.unfiltered, required this.onRemove, required this.say});

  final AskQuery query;
  final int unfiltered;
  final ValueChanged<AskChipKey> onRemove;
  final Say say;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    const kept = {AskChipKey.person, AskChipKey.others, AskChipKey.scene, AskChipKey.said, AskChipKey.onScreen};
    final loosen = askChips(query).where((x) => !kept.contains(x.key)).toList();
    return CustomPaint(
      foregroundPainter: DashedCapsule(c.line, radius: tw(8)),
      child: Padding(
        padding: EdgeInsets.all(tw(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              say('Nothing matched all of that.'),
              style: askText(MamType.sm, weight: FontWeight.w500, color: c.fg),
            ),
            SizedBox(height: tw(8)),
            Text(
              unfiltered > 0 && loosen.isNotEmpty
                  ? say('{{n}} results came close but not with every filter. Remove one to see them:', {
                      'n': unfiltered,
                    })
                  : say('Try other words, or remove a part of the request.'),
              style: askText(MamType.sm, color: c.fgMuted),
            ),
            if (loosen.isNotEmpty) ...[
              SizedBox(height: tw(8)),
              Wrap(
                spacing: tw(6),
                runSpacing: tw(6),
                children: [
                  for (final x in loosen)
                    AskPill(
                      label: say('Without {{what}}', {'what': x.label}),
                      icon: LucideIcons.x,
                      iconColor: c.fgMuted,
                      onTap: () => onRemove(x.key),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Words of an answer

const _sourceLabel = {
  AskSource.footage: 'the same footage',
  AskSource.similar: 'look-alike pictures',
  AskSource.faces: 'faces',
  AskSource.visual: 'pictures',
  AskSource.text: 'titles, tags, metadata, transcripts and text in picture',
  AskSource.transcript: 'transcripts',
  AskSource.ocr: 'text in picture',
  AskSource.filters: 'the library',
};

/// The searches a query will run (what "Searching …" names).
List<AskSource> plannedSources(AskQuery q, AskEngines e) {
  final out = <AskSource>[
    if (q.media != null) q.media!.kind == AskMediaKind.image ? AskSource.similar : AskSource.footage,
    if (q.person != null && e.faces) AskSource.faces,
    if (q.scene.isNotEmpty && e.visual) AskSource.visual,
    if (q.scene.isNotEmpty) AskSource.text,
    if (q.said?.isNotEmpty ?? false) AskSource.transcript,
    if (q.onScreen?.isNotEmpty ?? false) AskSource.ocr,
  ];
  return out.isEmpty ? [AskSource.filters] : out;
}

String sourcesText(List<AskSource> list, Say say) => listOf(say, [
  for (final s in {...list}) say(_sourceLabel[s]!),
]);

const _noun = {
  MediaTab.all: ('{{n}} match', '{{n}} matches'),
  MediaTab.video: ('{{n}} video', '{{n}} videos'),
  MediaTab.image: ('{{n}} photo', '{{n}} photos'),
  MediaTab.audio: ('{{n}} audio file', '{{n}} audio files'),
  MediaTab.document: ('{{n}} document', '{{n}} documents'),
  MediaTab.graphics: ('{{n}} graphic', '{{n}} graphics'),
  MediaTab.caption: ('{{n}} caption file', '{{n}} caption files'),
};

/// "24 videos with Elif Yılmaz", "100+ matches found".
String summary(int n, AskQuery q, Say say) {
  final (one, many) = _noun[q.type] ?? _noun[MediaTab.all]!;
  final what = say(n == 1 ? one : many, {'n': n == 100 ? '100+' : n});
  final people = [?q.person?.name, ...?q.others?.map((p) => p.name)].where((x) => x.isNotEmpty).toList();
  return people.isNotEmpty
      ? say('{{what}} with {{person}}', {'what': what, 'person': listOf(say, people)})
      : say('{{what}} found', {'what': what});
}
