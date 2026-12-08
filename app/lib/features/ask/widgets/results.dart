import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/lucide_glyph.dart';
import '../../../shared/ui/ui.dart';
import '../../../shared/ui/results/result_asset.dart' show kindMeta;
import '../../cloud/cloud_account.dart';
import '../../cloud/cloud_results.dart' show cloudResult;
import '../ask_state.dart';
import '../logic/query.dart';
import '../logic/reply.dart';
import '../logic/run.dart';
import '../logic/session.dart';
import 'ask_kit.dart';
import 'person_avatar.dart';

/// "1:05", "1:02:03" from milliseconds; "" for none (`shortDuration`).
String shortDuration(num ms) {
  if (!ms.isFinite || ms <= 0) return '';
  final total = (ms / 1000).round();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String pad(int n) => '$n'.padLeft(2, '0');
  return h > 0 ? '$h:${pad(m)}:${pad(s)}' : '$m:${pad(s)}';
}

/// A moment as the answers show it ("0:00" at the start).
String clockAt(double s) {
  final text = shortDuration((s < 0 ? 0 : s) * 1000);
  return text.isEmpty ? (s <= 0 ? '0:00' : shortDuration(1)) : text;
}

/// "1080p · 25 fps", "4K", else the type.
String technical(CloudAsset a) {
  if (a.width > 0 && a.height > 0) {
    final res = a.height >= 2160 ? '4K' : '${a.height}p';
    final fps = (a.fps * 100).round() / 100;
    final fpsText = fps == fps.roundToDouble() ? '${fps.toInt()}' : '$fps';
    // The server's own frame rate (the app's asset model assumes 25 when it has none).
    final known = a.raw['fps'] is num && (a.raw['fps'] as num) > 0;
    return known ? '$res · $fpsText fps' : res;
  }
  return assetType(a);
}

/// The server's type of an asset ("Video", "Image", "Audio", "Document" …).
String assetType(CloudAsset a) {
  final t = a.raw['type'];
  if (t is String && t.isNotEmpty) return t;
  return switch (a.kind) {
    CloudMediaKind.video => 'Video',
    CloudMediaKind.image => 'Image',
    CloudMediaKind.audio => 'Audio',
    CloudMediaKind.other => 'Document',
  };
}

/// Findings, named the way an archivist reads them, with their icons.
({String title, Widget icon}) evidenceLook(EvidenceKind kind, {double size = 14, Color? color}) => switch (kind) {
  EvidenceKind.footage => (title: 'Same footage', icon: Icon(LucideIcons.clapperboard, size: size, color: color)),
  EvidenceKind.similar => (
    title: 'Looks like your file',
    icon: LucideIcon(LucideGlyph.images, size: size, color: color),
  ),
  EvidenceKind.person => (title: 'People', icon: Icon(LucideIcons.user, size: size, color: color)),
  EvidenceKind.visual => (title: 'Visual match', icon: Icon(LucideIcons.eye, size: size, color: color)),
  EvidenceKind.transcript => (title: 'Transcript', icon: Icon(LucideIcons.messageSquare, size: size, color: color)),
  EvidenceKind.ocr => (title: 'Text in picture', icon: Icon(LucideIcons.scanLine, size: size, color: color)),
  EvidenceKind.title => (title: 'Title', icon: Icon(LucideIcons.heading, size: size, color: color)),
  EvidenceKind.description => (title: 'Description', icon: Icon(LucideIcons.alignLeft, size: size, color: color)),
  EvidenceKind.tag => (title: 'Tags', icon: Icon(LucideIcons.tag, size: size, color: color)),
  EvidenceKind.marker => (title: 'Markers', icon: Icon(LucideIcons.flag, size: size, color: color)),
  EvidenceKind.metadata => (title: 'Metadata', icon: Icon(LucideIcons.database, size: size, color: color)),
};

/// The order findings are told in.
const evidenceOrder = [
  EvidenceKind.footage,
  EvidenceKind.similar,
  EvidenceKind.person,
  EvidenceKind.visual,
  EvidenceKind.transcript,
  EvidenceKind.ocr,
  EvidenceKind.marker,
  EvidenceKind.tag,
  EvidenceKind.title,
  EvidenceKind.description,
  EvidenceKind.metadata,
];

