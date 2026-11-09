import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../platform/export_file.dart';
import '../../../shared/ui/ui.dart';
import '../../library/library_controller.dart';
import '../../search/search_controller.dart';
import '../script_controller.dart';

/// One timed piece of text (a spoken sentence, a line read on screen).
typedef TimedText = ({double start, double end, String text});

/// What was said, from the video's speech transcript (Whisper): the line being spoken is
/// lit, a click plays from it, Find steps through matches; copy or export it as SRT, VTT
/// or plain text. (The web shows this simulated; here it is the app's own transcript.)
class TranscriptPanel extends ConsumerStatefulWidget {
  const TranscriptPanel({super.key, required this.videoId, required this.position, required this.onSeek});

  final String videoId;
  final ValueListenable<double> position;
  final ValueChanged<double> onSeek;

  /// The speech of [annotations], in order.
  static List<TimedText> lines(List<Annotation> annotations) => [
    for (final a in annotations)
      if (a.kind == 'speech' && a.text.trim().isNotEmpty) (start: a.start, end: a.end, text: a.text.trim()),
  ];

  static String srt(List<TimedText> lines, {bool vtt = false}) {
    String stamp(double s) {
      final t = formatVttTimestamp(s);
      return vtt ? t : t.replaceAll('.', ',');
    }

    final b = StringBuffer(vtt ? 'WEBVTT\n\n' : '');
    for (final (i, l) in lines.indexed) {
      if (!vtt) b.writeln(i + 1);
      b
        ..writeln('${stamp(l.start)} --> ${stamp(l.end)}')
        ..writeln(l.text)
        ..writeln();
    }
    return b.toString();
  }

  @override
  ConsumerState<TranscriptPanel> createState() => _TranscriptPanelState();
}

