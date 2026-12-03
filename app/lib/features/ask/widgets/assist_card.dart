import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../../ai/ai_hooks.dart';
import '../../ai/ai_run.dart';
import '../../ai/ai_ui.dart' show AiMark;
import '../../../platform/local_ai.dart' show SummaryType;
import '../../ai/logic/text.dart' show bulletLines;
import '../ask_assist.dart';
import '../ask_state.dart';
import '../logic/act.dart';
import '../logic/assist.dart';
import '../logic/command.dart';
import '../logic/language.dart';
import '../logic/reply.dart';
import '../logic/run.dart';
import '../logic/topics.dart';
import 'action_card.dart' show assetTypeName, clock;
import 'ask_kit.dart';
import 'results.dart' show AskThumb;
import 'turn.dart' show CardScope;

/// Work's answers from the clips' own words (`AssistCard`): a summary, a translation, tag / title
/// / description ideas, chapters or key moments. The instant result (no model) shows at once;
/// when the on-device model is already here it writes a better one beside it. Nothing is saved
/// until Use or Add, and the notification offers Undo.
class AssistCard extends ConsumerStatefulWidget {
  const AssistCard({
    super.key,
    required this.topicId,
    required this.turn,
    required this.results,
    required this.scope,
    required this.sourceTurn,
  });

  final String topicId;
  final AskTurn turn;
  final List<AskHit> results;
  final CardScope scope;
  final String? sourceTurn;

  @override
  ConsumerState<AssistCard> createState() => _AssistCardState();
}

class _Ctx {
  const _Ctx(this.say, this.hits, this.play, this.saved, this.lang);
  final Say say;
  final List<AskHit> hits;
  final void Function(AskHit hit, double at) play;
  final void Function(String text) saved;
  final String lang;

  AskHit hitOf(ClipText c) => hits.firstWhere((h) => h.asset.id == c.asset.id);
}

class _AssistCardState extends ConsumerState<AssistCard> {
  TargetChoice? _choice;

  AskCommand get cmd => widget.turn.command!;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final a = cmd.action;
    final say = sayIn(widget.turn.lang ?? cmd.lang.name);
    final resolved = resolveTarget(
      cmd.target,
      AskScope(
        selected: widget.scope.selected,
        open: widget.scope.open == null ? null : (hit: widget.scope.open!.hit, time: widget.scope.open!.time),
        results: widget.results,
        pickedBefore: widget.turn.scope?.selected.length,
      ),
      _choice,
    );
    final hits = resolved.hits.take(maxClips).toList();
    final choices = <(TargetChoice, String)>[
      if (widget.scope.selected.isNotEmpty)
        (TargetChoice.selected, say('Selected ({{n}})', {'n': widget.scope.selected.length})),
      if (widget.scope.open != null) (TargetChoice.open, say('Open one')),
      if (widget.results.isNotEmpty) (TargetChoice.results, say('All results ({{n}})', {'n': widget.results.length})),
    ];
    rememberClipAssets(ref, [for (final h in hits) h.asset]);
    final texts = hits.isEmpty ? null : ref.watch(clipTextsProvider([for (final h in hits) h.asset.id]));
    void play(AskHit hit, double at) => ref
        .read(findSessionProvider.notifier)
        .setOpen(
          '${widget.sourceTurn ?? widget.turn.id}:${hit.asset.id}',
          hit.copyWith(at: at),
          widget.turn.query,
          time: at,
        );
    void saved(String text) => ref
        .read(askTopicsProvider.notifier)
        .setOutcome(
          widget.topicId,
          widget.turn.id,
          TurnOutcome(status: OutcomeStatus.done, text: text, ids: [for (final h in hits) '${h.asset.id}'], at: 0),
        );
    final ctx = _Ctx(say, hits, play, saved, widget.turn.lang ?? cmd.lang.name);