/// "Strong match" from 0.8, "Good match" from 0.6, else "Possible match".
String strength(double? score) => (score ?? 0) >= 0.8
    ? 'Strong match'
    : (score ?? 0) >= 0.6
    ? 'Good match'
    : 'Possible match';

/// The same finding at several moments: one row with each moment.
class MergedEvidence {
  MergedEvidence(this.kind, this.text, this.score, this.times);
  final EvidenceKind kind;
  final String text;
  double? score;
  final List<double> times;
}

List<MergedEvidence> mergeEvidence(Iterable<Evidence> items) {
  final rows = <MergedEvidence>[];
  for (final e in items) {
    final row = rows.where((r) => r.text == e.text).firstOrNull;
    if (row != null) {
      if (e.at != null && !row.times.contains(e.at)) row.times.add(e.at!);
      row.score = [row.score ?? 0, e.score ?? 0].reduce((a, b) => a > b ? a : b);
    } else {
      rows.add(MergedEvidence(e.kind, e.text, e.score, [?e.at]));
    }
  }
  for (final r in rows) {
    r.times.sort();
  }
  return rows;
}

/// The finding a tile shows on hover: a quote when there is one.
({EvidenceKind kind, String text})? headline(AskHit hit) {
  for (final k in evidenceOrder) {
    final e = hit.evidence.where((x) => x.kind == k).firstOrNull;
    if (e == null || e.kind == EvidenceKind.visual || e.kind == EvidenceKind.title) continue;
    return (
      kind: e.kind,
      text: e.kind == EvidenceKind.transcript || e.kind == EvidenceKind.ocr ? '“${e.text}”' : e.text,
    );
  }
  return null;
}

/// The words searched for, marked in a quote (`<mark class="bg-accent/25">`).
class Highlight extends StatelessWidget {
  const Highlight({super.key, required this.text, required this.words, required this.style});

  final String text;
  final List<String> words;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Text.rich(
      TextSpan(style: style, children: highlightSpans(text, words, c.accent.withValues(alpha: 0.25), c.fg)),
    );
  }
}

/// [text] in pieces, the folded [words] found in it marked.
List<InlineSpan> highlightSpans(String text, List<String> words, Color mark, Color fg) {
  if (words.isEmpty) return [TextSpan(text: text)];
  final folded = fold(text);
  final marks = <(int, int)>[];
  for (final w in words) {
    final f = fold(w);
    if (f.isEmpty) continue;
    for (var i = folded.indexOf(f); i >= 0; i = folded.indexOf(f, i + f.length)) {
      marks.add((i, i + f.length));
    }
  }
  if (marks.isEmpty || folded.length != text.length) return [TextSpan(text: text)];
  marks.sort((a, b) => a.$1.compareTo(b.$1));
  final out = <InlineSpan>[];
  var at = 0;
  for (final (from, to) in marks) {
    if (from < at) continue;
    out
      ..add(TextSpan(text: text.substring(at, from)))
      ..add(
        TextSpan(
          text: text.substring(from, to),
          style: TextStyle(backgroundColor: mark, color: fg),
        ),
      );
    at = to;
  }
  out.add(TextSpan(text: text.substring(at)));
  return out;
}

/// A checkbox on a result, to pick it for an action (shown on hover, and while picking).
class PickBox extends StatelessWidget {
  const PickBox({super.key, required this.checked, required this.onChange, required this.say, this.visible = false});

  final bool checked;
  final VoidCallback onChange;
  final Say say;

