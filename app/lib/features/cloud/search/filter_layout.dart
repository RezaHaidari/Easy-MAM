import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../library/library_controller.dart';

/// The arrangement of the filter panel: section order, hidden sections and which are open.
/// Kept on this device, as the web keeps it per browser. Metadata groups of the schema are
/// sections too (`meta:<group>`); new ones appear where the "metadata" slot is.
class FilterLayout {
  const FilterLayout({this.order = defaultOrder, this.custom = false, this.hidden = const [], this.open = const {}});

  /// Media filters first, then metadata groups, then the team's own marks (rating, colour
  /// label); who and when come last. Name, description & format first: the most used way to
  /// narrow a search by hand.
  static const defaultOrder = [
    'text',
    'faces',
    'duration',
    'size',
    'resolution',
    'minw',
    'fps',
    'tags',
    'aspect',
    'audio',
    'state',
    'metadata',
    'rating',
    'label',
    'created',
    'people',
    'updated',
  ];

  final List<String> order;

  /// True once reordered; until then the order follows the app's default.
  final bool custom;
  final List<String> hidden;
  final Map<String, bool> open;

  /// Older layouts lack sections added since: they take their default place.
  factory FilterLayout.fromJson(Object? raw) {
    final j = raw is Map ? asJsonMap(raw) : const <String, Object?>{};
    final custom = j['custom'] == true;
    final order = custom
        ? [
            for (final x in asJsonList(j['order']))
              if (x is String) x,
          ]
        : [...defaultOrder];
    for (final (i, id) in defaultOrder.indexed) {
      if (order.contains(id)) continue;
      final prev = defaultOrder.take(i).toList().reversed.where(order.contains).firstOrNull;
      order.insert(prev == null ? 0 : order.indexOf(prev) + 1, id);
    }
    return FilterLayout(
      order: order,
      custom: custom,
      hidden: [
        for (final x in asJsonList(j['hidden']))
          if (x is String) x,
      ],
      open: {
        if (j['open'] is Map)
          for (final MapEntry(:key, :value) in asJsonMap(j['open']).entries)
            if (value is bool) key: value,
      },
    );
  }

  JsonMap toJson() => {'order': order, 'custom': custom, 'hidden': hidden, 'open': open};
}

/// Orders the section ids of this tab by the saved layout. Ids it has never seen (a new
/// metadata group) take the "metadata" slot, in schema order.
List<String> arrangeSections(List<String> ids, List<String> order) {
  double rank(String id) {
    final i = order.indexOf(id);
    if (i >= 0) return i.toDouble();
    final slot = id.startsWith('meta:') ? order.indexOf('metadata') : -1;
    return slot >= 0 ? slot + 0.5 : order.length.toDouble();
  }

  final ranked = [for (final (i, id) in ids.indexed) (id, rank(id), i)]
    ..sort((a, b) => a.$2 != b.$2 ? a.$2.compareTo(b.$2) : a.$3.compareTo(b.$3));
  return [for (final r in ranked) r.$1];
}

final filterLayoutProvider = NotifierProvider<FilterLayoutStore, FilterLayout>(FilterLayoutStore.new);

class FilterLayoutStore extends Notifier<FilterLayout> {
  static const key = 'filters.layout';

  @override
  FilterLayout build() => FilterLayout.fromJson(ref.read(libraryProvider).store.readPref(key));

  void _set(FilterLayout next) {
    state = next;
    ref.read(libraryProvider).store.writePref(key, next.toJson());
  }

  /// Puts [id] just before [before] (or at the end when it is null).
  void move(String id, String? before) {
    if (id == before) return;
    final order = state.order.where((x) => x != id).toList();
    final at = before == null ? order.length : order.indexOf(before);
    order.insert(at < 0 ? order.length : at, id);
    _set(FilterLayout(order: order, custom: true, hidden: state.hidden, open: state.open));
  }

  void setHidden(String id, bool hidden) => _set(
    FilterLayout(
      order: state.order,
      custom: state.custom,
      hidden: [...state.hidden.where((x) => x != id), if (hidden) id],
      open: state.open,
    ),
  );

  void setOpen(String id, bool open) => _set(
    FilterLayout(order: state.order, custom: state.custom, hidden: state.hidden, open: {...state.open, id: open}),
  );

  void reset() => _set(const FilterLayout());
}
