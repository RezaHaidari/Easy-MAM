import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/json.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_ask.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_models.dart';
import '../../data/db/item_store.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_exports.dart';
import '../cloud/cloud_favorites.dart';
import '../library/library_controller.dart';
import 'ask_state.dart';
import 'logic/act.dart';
import 'logic/command.dart';
import 'logic/query.dart';
import 'logic/run.dart';
import 'logic/topics.dart';

// ---------------------------------------------------------------- Running many

/// A thrown error stops one item; its words go to the summary.
String describe(Object e) => e is CloudException ? e.message : '$e'.replaceFirst('Bad state: ', '');

/// One item's result.
class BulkResult<T> {
  const BulkResult(this.item, this.outcome, [this.reason]);
  final T item;

  /// "done", "skipped" or "failed".
  final String outcome;
  final String? reason;
}

/// What a run did: each item's result and the steps to reverse it, newest first.
class BulkRun<T> {
  BulkRun(this.results, {required this.cancelled, required this.undo});
  final List<BulkResult<T>> results;
  final bool cancelled;
  final List<Future<void> Function()> undo;

  List<T> get done => [for (final r in results) if (r.outcome == 'done') r.item];
  List<BulkResult<T>> get skipped => [for (final r in results) if (r.outcome == 'skipped') r];
  List<BulkResult<T>> get failed => [for (final r in results) if (r.outcome == 'failed') r];
}

/// Cancels a run between items.
class AskCancel {
  var cancelled = false;
  void cancel() => cancelled = true;
}

/// The context of one item's work: whether to stop, and how to undo what it changed.
class BulkContext {
  BulkContext(this.cancel, this._undo);
  final AskCancel cancel;
  final List<Future<void> Function()> _undo;

  /// Registers how to reverse a change that was just made (replayed newest first by Undo).
  void undo(Future<void> Function() op) => _undo.insert(0, op);
}

/// Runs [work] per item, a few at a time (the web's `runBulk`): null or "done" is done, a string
/// is a skip with that reason, a throw is a failure.
Future<BulkRun<T>> runBulk<T>(
  List<T> items,
  Future<String?> Function(T item, BulkContext ctx) work, {
  int concurrency = 4,
  AskCancel? cancel,
  void Function(int done, int total)? onProgress,
}) async {
  final stop = cancel ?? AskCancel();
  final results = List<BulkResult<T>?>.filled(items.length, null);
  final undo = <Future<void> Function()>[];
  var next = 0;
  var finished = 0;
  Future<void> worker() async {
    while (!stop.cancelled) {
      final i = next++;
      if (i >= items.length) return;
      final item = items[i];
      try {
        final out = await work(item, BulkContext(stop, undo));
        results[i] = out == null || out == 'done' ? BulkResult(item, 'done') : BulkResult(item, 'skipped', out == 'skipped' ? null : out);
      } catch (e) {
        if (stop.cancelled) return;
        results[i] = BulkResult(item, 'failed', describe(e));
      }
      finished++;
      onProgress?.call(finished, items.length);
    }
  }

  await Future.wait([for (var i = 0; i < math.min(concurrency, items.length); i++) worker()]);
  final list = results.whereType<BulkResult<T>>().toList();
  return BulkRun(list, cancelled: stop.cancelled && list.length < items.length, undo: undo);
}

/// Replays an undo log; the number of steps that could not be undone.
Future<int> replayUndo(List<Future<void> Function()> ops) async {
  var failed = 0;
  for (final op in ops) {
    try {
      await op();
    } catch (_) {
      failed++;
    }
  }
  return failed;
}

// ---------------------------------------------------------------- Moments

/// A little room before and after a spoken moment, so a cut does not start mid-word.
const _pad = 0.4;

bool isTimed(CloudAsset a) => a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio;

int? fileIdOf(CloudAsset a) {
  final v = a.raw['id_file'];
  return v is num && v > 0 ? v.toInt() : null;
}

List<Map<Object?, Object?>> _rawList(CloudAsset a, String key) => [
  for (final x in (a.raw[key] as List?) ?? const [])
    if (x is Map) x,
];

double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

