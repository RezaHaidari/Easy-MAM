import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud/cloud_api_search.dart';
import '../cloud/cloud_account.dart';
import '../library/library_controller.dart';

/// A followed folder: what is new in it since [lastSeen] counts (the web's `lib/follow.ts`).
class Followed {
  const Followed({required this.id, required this.name, required this.lastSeen});

  final int id;
  final String name;
  final DateTime lastSeen;

  Map<String, Object?> toJson() => {'id_bin': id, 'name': name, 'lastSeen': lastSeen.toUtc().toIso8601String()};

  static Followed? fromJson(Object? j) {
    if (j is! Map || j['id_bin'] is! int) return null;
    return Followed(
      id: j['id_bin'] as int,
      name: '${j['name'] ?? ''}',
      lastSeen: DateTime.tryParse('${j['lastSeen']}') ?? DateTime.now(),
    );
  }

  Followed seenNow() => Followed(id: id, name: name, lastSeen: DateTime.now());
}

/// The most folders counted (one small request each).
const followLimit = 20;

final followsProvider = NotifierProvider<Follows, List<Followed>>(Follows.new);

/// Followed folders: "what's new since I last looked", counted with the API's date filter. The
/// server has no subscriptions or e-mail, so this lives on this device (per server and project)
/// and shows in the app: the notification bell and the start page (What's new, WS2).
class Follows extends Notifier<List<Followed>> {
  String? get _key {
    final project = ref.read(cloudAccountProvider).project;
    return project == null ? null : 'follows@${ref.read(cloudClientProvider).server}#${project.id}';
  }

  @override
  List<Followed> build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    final key = _key;
    if (key == null) return const [];
    final raw = ref.read(libraryProvider).store.readPref(key);
    return [
      if (raw is List)
        for (final f in raw) ?Followed.fromJson(f),
    ];
  }

  void _save(List<Followed> items) {
    state = items;
    final key = _key;
    if (key != null) ref.read(libraryProvider).store.writePref(key, [for (final f in items) f.toJson()]);
  }

  bool has(int id) => state.any((f) => f.id == id);

  void follow(int id, String name) {
    if (has(id)) return;
    final items = [...state, Followed(id: id, name: name, lastSeen: DateTime.now())];
    _save(items.length > followLimit ? items.sublist(items.length - followLimit) : items);
  }

  void unfollow(int id) => _save([
    for (final f in state)
      if (f.id != id) f,
  ]);

  /// Everything up to now counts as seen.
  void markSeen(int id) => _save([for (final f in state) f.id == id ? f.seenNow() : f]);
}

String _pad(int n) => n.toString().padLeft(2, '0');

/// The API's date filter takes local wall-clock time.
String localStamp(DateTime at) {
  final d = at.toLocal();
  return '${d.year}-${_pad(d.month)}-${_pad(d.day)}T${_pad(d.hour)}:${_pad(d.minute)}:${_pad(d.second)}';
}

/// The day part, for a Browse link filtered to what is new ("created from that day").
String localDay(DateTime at) => localStamp(at).substring(0, 10);

/// A followed folder with new files.
class FolderNews {
  const FolderNews(this.folder, this.count);
  final Followed folder;
  final int count;
}

/// New files per followed folder since it was last seen (folders with nothing new are left
/// out); read again every ten minutes.
final whatsNewProvider = FutureProvider<List<FolderNews>>((ref) async {
  final items = ref.watch(followsProvider);
  if (items.isEmpty) return const [];
  final timer = Timer(const Duration(minutes: 10), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  final api = ref.read(cloudApiProvider);
  final counts = await Future.wait([
    for (final f in items.take(followLimit))
      api
          .searchStructured({'create_date_min': localStamp(f.lastSeen)}, limit: 10, parentBin: f.id)
          .then((page) => FolderNews(f, page.total))
          .catchError((Object _) => FolderNews(f, 0)),
  ]);
  return [
    for (final c in counts)
      if (c.count > 0) c,
  ];
});

/// Followed folders with new files: they count as unread in the bell.
final newFolderCountProvider = Provider<int>((ref) => ref.watch(whatsNewProvider).value?.length ?? 0);