    Widget content;
    if (hits.isEmpty) {
      content = Text(
        say('Nothing to read. Search first, pick results, or open one.'),
        style: askText(MamType.sm, color: c.fgMuted),
      );
    } else if (texts == null || (texts.isLoading && !texts.hasValue)) {
      content = SpinLine(say('Reading what is said and written in them…'));
    } else if (texts.hasError && !texts.hasValue) {
      content = Text('${texts.error}', style: askText(MamType.sm, color: c.danger));
    } else if (!texts.requireValue.any(hasWords)) {
      content = Text(
        hits.length == 1
            ? say(
                'Nothing is said or written in {{name}} yet, so there is nothing to read. Speech to text or OCR may not have run on it.',
                {'name': hits.first.asset.name},
              )
            : say('Nothing is said or written in these yet. Speech to text or OCR may not have run on them.'),
        style: askText(MamType.sm, color: c.fgMuted),
      );
    } else {
      final clips = texts.requireValue;
      content = switch (a) {
        SummarizeAction() => _Summary(ctx: ctx, clips: clips),
        TranslateAction() => _Translation(ctx: ctx, clips: clips, action: a),
        SuggestAction(:final what) when what == SuggestWhat.tags => _TagIdeas(ctx: ctx, clips: clips),
        SuggestAction(:final what) => _WriteIdeas(ctx: ctx, clips: clips, title: what == SuggestWhat.title),
        ChaptersAction(:final key) => _Chapters(ctx: ctx, clips: clips, keyMoments: key),
        _ => const SizedBox.shrink(),
      };
    }
    final done = widget.turn.outcome != null;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: tw(768)),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.surface1,
            borderRadius: BorderRadius.circular(tw(12)),
            border: Border.all(color: c.line),
            boxShadow: const [
              BoxShadow(color: Color(0x80000000), offset: Offset(0, 6), blurRadius: 24, spreadRadius: -14),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: tw(12), vertical: tw(10)),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: tw(32),
                      height: tw(32),
                      decoration: BoxDecoration(
                        color: (done ? c.ready : c.accent).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(tw(8)),
                      ),
                      child: Icon(
                        switch (a.kind) {
                          CommandKind.summarize => LucideIcons.fileText,
                          CommandKind.translate => LucideIcons.languages,
                          CommandKind.suggest => LucideIcons.sparkles,
                          _ => LucideIcons.listTree,
                        },
                        size: tw(16),
                        color: done ? c.ready : c.accent,
                      ),
                    ),
                    SizedBox(width: tw(10)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _titleOf(say, a),
                            style: askText(MamType.sm, weight: FontWeight.w600, color: c.fg),
                          ),
                          Text(
                            hits.isEmpty
                                ? say('No results to read')
                                : hits.length == 1
                                ? hits.first.asset.name
                                : countOf(say, hits.length, [for (final h in hits) assetTypeName(h.asset)]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: askText(MamType.xs, color: c.fgFaint),
                          ),
                        ],
                      ),
                    ),
                    if (resolved.hits.length > maxClips)
                      Text(say('The first {{n}}', {'n': maxClips}), style: askText(MamType.xs2, color: c.fgFaint)),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.all(tw(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (choices.length > 1) ...[
                      Wrap(
                        spacing: tw(6),
                        runSpacing: tw(6),
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(say('For'), style: askText(MamType.xs, color: c.fgFaint)),
                          for (final (value, label) in choices)
                            AskPill(
                              label: label,
                              on: resolved.choice == value,
                              onTap: () => setState(() => _choice = value),
                            ),
                        ],
                      ),
                      SizedBox(height: tw(12)),
                    ],
                    content,
                  ],
                ),
              ),
              if (done)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: tw(12), vertical: tw(8)),
                  decoration: BoxDecoration(
                    color: c.surface2.withValues(alpha: 0.4),
                    border: Border(top: BorderSide(color: c.line)),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.checkCircle2, size: tw(14), color: c.ready),
                      SizedBox(width: tw(8)),
                      Expanded(
                        child: Text(widget.turn.outcome!.text, style: askText(MamType.xs, color: c.fgMuted)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _titleOf(Say say, CommandAction a) => switch (a) {
    SummarizeAction() => say('Summary'),
    TranslateAction(:final to) =>
      to != null ? say('Translate into {{lang}}', {'lang': languageName(to)}) : say('Translate'),
    SuggestAction(:final what) =>
      what == SuggestWhat.tags
          ? say('Tag ideas')
          : what == SuggestWhat.title
          ? say('Name ideas')
          : say('A description'),
    ChaptersAction(:final key) => key ? say('Key moments') : say('Chapters'),
    _ => '',
  };
}

/// The language a clip speaks: the detector when it is ready, else a good guess.
Future<String> _clipLanguage(AiRun ai, ClipText c) async {
  final sample = c.plain.length > 2000 ? c.plain.substring(0, 2000) : c.plain;
  try {
    final found = await ai.detectLanguage(sample);
    if (found != null) return found.language;
  } catch (_) {}
  return looksTurkish(sample) ? 'tr' : 'en';
}

Future<void> _copy(BuildContext context, String text, Say say) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(say('Copied'))));
}