/// Where something happens in a clip (said, written, a person), from the search's own findings
/// when it has them, else from the clip's transcript, text or faces (`momentsIn`).
Future<List<Moment>> momentsIn(CloudApi api, CloudAsset asset, MomentSpec spec, AskHit? hit) async {
  final said = spec.said;
  if (said != null) {
    final quick = [
      for (final s in [..._rawList(asset, 'matchedTranscriptSegments'), if (hit != null) ..._rawList(hit.asset, 'matchedTranscriptSegments')])
        if ('${s['text'] ?? ''}'.isNotEmpty && mentions('${s['text']}', said))
          Moment(start: _n(s['startMs']) / 1000, end: _n(s['endMs']) / 1000, label: '${s['text']}'),
    ];
    if (quick.isNotEmpty) return mergeMoments(quick, 0);
    final list = await api.askTranscript(asset.id);
    return mergeMoments([
      for (final s in list)
        if (mentions(s.text, said)) Moment(start: s.start, end: s.end, label: s.text),
    ], 0);
  }
  final text = spec.text;
  if (text != null) {
    final file = fileIdOf(asset);
    if (file == null) return const [];
    final list = await api.askOcr(file);
    return mergeMoments([
      for (final s in list)
        if (mentions(s.text, text)) Moment(start: s.start, end: s.end, label: s.text),
    ]);
  }
  final person = spec.person;
  if (person != null) {
    final quick = [
      for (final f in _rawList(hit?.asset ?? asset, 'faceMatches'))
        if (f['personId'] == person.id) Moment(start: _n(f['start']), end: _n(f['end']), label: person.name),
    ];
    final file = fileIdOf(asset);
    if (file == null) return mergeMoments(quick);
    final faces = (await api.askFacesOfFile(file)).where((f) => f.personId == person.id).toList();
    return mergeMoments(
      faces.isNotEmpty ? [for (final f in faces) Moment(start: f.start, end: f.end, label: person.name)] : quick,
    );
  }
  if (spec.found) return mergeMoments(foundMoments(asset, hit));
  return const [];
}

/// Works out what each clip gets (`planCommand`): where the markers go, which ranges are cut,
/// or why it is left out. Times may need the player ("here"), the clip's frame rate or length;
/// moments may need its transcript, text or faces (fetched here).
Future<List<PlanItem>> planCommand(
  CloudApi api,
  AskCommand cmd,
  List<AskHit> hits, {
  ({String id, double time})? here,
}) {
  final a = cmd.action;
  final spec = switch (a) {
    MarkerAction(:final moments) || TrimAction(:final moments) || CutAction(:final moments) => moments,
    _ => null,
  };
  return Future.wait([
    for (final hit in hits)
      () async {
        final asset = hit.asset;
        if (a is ImageAction) {
          return PlanItem(hit: hit, points: const [], ranges: const [], problem: asset.kind != CloudMediaKind.image ? PlanProblem.notImage : null);
        }
        if (a is! MarkerAction && a is! TrimAction && a is! CutAction) return PlanItem(hit: hit, points: const [], ranges: const []);
        if (!isTimed(asset)) return PlanItem(hit: hit, points: const [], ranges: const [], problem: PlanProblem.notMedia);
        final at = here != null && here.id == '${asset.id}' ? here.time : null;
        final duration = asset.durationSec;
        final fps = asset.fps > 0 ? asset.fps : 25.0;
        if (spec != null) {
          List<Moment> found;
          try {
            found = await momentsIn(api, asset, spec, hit);
          } catch (_) {
            found = const [];
          }
          if (found.isEmpty) return PlanItem(hit: hit, points: const [], ranges: const [], problem: PlanProblem.noMoments);
          if (a is MarkerAction) {
            return PlanItem(hit: hit, points: [for (final m in found) Moment(start: m.start, end: m.start, label: m.label)], ranges: const []);
          }
          return PlanItem(
            hit: hit,
            points: const [],
            ranges: [
              for (final m in found)
                Moment(
                  start: math.max(0, m.start - _pad),
                  end: math.min(duration > 0 ? duration : double.infinity, math.max(m.end, m.start + 1) + _pad),
                  label: m.label,
                ),
            ],
          );
        }
        if (a is MarkerAction) {
          final t = a.at != null ? secondsOf(a.at!, fps, at) : at;
          if (t == null) return PlanItem(hit: hit, points: const [], ranges: const [], problem: PlanProblem.needsTime);
          return PlanItem(hit: hit, points: [Moment(start: t, end: t)], ranges: const []);
        }
        final span = a is TrimAction ? a.span : (a as CutAction).span;
        final r = span == null ? null : rangeOf(span, duration, fps, at);
        if (r == null || r.end - r.start < 0.04) {
          return PlanItem(hit: hit, points: const [], ranges: const [], problem: PlanProblem.needsTime);
        }
        return PlanItem(hit: hit, points: const [], ranges: [Moment(start: r.start, end: r.end)]);
      }(),
  ]);
}

