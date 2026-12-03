import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/json.dart';
import '../../data/cloud/cloud_api_folders.dart';
import '../settings/settings_controller.dart';
import 'cloud_account.dart';

/// A followed folder: what is new in it since [lastSeen] (the web's `lib/follow.ts`).
class FollowedFolder {
  const FollowedFolder({required this.id, required this.name, required this.lastSeen});

  factory FollowedFolder.fromJson(JsonMap j) => FollowedFolder(
    id: (j['id_bin'] as num).toInt(),
    name: '${j['name'] ?? ''}',
    lastSeen: DateTime.tryParse('${j['lastSeen'] ?? ''}') ?? DateTime.now(),
  );

  final int id;
  final String name;
  final DateTime lastSeen;

  JsonMap toJson() => {'id_bin': id, 'name': name, 'lastSeen': lastSeen.toUtc().toIso8601String()};
}

/// The most folders counted (one small request each).
const followLimit = 20;

/// Followed folders of this project. The server has no subscriptions, so they live on this
/// device (per project, with the settings) and show under the bell and on the start page.
final followsProvider = NotifierProvider<Follows, List<FollowedFolder>>(Follows.new);

class Follows extends Notifier<List<FollowedFolder>> {
  String get _key => '${ref.read(cloudAccountProvider).project?.id ?? 0}';

  @override
  List<FollowedFolder> build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    final all = asJsonMap(ref.read(settingsProvider).extra['follows']);
    return [
      for (final f in asJsonList(all[_key]))
        if (asJsonMap(f)['id_bin'] is num) FollowedFolder.fromJson(asJsonMap(f)),
    ];
  }

  bool has(int id) => state.any((f) => f.id == id);

  void _save(List<FollowedFolder> items) {
    state = items;
    final key = _key;
    ref.read(settingsProvider.notifier).update((s) {
      final all = asJsonMap(s.extra['follows']);
      return s.copyWith(
        extra: {
          ...s.extra,
          'follows': {
            ...all,
            key: [for (final f in items) f.toJson()],
          },
        },
      );
    });
  }

  void follow(int id, String name) {
    if (has(id)) return;
    final items = [...state, FollowedFolder(id: id, name: name, lastSeen: DateTime.now())];
    _save(items.length > followLimit ? items.sublist(items.length - followLimit) : items);
  }

  void unfollow(int id) => _save([...state.where((f) => f.id != id)]);

  /// Everything up to now counts as seen.
  void markSeen(int id) => _save([
    for (final f in state) f.id == id ? FollowedFolder(id: f.id, name: f.name, lastSeen: DateTime.now()) : f,
  ]);
}

String _pad(int n) => '$n'.padLeft(2, '0');

/// The API's date filter takes local wall-clock time.
String localStamp(DateTime t) {
  final d = t.toLocal();
  return '${d.year}-${_pad(d.month)}-${_pad(d.day)}T${_pad(d.hour)}:${_pad(d.minute)}:${_pad(d.second)}';
}

/// The day part, for a Browse link filtered to what is new ("created from that day").
String localDay(DateTime t) => localStamp(t).substring(0, 10);

/// New files per followed folder since it was last seen (folders with nothing new left out).
final whatsNewProvider = FutureProvider<List<({FollowedFolder folder, int count})>>((ref) async {
  final items = ref.watch(followsProvider);
  if (items.isEmpty || !ref.read(cloudAccountProvider).signedIn) return const [];
  final api = ref.read(cloudApiProvider);
  final counts = await Future.wait([
    for (final f in items.take(followLimit))
      api
          .searchCount({'create_date_min': localStamp(f.lastSeen)}, parentBin: f.id)
          .then((n) => (folder: f, count: n), onError: (Object _) => (folder: f, count: 0)),
  ]);
  return [for (final c in counts) if (c.count > 0) c];
});

/// The Browse address of what is new in [f] (newest first).
String whatsNewHref(FollowedFolder f) =>
    Uri(path: '/search', queryParameters: {'bin': '${f.id}', 'created': '${localDay(f.lastSeen)}..', 'sort': 'newest'})
        .toString();
