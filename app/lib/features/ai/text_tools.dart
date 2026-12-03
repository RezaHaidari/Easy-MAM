import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../platform/local_ai.dart';
import '../../shared/ui/feedback.dart';
import '../../shared/ui/lucide_icons.dart';
import '../../shared/ui/mam_button.dart';
import 'ai_hooks.dart';
import 'ai_run.dart';
import 'ai_ui.dart';
import 'logic/text.dart';

/// What [TextTools] gives its builder: Translate and Summarize for a list of text lines (a
/// transcript, the text read in a picture), each offered only when the on-device models are
/// already set up. Nothing is saved: the original text stays.
class TextToolsState {
  const TextToolsState({
    required this.to,
    required this.canTranslate,
    required this.translating,
    required this.translations,
    required this.done,
    required this.total,
    required this.toggleTranslate,
    required this.canSummarize,
    required this.summaryOpen,
    required this.summary,
    required this.summarizing,
    required this.toggleSummary,
  });

  /// The reader's language (base code).
  final String to;

  /// The text is in another language and the translator is ready.
  final bool canTranslate;

  /// Showing the translation.
  final bool translating;

  /// Each line's translation so far (by its text); null while the original is shown.
  final Map<String, String>? translations;

  /// Lines translated, of [total].
  final int done;
  final int total;
  final VoidCallback toggleTranslate;

  /// The text is long enough and the summarizer is ready.
  final bool canSummarize;
  final bool summaryOpen;

  /// The summary so far (null while it is being started).
  final String? summary;
  final bool summarizing;
  final VoidCallback toggleSummary;

  /// [text] as the reader sees it now (its translation when there is one).
  String show(String text) => translations?[text] ?? text;
}

/// The web's `useTextTools`: keeps the translate and summary state of [lines] and builds
/// with it; put [TextToolButtons] in the panel's toolbar and [TextToolNotes] under it, and
/// show each line through [TextToolsState.show].
///
/// ```dart
/// TextTools(
///   lines: [for (final s in transcript) s.text],
///   summaryContext: 'The transcript of a clip in a broadcast archive.',
///   minChars: 400,
///   builder: (context, tools) => Column(children: [
///     Row(children: [const Spacer(), TextToolButtons(tools: tools)]),
///     TextToolNotes(tools: tools),
///     for (final s in transcript) Text(tools.show(s.text)),
///   ]),
/// )
/// ```
class TextTools extends ConsumerStatefulWidget {
  const TextTools({
    super.key,
    required this.lines,
    required this.summaryContext,
    required this.minChars,
    this.separator = ' ',
    required this.builder,
  });

  /// The text, line by line.
  final List<String> lines;

  /// What the text is, to steer the summary (English).
  final String summaryContext;

  /// Shorter text than this has nothing to summarize.
  final int minChars;

  /// Joins the lines for detection and the summary.
  final String separator;
  final Widget Function(BuildContext context, TextToolsState tools) builder;

  @override
  ConsumerState<TextTools> createState() => _TextToolsState();
}

class _TextToolsState extends ConsumerState<TextTools> {
  // ---- translate
  bool _wanted = false;
  String _pair = '';
  Map<String, String> _done = const {};
  String? _job;
  AiAbort? _translateAbort;

  // ---- summarize
  String? _openFor;
  (String, String)? _made;
  bool _busy = false;
  AiAbort? _summaryAbort;

  List<String> _texts = const [];
  String _joined = '';
  List<String>? _from;

  @override
  void dispose() {
    _translateAbort?.abort();
    _summaryAbort?.abort();
    super.dispose();
  }

  void _measure() {
    if (identical(_from, widget.lines)) return;
    _from = widget.lines;
    _texts = widget.lines.where((x) => x.trim().isNotEmpty).toSet().toList();
    _joined = widget.lines.map((l) => l.trim()).where((l) => l.isNotEmpty).join(widget.separator);
  }