// ---------------------------------------------------------------- Running a command

/// What the card gives the run: names, tags, choices.
class RunOptions {
  const RunOptions({
    required this.name,
    required this.tags,
    required this.keepTrim,
    required this.output,
    required this.join,
    required this.names,
    this.share = false,
    this.stars,
    this.cancel,
    this.onProgress,
    this.folder,
    this.renames = const {},
    this.field,
  });

  final String name;
  final List<String> tags;

  /// Cut: also keep the range as a trim on the source.
  final bool keepTrim;
  final CutOutput output;

  /// Cut: one clip of the moments joined.
  final bool join;

  /// Cut to a new clip: also give each clip a public link when it is ready.
  final bool share;

  /// Rate: the stars to set (null clears).
  final int? stars;
  final AskCancel? cancel;
  final void Function(int done, int total)? onProgress;

  /// Default names in the request's language.
  final ({String marker, String trim, String Function(CloudAsset asset, Moment m) clip}) names;

  /// Move or copy: the folder chosen on the card.
  final ({int id, String name})? folder;

  /// Rename: each asset's new name.
  final Map<int, String> renames;

  /// A field: its name ("description" or a metadata field) and the value (null clears it).
  final ({String name, String? value})? field;
}

/// What was made, for the summary.
class ActResult {
  ActResult(this.run, {required this.made, required this.background, required this.clips});
  final BulkRun<PlanItem> run;
  final int made;

  /// Exports rendering in the background.
  final bool background;

  /// Clips to share: each completes with the new asset's id when it is rendered and saved.
  final List<({String name, Future<int> saved})> clips;
}

int _ms(double s) => math.max(0, (s * 1000).round());

/// The id of a trim just added (some servers answer 1 instead of the id: it is looked up then).
Future<int?> _addedMark(CloudApi api, int assetId, Object? answer, String name, int markIn) async {
  if (answer is num && answer > 1) return answer.toInt();
  final list = await api.marks(assetId);
  final same = list.where((m) => m.name == name && ((m.start * 1000).round() - markIn).abs() < 2).toList()
    ..sort((x, y) => y.id.compareTo(x.id));
  return same.firstOrNull?.id;
}

/// Renders [ranges] of [asset] (an export job) and follows it; then saves the file as a new asset
/// next to its source, or downloads it. Completes with the new asset's id (0 for a download).
Future<int> exportClip(
  ProviderContainer ref,
  CloudAsset asset,
  String name,
  List<Moment> ranges, {
  required bool asAsset,
  String description = '',
}) async {
  final api = ref.read(cloudApiProvider);
  final exports = ref.read(cloudExportsProvider.notifier);
  var job = await api.askStartExport(
    asset.id,
    [for (final r in ranges) (start: _ms(r.start), duration: math.max(40, _ms(r.end) - _ms(r.start)))],
    fileName: '$name.mp4',
  );
  exports.put(TrackedExport(job: job, label: name, asAsset: asAsset));
  final deadline = DateTime.now().add(const Duration(minutes: 30));
  while (!job.finished && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(seconds: 2));
    job = await api.exportStatus(job);
    exports.update(job.id, (e) => e.copyWith(job: job));
  }
  if (!job.completed) throw StateError(job.error ?? job.status);
  if (asAsset) {
    final saved = await api.exportAsAsset(job, name, description: description);
    exports.update(job.id, (e) => e.copyWith(savedAssetId: saved));
    return saved;
  }
  final url = await api.exportDownloadUrl(job);
  if (url.isNotEmpty) await launchUrl(Uri.parse(url));
  return 0;
}