  /// Shown without hovering (results are being picked, or the tile is hovered).
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      checked: checked,
      label: checked ? say('Unselect') : say('Select'),
      button: true,
      child: Hover(
        onTap: onChange,
        builder: (context, hover) => AnimatedOpacity(
          duration: MamMotion.of(context, MamMotion.fast),
          opacity: checked || visible || hover ? 1 : 0,
          child: Container(
            width: tw(20),
            height: tw(20),
            decoration: BoxDecoration(
              color: checked ? c.accent : Colors.black.withValues(alpha: hover ? 0.6 : 0.45),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: checked ? c.accent : Colors.white.withValues(alpha: 0.7)),
              boxShadow: const [BoxShadow(color: Color(0x1A000000), offset: Offset(0, 1), blurRadius: 2)],
            ),
            child: checked ? Icon(LucideIcons.check, size: tw(14), color: Colors.white, weight: 700) : null,
          ),
        ),
      ),
    );
  }
}

/// The asset actions a tile's context menu ends with (the web's `useAssetActions().menu`).
typedef AssetMenu = List<MamMenuEntry> Function(CloudAsset asset);

/// A result in the grid (`Tile`): the picture with the first finding's badge, the duration, the
/// quote on hover, the name and its format; a checkbox to pick it.
class AskTile extends StatelessWidget {
  const AskTile({
    super.key,
    required this.hit,
    required this.active,
    required this.picked,
    required this.picking,
    required this.onPick,
    required this.onSelect,
    required this.onOpen,
    required this.menu,
    required this.say,
    this.compact = false,
  });

  final AskHit hit;
  final bool active;
  final bool picked;
  final bool picking;
  final bool compact;
  final VoidCallback onPick;
  final VoidCallback onSelect;

  /// Opens the asset (a double click in Find), at [AskHit.at].
  final VoidCallback onOpen;
  final AssetMenu menu;
  final Say say;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final a = hit.asset;
    final first = evidenceOrder.where((k) => hit.evidence.any((e) => e.kind == k)).firstOrNull;
    final line = headline(hit);
    final duration = shortDuration(a.durationSec * 1000);
    final face = first == EvidenceKind.person ? _firstFace(a) : null;
    final personName = first == EvidenceKind.person
        ? hit.evidence.firstWhere((e) => e.kind == EvidenceKind.person).text
        : null;
    List<MamMenuEntry> items() => [
      MamMenuItem(label: l10n.askWhyItMatched, icon: LucideIcons.sparkles, onSelect: onSelect),
      MamMenuItem(label: picked ? l10n.askUnselect : l10n.askSelect, icon: LucideIcons.checkSquare, onSelect: onPick),
      if (hit.at != null)
        MamMenuItem(label: l10n.askPlayFrom(clockAt(hit.at!)), icon: LucideIcons.play, onSelect: onOpen),
      const MamMenuSeparator(),
      ...menu(a),
    ];
    final tile = MamContextMenu(
      items: items,
      child: Hover(
        cursor: SystemMouseCursors.basic,
        onTap: () {
          // While results are picked a click picks (as in a photo library); ⌘/Ctrl/Shift-click always does.
          final keys = HardwareKeyboard.instance;
          if (picking || keys.isMetaPressed || keys.isControlPressed || keys.isShiftPressed) {
            onPick();
          } else {
            onSelect();
          }
        },
        // Work: a double click shows it up close; Find: it opens.
        onDoubleTap: compact ? onSelect : onOpen,
        builder: (context, hover) => Semantics(
          button: true,
          selected: active,
          label: a.name,
          child: Tooltip(
            message: a.name,
            waitDuration: const Duration(milliseconds: 800),
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: c.mediaBg, borderRadius: BorderRadius.circular(6)),
                        foregroundDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: picked || active || hover ? c.accent : c.line,
                            width: picked || active ? 2 : 1,
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AskThumb(asset: a, fit: BoxFit.cover, width: tw(320), iconSize: tw(24)),
                            if (picked) ColoredBox(color: c.accent.withValues(alpha: 0.15)),
                            if (first != null)
                              Positioned(
                                left: tw(6),
                                top: tw(6),
                                right: tw(32),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: _Badge(
                                    icon: face != null
                                        ? FaceImage(url: face, size: 16, fallback: personName)
                                        : evidenceLook(first, size: tw(12), color: Colors.white).icon,
                                    text: personName ?? say(evidenceLook(first).title),
                                  ),
                                ),
                              ),
                            if (duration.isNotEmpty)
                              Positioned(
                                right: tw(6),
                                bottom: tw(6),
                                child: AnimatedOpacity(
                                  duration: MamMotion.of(context, MamMotion.fast),
                                  opacity: hover ? 0 : 1,
                                  child: Container(
                                    padding: EdgeInsets.symmetric(horizontal: tw(4)),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(duration, style: askMono(MamType.xs2, color: Colors.white)),
                                  ),
                                ),
                              ),
                            if (line != null)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: AnimatedOpacity(
                                  duration: MamMotion.of(context, MamMotion.fast),
                                  opacity: hover ? 1 : 0,
                                  child: Container(
                                    padding: EdgeInsets.fromLTRB(tw(8), tw(20), tw(8), tw(6)),
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                        colors: [Color(0xD9000000), Color(0x99000000), Color(0x00000000)],
                                      ),
                                    ),
                                    child: Text(
                                      line.text,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: askText(MamType.xs2, color: Colors.white, height: 1.375),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: tw(6)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: tw(2)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: askText(MamType.xs, weight: FontWeight.w500, color: c.fg),
                          ),
                          if (!compact)
                            Text(
                              technical(a),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: askText(MamType.xs2, color: c.fgFaint),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                Positioned(
                  right: tw(6),
                  top: tw(6),
                  child: PickBox(checked: picked, onChange: onPick, say: say, visible: picking || hover),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return _TileFocus(onActivate: onSelect, child: tile);
  }

  static String? _firstFace(CloudAsset a) {
    final list = a.raw['faceMatches'];
    if (list is! List || list.isEmpty) return null;
    final first = list.first;
    if (first is! Map) return null;
    final url = first['thumbnailUrl'] ?? first['thumbnail_url'];
    return url is String && url.isNotEmpty ? url : null;
  }
}

/// A finding's badge over the picture (`h-5 rounded-full bg-black/65 px-1.5 text-2xs text-white`).
class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.text});

  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    height: tw(20),
    padding: EdgeInsets.symmetric(horizontal: tw(6)),
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        SizedBox(width: tw(4)),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: askText(MamType.xs2, weight: FontWeight.w500, color: Colors.white, height: 1.2),
          ),
        ),
      ],
    ),
  );
}

