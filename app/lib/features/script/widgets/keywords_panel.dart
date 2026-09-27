import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../script_controller.dart';
import 'script_view.dart';

/// A group of extracted keywords (objects, people, actions ...) with counts.
class KeywordGroup {
  const KeywordGroup(this.id, this.counts);
  final String id;

  /// keyword -> occurrences, most frequent first.
  final List<MapEntry<String, int>> counts;
}

/// Groups every keyword of a script by what it describes.
List<KeywordGroup> groupKeywords(List<Annotation> annotations) {
  final groups = <String, Map<String, int>>{};
  void add(String group, String value) {
    final v = value.trim();
    if (v.isEmpty) return;
    final m = groups.putIfAbsent(group, () => {});
    m[v] = (m[v] ?? 0) + 1;
  }

  for (final a in annotations) {
    switch (a.kind) {
      case 'scene':
        final d = a.scene;
        if (d == null) break;
        for (final s in d.actions) {
          add('actions', s);
        }
        for (final s in d.people) {
          add('people', s);
        }
        for (final s in d.animals) {
          add('animals', s);
        }
        for (final s in d.objects) {
          add('objects', s);
        }
        for (final s in d.text) {
          add('text', s);
        }
        for (final s in d.teams) {
          add('teams', s);
        }
        if (d.sport.isNotEmpty) add('sports', d.sport);
        if (d.setting.isNotEmpty) add('places', d.setting);
        for (final s in d.tags) {
          add('tags', s);
        }
      case 'tag':
        add('detected', a.label.isEmpty ? a.text : a.label);
      case 'safety':
        add('safety', safetyLabel(a.label.isEmpty ? a.text : a.label));
    }
  }
  const order = [
    'safety', 'actions', 'people', 'animals', 'objects', 'sports', 'teams', 'text', 'places', 'detected', 'tags', //
  ];
  return [
    for (final id in order)
      if (groups[id] case final m?)
        KeywordGroup(
          id,
          m.entries.toList()..sort((a, b) => b.value != a.value ? b.value - a.value : a.key.compareTo(b.key)),
        ),
  ];
}

/// Every object, person, action, team, on-screen text ... found in the video.
/// Tapping a keyword shows where it occurs in the script.
class KeywordsPanel extends ConsumerWidget {
  const KeywordsPanel({super.key, required this.videoId, required this.onKeyword});
  final String videoId;
  final ValueChanged<String> onKeyword;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final analysis = ref.watch(videoAnalysisProvider(videoId));
    final groups = groupKeywords(analysis.annotations);
    if (groups.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Text(
            l10n.keywordsEmpty,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.xl),
      children: [
        for (final g in groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: Gap.sm, bottom: 6),
            child: Text(
              _groupTitle(context, g.id).toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 0.6,
                color: muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in g.counts)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: g.id == 'safety'
                      ? const Icon(Icons.warning_amber_rounded, size: 14, color: AnnotationPalette.safety)
                      : null,
                  label: Text(e.value > 1 ? '${e.key}  ${e.value}' : e.key),
                  onPressed: () => onKeyword(g.id == 'safety' ? e.key.toLowerCase() : e.key),
                ),
            ],
          ),
        ],
      ],
    );
  }

  static String _groupTitle(BuildContext context, String id) {
    final l10n = context.l10n;
    return switch (id) {
      'safety' => l10n.kwSafety,
      'actions' => l10n.kwActions,
      'people' => l10n.kwPeople,
      'animals' => l10n.kwAnimals,
      'objects' => l10n.kwObjects,
      'sports' => l10n.kwSports,
      'teams' => l10n.kwTeams,
      'text' => l10n.onScreenText,
      'places' => l10n.kwPlaces,
      'detected' => l10n.kwDetected,
      _ => l10n.kwTags,
    };
  }
}