/// Runs a command on the planned items (`runCommand`), keeping an undo log.
Future<ActResult> runCommand(ProviderContainer ref, AskCommand cmd, List<PlanItem> items, RunOptions opts) async {
  final api = ref.read(cloudApiProvider);
  final a = cmd.action;
  var made = 0;
  var background = false;
  final clips = <({String name, Future<int> saved})>[];
  final todo = [for (final i in items) if (i.problem == null) i];
  final run = await runBulk<PlanItem>(
    todo,
    (item, ctx) async {
      final asset = item.hit.asset;
      switch (a) {
        case TagAction() || UntagAction():
          final have = await api.tags(asset.id);
          final known = {for (final g in have) g.value.toLowerCase(): g};
          var changed = 0;
          for (final tag in opts.tags) {
            final existing = known[tag.toLowerCase()];
            if (a is TagAction) {
              if (existing != null) continue;
              final id = await api.askAddTag(asset.id, tag);
              changed++;
              ctx.undo(() async {
                final added = id != null && id > 1 ? id : (await api.tags(asset.id)).where((g) => g.value == tag).firstOrNull?.id;
                if (added != null) await api.deleteTag(added);
              });
            } else if (existing != null) {
              await api.deleteTag(existing.id);
              changed++;
              ctx.undo(() => api.askAddTag(asset.id, existing.value));
            }
          }
          made += changed;
          return changed > 0 ? null : (a is TagAction ? 'already-tagged' : 'no-such-tag');
        case MarkerAction() || TrimAction():
          final marker = a is MarkerAction;
          final list = marker ? item.points : item.ranges;
          for (final m in list) {
            final label = m.label;
            final name = opts.name.isNotEmpty
                ? opts.name
                : (label != null && label.isNotEmpty && list.length > 1 ? clipLabel(label) : (marker ? opts.names.marker : opts.names.trim));
            final markIn = _ms(m.start);
            final answer = await api.askAddTrimPoint(
              assetId: asset.id,
              name: name,
              description: label != null && label != name ? label : '',
              markIn: markIn,
              markOut: marker ? markIn : _ms(m.end),
              type: marker ? 1 : 0,
            );
            made++;
            ctx.undo(() async {
              final id = await _addedMark(api, asset.id, answer, name, markIn);
              if (id != null) await api.deleteMark(id);
            });
          }
          return null;
        case CutAction():
          final groups = opts.join && item.ranges.length > 1 ? [item.ranges] : [for (final r in item.ranges) [r]];
          for (final (gi, group) in groups.indexed) {
            final first = group.first;
            final name = opts.name.isNotEmpty
                ? (groups.length > 1 ? '${opts.name} ${gi + 1}' : opts.name)
                : opts.names.clip(asset, first);
            if (opts.keepTrim) {
              for (final (ri, r) in group.indexed) {
                final markName = group.length > 1 ? '$name (${ri + 1})' : name;
                final answer = await api.askAddTrimPoint(
                  assetId: asset.id,
                  name: markName,
                  description: r.label ?? '',
                  markIn: _ms(r.start),
                  markOut: _ms(r.end),
                  type: 0,
                );
                ctx.undo(() async {
                  final id = await _addedMark(api, asset.id, answer, markName, _ms(r.start));
                  if (id != null) await api.deleteMark(id);
                });
              }
            }
            final description = [for (final r in group) ?r.label].where((x) => x.isNotEmpty).join(' · ');
            final asAsset = opts.output == CutOutput.asset;
            // Cloud renders in the background; the exports list says when it is ready.
            final saved = exportClip(ref, asset, name, group, asAsset: asAsset, description: description);
            unawaited(saved.then((_) {}, onError: (Object _) {}));
            if (opts.share && asAsset) clips.add((name: name, saved: saved));
            background = true;
            made++;
          }
          return null;
        case MoveAction(:final copy):
          final folder = opts.folder;
          if (folder == null) throw StateError('no-folder');
          final from = asset.binId ?? 0;
          if (!copy && from == folder.id) return 'already-there';
          final shortcut = asset.raw['id_asset_shortcut'];
          if (copy) {
            await api.copyAssets([asset.id], folder.id);
          } else {
            await api.moveAssets([asset.id], folder.id);
          }
          made++;
          // A copy is a new asset somewhere else: nothing to put back. A move goes back to its folder.
          if (!copy && from > 0 && shortcut == null) ctx.undo(() => api.moveAssets([asset.id], from));
          return null;
        case DeleteAction():
          // A shortcut is removed as a shortcut (deleting by asset id would bin the original).
          final shortcut = asset.raw['id_asset_shortcut'];
          if (shortcut is num && shortcut > 0) {
            await api.askDeleteShortcut(shortcut.toInt());
          } else {
            await api.deleteAssets([asset.id]);
            ctx.undo(() => api.restore([asset.id]));
          }
          made++;
          return null;
        case RenameAction():
          final to = opts.renames[asset.id];
          if (to == null || to == asset.name) return 'same-name';
          await api.askEditAsset(asset.id, to, asset.description);
          made++;
          ctx.undo(() => api.askEditAsset(asset.id, asset.name, asset.description));
          return null;
        case FieldAction() || RateAction():
          final field = a is RateAction
              ? (name: ratingField, value: a.stars == null ? null : '${a.stars}')
              : (opts.field ?? (name: (a as FieldAction).field, value: a.value));
          if (fold(field.name) == 'description') {
            final before = asset.description;
            if (before == (field.value ?? '')) return 'already-set';
            await api.askEditAsset(asset.id, asset.name, field.value ?? '');
            made++;
            ctx.undo(() => api.askEditAsset(asset.id, asset.name, before));
            return null;
          }
          // A metadata field, by its name (without case or accents), on whichever page has it.
          final pages = await api.metadata(asset.id);
          final wanted = fold(field.name);
          final page = pages.where((p) => p.fields.any((f) => fold(f.name) == wanted)).firstOrNull;
          if (page == null) return a is RateAction ? 'no-field' : 'no-field';
          if (!page.canEdit) return 'no-permission';
          final before = page.fields.firstWhere((f) => fold(f.name) == wanted);
          if (before.value == (field.value ?? '')) return a is RateAction ? 'already-rated' : 'already-set';
          Future<void> write(String v) => api.saveMetadata(asset.id, page, {before.metadataId: v});
          await write(field.value ?? '');
          made++;
          ctx.undo(() => write(before.value));
          return null;
        case LabelAction(:final color):
          final labels = ref.read(askLabelsProvider.notifier);
          final before = labels.of(asset.id);
          if (before == color) return 'already-set';
          labels.set([asset.id], color);
          made++;
          ctx.undo(() async => labels.set([asset.id], before));
          return null;
        case BookmarkAction(:final on):
          final favorites = ref.read(cloudFavoritesProvider.notifier);
          if (favorites.has(asset.id) == on) return 'already-set';
          favorites.set([asset], on);
          made++;
          ctx.undo(() async => favorites.set([asset], !on));
          return null;
        default:
          return 'skipped';
      }
    },
    // Exports are heavier: two at a time.
    concurrency: a is CutAction ? 2 : 4,
    cancel: opts.cancel,
    onProgress: opts.onProgress,
  );
  return ActResult(run, made: made, background: background, clips: clips);
}