/// A result tile the keyboard can reach: a ring while it has the focus, and Space or Enter
/// shows it up close ([onActivate]).
class _TileFocus extends StatefulWidget {
  const _TileFocus({required this.onActivate, required this.child});
  final VoidCallback onActivate;
  final Widget child;

  @override
  State<_TileFocus> createState() => _TileFocusState();
}

class _TileFocusState extends State<_TileFocus> {
  var _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    onFocusChange: (f) => setState(() => _focused = f),
    onKeyEvent: (_, e) {
      if (e is! KeyDownEvent) return KeyEventResult.ignored;
      if (e.logicalKey != LogicalKeyboardKey.enter && e.logicalKey != LogicalKeyboardKey.space) {
        return KeyEventResult.ignored;
      }
      widget.onActivate();
      return KeyEventResult.handled;
    },
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional
            ? Border.all(color: context.mam.accent, width: 2)
            : null,
      ),
      child: widget.child,
    ),
  );
}

/// A grid of equal columns at least [min] wide (`grid-template-columns: repeat(auto-fill, minmax(min, 1fr))`).
/// With [walk], the arrow keys move the focus between its items (the web's `moveFocus`): left
/// and right one step, up and down one row.
class AutoGrid extends StatefulWidget {
  const AutoGrid({
    super.key,
    required this.min,
    required this.gapX,
    required this.gapY,
    required this.children,
    this.walk = false,
  });

  final double min;
  final double gapX;
  final double gapY;
  final List<Widget> children;
  final bool walk;

  @override
  State<AutoGrid> createState() => _AutoGridState();
}

class _AutoGridState extends State<AutoGrid> {
  /// One per item: holds the focus of whatever in it takes it.
  final _slots = <FocusNode>[];
  var _columns = 1;

