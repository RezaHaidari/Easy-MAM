import 'package:file_selector/file_selector.dart';

import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/layout/breakpoints.dart';
import '../cloud_search.dart';
import '../../../shared/ui/ui.dart';

/// The cloud's search field: words or pictures (a switch in the field), filters beside it.
class CloudSearchField extends ConsumerStatefulWidget {
  const CloudSearchField({super.key});

  @override
  ConsumerState<CloudSearchField> createState() => _CloudSearchFieldState();
}

class _CloudSearchFieldState extends ConsumerState<CloudSearchField> {
  late final _text = TextEditingController(text: ref.read(cloudSearchProvider).query);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final search = ref.watch(cloudSearchProvider);
    final controller = ref.read(cloudSearchProvider.notifier);
    final visual = search.mode == CloudSearchMode.visual;
    final filters = search.mode == CloudSearchMode.advanced ? search.filters.length : 0;
    ref.listen(cloudSearchProvider.select((s) => s.query), (_, q) {
      if (q != _text.text) _text.text = q;
    });
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: WindowSize.of(context).isCompact ? 220 : 300,
          child: TextField(
            controller: _text,
            textInputAction: TextInputAction.search,
            onSubmitted: (q) => unawaited(controller.search(q)),
            decoration: InputDecoration(
              isDense: true,
              hintText: visual ? l10n.cloudSearchVisualHint : l10n.cloudSearchHint,
              prefixIcon: MamMenuButton<CloudSearchMode>(
                tooltip: l10n.cloudSearchMode,
                icon: Icon(visual ? Icons.image_search_rounded : Icons.search_rounded, size: 20),
                onSelected: (m) {
                  controller.setMode(m);
                  if (_text.text.trim().isNotEmpty) unawaited(controller.search(_text.text, mode: m));
                },
                itemBuilder: (context) => [
                  NativeMenuItem(value: CloudSearchMode.text, checked: !visual, label: l10n.cloudSearchWords),
                  NativeMenuItem(value: CloudSearchMode.visual, checked: visual, label: l10n.cloudSearchVisual),
                ],
              ),
              suffixIcon: search.query.isEmpty && _text.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l10n.clear,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _text.clear();
                        controller.clear();
                      },
                    ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: Gap.xs),
        // The web's find by media: clips that look like a picture or a short video.
        IconButton(
          tooltip: l10n.cloudFindByMedia,
          icon: const Icon(LucideIcons.paperclip),
          onPressed: () async {
            final file = await openFile(
              acceptedTypeGroups: const [
                XTypeGroup(
                  label: 'Media',
                  extensions: ['jpg', 'jpeg', 'png', 'heic', 'webp', 'mp4', 'mov', 'm4v'],
                  uniformTypeIdentifiers: ['public.image', 'public.movie'],
                ),
              ],
            );
            if (file == null) return;
            _text.text = file.name;
            unawaited(controller.searchByMedia(File(file.path)));
          },
        ),
        IconButton(
          tooltip: l10n.cloudFilters,
          icon: Badge(isLabelVisible: filters > 0, label: Text('$filters'), child: const Icon(Icons.tune_rounded)),
          onPressed: () => unawaited(showCloudFilters(context)),
        ),
      ],
    );
  }
}

/// Advanced search: name, kind, when added, length, tags, description, size of the frame and
/// what has been made for the file. A sheet on phones, a dialog elsewhere.
Future<void> showCloudFilters(BuildContext context) {
  if (WindowSize.of(context).isCompact) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: const _Filters(),
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720), child: const _Filters()),
    ),
  );
}

class _Filters extends ConsumerStatefulWidget {
  const _Filters();

  @override
  ConsumerState<_Filters> createState() => _FiltersState();
}

class _FiltersState extends ConsumerState<_Filters> {
  late final Map<String, String> _values = {...ref.read(cloudSearchProvider).filters};
  late final _name = TextEditingController(text: _values['asset_name']);
  late final _tag = TextEditingController(text: _values['tag']);
  late final _description = TextEditingController(text: _values['description']);
  late final _minWidth = TextEditingController(text: _values['width_min']);
  late final _minHeight = TextEditingController(text: _values['height_min']);