/// The project metadata field ratings are kept in (the web's `RATING_FIELD`).
const ratingField = 'Rating';

// ---------------------------------------------------------------- Colour labels

/// Colour labels of assets, kept on this device per project (the web's `useLabels`).
final askLabelsProvider = NotifierProvider<AskLabels, Map<int, String>>(AskLabels.new);

class AskLabels extends Notifier<Map<int, String>> {
  ItemStore? get _store {
    try {
      return ref.read(libraryProvider).store;
    } catch (_) {
      return null;
    }
  }

  String get _key => 'mam.labels@${ref.read(cloudAccountProvider).project?.id ?? 0}';

  @override
  Map<int, String> build() {
    ref.watch(cloudAccountProvider.select((s) => s.project?.id));
    final raw = asJsonMap(_store?.readPref(_key));
    return {
      for (final MapEntry(:key, :value) in raw.entries)
        if (int.tryParse(key) case final id? when value is String) id: value,
    };
  }

  String? of(int id) => state[id];

  void set(Iterable<int> ids, String? color) {
    final next = {...state};
    for (final id in ids) {
      if (color == null) {
        next.remove(id);
      } else {
        next[id] = color;
      }
    }
    state = next;
    _store?.writePref(_key, {for (final MapEntry(:key, :value) in next.entries) '$key': value});
  }
}