  @override
  void dispose() {
    for (final n in _slots) {
      n.dispose();
    }
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isAltPressed || keys.isMetaPressed || keys.isControlPressed) return KeyEventResult.ignored;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final delta = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => rtl ? 1 : -1,
      LogicalKeyboardKey.arrowRight => rtl ? -1 : 1,
      LogicalKeyboardKey.arrowUp => -_columns,
      LogicalKeyboardKey.arrowDown => _columns,
      _ => null,
    };
    if (delta == null) return KeyEventResult.ignored;
    final i = _slots.indexWhere((n) => n.hasFocus);
    if (i < 0 || i + delta < 0 || i + delta >= _slots.length) return KeyEventResult.ignored;
    final next = _slots[i + delta].descendants.where((n) => n.canRequestFocus).firstOrNull;
    if (next == null) return KeyEventResult.ignored;
    next.requestFocus();
    if (next.context case final at?) {
      unawaited(Scrollable.ensureVisible(at, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final gapX = widget.gapX;
      final columns = ((box.maxWidth + gapX) / (widget.min + gapX)).floor().clamp(1, 1000);
      final width = (box.maxWidth - gapX * (columns - 1)) / columns;
      _columns = columns;
      if (widget.walk) {
        while (_slots.length < widget.children.length) {
          _slots.add(FocusNode(canRequestFocus: false, skipTraversal: true));
        }
        while (_slots.length > widget.children.length) {
          _slots.removeLast().dispose();
        }
      }
      final grid = Wrap(
        spacing: gapX,
        runSpacing: widget.gapY,
        children: [
          for (final (i, w) in widget.children.indexed)
            SizedBox(width: width, child: widget.walk ? Focus(focusNode: _slots[i], child: w) : w),
        ],
      );
      return widget.walk ? Focus(canRequestFocus: false, skipTraversal: true, onKeyEvent: _onKey, child: grid) : grid;
    },
  );
}

/// Results of an answer in Find: tiles at least 150 px wide, 12 px apart (16 px between rows).
class AskGrid extends StatelessWidget {
  const AskGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AutoGrid(min: 150, gapX: tw(12), gapY: tw(16), walk: true, children: children);
}

/// The loading grid: twelve grey tiles.
class AskGridSkeleton extends StatelessWidget {
  const AskGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return AskGrid(
      children: [
        for (var i = 0; i < 12; i++)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(6)),
                ),
              ),
              SizedBox(height: tw(6)),
              FractionallySizedBox(
                widthFactor: 0.75,
                child: Container(
                  height: tw(12),
                  decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(6)),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Picks shared by the answers of the open topic, by key.
bool isPicked(WidgetRef ref, String key) => ref.watch(findSessionProvider.select((s) => s.picked.containsKey(key)));

/// Work: an answer is what the next action is for, so it is kept small: one row of results to
/// pick from (a click picks; a double click shows it up close), the whole answer a click away.
class AskStrip extends ConsumerWidget {
  const AskStrip({
    super.key,
    required this.hits,
    required this.turnId,
    required this.selected,
    required this.onSelect,
    required this.onMore,
    required this.menu,
    required this.say,
    required this.onOpen,
  });

  static const shown = 12;

  final List<AskHit> hits;
  final String turnId;
  final String? selected;
  final ValueChanged<AskHit> onSelect;
  final ValueChanged<AskHit> onOpen;
  final VoidCallback onMore;
  final AssetMenu menu;
  final Say say;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final picked = ref.watch(findSessionProvider.select((s) => s.picked));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AutoGrid(
          min: 112,
          gapX: tw(10),
          gapY: tw(12),
          walk: true,
          children: [
            for (final h in hits.take(shown))
              AskTile(
                hit: h,
                active: selected == '$turnId:${h.asset.id}',
                picked: picked.containsKey('$turnId:${h.asset.id}'),
                picking: true,
                compact: true,
                onPick: () => ref.read(findSessionProvider.notifier).toggle('$turnId:${h.asset.id}', h),
                onSelect: () => onSelect(h),
                onOpen: () => onOpen(h),
                menu: menu,
                say: say,
              ),
          ],
        ),
        if (hits.length > shown) ...[
          SizedBox(height: tw(8)),
          Hover(
            onTap: onMore,
            builder: (context, hover) => Text(
              say('{{n}} more · See all in Find', {'n': hits.length - shown}),
              style: askText(MamType.xs, color: c.accent, decoration: hover ? TextDecoration.underline : null),
            ),
          ),
        ],
      ],
    );
  }
}

