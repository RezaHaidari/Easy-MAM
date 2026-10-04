import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/context_menu.dart';
import '../../../core/formatters.dart';
import '../../../shared/widgets/native_menu.dart';

/// Kinds a script can be filtered by.
enum ScriptFilter {
  all,
  scene,
  speech,
  tag,
  safety;

  bool accepts(Annotation a) => this == all ? a.kind != 'tag' : a.kind == name;
}

/// Human-readable safety label ("revealing_clothing" -> "Revealing clothing").
String safetyLabel(String label) {
  final text = label.replaceAll('_', ' ');
  return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
}

/// Whether [a] mentions [needle] (case-insensitive) in any field.
bool annotationMatches(Annotation a, String needle) {
  if (needle.isEmpty) return true;
  final n = needle.toLowerCase();
  if (a.text.toLowerCase().contains(n) || a.label.toLowerCase().contains(n)) return true;
  if (a.keywords.any((k) => k.contains(n))) return true;
  final d = a.scene;
  if (d == null) return false;
  return [
    d.setting,
    d.sport,
    d.score,
    ...d.actions,
    ...d.people,
    ...d.animals,
    ...d.objects,
    ...d.text,
    ...d.teams,
  ].any((s) => s.toLowerCase().contains(n));
}

/// One entry of the script: time range, what happens, and its details.
class ScriptEntry extends StatelessWidget {
  const ScriptEntry({
    super.key,
    required this.annotation,
    required this.onSeek,
    this.active = false,
    this.position,
    this.onHover,
    this.onKeyword,
  });

  final Annotation annotation;
  final ValueChanged<double> onSeek;

  /// Under the playhead right now.
  final bool active;

  /// Playback time, for the progress line of an active entry.
  final ValueListenable<double>? position;
  final ValueChanged<bool>? onHover;
  final ValueChanged<String>? onKeyword;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final a = annotation;
    final color = AnnotationPalette.of(a.kind);
    final body = switch (a.kind) {
      'scene' => _SceneBody(annotation: a, onKeyword: onKeyword),
      'speech' => Text(
        '“${a.text}”',
        style: theme.textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic, height: 1.35),
      ),
      'safety' => Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              safetyLabel(a.label.isEmpty ? a.text : a.label),
              style: theme.textTheme.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
          if (a.source == 'tags') ...[
            const SizedBox(width: 6),
            Text(
              formatPercent(a.confidence),
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
      _ => Row(
        children: [
          Flexible(child: Text(a.text, style: theme.textTheme.bodyMedium)),
          const SizedBox(width: 6),
          Text(
            '${a.category.isEmpty ? '' : '${a.category} · '}${formatPercent(a.confidence)}',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    };
    final pos = position;
    final l10n = context.l10n;
    final text = a.text.isEmpty ? a.label : a.text;
    // Right-click: play from here, copy the line or its time.
    return ContextMenuRegion<int>(
      items: (context) => [
        NativeMenuItem(value: 0, label: l10n.playFromHere),
        if (text.isNotEmpty) NativeMenuItem(value: 1, label: l10n.copyText),
        NativeMenuItem(value: 2, label: l10n.copyTimecode),
      ],
      onSelected: (v) => switch (v) {
        0 => onSeek(a.start),
        1 => unawaited(Clipboard.setData(ClipboardData(text: text))),
        _ => unawaited(Clipboard.setData(ClipboardData(text: '${formatClock(a.start)} – ${formatClock(a.end)}'))),
      },
      child: _entry(context, a, color, body, pos),
    );
  }

  Widget _entry(BuildContext context, Annotation a, Color color, Widget body, ValueListenable<double>? pos) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? color.withValues(alpha: 0.45) : Colors.transparent),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onSeek(a.start),
            onHover: onHover,
            child: Stack(
              children: [
                Positioned(
                  left: Gap.sm,
                  top: Gap.sm + 2,
                  bottom: Gap.sm + 2,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: active ? 4 : 3,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: active ? 1 : 0.7),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.sm + 12, Gap.sm, Gap.sm, Gap.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '${formatClock(a.start)} – ${formatClock(a.end)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: active ? color : scheme.onSurfaceVariant,
                              fontWeight: active ? FontWeight.w700 : null,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (active) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.graphic_eq_rounded, size: 13, color: color),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      body,
                      if (active && pos != null && a.end > a.start) ...[
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 2,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _ProgressPainter(
                              position: pos,
                              start: a.start,
                              end: a.end,
                              color: color,
                              track: color.withValues(alpha: 0.18),
                            ),
                          ),
                        ),
                      ],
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

/// How far playback is through an entry; repaints with the playhead, not the list.
class _ProgressPainter extends CustomPainter {
  _ProgressPainter({
    required this.position,
    required this.start,
    required this.end,
    required this.color,
    required this.track,
  }) : super(repaint: position);

  final ValueListenable<double> position;
  final double start;
  final double end;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final f = ((position.value - start) / (end - start)).clamp(0.0, 1.0);
    final r = Radius.circular(size.height / 2);
    canvas
      ..drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), Paint()..color = track)
      ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width * f, size.height), r), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ProgressPainter old) =>
      old.position != position || old.start != start || old.end != end || old.color != color;
}