  /// Translates line by line, the visible order first; shown in small batches.
  void _translate(String job, String from, String to) {
    _translateAbort?.abort();
    final abort = _translateAbort = AiAbort();
    _job = job;
    final run = ref.read(aiRunProvider);
    final texts = _texts;
    final pair = '$from>$to';
    final found = <String, String>{};
    final todo = <(int, String)>[];
    for (final (id, text) in texts.indexed) {
      final hit = run.cachedTranslation(text, from, to);
      if (hit != null) {
        found[text] = hit;
      } else {
        todo.add((id, text));
      }
    }
    Timer? timer;
    void flush() {
      timer = null;
      if (abort.aborted || !mounted) return;
      setState(() {
        _pair = pair;
        _done = Map.of(found);
      });
    }

    timer = Timer(Duration.zero, flush);
    run
        .translateMany<int>(
          todo,
          from,
          to,
          abort: abort,
          onEach: (id, out) {
            found[texts[id]] = out;
            timer ??= Timer(const Duration(milliseconds: 150), flush);
          },
        )
        .then((_) {
          timer?.cancel();
          flush();
        })
        .catchError((Object e) {
          timer?.cancel();
          if (abort.aborted || !mounted) return;
          setState(() {
            _wanted = false;
            _job = null;
          });
          aiError(context, e, context.l10n.aiCouldNotTranslate);
        });
  }

  Future<void> _toggleSummary(bool open, String key, String to) async {
    _summaryAbort?.abort();
    if (open) {
      setState(() => _openFor = null);
      return;
    }
    final run = ref.read(aiRunProvider);
    final req = SummaryRequest(
      text: _joined,
      type: SummaryType.tldr,
      length: 'medium',
      to: to,
      context: widget.summaryContext,
    );
    setState(() => _openFor = key);
    final hit = run.cachedSummary(req);
    if (hit != null) {
      setState(() => _made = (key, hit));
      return;
    }
    final abort = _summaryAbort = AiAbort();
    final what = context.l10n.aiCouldNotSummarize;
    setState(() => _busy = true);
    try {
      final text = await run.summarize(
        req.copyWith(
          abort: abort,
          onPartial: (v) {
            if (!abort.aborted && mounted) setState(() => _made = (key, v));
          },
        ),
      );
      if (!abort.aborted && mounted) setState(() => _made = (key, text));
    } on Object catch (e) {
      if (!mounted) return;
      if (_summaryAbort == abort) setState(() => _openFor = null);
      aiError(context, e, what);
    } finally {
      if (mounted && _summaryAbort == abort) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    _measure();
    final to = ref.watch(targetLanguageProvider);
    final translator = ref.watch(aiReadyProvider(AiKind.translator));
    final from = watchDetectedLanguage(ref, _joined, enabled: translator)?.language;
    final canTranslate = translator && _texts.isNotEmpty && needsTranslation(from, to);
    final translating = _wanted && canTranslate;
    final pair = '$from>$to';
    final job = '$pair:${hashText(_joined)}';
    if (translating && _job != job) {
      _job = job;
      scheduleMicrotask(() {
        if (mounted && _job == job) _translate(job, from!, to);
      });
    } else if (!translating && _job != null) {
      _job = null;
      _translateAbort?.abort();
    }
    final translations = !translating ? null : (_pair == pair ? _done : const <String, String>{});
    final done = translations == null ? 0 : _texts.where(translations.containsKey).length;

    final canSummarize = ref.watch(aiReadyProvider(AiKind.summarizer)) && _joined.length >= widget.minChars;
    final key = '$to:${hashText(_joined)}';
    // A changed text closes its summary: it no longer says what the text says.
    final summaryOpen = canSummarize && _openFor == key;
    final tools = TextToolsState(
      to: to,
      canTranslate: canTranslate,
      translating: translating,
      translations: translations,
      done: done,
      total: _texts.length,
      toggleTranslate: () => setState(() => _wanted = !translating),
      canSummarize: canSummarize,
      summaryOpen: summaryOpen,
      summary: summaryOpen && _made?.$1 == key ? _made!.$2 : null,
      summarizing: summaryOpen && _busy,
      toggleSummary: () => unawaited(_toggleSummary(summaryOpen, key, to)),
    );
    return widget.builder(context, tools);
  }
}

/// The two toolbar buttons; each shows only when it can be used right now.
class TextToolButtons extends StatelessWidget {
  const TextToolButtons({super.key, required this.tools});
  final TextToolsState tools;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (tools.canTranslate)
          MamButton.icon(
            key: const ValueKey('text-translate'),
            icon: LucideIcons.languages,
            tooltip: tools.translating ? l10n.aiShowTheOriginal : l10n.aiTranslateInto(languageName(tools.to)),
            active: tools.translating,
            onPressed: tools.toggleTranslate,
          ),
        if (tools.canSummarize)
          MamButton.icon(
            key: const ValueKey('text-summarize'),
            icon: LucideIcons.sparkles,
            tooltip: tools.summaryOpen ? l10n.aiHideSummary : l10n.aiSummarize,
            active: tools.summaryOpen,
            onPressed: tools.toggleSummary,
          ),
      ],
    );
  }
}