/// Results as the moments that answered (`MomentList`): each quote with the words found, and where.
class MomentList extends ConsumerWidget {
  const MomentList({
    super.key,
    required this.hits,
    required this.query,
    required this.turnId,
    required this.selected,
    required this.say,
    required this.onSelect,
  });

  final List<AskHit> hits;
  final AskQuery query;
  final String turnId;
  final String? selected;
  final Say say;
  final void Function(AskHit hit, double? at) onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final words = keywords(
      [query.said, query.onScreen, query.scene].whereType<String>().where((s) => s.isNotEmpty).join(' '),
    );
    final picked = ref.watch(findSessionProvider.select((s) => s.picked));
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(tw(12)),
        border: Border.all(color: c.line),
      ),
      child: Column(
        children: [
          for (final (i, h) in hits.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
            _MomentRow(
              hit: h,
              words: words,
              active: selected == '$turnId:${h.asset.id}',
              picked: picked.containsKey('$turnId:${h.asset.id}'),
              onPick: () => ref.read(findSessionProvider.notifier).toggle('$turnId:${h.asset.id}', h),
              onSelect: (at) => onSelect(h, at),
              say: say,
            ),
          ],
        ],
      ),
    );
  }
}

class _MomentRow extends StatelessWidget {
  const _MomentRow({
    required this.hit,
    required this.words,
    required this.active,
    required this.picked,
    required this.onPick,
    required this.onSelect,
    required this.say,
  });

