import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_ask.dart';
import '../../data/cloud/cloud_models.dart';
import '../../platform/local_ai.dart';
import '../../shared/ui/feedback.dart';
import '../../shared/ui/lucide_icons.dart';
import 'ai_hooks.dart';
import 'ai_run.dart';
import 'ai_ui.dart';
import 'clip_source.dart';
import 'logic/extract.dart';

const _minChars = 400;

/// "About this clip": its key lines (what it says that matters, found at once from the
/// transcript, each playable through [onPlay]), and, when the on-device language model is
/// already set up, a short written summary in the reader's language on request. Nothing
/// shows for a clip with too little speech.
class AboutClip extends ConsumerStatefulWidget {
  const AboutClip({super.key, required this.asset, this.fps = 25, this.onPlay});

  final CloudAsset asset;
  final double fps;

  /// Plays from a moment (seconds); without it the times are plain text.
  final ValueChanged<double>? onPlay;

  @override
  ConsumerState<AboutClip> createState() => _AboutClipState();
}

class _AboutClipState extends ConsumerState<AboutClip> {
  (String, String)? _made;
  bool _busy = false;
  AiAbort? _abort;
  List<AskTranscriptLine>? _seen;
  List<Line> _moments = const [];

  /// The key moments of [segments] (worked out again only when they change).
  List<Line> _keyMoments(List<AskTranscriptLine> segments) {
    if (!identical(segments, _seen)) {
      _seen = segments;
      _moments = keyMoments([for (final s in segments) TimedLine(text: s.text, start: s.start, end: s.end)], 2);
    }
    return _moments;
  }

  @override
  void dispose() {
    _abort?.abort();
    super.dispose();
  }

  Future<void> _write(SummaryRequest req, String key) async {
    _abort?.abort();
    final abort = _abort = AiAbort();
    final what = context.l10n.aiCouldNotSummarize;
    setState(() => _busy = true);
    try {
      await ref
          .read(aiRunProvider)
          .summarize(
            req.copyWith(
              abort: abort,
              onPartial: (v) {
                if (mounted) setState(() => _made = (key, v));
              },
            ),
          );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _made = null);
      aiError(context, e, what);
    } finally {
      if (mounted && _abort == abort) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final asset = widget.asset;
    final canWrite = ref.watch(aiReadyProvider(AiKind.summarizer));
    final hearable = clipHearable(ref, asset);
    final segments = hearable
        ? ref.watch(clipTranscriptProvider(asset.id)).value ?? const <AskTranscriptLine>[]
        : const <AskTranscriptLine>[];
    final to = ref.watch(targetLanguageProvider);
    final text = segments.map((s) => s.text.trim()).join(' ');
    final moments = _keyMoments(segments);
    if (text.length < _minChars || moments.isEmpty) return const SizedBox.shrink();
    final req = SummaryRequest(
      text: text,
      type: SummaryType.tldr,
      length: 'short',
      to: to,
      context: 'The transcript of a clip in a broadcast archive.',
    );
    final key = '${asset.id}:$to:${text.length}';
    final summary = _made?.$1 == key ? _made!.$2 : (canWrite ? ref.read(aiRunProvider).cachedSummary(req) : null);
    final small = TextStyle(fontSize: MamType.xs, color: c.accent);
    return Semantics(
      container: true,
      label: l10n.aiAboutClip,
      child: Column(
        key: const ValueKey('about-clip'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(l10n.aiAboutClip, style: MamType.label(context)),
          ),
          if (summary != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text.rich(
                key: const ValueKey('about-clip-summary'),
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
          for (final m in moments)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.onPlay case final play?)
                    _Link(
                      label: l10n.aiPlayFrom(timecode(m.start, widget.fps)),
                      onTap: () => play(m.start),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.play, size: 10, color: c.accent),
                          const SizedBox(width: 2),
                          Text(timecode(m.start, widget.fps), style: MamType.mono(color: c.accent)),
                        ],
                      ),
                    )
                  else
                    Text(timecode(m.start, widget.fps), style: MamType.mono(color: c.fgFaint)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Tooltip(
                      message: m.text,
                      waitDuration: MamMotion.tooltip,
                      child: Text(
                        '“${m.text}”',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: usesDesktopSizes ? 13 : 14, color: c.fgMuted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (canWrite && summary == null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _Link(
                key: const ValueKey('about-clip-run'),
                onTap: _busy ? null : () => unawaited(_write(req, key)),
                child: Opacity(
                  opacity: _busy ? 0.7 : 1,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_busy)
                        MamSpinner(size: 14, color: c.accent)
                      else
                        Icon(LucideIcons.sparkles, size: 14, color: c.accent),
                      const SizedBox(width: 4),
                      Text(l10n.aiWriteShortSummary, style: small),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// An accent text link (underlined while hovered).
class _Link extends StatefulWidget {
  const _Link({super.key, required this.child, this.onTap, this.label});
  final Widget child;
  final VoidCallback? onTap;
  final String? label;

  @override
  State<_Link> createState() => _LinkState();
}

class _LinkState extends State<_Link> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    child: MouseRegion(
      cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: DefaultTextStyle.merge(
          style: TextStyle(decoration: _hover && widget.onTap != null ? TextDecoration.underline : null),
          child: widget.child,
        ),
      ),
    ),
  );
}