/// Lines of a clip, each playable from its time.
class _Lines extends StatelessWidget {
  const _Lines({required this.ctx, required this.clip, required this.lines});

  final _Ctx ctx;
  final ClipText clip;
  final List<TimedLine> lines;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final playable = clip.said.isNotEmpty || clip.asset.kind == CloudMediaKind.video;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final l in lines)
          Padding(
            padding: EdgeInsets.only(bottom: tw(4)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (playable) ...[
                  Padding(
                    padding: EdgeInsets.only(top: tw(2)),
                    child: PlayChip(
                      label: clock(l.start),
                      semanticLabel: ctx.say('Play from {{time}}', {'time': clock(l.start)}),
                      onTap: () => ctx.play(ctx.hitOf(clip), l.start),
                    ),
                  ),
                  SizedBox(width: tw(8)),
                ],
                Expanded(
                  child: Text(l.text, style: askText(MamType.sm, color: c.fg.withValues(alpha: 0.9))),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ClipHead extends StatelessWidget {
  const _ClipHead({required this.clip});

  final ClipText clip;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Row(
      children: [
        Container(
          width: tw(40),
          height: tw(24),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: c.mediaBg, borderRadius: BorderRadius.circular(tw(4))),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(tw(4)),
            border: Border.all(color: c.line),
          ),
          child: AskThumb(asset: clip.asset, fit: BoxFit.cover, width: tw(80), iconSize: tw(12)),
        ),
        SizedBox(width: tw(8)),
        Expanded(
          child: Text(
            clip.asset.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: askText(MamType.xs, weight: FontWeight.w500, color: c.fg),
          ),
        ),
      ],
    );
  }
}

/// A one-off job of the on-device model, run once per card.
class _Job<T> {
  Future<T>? future;
  Future<T> run(Future<T> Function() make) => future ??= make();
}

// ---------------------------------------------------------------- Summary

class _Summary extends ConsumerStatefulWidget {
  const _Summary({required this.ctx, required this.clips});

  final _Ctx ctx;
  final List<ClipText> clips;

  @override
  ConsumerState<_Summary> createState() => _SummaryState();
}

