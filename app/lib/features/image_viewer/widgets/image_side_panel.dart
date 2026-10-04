import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/video_item.dart';
import '../../library/library_controller.dart';
import '../../script/script_controller.dart';
import '../../script/widgets/script_panel.dart' show depthLabel;
import '../image_page.dart' show imageStageLabel;
import '../keywords.dart';
import '../mask_art.dart';
import '../../../shared/widgets/native_menu.dart';

/// Details, keywords and objects of an image, plus its analysis controls.
class ImageSidePanel extends StatelessWidget {
  const ImageSidePanel({
    super.key,
    required this.image,
    required this.analysis,
    required this.objects,
    required this.status,
    required this.progress,
    required this.error,
    required this.selectedObjects,
    required this.selectedKeywords,
    required this.hovered,
    required this.onKeyword,
    required this.onObject,
    required this.onHoverObject,
    required this.onAnalyze,
    required this.onCancel,
  });

  final VideoItem image;
  final VideoAnalysisState analysis;
  final List<Annotation> objects;
  final AnalysisState status;
  final IndexProgress? progress;
  final String? error;
  final Set<String> selectedObjects;
  final Set<String> selectedKeywords;
  final String? hovered;

  /// A keyword chip was clicked (`additive`: ⌘/Ctrl held).
  final void Function(String keyword, bool additive) onKeyword;
  final void Function(String id, bool additive) onObject;
  final ValueChanged<String?> onHoverObject;
  final ValueChanged<AnalysisDepth> onAnalyze;
  final VoidCallback onCancel;

  static bool get _additive => HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isControlPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: DefaultTabController(
        length: 3,
        initialIndex: 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.sm),
              child: _AnalysisControls(
                image: image,
                status: status,
                progress: progress,
                error: error,
                onAnalyze: onAnalyze,
                onCancel: onCancel,
              ),
            ),
            TabBar(
              tabs: [
                Tab(text: l10n.tabDetails, height: 40),
                Tab(text: l10n.tabKeywords, height: 40),
                Tab(text: objects.isEmpty ? l10n.tabObjects : '${l10n.tabObjects} ${objects.length}', height: 40),
              ],
            ),
            Expanded(
              child: !analysis.loaded
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : TabBarView(
                      children: [
                        _Details(annotations: analysis.annotations),
                        _Keywords(
                          annotations: analysis.annotations,
                          objects: objects,
                          selected: selectedKeywords,
                          onKeyword: (k) => onKeyword(k, _additive),
                        ),
                        _Objects(
                          objects: objects,
                          selected: selectedObjects,
                          hovered: hovered,
                          onObject: (id) => onObject(id, _additive),
                          onHover: onHoverObject,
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

class _AnalysisControls extends StatelessWidget {
  const _AnalysisControls({
    required this.image,
    required this.status,
    required this.progress,
    required this.error,
    required this.onAnalyze,
    required this.onCancel,
  });

  final VideoItem image;
  final AnalysisState status;
  final IndexProgress? progress;
  final String? error;
  final ValueChanged<AnalysisDepth> onAnalyze;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final running = status == AnalysisState.analyzing || status == AnalysisState.queued;
    final depth = image.depth ?? image.analyzedDepth ?? AnalysisDepth.standard;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: running
                  ? OutlinedButton.icon(
                      onPressed: onCancel,
                      icon: const Icon(Icons.stop_circle_outlined, size: 18),
                      label: Text(l10n.cancel),
                    )
                  : FilledButton.tonalIcon(
                      onPressed: () => onAnalyze(depth),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(status == AnalysisState.analyzed ? l10n.reanalyzeImage : l10n.analyzeImage),
                    ),
            ),
            const SizedBox(width: Gap.sm),
            PopupMenuButton<AnalysisDepth>(
              enabled: !running,
              tooltip: l10n.imageDepthTooltip,
              initialValue: depth,
              onSelected: onAnalyze,
              itemBuilder: (context) => [
                for (final d in AnalysisDepth.values)
                  NativeMenuItem(
                    value: d,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(depthLabel(context, d)),
                      subtitle: Text(switch (d) {
                        AnalysisDepth.quick => l10n.imageDepthQuickHint,
                        AnalysisDepth.standard => l10n.imageDepthStandardHint,
                        AnalysisDepth.deep => l10n.imageDepthDeepHint,
                      }),
                    ),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: Gap.sm),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(depthLabel(context, depth), style: theme.textTheme.bodyMedium),
                    const Icon(Icons.arrow_drop_down_rounded),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (running) ...[
          const SizedBox(height: Gap.sm),
          LinearProgressIndicator(value: status == AnalysisState.queued ? null : progress?.fraction),
          const SizedBox(height: 4),
          Text(
            imageStageLabel(context, progress?.stage ?? 'queued'),
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ] else if (error != null) ...[
          const SizedBox(height: Gap.xs),
          Text(l10n.analysisFailed(error!), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
        ],
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.annotations});
  final List<Annotation> annotations;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final scene = annotations.where((a) => a.kind == 'scene').firstOrNull;
    final d = scene?.scene;
    if (scene == null) {
      return _Empty(icon: Icons.subject_rounded, text: l10n.noDescriptionYet);
    }
    Widget section(String title, List<String> items, {IconData? icon}) => items.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: Gap.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(color: muted, letterSpacing: 0.6),
                ),
                const SizedBox(height: 4),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 3, right: 6),
                          child: Icon(icon ?? Icons.circle, size: icon == null ? 5 : 14, color: muted),
                        ),
                        Expanded(child: SelectableText(item, style: theme.textTheme.bodyMedium)),
                      ],
                    ),
                  ),
              ],
            ),
          );
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.xl),
      children: [
        SelectableText(scene.text, style: theme.textTheme.bodyLarge?.copyWith(height: 1.45)),
        if (d != null) ...[
          if (d.safety.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Gap.md),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in d.safety)
                    Chip(
                      avatar: const Icon(Icons.warning_amber_rounded, size: 14, color: AnnotationPalette.safety),
                      label: Text(s.replaceAll('_', ' ')),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
          section(l10n.detailSetting, [if (d.setting.isNotEmpty) d.setting], icon: Icons.place_outlined),
          section(l10n.detailPeople, d.people, icon: Icons.person_outline_rounded),
          section(l10n.detailActions, d.actions, icon: Icons.directions_run_rounded),
          section(l10n.detailAnimals, d.animals, icon: Icons.pets_rounded),
          section(l10n.detailObjects, d.objects, icon: Icons.category_outlined),
          section(l10n.onScreenText, d.text, icon: Icons.text_fields_rounded),
          section(
            l10n.detailSport,
            [
              [
                if (d.sport.isNotEmpty) d.sport,
                if (d.teams.isNotEmpty) d.teams.join(' vs '),
                if (d.score.isNotEmpty) d.score,
              ].join(' · '),
            ].where((s) => s.isNotEmpty).toList(),
            icon: Icons.sports_rounded,
          ),
        ],
      ],
    );
  }
}