  final AskHit hit;
  final List<String> words;
  final bool active;
  final bool picked;
  final VoidCallback onPick;
  final ValueChanged<double?> onSelect;
  final Say say;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final lines = mergeEvidence(
      hit.evidence.where(
        (e) => e.kind == EvidenceKind.transcript || e.kind == EvidenceKind.ocr || e.kind == EvidenceKind.marker,
      ),
    ).take(3).toList();
    return Hover(
      onTap: () => onSelect(null),
      builder: (context, hover) => Container(
        color: active ? c.surfaceSel : (hover ? c.surface2 : null),
        padding: EdgeInsets.symmetric(horizontal: tw(12), vertical: tw(10)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: tw(2)),
              child: Stack(
                children: [
                  Container(
                    width: tw(96),
                    height: tw(56),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(color: c.mediaBg, borderRadius: BorderRadius.circular(6)),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: c.line),
                    ),
                    child: AskThumb(asset: hit.asset, fit: BoxFit.cover, width: tw(192), iconSize: tw(20)),
                  ),
                  Positioned(
                    left: tw(4),
                    top: tw(4),
                    child: PickBox(checked: picked, onChange: onPick, say: say, visible: hover),
                  ),
                ],
              ),
            ),
            SizedBox(width: tw(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hit.asset.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: askText(MamType.sm, weight: FontWeight.w500, color: c.fg),
                  ),
                  if (lines.isEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: tw(4)),
                      child: Text(technical(hit.asset), style: askText(MamType.xs, color: c.fgFaint)),
                    ),
                  for (final e in lines)
                    Padding(
                      padding: EdgeInsets.only(top: tw(4)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: tw(2)),
                            child: Tooltip(
                              message: say(evidenceLook(e.kind).title),
                              child: evidenceLook(e.kind, color: c.fgFaint).icon,
                            ),
                          ),
                          SizedBox(width: tw(8)),
                          Expanded(
                            child: e.kind == EvidenceKind.marker
                                ? Text(e.text, style: askText(MamType.sm, color: c.fgMuted))
                                : Text.rich(
                                    TextSpan(
                                      style: askText(MamType.sm, color: c.fgMuted),
                                      children: [
                                        const TextSpan(text: '“'),
                                        ...highlightSpans(e.text, words, c.accent.withValues(alpha: 0.25), c.fg),
                                        const TextSpan(text: '”'),
                                      ],
                                    ),
                                  ),
                          ),
                          if (e.times.isNotEmpty) ...[
                            SizedBox(width: tw(8)),
                            PlayChip(
                              label: clockAt(e.times.first),
                              semanticLabel: say('Play from {{time}}', {'time': clockAt(e.times.first)}),
                              onTap: () => onSelect(e.times.first),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What a file found (`MediaMatches`): a short list with the match strength and the moments that
/// match, and a way to the full media search results.
class MediaMatches extends StatefulWidget {
  const MediaMatches({
    super.key,
    required this.hits,
    required this.turnId,
    required this.selected,
    required this.onSelect,
    required this.onOpenAt,
    required this.menu,
    this.onOpenResults,
  });

  final List<AskHit> hits;
  final String turnId;
  final String? selected;
  final ValueChanged<AskHit> onSelect;
  final void Function(AskHit hit, double? at) onOpenAt;
  final AssetMenu menu;

  /// Opens the media search results (only while the file is still here).
  final VoidCallback? onOpenResults;

  @override
  State<MediaMatches> createState() => _MediaMatchesState();
}

class _MediaMatchesState extends State<MediaMatches> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final shown = _all ? widget.hits : widget.hits.take(6).toList();
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: tw(768)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: c.surface1,
              borderRadius: BorderRadius.circular(tw(12)),
              border: Border.all(color: c.line),
            ),
            child: Column(
              children: [
                for (final (i, h) in shown.indexed) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
                  _MatchRow(
                    hit: h,
                    active: widget.selected == '${widget.turnId}:${h.asset.id}',
                    onSelect: () => widget.onSelect(h),
                    onOpenAt: (at) => widget.onOpenAt(h, at),
                    menu: () => [
                      MamMenuItem(
                        label: l10n.askWhyItMatched,
                        icon: LucideIcons.sparkles,
                        onSelect: () => widget.onSelect(h),
                      ),
                      const MamMenuSeparator(),
                      ...widget.menu(h.asset),
                    ],
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: tw(8)),
          Row(
            children: [
              if (widget.hits.length > 6)
                AskButton(
                  label: _all ? l10n.askShowFewer : l10n.askShowAllN(widget.hits.length),
                  variant: AskVariant.ghost,
                  height: tw(24),
                  padding: EdgeInsets.symmetric(horizontal: tw(8)),
                  onPressed: () => setState(() => _all = !_all),
                ),
              const Spacer(),
              if (widget.onOpenResults != null)
                AskButton(
                  iconWidget: LucideIcon(LucideGlyph.scanSearch, size: tw(14), color: c.controlFg),
                  label: l10n.askOpenMediaResults,
                  height: tw(24),
                  padding: EdgeInsets.symmetric(horizontal: tw(8)),
                  onPressed: widget.onOpenResults,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({
    required this.hit,
    required this.active,
    required this.onSelect,
    required this.onOpenAt,
    required this.menu,
  });

  final AskHit hit;
  final bool active;
  final VoidCallback onSelect;
  final ValueChanged<double?> onOpenAt;
  final List<MamMenuEntry> Function() menu;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final found = hit.evidence.where((e) => e.kind == EvidenceKind.footage || e.kind == EvidenceKind.similar).toList();
    final best = (found.fold<double>(0, (m, e) => (e.score ?? 0) > m ? e.score! : m) * 100).round();
    final tone = best >= 85 ? c.ready : (best >= 70 ? c.info : c.warn);
    final times = {for (final e in found) ?e.at}.toList()..sort();
    final footage = found.any((e) => e.kind == EvidenceKind.footage);
    return MamContextMenu(
      items: menu,
      child: Hover(
        onTap: onSelect,
        onDoubleTap: () => onOpenAt(hit.at),
        builder: (context, hover) => Semantics(
          button: true,
          selected: active,
          label: hit.asset.name,
          child: Container(
            color: active ? c.surfaceSel : (hover ? c.surface2 : null),
            padding: EdgeInsets.symmetric(horizontal: tw(10), vertical: tw(8)),
            child: Row(
              children: [
                Container(
                  width: tw(72),
                  height: tw(40),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: c.mediaBg, borderRadius: BorderRadius.circular(6)),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: c.line),
                  ),
                  child: AskThumb(asset: hit.asset, fit: BoxFit.cover, width: tw(144), iconSize: tw(16)),
                ),
                SizedBox(width: tw(12)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hit.asset.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: askText(MamType.sm, color: c.fg),
                      ),
                      Text(
                        '${footage ? l10n.askSameFootage : l10n.askLooksLikeYourFile} · ${technical(hit.asset)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: askText(MamType.xs2, color: c.fgFaint),
                      ),
                    ],
                  ),
                ),
                if (usesDesktopSizes)
                  Wrap(
                    spacing: tw(4),
                    runSpacing: tw(4),
                    children: [
                      for (final at in times.take(4))
                        PlayChip(
                          label: clockAt(at),
                          semanticLabel: l10n.askPlayFrom(clockAt(at)),
                          onTap: () => onOpenAt(at),
                        ),
                    ],
                  ),
                SizedBox(
                  width: tw(40),
                  child: Tooltip(
                    message: l10n.askMatch,
                    child: Text(
                      '$best%',
                      textAlign: TextAlign.end,
                      style: askMono(MamType.sm, color: tone, weight: FontWeight.w600),
                    ),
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

/// Find: what is picked, and the way to act on it (in Work).
class PickedBar extends ConsumerWidget {
  const PickedBar({super.key, required this.say, required this.onWork});

  final Say say;
  final VoidCallback onWork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final n = pickedHits(ref.watch(findSessionProvider.select((s) => s.picked))).length;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: usesDesktopSizes ? tw(32) : tw(16)),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: tw(8), vertical: tw(6)),
            decoration: BoxDecoration(
              color: c.accent.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(tw(16)),
              border: Border.all(color: c.accent.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: tw(6)),
                    child: Row(
                      children: [
                        Icon(LucideIcons.checkSquare, size: tw(16), color: c.accent),
                        SizedBox(width: tw(6)),
                        Text(
                          say('{{n}} selected', {'n': n}),
                          style: askText(MamType.sm, weight: FontWeight.w500, color: c.fg),
                        ),
                      ],
                    ),
                  ),
                ),
                AskButton(
                  icon: LucideIcons.wand2,
                  label: say('Work on these'),
                  variant: AskVariant.primary,
                  height: tw(24),
                  padding: EdgeInsets.symmetric(horizontal: tw(8)),
                  onPressed: onWork,
                ),
                SizedBox(width: tw(4)),
                AskButton(
                  icon: LucideIcons.x,
                  label: say('Clear'),
                  variant: AskVariant.ghost,
                  height: tw(24),
                  padding: EdgeInsets.symmetric(horizontal: tw(8)),
                  semanticLabel: say('Clear the selection'),
                  onPressed: () => ref.read(findSessionProvider.notifier).clearPicked(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Unused hook so the analyzer sees [unawaited] used where menus open later.
void ignoreFuture(Future<void> f) => unawaited(f);

/// A result's picture (the web's `Thumb`): the thumbnail, else (and while it loads) the type's
/// icon at [iconSize].
class AskThumb extends ConsumerWidget {
  const AskThumb({super.key, required this.asset, this.fit = BoxFit.cover, this.width = 320, this.iconSize = 24});

  final CloudAsset asset;
  final BoxFit fit;
  final double width;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meta = kindMeta(cloudResult(asset).kind);
    final placeholder = Center(
      child: Icon(meta.icon, size: iconSize, color: meta.color(context.mam)),
    );
    final raw = asset.isImage ? asset.proxyUrl ?? asset.thumbnailUrl : asset.thumbnailUrl;
    if (raw == null || !asset.ready) return placeholder;
    final client = ref.watch(cloudClientProvider);
    final url = client.absolute(raw);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Image.network(
      url,
      headers: client.mediaHeaders(url),
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: (width * dpr).clamp(64, 2048).round(),
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => placeholder,
      frameBuilder: (context, child, frame, sync) => sync || frame != null ? child : placeholder,
    );
  }
}