class _SceneBody extends StatelessWidget {
  const _SceneBody({required this.annotation, this.onKeyword});
  final Annotation annotation;
  final ValueChanged<String>? onKeyword;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final d = annotation.scene ?? SceneDetails(summary: annotation.text);
    final sportLine = [
      if (d.sport.isNotEmpty) d.sport,
      if (d.teams.isNotEmpty) d.teams.join(' vs '),
      if (d.score.isNotEmpty) d.score,
    ].join(' · ');
    Widget chips(IconData icon, List<String> items) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3, right: 6),
            child: Icon(icon, size: 14, color: scheme.onSurfaceVariant),
          ),
          Expanded(
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [for (final item in items) _KeywordChip(label: item, onTap: onKeyword)],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          d.summary.isEmpty ? annotation.text : d.summary,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
        ),
        if (d.safety.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(spacing: 4, runSpacing: 4, children: [for (final s in d.safety) _SafetyBadge(label: s)]),
          ),
        if (sportLine.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Icon(Icons.sports_rounded, size: 14, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(sportLine, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        if (d.actions.isNotEmpty) chips(Icons.directions_run_rounded, d.actions),
        if (d.people.isNotEmpty) chips(Icons.person_outline_rounded, d.people),
        if (d.animals.isNotEmpty) chips(Icons.pets_rounded, d.animals),
        if (d.objects.isNotEmpty) chips(Icons.category_outlined, d.objects),
        if (d.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1, right: 6),
                  child: Tooltip(
                    message: l10n.onScreenText,
                    child: Icon(Icons.text_fields_rounded, size: 14, color: scheme.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  child: Text(
                    d.text.join('  ·  '),
                    style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        if (d.setting.isNotEmpty || d.tags.isNotEmpty)
          chips(Icons.sell_outlined, [d.setting, ...d.tags].where((s) => s.isNotEmpty).toList()),
      ],
    );
  }
}

class _KeywordChip extends StatelessWidget {
  const _KeywordChip({required this.label, this.onTap});
  final String label;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ContextMenuRegion<int>(
      items: (context) => [
        if (onTap != null) NativeMenuItem(value: 0, label: context.l10n.findInVideo),
        NativeMenuItem(value: 1, label: context.l10n.copyText),
      ],
      onSelected: (v) => v == 0 ? onTap?.call(label) : unawaited(Clipboard.setData(ClipboardData(text: label))),
      child: _chip(context, scheme),
    );
  }

  Widget _chip(BuildContext context, ColorScheme scheme) {
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap == null ? null : () => onTap!(label),
        // Touch screens: big enough for a finger.
        child: Padding(
          padding: isTouchPlatform(context)
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
              : const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(label, style: TextStyle(fontSize: isTouchPlatform(context) ? 13 : 12, height: 1.3)),
        ),
      ),
    );
  }
}

class _SafetyBadge extends StatelessWidget {
  const _SafetyBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    const color = AnnotationPalette.safety;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.warning_amber_rounded, size: 12, color: color),
          const SizedBox(width: 3),
          Text(
            safetyLabel(label),
            style: const TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w600, height: 1.2),
          ),
        ],
      ),
    );
  }
}
