import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';


import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart' show timecode;
import '../../core/json.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/menu_entries.dart';
import 'cloud_account.dart';
import 'cloud_asset_vision.dart';
import 'cloud_asset_tabs.dart';
import 'cloud_capabilities.dart';

/// Who is in a clip, on the asset page: the People side tab (the web's
/// components/face/asset-people.tsx) and the face boxes on the picture
/// (components/face/face-boxes.tsx), with the bits of lib/face/queries.ts they use: the face
/// jobs of the asset, polled every 3 s while the latest waits or runs, and the faces reloaded
/// once it is done.

// ---- data ------------------------------------------------------------------------------------

/// The face analysis jobs of an asset, newest first. Asked again every 3 s while the latest
/// waits or runs (the web's `useFaceJobsOfAsset`).
final faceJobsOfAssetProvider = FutureProvider.autoDispose.family<List<AssetJob>, int>((ref, assetId) async {
  final jobs = await ref.read(cloudApiProvider).assetJobsOfType(assetId, faceJobType, 'Face_Vector_Generation');
  final latest = jobs.firstOrNull;
  if (latest != null && (latest.state == AssetJobState.pending || latest.state == AssetJobState.active)) {
    final timer = Timer(const Duration(seconds: 3), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return jobs;
});

/// The face boxes of a file, ready to look up by time (empty until its faces are loaded).
final fileFaceIndexProvider = Provider.autoDispose.family<FaceIndex, int>((ref, fileId) {
  final faces = ref.watch(fileFacesProvider(fileId)).value;
  return faces == null ? FaceIndex.empty : FaceIndex.of(faces);
});

typedef _Person = ({int id, String? name, bool labelled, int media, int? thumbnailFaceId});

/// Person cards whose name matches [q] (first page), for "Who is this?".
final _personsProvider = FutureProvider.autoDispose.family<List<_Person>, String>((ref, q) async {
  final data = asJsonMap(
    await ref.read(cloudApiProvider).client.get('Face/persons', query: {'q': q.trim(), 'offset': 0, 'limit': 30}),
  );
  return [
    for (final raw in asJsonList(data['items']))
      if (asJsonMap(raw) case final p)
        (
          id: asIntOr(p['id_person'], 0),
          name: '${p['name'] ?? ''}'.trim().isEmpty ? null : '${p['name']}',
          labelled: p['is_labelled'] is bool ? p['is_labelled'] as bool : '${p['name'] ?? ''}'.trim().isNotEmpty,
          media: asIntOr(p['media_count'], 0),
          thumbnailFaceId: (p['thumbnail_face_id'] as num?)?.toInt(),
        ),
  ];
});

Future<void> _renamePerson(CloudApi api, int id, String name) =>
    api.client.send('PATCH', 'Face/persons/$id', body: {'name': name.trim()});

/// Everything of [source] moves to [target], which keeps its name and picture.
Future<void> _mergePerson(CloudApi api, int source, int target) =>
    api.client.post('Face/persons/$source/merge', body: {'targetPersonId': target});

/// Ids of the faces like [faceId] (at the "Balanced" strictness, 0.55).
Future<Set<int>> _similarFaceIds(CloudApi api, int faceId) async {
  final data = asJsonMap(await api.client.get('Face/faces/$faceId/similar', query: {'threshold': 0.55, 'limit': 100}));
  return {for (final f in asJsonList(data['items'])) asIntOr(asJsonMap(f)['id_file_face'], 0)};
}

Future<void> _retryFaceJob(CloudApi api, int jobId) => api.client.post('Face/jobs/$jobId/retry');

/// A face error in plain words, else the server's message.
String faceErrorMessage(Object e, AppLocalizations l10n) {
  final code = e is CloudException ? e.code : '';
  return switch (code) {
    'already_assigned' => l10n.assetPeopleErrAlreadyAssigned,
    'rejection_conflict' => l10n.assetPeopleErrRejectionConflict,
    'already_completed' => l10n.assetPeopleErrAlreadyCompleted,
    'job_exists' => l10n.assetPeopleErrJobExists,
    'retry_existing' || 'not_failed' => l10n.assetPeopleErrNotFailed,
    'queue_unavailable' => l10n.assetPeopleErrQueue,
    'face_disabled' => l10n.assetPeopleErrDisabled,
    _ => e is CloudException ? e.message : '$e',
  };
}

/// Why a job failed, from its result ("L*FailedL*: no faces" → "no faces"; the web's
/// `jobResult(...).detail`).
String _jobDetail(String raw) {
  final text = raw.trim();
  final m =
      RegExp(r'^L[*\d]?\s*([A-Za-z_ ]+?)\s*L[*\d]?\s*[:\-–]?\s*([\s\S]*)$').firstMatch(text) ??
      RegExp(
        r'^(success(?:ed|ful)?|succeeded|completed?|finished|fail(?:ed|ure)?|error|cancell?ed)\b\s*[:\-–.]?\s*([\s\S]*)$',
        caseSensitive: false,
      ).firstMatch(text);
  if (m == null) return '';
  return (m[2] ?? '')
      .replaceAllMapped(RegExp(r'L[*\d]([^*]+?)L[*\d]'), (x) => x[1]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// A face crop's address, with the project the session is in.
String _cropUrl(CloudClient client, String path) =>
    client.api(path, {'id_project': client.session?.token.project.id}).toString();

void _toast(BuildContext context, String title, {String? description}) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: description == null
          ? Text(title)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(description),
              ],
            ),
    ),
  );
}

// ---- grouping --------------------------------------------------------------------------------

/// The faces of one person in this clip.
@immutable
class PersonRow {
  const PersonRow({required this.personId, required this.name, required this.faces, required this.best});

  final int personId;
  final String? name;
  final List<AssetFace> faces;

  /// The sharpest crop, for the row's picture.
  final AssetFace best;
}

List<Span> _spans(Iterable<AssetFace> faces) => [for (final f in faces) (start: f.start, end: f.end)];

/// The faces of a file grouped by person: named first, then by time on screen; unnamed faces
/// apart ([loose]). Rejected matches are left out.
({List<PersonRow> rows, List<AssetFace> loose}) groupFaces(List<AssetFace> faces) {
  final groups = <int, List<AssetFace>>{};
  final loose = <AssetFace>[];
  for (final f in faces) {
    if (f.status == 'rejected') continue;
    final id = f.personId;
    if (id == null) {
      loose.add(f);
    } else {
      (groups[id] ??= []).add(f);
    }
  }
  final rows = [
    for (final MapEntry(key: personId, value: list) in groups.entries)
      PersonRow(
        personId: personId,
        name: list.map((f) => f.personName).firstWhere((n) => n != null && n.isNotEmpty, orElse: () => null),
        faces: list,
        best: list.reduce((a, b) => b.quality > a.quality ? b : a),
      ),
  ];
  // Stable, as the web's sort: equal rows keep the order they were first seen in.
  final time = {for (final r in rows) r.personId: screenTime(_spans(r.faces))};
  final order = {for (final (i, r) in rows.indexed) r.personId: i};
  rows.sort((a, b) {
    final named = (b.name != null ? 1 : 0) - (a.name != null ? 1 : 0);
    if (named != 0) return named;
    final t = time[b.personId]!.compareTo(time[a.personId]!);
    return t != 0 ? t : order[a.personId]!.compareTo(order[b.personId]!);
  });
  return (rows: rows, loose: loose);
}