class _SummaryState extends ConsumerState<_Summary> {
  final _job = _Job<String>();

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final say = widget.ctx.say;
    final ready = ref.watch(aiReadyProvider(AiKind.summarizer));
    final withWords = widget.clips.where(hasWords).toList();
    final one = withWords.length == 1 ? withWords.first : null;
    final reader = ref.watch(targetLanguageProvider);
    final ai = ref.read(aiRunProvider);
    final model = ready
        ? _job.run(
            () => ai.summarize(
              SummaryRequest(
                text: one != null
                    ? one.source
                    : withWords.map((x) => '${x.asset.name}: ${instantSummary(x, 2).text}').join('\n'),
                type: SummaryType.keyPoints,
                to: reader,
                context: one != null
                    ? 'A clip in a media archive: what is said and shown in it.'
                    : 'Several clips in a media archive, one line each.',
              ),
            ),
          )
        : null;
    final instant = one != null ? instantSummary(one, 5) : null;
    return FutureBuilder<String>(
      future: model,
      builder: (context, snap) {
        final written = snap.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ready) ...[
              Container(
                padding: EdgeInsets.all(tw(10)),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(tw(8)),
                  border: Border.all(color: c.accent.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const AiMark(),
                        SizedBox(width: tw(6)),
                        Text(
                          say('Summary'),
                          style: askText(MamType.xs2, weight: FontWeight.w500, color: c.fgMuted),
                        ),
                      ],
                    ),
                    SizedBox(height: tw(4)),
                    if (snap.connectionState != ConnectionState.done)
                      SpinLine(say('Writing on this device…'), iconSize: tw(12))
                    else if (snap.hasError)
                      Text('${snap.error}', style: askText(MamType.xs, color: c.fgFaint))
                    else
                      for (final l in bulletLines(written ?? ''))
                        Padding(
                          padding: EdgeInsets.only(left: tw(4), bottom: tw(2)),
                          child: Text('•  $l', style: askText(MamType.sm, color: c.fg.withValues(alpha: 0.9))),
                        ),
                  ],
                ),
              ),
              SizedBox(height: tw(12)),
            ],
            if (one != null && instant != null) ...[
              if (!ready && instant.text.isNotEmpty) ...[
                Text(instant.text, style: askText(MamType.sm, color: c.fg.withValues(alpha: 0.9))),
                SizedBox(height: tw(12)),
              ],
              Text(
                say('Key lines'),
                style: askText(MamType.xs2, weight: FontWeight.w500, color: c.fgFaint),
              ),
              SizedBox(height: tw(4)),
              _Lines(
                ctx: widget.ctx,
                clip: one,
                lines: [for (final m in instant.moments) TimedLine(text: m.text, start: m.start, end: m.end)],
              ),
            ] else ...[
              for (final x in withWords) ...[
                _ClipHead(clip: x),
                SizedBox(height: tw(4)),
                _Lines(
                  ctx: widget.ctx,
                  clip: x,
                  lines: [
                    for (final m in instantSummary(x, 2).moments) TimedLine(text: m.text, start: m.start, end: m.end),
                  ],
                ),
                SizedBox(height: tw(10)),
              ],
              if (widget.clips.length > withWords.length)
                Text(
                  say('{{n}} have nothing said or written yet.', {'n': widget.clips.length - withWords.length}),
                  style: askText(MamType.xs2, color: c.fgFaint),
                ),
            ],
            SizedBox(height: tw(12)),
            Wrap(
              spacing: tw(6),
              runSpacing: tw(6),
              children: [
                AskButton(
                  icon: LucideIcons.copy,
                  label: say('Copy'),
                  height: tw(24),
                  padding: EdgeInsets.symmetric(horizontal: tw(8)),
                  onPressed: () => unawaited(
                    _copy(
                      context,
                      written != null
                          ? bulletLines(written).map((l) => '• $l').join('\n')
                          : one != null
                          ? instant!.text
                          : withWords.map((x) => '${x.asset.name}: ${instantSummary(x, 2).text}').join('\n'),
                      say,
                    ),
                  ),
                ),
                if (one != null && ((instant?.text.isNotEmpty ?? false) || written != null))
                  AskButton(
                    icon: LucideIcons.check,
                    label: say('Use as description'),
                    height: tw(24),
                    padding: EdgeInsets.symmetric(horizontal: tw(8)),
                    onPressed: () {
                      final text = written != null ? bulletLines(written).join(' ') : instant!.text;
                      unawaited(writeEach(context, ref, [(asset: one.asset, name: null, description: text)]));
                      widget.ctx.saved(say('Saved as the description of {{name}}.', {'name': one.asset.name}));
                    },
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- Translation

class _Translation extends ConsumerStatefulWidget {
  const _Translation({required this.ctx, required this.clips, required this.action});

  final _Ctx ctx;
  final List<ClipText> clips;
  final TranslateAction action;

  @override
  ConsumerState<_Translation> createState() => _TranslationState();
}

class _TranslationState extends ConsumerState<_Translation> {
  final _job = _Job<({String from, List<TimedLine>? lines})>();

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final say = widget.ctx.say;
    final clip = widget.clips.where(hasWords).firstOrNull ?? widget.clips.first;
    final String to = widget.action.to ?? ref.watch(targetLanguageProvider);
    final what = widget.action.what;
    final source = switch (what) {
      TranslateWhat.title => [TimedLine(text: clip.asset.name, start: 0, end: 0)],
      TranslateWhat.description => [TimedLine(text: clip.asset.description, start: 0, end: 0)],
      TranslateWhat.ocr => clip.shown.take(300).toList(),
      TranslateWhat.transcript => clip.said.take(300).toList(),
    };
    if (!source.any((l) => l.text.trim().isNotEmpty)) {
      return Text(
        what == TranslateWhat.ocr
            ? say('No text was found in the picture.')
            : what == TranslateWhat.description
            ? say('It has no description.')
            : say('Nothing is said in it yet.'),
        style: askText(MamType.sm, color: c.fgMuted),
      );
    }
    final ai = ref.read(aiRunProvider);
    final job = _job.run(() async {
      final String from = await _clipLanguage(ai, clip);
      if (from.split('-').first == to.split('-').first) return (from: from, lines: null);
      if (source.length == 1) {
        return (
          from: from,
          lines: [TimedLine(text: await ai.translate(source.first.text, from, to), start: 0, end: 0)],
        );
      }
      final out = [for (final l in source) TimedLine(text: l.text, start: l.start, end: l.end)];
      await ai.translateMany<int>(
        [for (final (i, l) in source.indexed) (i, l.text)],
        from,
        to,
        onEach: (i, text) => out[i] = TimedLine(text: text, start: out[i].start, end: out[i].end),
      );
      return (from: from, lines: out);
    });
    return FutureBuilder(
      future: job,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return SpinLine(say('Translating into {{lang}} on this device…', {'lang': languageName(to)}));
        }
        if (snap.hasError) return Text('${snap.error}', style: askText(MamType.sm, color: c.fgMuted));
        final data = snap.requireData;
        final lines = data.lines;
        if (lines == null) {
          return Text(
            say('It is already in {{lang}}.', {'lang': languageName(to)}),
            style: askText(MamType.sm, color: c.fgMuted),
          );
        }
        final timed = what == TranslateWhat.transcript || what == TranslateWhat.ocr;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const AiMark(),
                SizedBox(width: tw(6)),
                Text(
                  say('{{from}} → {{to}}', {'from': languageName(data.from), 'to': languageName(to)}),
                  style: askText(MamType.xs2, color: c.fgFaint),
                ),
              ],
            ),
            SizedBox(height: tw(8)),
            if (widget.clips.length > 1) ...[_ClipHead(clip: clip), SizedBox(height: tw(8))],
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: tw(288)),
              child: SingleChildScrollView(
                child: timed
                    ? _Lines(ctx: widget.ctx, clip: clip, lines: lines)
                    : Text(lines.first.text, style: askText(MamType.sm, color: c.fg.withValues(alpha: 0.9))),
              ),
            ),
            SizedBox(height: tw(8)),
            Wrap(
              spacing: tw(6),
              runSpacing: tw(6),
              children: [
                AskButton(
                  icon: LucideIcons.copy,
                  label: say('Copy'),
                  height: tw(24),
                  padding: EdgeInsets.symmetric(horizontal: tw(8)),
                  onPressed: () => unawaited(
                    _copy(context, lines.map((l) => timed ? '${clock(l.start)}  ${l.text}' : l.text).join('\n'), say),
                  ),
                ),
                if (what == TranslateWhat.title || what == TranslateWhat.description)
                  AskButton(
                    icon: LucideIcons.check,
                    label: what == TranslateWhat.title ? say('Use as name') : say('Use as description'),
                    height: tw(24),
                    padding: EdgeInsets.symmetric(horizontal: tw(8)),
                    onPressed: () {
                      final text = lines.first.text;
                      unawaited(
                        writeEach(context, ref, [
                          (
                            asset: clip.asset,
                            name: what == TranslateWhat.title ? text : null,
                            description: what == TranslateWhat.description ? text : null,
                          ),
                        ]),
                      );
                      widget.ctx.saved(
                        what == TranslateWhat.title
                            ? say('Renamed to the translation.')
                            : say('Saved the translated description.'),
                      );
                    },
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- Tag ideas

class _TagIdeas extends ConsumerStatefulWidget {
  const _TagIdeas({required this.ctx, required this.clips});

  final _Ctx ctx;
  final List<ClipText> clips;

  @override
  ConsumerState<_TagIdeas> createState() => _TagIdeasState();
}

class _TagIdeasState extends ConsumerState<_TagIdeas> {
  final _job = _Job<Map<int, List<String>>>();

  /// Every idea starts chosen; a click leaves it out.
  final _off = <String>{};

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final say = widget.ctx.say;
    final ready = ref.watch(aiReadyProvider(AiKind.model));
    final withWords = widget.clips.where(hasWords).toList();
    final ai = ref.read(aiRunProvider);
    final model = ready
        ? _job.run(
            () async => {
              for (final x in withWords.take(6))
                x.asset.id: await ai
                    .suggestTags(x.source, from: await _clipLanguage(ai, x), existing: x.tags)
                    .catchError((Object _) => <String>[]),
            },
          )
        : null;
    return FutureBuilder(
      future: model,
      builder: (context, snap) {
        final fromModel = snap.data ?? const <int, List<String>>{};
        List<String> ideas(ClipText x) {
          final have = {for (final t in x.tags) t.toLowerCase()};
          final ai = [
            for (final t in fromModel[x.asset.id] ?? const <String>[])
              if (!have.contains(t.toLowerCase())) t,
          ];
          final out = <String, String>{};
          for (final t in [...ai, ...instantTags(x)]) {
            out.putIfAbsent(t.toLowerCase(), () => t);
          }
          return out.values.take(10).toList();
        }

        String key(ClipText x, String tag) => '${x.asset.id}:${tag.toLowerCase()}';
        final chosen = [
          for (final x in withWords)
            (
              asset: x.asset,
              tags: [
                for (final t in ideas(x))
                  if (!_off.contains(key(x, t))) t,
              ],
            ),
        ];
        final count = chosen.fold<int>(0, (n, x) => n + x.tags.length);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ready && snap.connectionState != ConnectionState.done) ...[
              SpinLine(say('Finding more on this device…'), size: MamType.xs2, iconSize: tw(12)),
              SizedBox(height: tw(12)),
            ],
            for (final x in withWords) ...[
              if (withWords.length > 1) ...[_ClipHead(clip: x), SizedBox(height: tw(6))],
              if (ideas(x).isEmpty)
                Text(say('No new tags found in its words.'), style: askText(MamType.xs, color: c.fgFaint))
              else
                Wrap(
                  spacing: tw(4),
                  runSpacing: tw(4),
                  children: [
                    for (final t in ideas(x))
                      AskPill(
                        label: '#$t',
                        on: !_off.contains(key(x, t)),
                        strike: _off.contains(key(x, t)),
                        trailing: (fromModel[x.asset.id] ?? const []).contains(t)
                            ? Padding(
                                padding: EdgeInsets.only(left: tw(4)),
                                child: Icon(LucideIcons.sparkles, size: tw(10), color: c.accent),
                              )
                            : null,
                        onTap: () => setState(() {
                          if (!_off.remove(key(x, t))) _off.add(key(x, t));
                        }),
                      ),
                  ],
                ),
              SizedBox(height: tw(12)),
            ],
            Wrap(
              spacing: tw(6),
              runSpacing: tw(6),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AskButton(
                  icon: LucideIcons.tag,
                  label: count == 1 ? say('Add 1 tag') : say('Add {{n}} tags', {'n': count}),
                  variant: AskVariant.primary,
                  height: tw(24),
                  padding: EdgeInsets.symmetric(horizontal: tw(8)),
                  onPressed: count == 0
                      ? null
                      : () {
                          unawaited(addTagsEach(context, ref, chosen));
                          widget.ctx.saved(
                            count == 1
                                ? say('Added 1 tag.')
                                : say('Added {{n}} tags. The notification has Undo.', {'n': count}),
                          );
                        },
                ),
                Text(say('Click a tag to leave it out.'), style: askText(MamType.xs2, color: c.fgFaint)),
              ],
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- Titles and descriptions

class _WriteIdeas extends ConsumerStatefulWidget {
  const _WriteIdeas({required this.ctx, required this.clips, required this.title});

  final _Ctx ctx;
  final List<ClipText> clips;
  final bool title;

  @override
  ConsumerState<_WriteIdeas> createState() => _WriteIdeasState();
}

class _WriteIdeasState extends ConsumerState<_WriteIdeas> {
  final _job = _Job<Map<int, List<String>>>();
  final _picked = <int, String>{};

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final say = widget.ctx.say;
    final title = widget.title;
    final ready = ref.watch(aiReadyProvider(title ? AiKind.model : AiKind.summarizer));
    final withWords = widget.clips.where(hasWords).take(8).toList();
    final ai = ref.read(aiRunProvider);
    final model = ready
        ? _job.run(
            () async => {
              for (final x in withWords)
                x.asset.id: await () async {
                  final from = await _clipLanguage(ai, x);
                  try {
                    return title
                        ? await ai.suggestTitles(x.source, from: from, useModel: true)
                        : [await ai.suggestDescription(x.source, from: from)].where((s) => s.isNotEmpty).toList();
                  } catch (_) {
                    return <String>[];
                  }
                }(),
            },
          )
        : null;
    return FutureBuilder(
      future: model,
      builder: (context, snap) {
        final fromModel = snap.data ?? const <int, List<String>>{};
        List<String> options(ClipText x) => {
          ...?fromModel[x.asset.id],
          ...(title ? instantTitles(x) : [instantDescription(x)]),
        }.where((s) => s.isNotEmpty).toList();
        String choice(ClipText x) => _picked[x.asset.id] ?? options(x).firstOrNull ?? '';
        final list = [
          for (final x in withWords)
            if (choice(x).isNotEmpty) (asset: x.asset, value: choice(x)),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ready && snap.connectionState != ConnectionState.done) ...[
              SpinLine(say('Writing more on this device…'), size: MamType.xs2, iconSize: tw(12)),
              SizedBox(height: tw(12)),
            ],
            for (final x in withWords) ...[
              if (withWords.length > 1) ...[_ClipHead(clip: x), SizedBox(height: tw(6))],
              for (final o in options(x))
                Padding(
                  padding: EdgeInsets.only(bottom: tw(4)),
                  child: Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: choice(x) == o,
                    child: Hover(
                      onTap: () => setState(() => _picked[x.asset.id] = o),
                      builder: (context, hover) {
                        final on = choice(x) == o;
                        return Container(
                          padding: EdgeInsets.symmetric(horizontal: tw(10), vertical: tw(6)),
                          decoration: BoxDecoration(
                            color: on ? c.accent.withValues(alpha: 0.06) : null,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: on ? c.accent.withValues(alpha: 0.5) : (hover ? c.lineStrong : c.line),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(top: tw(3)),
                                child: Icon(
                                  on ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                                  size: tw(14),
                                  color: on ? c.accent : c.fgFaint,
                                ),
                              ),
                              SizedBox(width: tw(8)),
                              Expanded(
                                child: Text(o, style: askText(MamType.sm, color: c.fg)),
                              ),
                              if ((fromModel[x.asset.id] ?? const []).contains(o)) ...[
                                SizedBox(width: tw(6)),
                                const AiMark(),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              SizedBox(height: tw(8)),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: AskButton(
                icon: LucideIcons.check,
                label: title
                    ? (list.length == 1 ? say('Use as name') : say('Use these names'))
                    : (list.length == 1 ? say('Use as description') : say('Use these descriptions')),
                variant: AskVariant.primary,
                height: tw(24),
                padding: EdgeInsets.symmetric(horizontal: tw(8)),
                onPressed: list.isEmpty
                    ? null
                    : () {
                        unawaited(
                          writeEach(context, ref, [
                            for (final x in list)
                              (asset: x.asset, name: title ? x.value : null, description: title ? null : x.value),
                          ]),
                        );
                        widget.ctx.saved(
                          title
                              ? (list.length == 1
                                    ? say('Renamed {{name}}.', {'name': list.first.asset.name})
                                    : say('Renamed {{n}} assets.', {'n': list.length}))
                              : say('Saved the description on {{n}}.', {'n': list.length}),
                        );
                      },
              ),
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- Chapters and key moments

class _Chapters extends ConsumerStatefulWidget {
  const _Chapters({required this.ctx, required this.clips, required this.keyMoments});

  final _Ctx ctx;
  final List<ClipText> clips;
  final bool keyMoments;

  @override
  ConsumerState<_Chapters> createState() => _ChaptersState();
}

class _ChaptersState extends ConsumerState<_Chapters> {
  final _off = <String>{};

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final say = widget.ctx.say;
    final timed = widget.clips
        .where(
          (x) => (x.asset.kind == CloudMediaKind.video || x.asset.kind == CloudMediaKind.audio) && x.lines.length >= 3,
        )
        .take(10)
        .toList();
    if (timed.isEmpty) {
      return Text(
        say('Markers need a video or sound with speech or text in it.'),
        style: askText(MamType.sm, color: c.fgMuted),
      );
    }
    String key(ClipText x, TimedLine p) => '${x.asset.id}:${p.start}';
    final points = [for (final x in timed) (clip: x, points: chapterPoints(x, widget.keyMoments))];
    final chosen = [
      for (final x in points)
        (
          asset: x.clip.asset,
          points: [
            for (final p in x.points)
              if (!_off.contains(key(x.clip, p))) p,
          ],
        ),
    ];
    final count = chosen.fold<int>(0, (n, x) => n + x.points.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final x in points) ...[
          if (timed.length > 1) ...[_ClipHead(clip: x.clip), SizedBox(height: tw(4))],
          for (final p in x.points)
            Padding(
              padding: EdgeInsets.only(bottom: tw(4)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: tw(3)),
                    child: Semantics(
                      checked: !_off.contains(key(x.clip, p)),
                      child: Hover(
                        onTap: () => setState(() {
                          if (!_off.remove(key(x.clip, p))) _off.add(key(x.clip, p));
                        }),
                        builder: (context, _) {
                          final on = !_off.contains(key(x.clip, p));
                          return Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: on ? c.accent : c.controlBg,
                              borderRadius: BorderRadius.circular(tw(4)),
                              boxShadow: c.controlEdge,
                            ),
                            child: on ? const Icon(LucideIcons.check, size: 11, color: Colors.white) : null,
                          );
                        },
                      ),
                    ),
                  ),
                  SizedBox(width: tw(8)),
                  Padding(
                    padding: EdgeInsets.only(top: tw(2)),
                    child: PlayChip(
                      label: clock(p.start),
                      onTap: () => widget.ctx.play(widget.ctx.hitOf(x.clip), p.start),
                    ),
                  ),
                  SizedBox(width: tw(8)),
                  Expanded(
                    child: Text(p.text, style: askText(MamType.sm, color: c.fg.withValues(alpha: 0.9))),
                  ),
                ],
              ),
            ),
          SizedBox(height: tw(8)),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: AskButton(
            icon: LucideIcons.listTree,
            label: count == 1 ? say('Add 1 marker') : say('Add {{n}} markers', {'n': count}),
            variant: AskVariant.primary,
            height: tw(24),
            padding: EdgeInsets.symmetric(horizontal: tw(8)),
            onPressed: count == 0
                ? null
                : () {
                    unawaited(addMarkersEach(context, ref, chosen));
                    widget.ctx.saved(say('Added {{n}} markers. The notification has Undo.', {'n': count}));
                  },
          ),
        ),
      ],
    );
  }
}