class _TranscriptPanelState extends ConsumerState<TranscriptPanel> {
  final _find = TextEditingController();
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  var _follow = true;
  var _match = 0;
  int? _current;

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_moved);
  }

  @override
  void dispose() {
    widget.position.removeListener(_moved);
    _find.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<TimedText> get _lines => TranscriptPanel.lines(ref.read(videoAnalysisProvider(widget.videoId)).annotations);

  void _moved() {
    final t = widget.position.value;
    final lines = _lines;
    final i = lines.lastIndexWhere((l) => l.start <= t);
    final now = i >= 0 && t < lines[i].end + 0.5 ? i : null;
    if (now == _current) return;
    setState(() => _current = now);
    if (_follow && now != null) _reveal(now);
  }

  void _reveal(int i) {
    final ctx = _keys[i]?.currentContext;
    if (ctx != null) {
      unawaited(Scrollable.ensureVisible(ctx, alignment: 0.3, duration: MamMotion.of(context, MamMotion.slide)));
    } else if (_scroll.hasClients) {
      // Not built yet: about where it is.
      _scroll.jumpTo((i * 44.0).clamp(0, _scroll.position.maxScrollExtent));
    }
  }

  List<int> _matches(List<TimedText> lines) {
    final q = _find.text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return [
      for (final (i, l) in lines.indexed)
        if (l.text.toLowerCase().contains(q)) i,
    ];
  }

  void _step(List<int> matches, int d) {
    if (matches.isEmpty) return;
    setState(() => _match = (_match + d) % matches.length);
    _reveal(matches[_match]);
  }

  Future<void> _export(String format) async {
    final video = ref.read(libraryProvider).byId(widget.videoId);
    final lines = _lines;
    final content = switch (format) {
      'srt' => TranscriptPanel.srt(lines),
      'vtt' => TranscriptPanel.srt(lines, vtt: true),
      _ => [for (final l in lines) '[${formatClock(l.start)}] ${l.text}'].join('\n'),
    };
    final base = video == null ? 'transcript' : p.basenameWithoutExtension(video.name);
    await exportTextFile(context, '$base.transcript.$format', content);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final theme = Theme.of(context);
    final lines = TranscriptPanel.lines(ref.watch(videoAnalysisProvider(widget.videoId)).annotations);
    if (lines.isEmpty) return _Empty(text: l10n.transcriptEmpty);
    final matches = _matches(lines);
    final query = _find.text.trim().toLowerCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.sm, Gap.sm),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: isDesktopPlatform ? 30 : 38,
                  child: TextField(
                    controller: _find,
                    onChanged: (_) => setState(() => _match = 0),
                    onSubmitted: (_) => _step(matches, 1),
                    decoration: InputDecoration(
                      hintText: l10n.transcriptFind,
                      prefixIcon: Icon(LucideIcons.search, size: 15, color: c.fgFaint),
                      prefixIconConstraints: const BoxConstraints(minWidth: 30),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    ),
                  ),
                ),
              ),
              if (matches.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  l10n.transcriptMatches(_match + 1, matches.length),
                  style: MamType.mono(size: 11, color: c.fgFaint),
                ),
                MamButton.icon(icon: LucideIcons.chevronUp, tooltip: l10n.back, onPressed: () => _step(matches, -1)),
                MamButton.icon(
                  icon: LucideIcons.chevronDown,
                  tooltip: l10n.forward,
                  onPressed: () => _step(matches, 1),
                ),
              ],
              MamButton.icon(
                icon: LucideIcons.locateFixed,
                tooltip: l10n.transcriptFollow,
                active: _follow,
                onPressed: () => setState(() => _follow = !_follow),
              ),
              MamMenuButton<String>(
                tooltip: l10n.moreActions,
                icon: const Icon(LucideIcons.moreHorizontal),
                onSelected: (v) {
                  if (v == 'copy') {
                    unawaited(Clipboard.setData(ClipboardData(text: [for (final l in lines) l.text].join('\n'))));
                  } else {
                    unawaited(_export(v));
                  }
                },
                itemBuilder: (_) => [
                  NativeMenuItem(value: 'copy', icon: Icons.content_copy_rounded, label: l10n.transcriptCopyAll),
                  NativeMenu.divider,
                  for (final f in ['srt', 'vtt', 'txt'])
                    NativeMenuItem(
                      value: f,
                      icon: Icons.file_download_outlined,
                      label: l10n.transcriptExport(f.toUpperCase()),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(Gap.sm, 0, Gap.sm, Gap.xl),
            itemCount: lines.length,
            itemBuilder: (context, i) {
              final l = lines[i];
              final now = i == _current;
              final found = matches.isNotEmpty && matches[_match] == i;
              final hit = query.isNotEmpty && l.text.toLowerCase().contains(query);
              return InkWell(
                key: _keys.putIfAbsent(i, GlobalKey.new),
                borderRadius: BorderRadius.circular(MamRadius.button),
                onTap: () => widget.onSeek(l.start),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  decoration: BoxDecoration(
                    color: now ? c.hit : (found ? c.cuedBg : Colors.transparent),
                    borderRadius: BorderRadius.circular(MamRadius.button),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 56,
                        child: Text(formatClock(l.start), style: MamType.mono(size: 11, color: c.fgFaint)),
                      ),
                      Expanded(
                        child: Text(
                          l.text,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: now ? c.hitFg : c.fg,
                            fontWeight: hit ? FontWeight.w600 : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Text read in the picture (signs, captions, scoreboards …), from the scene descriptions:
/// each line with where it shows; a click plays from there.
class OnScreenPanel extends ConsumerWidget {
  const OnScreenPanel({super.key, required this.videoId, required this.onSeek});

  final String videoId;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final annotations = ref.watch(videoAnalysisProvider(videoId)).annotations;
    final found = _group(annotations, (s) => s.text);
    if (found.isEmpty) return _Empty(text: l10n.onScreenEmpty);
    return _GroupList(
      groups: found,
      icon: LucideIcons.type,
      onSeek: onSeek,
      menu: (text) => [
        NativeMenuItem(value: 'copy', icon: Icons.content_copy_rounded, label: l10n.copied),
        NativeMenuItem(value: 'search', icon: LucideIcons.search, label: l10n.onScreenSearch),
      ],
      onMenu: (text, action) {
        if (action == 'copy') {
          unawaited(Clipboard.setData(ClipboardData(text: text)));
        } else {
          final search = ref.read(librarySearchProvider.notifier)..remember(text);
          unawaited(search.search(text, scope: SearchScope.scenes));
          context.go('/search');
        }
      },
    );
  }
}

/// The people the scene descriptions mention, with every time they appear.
class PeoplePanel extends ConsumerWidget {
  const PeoplePanel({super.key, required this.videoId, required this.onSeek});

  final String videoId;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final annotations = ref.watch(videoAnalysisProvider(videoId)).annotations;
    final people = _group(annotations, (s) => s.people);
    if (people.isEmpty) return _Empty(text: l10n.peopleEmpty);
    return _GroupList(groups: people, icon: LucideIcons.user, onSeek: onSeek);
  }
}

/// The distinct values [pick] gives over the scenes, each with the time ranges it appears in.
List<(String, List<(double, double)>)> _group(List<Annotation> annotations, List<String> Function(SceneDetails) pick) {
  final byText = <String, List<(double, double)>>{};
  final display = <String, String>{};
  for (final a in annotations) {
    final scene = a.scene;
    if (scene == null) continue;
    for (final v in pick(scene)) {
      final text = v.trim();
      if (text.isEmpty) continue;
      final key = text.toLowerCase();
      display.putIfAbsent(key, () => text);
      final ranges = byText.putIfAbsent(key, () => []);
      // Back-to-back scenes count as one appearance.
      if (ranges.isNotEmpty && a.start - ranges.last.$2 < 1) {
        ranges[ranges.length - 1] = (ranges.last.$1, a.end);
      } else {
        ranges.add((a.start, a.end));
      }
    }
  }
  final out = [for (final e in byText.entries) (display[e.key]!, e.value)];
  out.sort((a, b) => a.$2.first.$1.compareTo(b.$2.first.$1));
  return out;
}

class _GroupList extends StatelessWidget {
  const _GroupList({required this.groups, required this.icon, required this.onSeek, this.menu, this.onMenu});

  final List<(String, List<(double, double)>)> groups;
  final IconData icon;
  final ValueChanged<double> onSeek;
  final List<PopupMenuEntry<String>> Function(String text)? menu;
  final void Function(String text, String action)? onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, Gap.xl),
      itemCount: groups.length,
      separatorBuilder: (_, _) => Divider(height: Gap.lg, color: c.line),
      itemBuilder: (context, i) {
        final (text, ranges) = groups[i];
        final row = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(icon, size: 14, color: c.fgFaint),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
                Text(l10n.appearances(ranges.length), style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint)),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final (start, end) in ranges)
                  InkWell(
                    borderRadius: BorderRadius.circular(MamRadius.capsule),
                    onTap: () => onSeek(start),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: c.hit, borderRadius: BorderRadius.circular(MamRadius.capsule)),
                      child: Text(
                        '${formatClock(start)}–${formatClock(end)}',
                        style: MamType.mono(size: 11, color: c.hitFg),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
        if (menu == null) return row;
        return ContextMenuRegion<String>(
          title: text,
          items: (_) => menu!(text),
          onSelected: (a) => onMenu?.call(text, a),
          child: row,
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Gap.xl),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.mam.fgFaint),
      ),
    ),
  );
}