String _personLabel(String? name, AppLocalizations l10n) => name ?? l10n.searchUnknownPerson;

// ---- the People tab --------------------------------------------------------------------------

/// Who is in this clip, when, and how to name them: analysis on request (and its progress), one
/// row per person with where they appear, and the faces nobody has named yet to pick and name
/// together.
class AssetPeoplePanel extends ConsumerStatefulWidget {
  const AssetPeoplePanel({
    super.key,
    required this.asset,
    required this.fps,
    required this.duration,
    required this.time,
    required this.onSeek,
    required this.canEdit,
    this.focus,
  });

  final CloudAsset asset;
  final double fps;
  final double duration;
  final ValueListenable<double> time;
  final ValueChanged<double> onSeek;
  final bool canEdit;

  /// A face picked elsewhere (the timeline, a box on the picture): its person is shown; a face
  /// nobody named is picked, ready to name. [n] changes with every pick.
  final ({int id, int n})? focus;

  @override
  ConsumerState<AssetPeoplePanel> createState() => _AssetPeoplePanelState();
}

class _AssetPeoplePanelState extends ConsumerState<AssetPeoplePanel> {
  List<int> _chosen = const [];
  bool _gathering = false;
  bool _starting = false;

  /// What "Select similar" (or a copy) did, said in the "Who is this?" bar.
  String? _note;

  /// The row lit up by a pick elsewhere: `p<personId>`, or `loose`.
  String? _flash;
  int _shownFocus = 0;
  Timer? _flashTimer;
  ({int id, AssetJobState state})? _seen;

  final _nameFocus = FocusNode();
  final _scroll = ScrollController();
  final _rowKeys = <int, GlobalKey>{};
  final _looseKey = GlobalKey();

  List<AssetFace>? _groupedOf;
  ({List<PersonRow> rows, List<AssetFace> loose}) _grouped = (rows: const [], loose: const []);