/// Under the toolbar: the summary, and one line saying the text below is a translation.
class TextToolNotes extends StatelessWidget {
  const TextToolNotes({super.key, required this.tools});
  final TextToolsState tools;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final lang = languageName(tools.to);
    final band = BoxDecoration(
      color: c.surface2,
      border: Border(bottom: BorderSide(color: c.line)),
    );
    final summary = tools.summary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tools.summaryOpen)
          Container(
            key: const ValueKey('text-summary'),
            decoration: band,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: summary != null
                      ? ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 160),
                          child: SingleChildScrollView(
                            child: SelectableText.rich(
                              TextSpan(
                                children: [
                                  const WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(padding: EdgeInsetsDirectional.only(end: 4), child: AiMark()),
                                  ),
                                  TextSpan(text: summary),
                                ],
                              ),
                              style: TextStyle(fontSize: MamType.sm, height: 1.6, color: c.fg.withValues(alpha: 0.9)),
                            ),
                          ),
                        )
                      : Row(
                          children: [
                            MamSpinner(color: c.accent),
                            const SizedBox(width: 6),
                            Text(
                              l10n.aiSummarizing,
                              style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                            ),
                          ],
                        ),
                ),
                if (summary != null && !tools.summarizing)
                  MamButton.icon(
                    icon: LucideIcons.copy,
                    tooltip: l10n.aiCopySummary,
                    variant: MamButtonVariant.ghost,
                    size: MamButtonSize.sm,
                    onPressed: () => unawaited(_copy(context, summary)),
                  ),
                MamButton.icon(
                  icon: LucideIcons.x,
                  tooltip: l10n.aiHideSummary,
                  variant: MamButtonVariant.ghost,
                  size: MamButtonSize.sm,
                  onPressed: tools.toggleSummary,
                ),
              ],
            ),
          ),
        if (tools.translating)
          Container(
            key: const ValueKey('text-translated'),
            decoration: band,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                if (tools.done < tools.total) MamSpinner(color: c.accent) else const AiMark(),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    tools.done < tools.total
                        ? l10n.aiTranslatingProgress(lang, tools.done, tools.total)
                        : l10n.aiTranslatedInto(lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                  ),
                ),
                GestureDetector(
                  onTap: tools.toggleTranslate,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Text(
                      l10n.aiShowOriginal,
                      style: TextStyle(fontSize: MamType.xs, color: c.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _copy(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final copied = context.l10n.aiCopied;
    await Clipboard.setData(ClipboardData(text: text));
    messenger?.showSnackBar(SnackBar(content: Text(copied), duration: const Duration(seconds: 1)));
  }
}