  @override
  void dispose() {
    for (final c in [_name, _tag, _description, _minWidth, _minHeight]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _day(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

  /// The last [days] days, today included (0: clear).
  void _dates(int days) => setState(() {
    _values.remove('create_date_min');
    _values.remove('create_date_max');
    if (days <= 0) return;
    final end = DateTime.now();
    _values['create_date_min'] = '${_day(end.subtract(Duration(days: days - 1)))}T00:00';
    _values['create_date_max'] = '${_day(end)}T23:59:59';
  });

  int _datePreset() {
    final min = DateTime.tryParse(_values['create_date_min'] ?? '');
    if (min == null) return 0;
    final days = DateTime.now().difference(min).inDays + 1;
    return const [1, 7, 30].contains(days) ? days : -1;
  }

  void _duration((int?, int?) range) => setState(() {
    _values.remove('duration_min');
    _values.remove('duration_max');
    if (range.$1 != null) _values['duration_min'] = '${range.$1}';
    if (range.$2 != null) _values['duration_max'] = '${range.$2}';
  });

  void _status(String yes, String no, String? value) => setState(() {
    _values.remove(yes);
    _values.remove(no);
    if (value != null) _values[value] = 'true';
  });

  void _apply() {
    for (final (key, c) in [
      ('asset_name', _name),
      ('tag', _tag),
      ('description', _description),
      ('width_min', _minWidth),
      ('height_min', _minHeight),
    ]) {
      final v = c.text.trim();
      if (v.isEmpty) {
        _values.remove(key);
      } else {
        _values[key] = v;
      }
    }
    unawaited(ref.read(cloudSearchProvider.notifier).filter({..._values}));
    Navigator.pop(context);
  }

  Widget _chips<T>(String label, T value, List<(T, String)> options, ValueChanged<T> onSelected) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          const SizedBox(height: Gap.xs),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (v, l) in options)
                ChoiceChip(
                  label: Text(l),
                  selected: v == value,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onSelected(v),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final min = int.tryParse(_values['duration_min'] ?? '');
    final max = int.tryParse(_values['duration_max'] ?? '');
    final durations = <((int?, int?), String)>[
      ((null, null), l10n.filterAny),
      ((null, 60), l10n.filterUnder1Min),
      ((60, 600), l10n.filter1To10Min),
      ((600, 3600), l10n.filter10To60Min),
      ((3600, null), l10n.filterOver1Hour),
    ];
    final duration = durations
        .map((d) => d.$1)
        .firstWhere((r) => r.$1 == min && r.$2 == max, orElse: () => (null, null));
    String? status(String yes, String no) => _values.containsKey(yes)
        ? yes
        : _values.containsKey(no)
        ? no
        : null;
    InputDecoration field(String label, {String? hint}) =>
        InputDecoration(labelText: label, hintText: hint, isDense: true, border: const OutlineInputBorder());
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.sm, Gap.sm),
          child: Row(
            children: [
              Expanded(child: Text(l10n.cloudFilters, style: theme.textTheme.titleMedium)),
              TextButton(
                onPressed: () => setState(() {
                  _values.clear();
                  for (final c in [_name, _tag, _description, _minWidth, _minHeight]) {
                    c.clear();
                  }
                }),
                child: Text(l10n.filterReset),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: _name, decoration: field(l10n.filterName)),
                const SizedBox(height: Gap.md),
                _chips(l10n.filterType, _values['type'] ?? '', [
                  ('', l10n.filterAny),
                  ('Video', l10n.kindVideo),
                  ('Image', l10n.kindImage),
                  ('Audio', l10n.kindAudio),
                  ('Document', l10n.filterDocument),
                ], (v) => setState(() => v.isEmpty ? _values.remove('type') : _values['type'] = v)),
                _chips(l10n.filterAdded, _datePreset(), [
                  (0, l10n.filterAny),
                  (1, l10n.filterToday),
                  (7, l10n.filter7Days),
                  (30, l10n.filter30Days),
                ], _dates),
                _chips(l10n.filterLength, duration, [for (final d in durations) (d.$1, d.$2)], _duration),
                TextField(controller: _tag, decoration: field(l10n.filterTag)),
                const SizedBox(height: Gap.md),
                TextField(controller: _description, decoration: field(l10n.filterDescription)),
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _minWidth,
                        keyboardType: TextInputType.number,
                        decoration: field(l10n.filterMinWidth, hint: '1920'),
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: TextField(
                        controller: _minHeight,
                        keyboardType: TextInputType.number,
                        decoration: field(l10n.filterMinHeight, hint: '1080'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.md),
                for (final (label, yes, no) in [
                  (l10n.filterHasProxy, 'has_proxy', 'doesnt_has_proxy'),
                  (l10n.filterHasThumbnail, 'has_thumbnail', 'doesnt_has_thumbnail'),
                ])
                  _chips<String?>(label, status(yes, no), [
                    (null, l10n.filterAny),
                    (yes, l10n.filterYes),
                    (no, l10n.filterNo),
                  ], (v) => _status(yes, no, v)),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(Gap.md),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
              const SizedBox(width: Gap.sm),
              FilledButton.icon(
                onPressed: _apply,
                icon: const Icon(Icons.search_rounded, size: 18),
                label: Text(l10n.filterApply),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