  @override
  void dispose() {
    _flashTimer?.cancel();
    _nameFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  int? get _fileId => fileIdOf(widget.asset.raw);

  void _refresh() {
    final fileId = _fileId;
    if (fileId != null) ref.invalidate(fileFacesProvider(fileId));
    ref.invalidate(faceJobsOfAssetProvider(widget.asset.id));
  }

  /// Reloads the faces when the latest analysis has just finished.
  void _track(AssetJob? latest) {
    final before = _seen;
    _seen = latest == null ? null : (id: latest.id, state: latest.state);
    if (latest?.state == AssetJobState.completed &&
        before != null &&
        (before.id != latest!.id || before.state != AssetJobState.completed)) {
      final fileId = _fileId;
      if (fileId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.invalidate(fileFacesProvider(fileId));
        });
      }
    }
  }

  /// Picked elsewhere: the person's row lights up (and comes into view); a face nobody named is
  /// picked, so "Who is this?" is ready.
  void _applyFocus(List<PersonRow> rows, List<AssetFace> loose) {
    final focus = widget.focus;
    if (focus == null || focus.n == _shownFocus) return;
    _shownFocus = focus.n;
    String? flash;
    final owner = rows.where((r) => r.faces.any((f) => f.id == focus.id)).firstOrNull;
    if (owner != null) {
      flash = 'p${owner.personId}';
    } else if (loose.any((f) => f.id == focus.id)) {
      flash = 'loose';
      if (widget.canEdit) _chosen = [focus.id];
    }
    if (flash == null) return;
    _flash = flash;
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _flash = null);
    });
    final key = flash == 'loose' ? _looseKey : _rowKeys[owner?.personId];
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(key?.currentContext));
  }

  /// Scrolls [target] into view the shortest way (`block: "nearest"`).
  void _reveal(BuildContext? target) {
    final box = target?.findRenderObject();
    if (box == null || !_scroll.hasClients) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    final pos = _scroll.position;
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final bottom = viewport.getOffsetToReveal(box, 1).offset;
    var to = pos.pixels;
    if (pos.pixels > top) {
      to = top;
    } else if (pos.pixels < bottom) {
      to = math.min(top, bottom);
    }
    to = to.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (to != pos.pixels) {
      unawaited(
        pos.animateTo(to, duration: MamMotion.of(context, const Duration(milliseconds: 300)), curve: Curves.easeOut),
      );
    }
  }

  Future<void> _analyse(int fileId) async {
    final l10n = context.l10n;
    setState(() => _starting = true);
    try {
      await ref.read(cloudApiProvider).startFaceJobs([fileId]);
      if (mounted) _toast(context, l10n.assetPeopleFindingFaces, description: l10n.assetPeopleProgressHere);
    } catch (e) {
      if (mounted) _toast(context, l10n.assetPeopleCouldNotStart, description: faceErrorMessage(e, l10n));
    } finally {
      if (mounted) {
        _refresh();
        setState(() => _starting = false);
      }
    }
  }

  Future<void> _retry(int jobId) async {
    final l10n = context.l10n;
    try {
      await _retryFaceJob(ref.read(cloudApiProvider), jobId);
    } catch (e) {
      if (mounted) _toast(context, l10n.assetPeopleCouldNotRetry, description: faceErrorMessage(e, l10n));
    } finally {
      if (mounted) _refresh();
    }
  }

  /// Runs a change, says how it went, and reloads the faces either way.
  Future<void> _change(Future<void> Function() run, {required String failed, String? done, String? doneBody}) async {
    final l10n = context.l10n;
    try {
      await run();
      if (done != null && mounted) _toast(context, done, description: doneBody);
    } catch (e) {
      if (mounted) _toast(context, failed, description: faceErrorMessage(e, l10n));
    } finally {
      if (mounted) _refresh();
    }
  }

  Future<void> _review(List<int> ids, String action, {required String failed, String? done, String? doneBody}) {
    final api = ref.read(cloudApiProvider);
    return _change(
      () => Future.wait([for (final id in ids) api.reviewAssetFace(id, action)]),
      failed: failed,
      done: done,
      doneBody: doneBody,
    );
  }

  List<MenuEntry> _personMenu(PersonRow row) {
    final l10n = context.l10n;
    return [
      if (row.name != null)
        MenuItem(
          label: l10n.pgRename,
          icon: LucideIcons.pencil,
          onSelect: () async {
            final value = await promptText(
              context,
              title: l10n.assetPeopleRenamePerson,
              message: l10n.assetPeopleRenameBody,
              label: l10n.pgFieldName,
              initial: row.name ?? '',
              confirmLabel: l10n.save,
            );
            if (value == null || value.trim().isEmpty || !mounted) return;
            final api = ref.read(cloudApiProvider);
            await _change(() => _renamePerson(api, row.personId, value), failed: l10n.assetPeopleCouldNotSaveName);
          },
        ),
      MenuItem(
        label: l10n.assetPeopleYesThem,
        icon: LucideIcons.userCheck,
        onSelect: () => _review(
          [for (final f in row.faces) f.id],
          'confirm',
          failed: l10n.assetPeopleCouldNotConfirm,
          done: l10n.assetPeopleConfirmed,
        ),
      ),
      MenuItem(
        label: l10n.assetPeopleNotThem,
        icon: LucideIcons.userX,
        onSelect: () => _review(
          [for (final f in row.faces) f.id],
          'reject',
          failed: l10n.assetPeopleCouldNotChangePerson,
          done: l10n.assetPeopleSeparated,
          doneBody: l10n.assetPeopleSeparatedBody,
        ),
      ),
      MenuItem(
        label: l10n.assetPeopleUseAsPicture,
        icon: LucideIcons.image,
        onSelect: () {
          final t = widget.time.value;
          final here = row.faces.where((f) => t >= f.start && t <= f.end).firstOrNull ?? row.best;
          _review(
            [here.id],
            'thumbnail',
            failed: l10n.assetPeopleCouldNotChangePicture,
            done: l10n.assetPeoplePictureChanged,
          );
        },
      ),
      const MenuSeparator(),
      MenuItem(
        label: l10n.assetPeopleEverywhere,
        icon: LucideIcons.users,
        onSelect: () => unawaited(context.push('/people?id=${row.personId}')),
      ),
      MenuItem(
        label: l10n.assetPeopleFindClips,
        icon: LucideIcons.search,
        onSelect: () => unawaited(context.push('/search?face=${row.personId}')),
      ),
    ];
  }

  /// Faces nobody named yet that look like [seeds], picked together with [scope]. The result is
  /// said in the "Who is this?" bar, not in a notification that would cover it.
  Future<void> _pickLike(List<AssetFace> seeds, List<int> scope, List<AssetFace> loose) async {
    if (seeds.isEmpty) return;
    final l10n = context.l10n;
    setState(() {
      _gathering = true;
      _note = null;
    });
    try {
      final api = ref.read(cloudApiProvider);
      // A few seeds are enough: similar faces of similar faces are mostly the same ones.
      final found = await Future.wait([for (final f in seeds.take(8)) _similarFaceIds(api, f.id)]);
      final ids = {for (final s in found) ...s};
      final base = {...scope, for (final f in seeds) f.id};
      final next = {
        ...base,
        for (final x in loose)
          if (ids.contains(x.id)) x.id,
      }.take(200).toList();
      final added = next.length - base.length;
      if (!mounted) return;
      setState(() {
        _chosen = next;
        _note = added > 0 ? l10n.assetPeopleSimilarAdded(added) : l10n.assetPeopleNoMoreLike;
      });
    } catch (e) {
      if (mounted) setState(() => _note = faceErrorMessage(e, l10n));
    } finally {
      if (mounted) setState(() => _gathering = false);
    }
  }

  List<MenuEntry> _faceMenu(AssetFace face, List<int> scope, List<int> picked, List<AssetFace> loose) {
    final l10n = context.l10n;
    return [
      MenuItem(
        label: l10n.assetPeopleNameFaces(math.max(1, scope.length)),
        icon: LucideIcons.userPlus,
        onSelect: () => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _nameFocus.requestFocus();
        }),
      ),
      MenuItem(
        label: l10n.assetPeopleSelectLike,
        icon: LucideIcons.scanFace,
        onSelect: () => unawaited(_pickLike([face], scope, loose)),
      ),
      MenuItem(label: l10n.playFromHere, icon: LucideIcons.play, onSelect: () => widget.onSeek(face.start)),
      // While faces are picked, nothing pops up over the "Who is this?" bar.
      MenuItem(
        label: l10n.assetPeopleCopyTimecode,
        icon: LucideIcons.copy,
        onSelect: () async {
          await Clipboard.setData(ClipboardData(text: timecode(face.start, widget.fps)));
          if (!mounted) return;
          if (picked.isNotEmpty) {
            setState(() => _note = l10n.assetPeopleTimecodeCopied);
          } else {
            _toast(context, l10n.copied);
          }
        },
      ),
      const MenuSeparator(),
      if (picked.length < math.min(loose.length, 200))
        MenuItem(
          label: l10n.selectAll,
          icon: LucideIcons.checkSquare,
          onSelect: () => setState(() => _chosen = [for (final f in loose.take(200)) f.id]),
        ),
      if (picked.isNotEmpty)
        MenuItem(
          label: l10n.shortcutsClearSelection,
          icon: LucideIcons.x,
          onSelect: () => setState(() => _chosen = const []),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final asset = widget.asset;
    final fileId = _fileId;
    final on = ref.watch(faceAvailableProvider).value ?? false;
    if (fileId == null) return MamEmpty(title: l10n.assetPeopleNothingToAnalyse, body: l10n.assetPeopleNoMediaFile);

    final jobs = on && asset.id > 0 ? ref.watch(faceJobsOfAssetProvider(asset.id)).value : null;
    final latest = jobs?.firstOrNull;
    _track(latest);
    final running = latest?.state == AssetJobState.pending || latest?.state == AssetJobState.active;
    final banner = _JobBanner(job: latest, pending: _starting, onRetry: widget.canEdit ? _retry : null);

    final faces = on ? ref.watch(fileFacesProvider(fileId)) : null;
    if (faces != null && !faces.hasValue && faces.hasError) {
      final e = faces.error!;
      return MamErrorState(
        message: faceErrorMessage(e, l10n),
        what: l10n.assetPeopleWhat,
        forbidden: e is CloudException && e.status == 403,
        onRetry: () => ref.invalidate(fileFacesProvider(fileId)),
      );
    }
    final list = faces?.value;
    if (list == null) return const MamLoading();

    if (!identical(list, _groupedOf)) {
      _groupedOf = list;
      _grouped = groupFaces(list);
    }
    final (:rows, :loose) = _grouped;
    _applyFocus(rows, loose);
    // Only faces still waiting for a name (named ones leave the list when the faces reload).
    final looseIds = {for (final f in loose) f.id};
    final picked = [
      for (final id in _chosen)
        if (looseIds.contains(id)) id,
    ];
    final analysed = list.isNotEmpty || latest?.state == AssetJobState.completed;

    if (!analysed) {
      return ListView(
        key: const ValueKey('asset-people'),
        padding: EdgeInsets.zero,
        children: [
          banner,
          if (!running && !_starting)
            Padding(
              key: const ValueKey('face-not-analysed'),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.surface3,
                      border: Border.all(color: c.line),
                    ),
                    child: Icon(LucideIcons.scanFace, size: 20, color: c.accent),
                  ),
                  const SizedBox(height: Gap.md),
                  Text(
                    l10n.assetPeopleFindWho,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                  ),
                  const SizedBox(height: 4),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Text(
                      l10n.assetPeopleFindWhoBody,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgMuted, height: 1.35),
                    ),
                  ),
                  if (widget.canEdit && latest?.state != AssetJobState.failed) ...[
                    const SizedBox(height: Gap.md),
                    MamButton.primary(
                      label: l10n.assetPeopleFindPeople,
                      icon: LucideIcons.scanFace,
                      onPressed: () => _analyse(fileId),
                    ),
                  ] else if (!widget.canEdit) ...[
                    const SizedBox(height: Gap.md),
                    Text(
                      l10n.assetPeopleEditorCanStart,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ],
                ],
              ),
            ),
        ],
      );
    }

    if (rows.isEmpty && loose.isEmpty) {
      return Column(
        key: const ValueKey('asset-people'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          banner,
          Expanded(
            child: MamEmpty(title: l10n.assetPeopleNoFaces, body: l10n.assetPeopleNoFacesBody),
          ),
        ],
      );
    }

    final pickedFaces = [
      for (final f in loose)
        if (picked.contains(f.id)) f,
    ];
    final someToName = rows.any((r) => r.name == null) || loose.isNotEmpty;
    _rowKeys.removeWhere((id, _) => !rows.any((r) => r.personId == id));

    return Column(
      key: const ValueKey('asset-people'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        banner,
        Expanded(
          child: Semantics(
            label: l10n.assetPeopleOnScreen,
            container: true,
            child: CustomScrollView(
              controller: _scroll,
              slivers: [
                if (AssetTabTools.visibleOf(context))
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: Row(
                        children: [
                          Icon(LucideIcons.users, size: 14, color: c.fgFaint),
                          const SizedBox(width: Gap.sm),
                          Text(
                            l10n.assetPeopleCount(rows.length),
                            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                          ),
                          if (someToName) ...[
                            const SizedBox(width: Gap.sm),
                            Flexible(
                              child: Text(
                                '· ${l10n.assetPeopleSomeToName}',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: MamType.xs, color: c.warn),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                SliverList.list(
                  children: [
                    for (final row in rows)
                      _PersonRowView(
                        key: _rowKeys.putIfAbsent(row.personId, GlobalKey.new),
                        row: row,
                        fps: widget.fps,
                        duration: widget.duration,
                        time: widget.time,
                        onSeek: widget.onSeek,
                        canEdit: widget.canEdit,
                        menu: () => _personMenu(row),
                        flash: _flash == 'p${row.personId}',
                        onSaved: _refresh,
                      ),
                  ],
                ),
                if (loose.isNotEmpty)
                  SliverMainAxisGroup(
                    slivers: [
                      const SliverToBoxAdapter(child: SizedBox(height: 10)),
                      PinnedHeaderSliver(
                        child: _LooseBar(
                          count: loose.length,
                          canEdit: widget.canEdit,
                          picked: picked.length,
                          all: picked.length == loose.length,
                          gathering: _gathering,
                          onSimilar: () => unawaited(_pickLike(pickedFaces, picked, loose)),
                          onAll: () => setState(
                            () => _chosen = picked.length == loose.length
                                ? const []
                                : [for (final f in loose.take(200)) f.id],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Container(
                          key: _looseKey,
                          padding: EdgeInsets.fromLTRB(12, widget.canEdit && picked.isEmpty ? 4 : 8, 12, 10),
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: c.line)),
                          ),
                          child: Column(
                            key: const ValueKey('loose-faces'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.canEdit && picked.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    isDesktopPlatform ? l10n.assetPeopleClickHint : l10n.assetPeopleTapHint,
                                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                                  ),
                                ),
                              _FaceGrid(
                                faces: loose,
                                selected: widget.canEdit ? picked : const [],
                                onSelect: (ids) {
                                  if (!widget.canEdit) return;
                                  setState(() {
                                    _note = null;
                                    _chosen = ids;
                                  });
                                },
                                onOpen: (f) => widget.onSeek(f.start),
                                size: 64,
                                fps: widget.fps,
                                label: l10n.assetPeopleFacesNotIdentified,
                                menu: widget.canEdit
                                    ? (f, scope) => _faceMenu(f, scope, picked, loose)
                                    : (f, _) => [
                                        MenuItem(
                                          label: l10n.playFromHere,
                                          icon: LucideIcons.play,
                                          onSelect: () => widget.onSeek(f.start),
                                        ),
                                      ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        // Who is this: kept at the bottom while faces are picked, wherever the list is scrolled.
        if (widget.canEdit && picked.isNotEmpty)
          Container(
            key: const ValueKey('who-is-this-bar'),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(top: BorderSide(color: c.line)),
              boxShadow: [
                BoxShadow(
                  offset: const Offset(0, -6),
                  blurRadius: 16,
                  spreadRadius: -8,
                  color: Colors.black.withValues(alpha: 0.5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _PickedStack(faces: pickedFaces.take(4).toList(), ring: c.surface2),
                    const SizedBox(width: Gap.sm),
                    Text(
                      l10n.assetPeopleSelected(picked.length),
                      style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.fg),
                    ),
                    if (_gathering) ...[const SizedBox(width: Gap.sm), const MamSpinner(size: 14)],
                    const Spacer(),
                    _TextAction(
                      icon: LucideIcons.x,
                      label: l10n.clear,
                      color: c.fgMuted,
                      hover: c.fg,
                      onPressed: () => setState(() {
                        _note = null;
                        _chosen = const [];
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_note != null && !_gathering)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _note!,
                        key: const ValueKey('who-is-this-note'),
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ),
                  ),
                _WhoIsThis(
                  faces: picked,
                  focusNode: _nameFocus,
                  placeholder: l10n.assetPeopleWhoIsThis,
                  compact: true,
                  above: true,
                  autofocus: true,
                  onDone: (_, _) => setState(() => _chosen = const []),
                  onSaved: _refresh,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The latest face analysis of a clip while it waits or runs, or why it failed (with Retry).
class _JobBanner extends StatelessWidget {
  const _JobBanner({required this.job, required this.pending, this.onRetry});

  final AssetJob? job;
  final bool pending;
  final ValueChanged<int>? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final job = this.job;
    if (pending || job?.state == AssetJobState.pending || job?.state == AssetJobState.active) {
      final progress = job?.state == AssetJobState.active ? job!.progress : 0;
      return Container(
        key: const ValueKey('face-progress'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  MamSpinner(size: 14, color: c.accent),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text(
                      job?.state == AssetJobState.active ? l10n.assetPeopleFinding(progress) : l10n.assetPeopleWaiting,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Semantics(
                label: l10n.assetPeopleProgressLabel,
                value: '$progress%',
                child: MamMeter(value: progress.toDouble(), max: 100),
              ),
            ],
          ),
        ),
      );
    }
    if (job?.state != AssetJobState.failed) return const SizedBox.shrink();
    final detail = _jobDetail(job!.result);
    return Container(
      key: const ValueKey('face-failed'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.05),
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.alertTriangle, size: 14, color: c.danger),
          ),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.assetPeopleDidNotFinish,
                  style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.fg),
                ),
                if (detail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Tooltip(
                      message: detail,
                      child: Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: Gap.sm),
            MamButton(
              label: l10n.retry,
              icon: LucideIcons.rotateCcw,
              size: MamButtonSize.xs,
              onPressed: () => onRetry!(job.id),
            ),
          ],
        ],
      ),
    );
  }
}

/// The bar over the faces nobody named, kept at the top while they scroll.
class _LooseBar extends StatelessWidget {
  const _LooseBar({
    required this.count,
    required this.canEdit,
    required this.picked,
    required this.all,
    required this.gathering,
    required this.onSimilar,
    required this.onAll,
  });

  final int count;
  final bool canEdit;
  final int picked;
  final bool all;
  final bool gathering;
  final VoidCallback onSimilar;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
        child: Container(
          key: const ValueKey('loose-faces-bar'),
          color: c.surface1.withValues(alpha: 0.95),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          // flex-wrap: the actions go to the end, or onto a line of their own when narrow.
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Gap.md,
            runSpacing: 4,
            children: [
              Wrap(
                spacing: Gap.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.assetPeopleNotIdentified,
                    style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.fg),
                  ),
                  Text(
                    l10n.assetPeopleFaces(count),
                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                  ),
                ],
              ),
              if (canEdit)
                Wrap(
                  spacing: Gap.md,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _TextAction(
                      key: const ValueKey('select-similar-faces'),
                      icon: LucideIcons.scanFace,
                      busy: gathering,
                      label: l10n.assetPeopleSelectSimilar,
                      tooltip: picked > 0 ? l10n.assetPeopleSimilarHint : l10n.assetPeoplePickFirst,
                      color: c.accent,
                      underline: true,
                      onPressed: picked == 0 || gathering ? null : onSimilar,
                    ),
                    _TextAction(
                      icon: LucideIcons.checkSquare,
                      label: all ? l10n.clear : l10n.selectAll,
                      color: c.accent,
                      underline: true,
                      onPressed: onAll,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A link-like button with a small icon (xs text): accent, underlined on hover; faint when off.
class _TextAction extends StatefulWidget {
  const _TextAction({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
    this.hover,
    this.tooltip,
    this.busy = false,
    this.underline = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color? hover;
  final String? tooltip;
  final bool busy;
  final bool underline;
  final VoidCallback? onPressed;

  @override
  State<_TextAction> createState() => _TextActionState();
}

class _TextActionState extends State<_TextAction> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.onPressed != null;
    final color = !on ? c.fgFaint : (_hover && widget.hover != null ? widget.hover! : widget.color);
    Widget child = MouseRegion(
      cursor: on ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: Semantics(
          button: true,
          enabled: on,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.busy) MamSpinner(size: 14, color: color) else Icon(widget.icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: MamType.xs,
                  color: color,
                  decoration: on && _hover && widget.underline ? TextDecoration.underline : null,
                  decorationColor: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (widget.tooltip != null) child = Tooltip(message: widget.tooltip, child: child);
    return child;
  }
}

/// Up to four picked faces, overlapping, each ringed in the bar's colour.
class _PickedStack extends StatelessWidget {
  const _PickedStack({required this.faces, required this.ring});

  final List<AssetFace> faces;
  final Color ring;

  @override
  Widget build(BuildContext context) {
    if (faces.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: 24 + 18.0 * (faces.length - 1),
      height: 24,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, f) in faces.indexed)
            Positioned(
              left: i * 18.0 - 2,
              top: -2,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
                padding: const EdgeInsets.all(2),
                child: _FaceImage(path: f.thumbnailPath, round: true),
              ),
            ),
        ],
      ),
    );
  }
}

// ---- a person -------------------------------------------------------------------------------

class _PersonRowView extends StatelessWidget {
  const _PersonRowView({
    super.key,
    required this.row,
    required this.fps,
    required this.duration,
    required this.time,
    required this.onSeek,
    required this.canEdit,
    required this.menu,
    required this.flash,
    required this.onSaved,
  });

  final PersonRow row;
  final double fps;
  final double duration;
  final ValueListenable<double> time;
  final ValueChanged<double> onSeek;
  final bool canEdit;
  final List<MenuEntry> Function() menu;
  final bool flash;
  final VoidCallback onSaved;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final color = personColor(row.personId);
    final label = _personLabel(row.name, l10n);
    final spans = _spans(row.faces);
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: l10n.assetPeoplePlayFirst,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => onSeek(row.faces.first.start),
              child: _Ringed(
                color: color,
                dashed: row.name == null,
                size: 40,
                child: _FaceImage(path: row.best.thumbnailPath, round: true, fallback: row.name),
              ),
            ),
          ),
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: MamType.sm,
                            fontWeight: FontWeight.w500,
                            color: row.name == null ? c.fgMuted : c.fg,
                            fontStyle: row.name == null ? FontStyle.italic : null,
                          ),
                        ),
                        Text(
                          '${l10n.assetPeopleAppearances(row.faces.length)} · ${formatSpan(screenTime(spans))}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                        ),
                      ],
                    ),
                  ),
                  if (canEdit) ...[
                    const SizedBox(width: Gap.sm),
                    Builder(
                      builder: (anchor) => _SmallIconButton(
                        icon: LucideIcons.moreHorizontal,
                        tooltip: l10n.assetPeopleMoreFor(label),
                        onPressed: () => unawaited(showMenuEntriesAt(anchor, menu(), alignEnd: true)),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  MamButton.icon(
                    icon: LucideIcons.chevronLeft,
                    tooltip: l10n.assetPeoplePrevious,
                    variant: MamButtonVariant.ghost,
                    size: MamButtonSize.xs,
                    onPressed: () {
                      final s = stepTo(row.faces.map((f) => f.start), time.value, -1);
                      if (s != null) onSeek(s);
                    },
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: ValueListenableBuilder<double>(
                      valueListenable: time,
                      builder: (_, t, _) => AppearanceStrip(
                        spans: spans,
                        duration: duration,
                        time: t,
                        color: color,
                        fps: fps,
                        onSeek: onSeek,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  MamButton.icon(
                    icon: LucideIcons.chevronRight,
                    tooltip: l10n.assetPeopleNext,
                    variant: MamButtonVariant.ghost,
                    size: MamButtonSize.xs,
                    onPressed: () {
                      final s = stepTo(row.faces.map((f) => f.start), time.value, 1);
                      if (s != null) onSeek(s);
                    },
                  ),
                ],
              ),
              if (row.name == null && canEdit) ...[
                const SizedBox(height: 6),
                _WhoIsThis(person: row.personId, compact: true, onSaved: onSaved),
              ],
            ],
          ),
        ),
      ],
    );
    return ValueListenableBuilder<double>(
      valueListenable: time,
      child: content,
      builder: (context, t, child) {
        final here = row.faces.any((f) => t >= f.start && t <= f.end);
        return AnimatedContainer(
          duration: MamMotion.of(context, const Duration(milliseconds: 500)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: flash
                ? c.accent.withValues(alpha: 0.15)
                : here
                ? c.hit.withValues(alpha: 0.4)
                : c.hit.withValues(alpha: 0),
            border: flash
                ? Border(
                    left: BorderSide(color: c.accent),
                    top: BorderSide(color: c.accent),
                    right: BorderSide(color: c.accent),
                    bottom: BorderSide(color: c.accent),
                  )
                : Border(bottom: BorderSide(color: c.line)),
          ),
          child: child,
        );
      },
    );
  }
}

/// A 24-pt square icon button that fills on hover (the row's "More" button).
class _SmallIconButton extends StatefulWidget {
  const _SmallIconButton({required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<_SmallIconButton> createState() => _SmallIconButtonState();
}

class _SmallIconButtonState extends State<_SmallIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final size = usesDesktopSizes ? 24.0 : 32.0;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onPressed,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: _hover ? c.surface4 : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(widget.icon, size: 16, color: _hover ? c.fg : c.fgMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where someone is on screen, over the length of the clip; a tap plays from there.
class AppearanceStrip extends StatelessWidget {
  const AppearanceStrip({
    super.key,
    required this.spans,
    required this.duration,
    required this.color,
    required this.fps,
    required this.onSeek,
    this.time,
  });

  final List<Span> spans;
  final double duration;
  final double? time;
  final Color color;
  final double fps;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final total = [duration, for (final s in spans) s.end, 0.001].reduce(math.max);
    return Semantics(
      label: l10n.assetPeopleAppearancesLabel,
      container: true,
      child: Container(
        height: 16,
        decoration: BoxDecoration(color: c.surface4, borderRadius: BorderRadius.circular(6)),
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            final t = time;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                for (final s in spans)
                  Positioned(
                    left: s.start / total * w,
                    top: 2,
                    bottom: 2,
                    width: math.max(4, math.max(0.01, s.end - s.start) / total * w),
                    child: _StripSegment(
                      color: color,
                      tooltip: '${timecode(s.start, fps)} – ${timecode(s.end, fps)}',
                      label: l10n.assetPeoplePlayFrom(timecode(s.start, fps)),
                      onTap: () => onSeek(s.start),
                    ),
                  ),
                if (t != null)
                  Positioned(
                    left: math.min(t, total) / total * w,
                    top: 0,
                    bottom: 0,
                    width: 1,
                    child: IgnorePointer(child: ColoredBox(color: c.fg)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StripSegment extends StatefulWidget {
  const _StripSegment({required this.color, required this.tooltip, required this.label, required this.onTap});

  final Color color;
  final String tooltip;
  final String label;
  final VoidCallback onTap;

  @override
  State<_StripSegment> createState() => _StripSegmentState();
}

class _StripSegmentState extends State<_StripSegment> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: widget.tooltip,
    child: Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              // hover:brightness-125
              color: _hover ? Color.lerp(widget.color, Colors.white, 0.2) : widget.color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    ),
  );
}

// ---- faces to pick --------------------------------------------------------------------------

/// Face crops to pick from: a tap toggles one, Shift+click a range; a double click plays the
/// clip from that face. At most [max] can be chosen together (the API assigns up to 200 at
/// once). A right-click (long press on touch) opens [menu]; on a face that is not picked it
/// picks that face alone first (as in a file browser).
class _FaceGrid extends StatefulWidget {
  const _FaceGrid({
    required this.faces,
    required this.selected,
    required this.onSelect,
    required this.label,
    this.onOpen,
    this.size = 88,
    this.fps = 25,
    this.menu,
  });

  final List<AssetFace> faces;
  final List<int> selected;
  final ValueChanged<List<int>> onSelect;
  final ValueChanged<AssetFace>? onOpen;
  final double size;
  final double fps;
  final String label;
  final List<MenuEntry> Function(AssetFace face, List<int> selected)? menu;

  static const max = 200;

  @override
  State<_FaceGrid> createState() => _FaceGridState();
}

class _FaceGridState extends State<_FaceGrid> {
  int? _anchor;
  ({int id, DateTime at})? _lastTap;

  void _toggle(int i, bool shift) {
    final id = widget.faces[i].id;
    final selected = widget.selected;
    List<int> next;
    if (shift && _anchor != null && _anchor! < widget.faces.length) {
      final a = math.min(_anchor!, i), b = math.max(_anchor!, i);
      next = {...selected, for (final f in widget.faces.sublist(a, b + 1)) f.id}.toList();
    } else {
      next = selected.contains(id)
          ? [
              for (final x in selected)
                if (x != id) x,
            ]
          : [...selected, id];
    }
    if (next.length > _FaceGrid.max) {
      _toast(context, context.l10n.assetPeopleAtMost(_FaceGrid.max));
      next = next.sublist(0, _FaceGrid.max);
    }
    _anchor = i;
    widget.onSelect(next);
  }

  void _tap(int i) {
    final f = widget.faces[i];
    _toggle(i, HardwareKeyboard.instance.isShiftPressed);
    // Two clicks on the same face: it toggled twice, and the clip plays from there.
    final now = DateTime.now();
    final last = _lastTap;
    if (last != null && last.id == f.id && now.difference(last.at) < kDoubleTapTimeout) {
      _lastTap = null;
      widget.onOpen?.call(f);
    } else {
      _lastTap = (id: f.id, at: now);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chosen = widget.selected.toSet();
    return Semantics(
      label: widget.label,
      container: true,
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = 8.0;
          final cols = math.max(1, ((box.maxWidth + gap) / (widget.size + gap)).floor());
          final cell = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final (i, f) in widget.faces.indexed)
                SizedBox(width: cell, child: _tile(context, l10n, i, f, chosen.contains(f.id))),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, AppLocalizations l10n, int i, AssetFace f, bool on) {
    final tc = timecode(f.start, widget.fps);
    final tile = _FaceTile(
      key: ValueKey('face-${f.id}'),
      face: f,
      on: on,
      tooltip: '${f.media}${f.media.isNotEmpty ? ' · ' : ''}$tc${f.personName != null ? ' · ${f.personName}' : ''}',
      label: l10n.assetPeopleFaceAt(f.media.isNotEmpty ? f.media : l10n.assetPeopleAClip, tc),
      onTap: () => _tap(i),
    );
    final menu = widget.menu;
    if (menu == null) return tile;
    return MenuEntriesRegion(
      // Right-click on a face outside the selection picks that face alone.
      onOpen: (_) {
        if (on) return;
        _anchor = i;
        widget.onSelect([f.id]);
      },
      entries: () => menu(f, on ? widget.selected : [f.id]),
      child: tile,
    );
  }
}

class _FaceTile extends StatefulWidget {
  const _FaceTile({
    super.key,
    required this.face,
    required this.on,
    required this.tooltip,
    required this.label,
    required this.onTap,
  });

  final AssetFace face;
  final bool on;
  final String tooltip;
  final String label;
  final VoidCallback onTap;

  @override
  State<_FaceTile> createState() => _FaceTileState();
}

class _FaceTileState extends State<_FaceTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: MamMotion.tooltip,
      child: Semantics(
        checked: on,
        label: widget.label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: on ? c.accent : (_hover ? c.surface4 : Colors.transparent),
                borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
              ),
              child: Stack(
                children: [
                  AspectRatio(aspectRatio: 1, child: _FaceImage(path: widget.face.thumbnailPath)),
                  PositionedDirectional(
                    top: 4,
                    end: 4,
                    child: AnimatedOpacity(
                      duration: MamMotion.of(context, MamMotion.fast),
                      opacity: on || _hover ? 1 : 0,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: on ? c.accent : Colors.black.withValues(alpha: 0.3),
                          border: Border.all(color: on ? Colors.white : Colors.white.withValues(alpha: 0.7)),
                        ),
                        child: on ? const Icon(LucideIcons.check, size: 12, color: Colors.white) : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---- naming ---------------------------------------------------------------------------------

/// "Who is this?": type a name, or pick an existing person (cards with the same name stay apart
/// and show their picture and media count, so the right one can be chosen).
///  - Faces ([faces]): a new name makes a new person; a pick adds the faces to that person.
///  - A card ([person]): a new name renames it; a pick merges it into that person (who keeps
///    name and picture).
class _WhoIsThis extends ConsumerStatefulWidget {
  const _WhoIsThis({
    this.faces = const [],
    this.person,
    this.onDone,
    this.compact = false,
    this.autofocus = false,
    this.placeholder,
    this.above = false,
    this.focusNode,
    required this.onSaved,
  });

  final List<int> faces;
  final int? person;
  final void Function(int personId, String name)? onDone;
  final bool compact;
  final bool autofocus;
  final String? placeholder;

  /// The suggestions open above the field (it sits at the bottom of the pane).
  final bool above;
  final FocusNode? focusNode;

  /// After any save, done or failed: the faces are loaded again.
  final VoidCallback onSaved;

  @override
  ConsumerState<_WhoIsThis> createState() => _WhoIsThisState();
}

class _WhoIsThisState extends ConsumerState<_WhoIsThis> {
  final _controller = TextEditingController();
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  bool _open = false;
  int _active = 0;
  bool _busy = false;
  double _width = 240;
  Timer? _closing;
  List<_Person> _last = const [];
  List<_Person> _options = const [];

  String get _typed => _controller.text.trim();
  bool get _empty => widget.person == null && widget.faces.isEmpty;
  int get _count => _options.length + (_typed.isNotEmpty ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    _focus.onKeyEvent = _key;
    _portal.show();
  }

  @override
  void dispose() {
    _closing?.cancel();
    _focus.removeListener(_focusChanged);
    _focus.onKeyEvent = null;
    if (widget.focusNode == null) _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _keepOpen() {
    _closing?.cancel();
    _closing = null;
  }

  // Closing on blur waits a moment (a click on an option may blur first); focusing again
  // cancels it.
  void _focusChanged() {
    _keepOpen();
    if (_focus.hasFocus) {
      setState(() => _open = _typed.isNotEmpty);
    } else {
      _closing = Timer(const Duration(milliseconds: 120), () {
        if (mounted) setState(() => _open = false);
      });
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        setState(() {
          _open = true;
          _active = math.max(0, math.min(_count - 1, _active + 1));
        });
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
        setState(() => _active = math.max(0, _active - 1));
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape when _open:
        setState(() => _open = false);
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  Future<void> _save({int? personId, required String name}) async {
    if (_empty) return;
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    final card = widget.person;
    setState(() => _busy = true);
    try {
      final int id;
      if (card != null) {
        if (personId != null) {
          await _mergePerson(api, card, personId);
          id = personId;
        } else {
          await _renamePerson(api, card, name);
          id = card;
        }
      } else {
        id = await api.assignAssetFaces(widget.faces, personId: personId, name: personId == null ? name : null);
      }
      if (!mounted) return;
      _toast(context, l10n.assetPeopleNamed(name), description: l10n.assetPeopleShownEverywhere);
      _controller.clear();
      setState(() => _open = false);
      widget.onDone?.call(id, name);
    } catch (e) {
      if (mounted) _toast(context, l10n.assetPeopleCouldNotSaveName, description: faceErrorMessage(e, l10n));
    } finally {
      widget.onSaved();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _pick(int i) {
    if (i < _options.length) {
      unawaited(_save(personId: _options[i].id, name: _options[i].name ?? _typed));
    } else if (_typed.isNotEmpty) {
      unawaited(_save(name: _typed));
    }
  }

  void _submit() {
    if (_typed.isEmpty) return;
    if (_open && _count > 0) return _pick(_active);
    unawaited(_save(name: _typed));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final typed = _typed;
    if (_open && typed.isNotEmpty) {
      final persons = ref.watch(_personsProvider(typed));
      // Keep the last suggestions while the next ones load.
      if (persons.value case final v?) _last = v;
    }
    _options = typed.isEmpty ? const [] : _last.where((p) => p.labelled && p.id != widget.person).take(6).toList();
    final listOpen = _open && _count > 0;
    final disabled = _busy || _empty;
    final height = widget.compact ? 28.0 : 32.0;

    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) {
        if (!listOpen) return const SizedBox.shrink();
        return Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            targetAnchor: widget.above ? Alignment.topLeft : Alignment.bottomLeft,
            followerAnchor: widget.above ? Alignment.bottomLeft : Alignment.topLeft,
            offset: Offset(0, widget.above ? -2 : 2),
            child: TextFieldTapRegion(child: _suggestions(context, l10n, typed)),
          ),
        );
      },
      child: CompositedTransformTarget(
        link: _link,
        child: LayoutBuilder(
          builder: (context, box) {
            _width = box.maxWidth.isFinite ? box.maxWidth : 240;
            return Row(
              key: const ValueKey('who-is-this'),
              children: [
                Expanded(
                  child: Semantics(
                    label: l10n.assetPeopleWhoIsThis,
                    child: MamInput(
                      controller: _controller,
                      focusNode: _focus,
                      autofocus: widget.autofocus,
                      enabled: !disabled,
                      placeholder: widget.placeholder ?? l10n.assetPeopleWhoIsThis,
                      height: usesDesktopSizes ? height : null,
                      onChanged: (_) {
                        _keepOpen();
                        setState(() {
                          _open = true;
                          _active = 0;
                        });
                      },
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (_busy)
                  SizedBox.square(
                    dimension: MamSize.buttonSm,
                    child: const Center(child: MamSpinner(size: 14)),
                  )
                else
                  MamButton.icon(
                    icon: LucideIcons.check,
                    tooltip: l10n.assetPeopleSaveName,
                    variant: MamButtonVariant.standard,
                    size: MamButtonSize.sm,
                    onPressed: typed.isEmpty || _empty ? null : () => unawaited(_save(name: typed)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _suggestions(BuildContext context, AppLocalizations l10n, String typed) {
    final c = context.mam;
    return Container(
      width: _width,
      constraints: const BoxConstraints(maxHeight: 256),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
        border: Border.all(color: c.lineStrong),
        boxShadow: c.shadowPop,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            if (_options.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
                child: Text(l10n.assetPeopleSamePersonAs, style: MamType.label(context)),
              ),
            for (final (i, p) in _options.indexed)
              _OptionRow(
                height: 36,
                active: i == _active,
                onHover: () => setState(() => _active = i),
                onTap: () => _pick(i),
                builder: (fg, faint) => [
                  _Ringed(
                    color: personColor(p.id),
                    dashed: !p.labelled,
                    size: 24,
                    child: _FaceImage(
                      path: p.thumbnailFaceId != null ? faceThumbPath(p.thumbnailFaceId!) : null,
                      round: true,
                      fallback: p.name,
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Flexible(
                    child: Text(
                      p.name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, color: fg),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    l10n.assetPeopleMedia(p.media),
                    style: TextStyle(fontSize: MamType.xs, color: faint),
                  ),
                ],
              ),
            if (typed.isNotEmpty)
              _OptionRow(
                height: 32,
                active: _active == _options.length,
                onHover: () => setState(() => _active = _options.length),
                onTap: () => _pick(_options.length),
                builder: (fg, _) => [
                  Icon(LucideIcons.userPlus, size: 16, color: fg),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text(
                      widget.person != null ? l10n.assetPeopleNameThem(typed) : l10n.assetPeopleNewPerson(typed),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, color: fg),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.height,
    required this.active,
    required this.onHover,
    required this.onTap,
    required this.builder,
  });

  final double height;
  final bool active;
  final VoidCallback onHover;
  final VoidCallback onTap;
  final List<Widget> Function(Color fg, Color faint) builder;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final fg = active ? Colors.white : c.fg;
    final faint = active ? Colors.white.withValues(alpha: 0.8) : c.fgFaint;
    return Semantics(
      selected: active,
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => onHover(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: usesDesktopSizes ? height : math.max(height, 44),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: active ? c.accent : null,
            child: Row(children: builder(fg, faint)),
          ),
        ),
      ),
    );
  }
}

// ---- pictures -------------------------------------------------------------------------------

/// A face crop from the archive, loaded with the session; the first letter of [fallback] (or a
/// person icon) until it is there or when it fails.
class _FaceImage extends ConsumerWidget {
  const _FaceImage({required this.path, this.round = false, this.fallback});

  final String? path;
  final bool round;
  final String? fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final placeholder = ColoredBox(
      color: c.surface4,
      child: Center(
        child: fallback != null && fallback!.isNotEmpty
            ? Text(
                fallback!.substring(0, 1).toUpperCase(),
                style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.fgMuted),
              )
            : FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 0.5,
                child: FittedBox(child: Icon(LucideIcons.user, color: c.fgMuted.withValues(alpha: 0.6))),
              ),
      ),
    );
    Widget child = placeholder;
    final path = this.path;
    if (path != null) {
      final client = ref.watch(cloudClientProvider);
      final url = _cropUrl(client, path);
      child = LayoutBuilder(
        builder: (context, box) {
          final px = (math.min(box.maxWidth, 256.0) * MediaQuery.devicePixelRatioOf(context)).round();
          return Image.network(
            url,
            headers: client.mediaHeaders(url),
            fit: BoxFit.cover,
            width: box.maxWidth,
            height: box.maxHeight,
            cacheWidth: px > 0 ? px : null,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => placeholder,
            frameBuilder: (context, image, frame, sync) => frame == null && !sync ? placeholder : image,
          );
        },
      );
    }
    return ExcludeSemantics(
      child: round ? ClipOval(child: child) : ClipRRect(borderRadius: BorderRadius.circular(6), child: child),
    );
  }
}

/// A round picture ringed in a person's colour: solid for named people, dashed for unknown
/// ones (`outline: 2px solid|dashed; outline-offset: 1px`).
class _Ringed extends StatelessWidget {
  const _Ringed({required this.color, required this.dashed, required this.size, required this.child});

  final Color color;
  final bool dashed;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _RingPainter(color, dashed),
    child: SizedBox.square(dimension: size, child: child),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.color, this.dashed);

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2 + 2;
    if (!dashed) {
      canvas.drawCircle(center, r, paint);
      return;
    }
    final rect = Rect.fromCircle(center: center, radius: r);
    const dash = 4.0, gap = 3.0;
    final n = math.max(4, (2 * math.pi * r / (dash + gap)).floor());
    final step = 2 * math.pi / n;
    final sweep = step * dash / (dash + gap);
    for (var i = 0; i < n; i++) {
      canvas.drawArc(rect, i * step - math.pi / 2, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color || old.dashed != dashed;
}

// ---- face boxes on the picture ----------------------------------------------------------------

/// Boxes and name tags around the faces on screen at [time]; a tag click calls [onPick] with the
/// face id. Corner marks in the person's colour (white for faces nobody named) and a name tag
/// above the face, or below it when the face touches the top of the picture. [picture] is
/// where the picture sits in this widget (see [fittedRect]); the boxes are clipped to it.
/// For images the time is 0 and every face shows.
class FaceBoxesOverlay extends StatelessWidget {
  const FaceBoxesOverlay({super.key, required this.index, required this.time, required this.picture, this.onPick});

  final FaceIndex index;
  final double time;
  final Rect picture;
  final ValueChanged<int>? onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final visible = index.at(time);
    final w = picture.width, h = picture.height;
    return Stack(
      children: [
        Positioned.fromRect(
          rect: picture,
          child: ClipRect(
            key: const ValueKey('face-overlay'),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final track in visible) ...[
                  Positioned(
                    key: ValueKey('face-box-${track.id}'),
                    left: track.box.x * w,
                    top: track.box.y * h,
                    width: track.box.w * w,
                    height: track.box.h * h,
                    child: IgnorePointer(child: CustomPaint(painter: _FaceFramePainter(_trackColor(track)))),
                  ),
                  // The tag sits above the face, or below it when the face touches the top.
                  if (track.box.y < 0.08)
                    Positioned(
                      key: ValueKey('face-tag-${track.id}'),
                      left: track.box.x * w,
                      top: (track.box.y + track.box.h) * h + 3,
                      child: _FaceTag(
                        track: track,
                        unknown: l10n.assetPeopleUnknown,
                        pick: l10n.assetPeopleShowInPeople,
                        onPick: onPick,
                      ),
                    )
                  else
                    Positioned(
                      key: ValueKey('face-tag-${track.id}'),
                      left: track.box.x * w,
                      bottom: h - track.box.y * h + 3,
                      child: _FaceTag(
                        track: track,
                        unknown: l10n.assetPeopleUnknown,
                        pick: l10n.assetPeopleShowInPeople,
                        onPick: onPick,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Color _trackColor(FaceTrack t) => t.personId != null ? personColor(t.personId!) : Colors.white.withValues(alpha: 0.92);

class _FaceTag extends StatefulWidget {
  const _FaceTag({required this.track, required this.unknown, required this.pick, this.onPick});

  final FaceTrack track;
  final String unknown;
  final String pick;
  final ValueChanged<int>? onPick;

  @override
  State<_FaceTag> createState() => _FaceTagState();
}

class _FaceTagState extends State<_FaceTag> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final onPick = widget.onPick;
    final name = track.name ?? widget.unknown;
    final tag = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 140),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: onPick != null && _hover ? 0.9 : 0.75),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: _trackColor(track), shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  color: track.name == null ? Colors.white.withValues(alpha: 0.75) : Colors.white,
                  fontStyle: track.suggested ? FontStyle.italic : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final tip = onPick != null ? '$name · ${widget.pick}' : name;
    if (onPick == null) {
      return IgnorePointer(
        child: Tooltip(message: tip, child: tag),
      );
    }
    return Tooltip(
      message: tip,
      child: Semantics(
        button: true,
        label: tip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onPick(track.id), child: tag),
        ),
      ),
    );
  }
}

/// A face's frame: a faint outline and four corner marks (24 % of each side, 6–14 pt), with
/// a 1-pt dark halo so it holds on bright pictures.
class _FaceFramePainter extends CustomPainter {
  const _FaceFramePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect.deflate(0.5), const Radius.circular(3));
    final cw = (size.width * 0.24).clamp(6.0, 14.0), ch = (size.height * 0.24).clamp(6.0, 14.0);
    const r = 3.0;
    Path corner(double x, double y, double sx, double sy) {
      // From the end of the horizontal mark round the corner to the end of the vertical one.
      return Path()
        ..moveTo(x + sx * cw, y)
        ..lineTo(x + sx * r, y)
        ..quadraticBezierTo(x, y, x, y + sy * r)
        ..lineTo(x, y + sy * ch);
    }

    const i = 1.0; // half the 2-pt border: drawn inside the box
    final corners = [
      corner(i, i, 1, 1),
      corner(size.width - i, i, -1, 1),
      corner(i, size.height - i, 1, -1),
      corner(size.width - i, size.height - i, -1, -1),
    ];
    final halo = Paint()
      ..color = Colors.black.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6);
    final mark = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final p in corners) {
      canvas.drawPath(p, halo);
    }
    canvas.drawRRect(
      rr,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    for (final p in corners) {
      canvas.drawPath(p, mark);
    }
  }

  @override
  bool shouldRepaint(_FaceFramePainter old) => old.color != color;
}