class _Keywords extends StatelessWidget {
  const _Keywords({required this.annotations, required this.objects, required this.selected, required this.onKeyword});
  final List<Annotation> annotations;
  final List<Annotation> objects;
  final Set<String> selected;
  final ValueChanged<String> onKeyword;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final groups = imageKeywords(annotations);
    if (groups.isEmpty) return _Empty(icon: Icons.sell_outlined, text: l10n.noKeywordsYet);
    String title(KeywordGroup g) => switch (g) {
      KeywordGroup.objects => l10n.keywordGroupObjects,
      KeywordGroup.people => l10n.detailPeople,
      KeywordGroup.animals => l10n.detailAnimals,
      KeywordGroup.actions => l10n.detailActions,
      KeywordGroup.things => l10n.keywordGroupThings,
      KeywordGroup.text => l10n.onScreenText,
      KeywordGroup.tags => l10n.keywordGroupTags,
      KeywordGroup.safety => l10n.kindSafety,
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.xl),
      children: [
        Text(l10n.keywordsHint, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        for (final MapEntry(key: group, value: words) in groups.entries) ...[
          const SizedBox(height: Gap.lg),
          Text(
            title(group).toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(color: muted, letterSpacing: 0.6),
          ),
          const SizedBox(height: Gap.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final w in words)
                () {
                  final matches = objects.where((o) => keywordMatchesObject(w, o)).length;
                  final color = group == KeywordGroup.objects
                      ? objectColor(objects.indexWhere((o) => o.label.toLowerCase() == w.toLowerCase()).clamp(0, 999))
                      : null;
                  return FilterChip(
                    avatar: matches > 0
                        ? Icon(Icons.select_all_rounded, size: 15, color: color ?? theme.colorScheme.primary)
                        : null,
                    label: Text(matches > 1 ? '$w · $matches' : w),
                    selected: selected.contains(w),
                    showCheckmark: false,
                    tooltip: matches > 0 ? l10n.keywordShowsObjects(matches) : null,
                    onSelected: (_) => onKeyword(w),
                  );
                }(),
            ],
          ),
        ],
      ],
    );
  }
}

class _Objects extends StatelessWidget {
  const _Objects({
    required this.objects,
    required this.selected,
    required this.hovered,
    required this.onObject,
    required this.onHover,
  });
  final List<Annotation> objects;
  final Set<String> selected;
  final String? hovered;
  final ValueChanged<String> onObject;
  final ValueChanged<String?> onHover;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    if (objects.isEmpty) return _Empty(icon: Icons.select_all_rounded, text: l10n.noObjectsYet);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.sm, Gap.sm, Gap.xl),
      itemCount: objects.length,
      itemBuilder: (context, i) {
        final o = objects[i];
        final mask = o.region?.mask;
        final isSelected = selected.contains(o.id);
        final color = objectColor(i);
        final extra = o.keywords.where((k) => k.toLowerCase() != o.label.toLowerCase()).take(4).join(', ');
        return MouseRegion(
          onEnter: (_) => onHover(o.id),
          onExit: (_) => onHover(null),
          child: Material(
            color: isSelected
                ? color.withValues(alpha: 0.14)
                : (o.id == hovered ? theme.colorScheme.surfaceContainerHigh : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onObject(o.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm + 2),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(o.label, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                          if (extra.isNotEmpty)
                            Text(
                              extra,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(color: muted),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Text(
                      mask == null ? l10n.boxOnly : formatPercent(mask.coverage),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: Gap.sm),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