// ---------------------------------------------------------------- Folders

/// The project's folders with their paths ("News / 2026 / Archive"), read once (up to 600, kept
/// two minutes) for "move these to …".
typedef FolderNode = ({int id, String name, String path});

({DateTime at, List<FolderNode> list, bool truncated})? _folderCache;
Future<({List<FolderNode> list, bool truncated})>? _folderLoad;

Future<({List<FolderNode> list, bool truncated})> folderTree(CloudApi api, {int limit = 600}) {
  final cache = _folderCache;
  if (cache != null && DateTime.now().difference(cache.at) < const Duration(minutes: 2)) {
    return Future.value((list: cache.list, truncated: cache.truncated));
  }
  return _folderLoad ??= () async {
    final out = <FolderNode>[];
    final queue = <({int? parent, String path})>[(parent: null, path: '')];
    var truncated = false;
    while (queue.isNotEmpty && out.length < limit) {
      final next = queue.removeAt(0);
      for (final b in await api.bins(parent: next.parent)) {
        if (out.length >= limit) {
          truncated = true;
          break;
        }
        final node = (id: b.id, name: b.name, path: next.path.isEmpty ? b.name : '${next.path} / ${b.name}');
        out.add(node);
        queue.add((parent: b.id, path: node.path));
      }
    }
    truncated = truncated || queue.isNotEmpty;
    _folderCache = (at: DateTime.now(), list: out, truncated: truncated);
    return (list: out, truncated: truncated);
  }().whenComplete(() => _folderLoad = null);
}

/// Forgets the folders read (after a folder is made, renamed or moved).
void forgetFolders() => _folderCache = null;

/// Folders a name may mean, best first.
final askFoldersProvider = FutureProvider.autoDispose.family<List<FolderMatch>, String>((ref, name) async {
  if (name.trim().isEmpty) return const [];
  final tree = await folderTree(ref.read(cloudApiProvider));
  return matchFolders(name, [for (final f in tree.list) FolderEntry(id: f.id, name: f.name, path: f.path)]);
});

// ---------------------------------------------------------------- Sharing cut clips

final _live = <String>{};

/// Whether the links of this action are still being made in this run.
bool sharingNow(String turnId) => _live.contains(turnId);

/// "Cut … and share a link": gives each clip a public link (7 days, viewing only) once it is
/// saved, and writes it to the action's outcome (the web's `shareClips`).
void shareClips(ProviderContainer ref, String topicId, String turnId, List<({String name, Future<int> saved})> clips) {
  if (clips.isEmpty) return;
  _live.add(turnId);
  void setLink(int index, ClipLink link) {
    final store = ref.read(askTopicsProvider.notifier);
    final outcome = ref.read(askTopicsProvider).byId(topicId)?.turns.where((u) => u.id == turnId).firstOrNull?.outcome;
    final links = outcome?.links;
    if (outcome == null || links == null) return;
    store.setOutcome(topicId, turnId, outcome.copyWith(links: [for (final (i, l) in links.indexed) i == index ? link : l]));
  }

  unawaited(
    Future.wait([
      for (final (index, clip) in clips.indexed)
        () async {
          try {
            final assetId = await clip.saved;
            final link = await _linkWhenReady(ref.read(cloudApiProvider), assetId);
            setLink(index, ClipLink(name: clip.name, status: ClipLinkStatus.ready, url: link.url, assetId: assetId));
          } catch (e) {
            setLink(index, ClipLink(name: clip.name, status: ClipLinkStatus.failed, error: describe(e)));
          }
        }(),
    ]).whenComplete(() => _live.remove(turnId)),
  );
}

/// A public link for a new clip, tried again while the clip is still being saved.
Future<SharedLink> _linkWhenReady(CloudApi api, int assetId) async {
  Object? last;
  for (var i = 0; i < 12; i++) {
    try {
      return await api.share(
        id: assetId,
        folder: false,
        policy: SharePolicy(expiresAt: DateTime.now().add(const Duration(days: 7)), label: 'Shared clip'),
      );
    } catch (e) {
      last = e;
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }
  throw last ?? StateError('The link could not be made.');
}
