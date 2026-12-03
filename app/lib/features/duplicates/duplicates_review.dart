import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/json.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_api_search.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/results/result_asset.dart';
import '../../shared/ui/results/result_cards.dart' show formatBytesWeb;
import '../../shared/ui/results/workspace.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_capabilities.dart';
import '../cloud/cloud_results.dart';
import '../cloud/widgets/cloud_widgets.dart' show pickCloudFolder;
import '../people/face_data.dart' show ToastVariant, showToast;
import 'duplicates_model.dart';

/// Most assets one scan looks at.
const scanLimit = 500;

/// Opens the near-duplicate review (the web's `components/duplicates/duplicates-review.tsx`):
/// scan a folder ([bin]) or the newest part of the library, then go through the groups of
/// look-alikes one by one: keep the best copy and move the others to the recycle bin, or mark
/// them as not duplicates. For the results views and Find / Work.
Future<void> openDuplicatesReview(BuildContext context, {int? bin}) => showDialog<void>(
  context: context,
  builder: (_) => Dialog(
    insetPadding: MamLayout.phone ? EdgeInsets.zero : const EdgeInsets.all(24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamLayout.phone ? 0 : MamRadius.dialog)),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1280, maxHeight: 900),
      child: DuplicatesReview(bin: bin),
    ),
  ),
);

/// What can be compared on this server: video / audio by fingerprint, photos by look.
({bool fingerprint, bool visual}) duplicateEngines(CloudCapabilities? caps, CloudProject? project) => (
  fingerprint:
      caps?.searchEnabled == true && project?.storageMode == 'SharedPath' && caps?.fingerprintEnabled != false,
  visual: caps?.visualSearch ?? false,
);

bool _playable(CloudAsset a) => a.kind == CloudMediaKind.video || a.kind == CloudMediaKind.audio;

bool _fingerprintMissing(JsonMap r) =>
    r['has_fingerprint'] is bool ? r['has_fingerprint'] != true : r.containsKey('fingerprintId') && (r['fingerprintId'] == null || '${r['fingerprintId']}'.isEmpty);

/// Whether an asset can be checked here, and how ('fingerprint' | 'visual' | null).
String? engineFor(CloudAsset a, ({bool fingerprint, bool visual}) engines) {
  if (_playable(a)) return engines.fingerprint && !_fingerprintMissing(a.raw) ? 'fingerprint' : null;
  if (a.kind == CloudMediaKind.image) return engines.visual && a.thumbnailUrl != null ? 'visual' : null;
  return null;
}

class DuplicatesReview extends ConsumerStatefulWidget {
  const DuplicatesReview({super.key, this.bin});
  final int? bin;

  @override
  ConsumerState<DuplicatesReview> createState() => _DuplicatesReviewState();
}

class _DuplicatesReviewState extends ConsumerState<DuplicatesReview> {
  int? _bin;
  String? _binName;
  Strictness _strictness = Strictness.close;
  ({String phase, int done, int total})? _progress;
  String? _summary;
  final _findings = <Finding>[];
  final _known = <int, CloudAsset>{};
  Set<String> _ignored = {};
  final _done = <String>{};
  String? _current;
  final _keep = <String, int>{};
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _bin = widget.bin;
    _ignored = _readIgnored();
    unawaited(_loadBinName());
  }

  String get _ignoredKey => 'duplicates.ignored.${ref.read(cloudAccountProvider).project?.id ?? 0}';

  Set<String> _readIgnored() {
    final raw = ref.read(workspaceProvider).value(_ignoredKey);
    return raw == null || raw.isEmpty ? {} : raw.split(',').toSet();
  }

  Set<String> _addIgnored(List<String> keys) {
    final all = {..._readIgnored(), ...keys};
    final kept = all.toList();
    unawaited(ref.setPagePref(_ignoredKey, kept.sublist(math.max(0, kept.length - 5000)).join(',')));
    return all;
  }

  Future<void> _loadBinName() async {
    final bin = _bin;
    setState(() => _binName = null);
    if (bin == null) return;
    try {
      final bins = await ref.read(cloudApiProvider).binsById([bin]);
      if (mounted && bin == _bin) setState(() => _binName = bins.firstOrNull?.name);
    } on Object catch (_) {}
  }

  List<DuplicateGroup> get _groups => [
    for (final g in groupFindings(_findings, _ignored))
      if (!_done.contains(g.key) && g.ids.every(_known.containsKey)) g,
  ];

  ({bool fingerprint, bool visual}) get _engines =>
      duplicateEngines(ref.read(cloudCapabilitiesProvider).value, ref.read(cloudAccountProvider).project);

  Future<void> _start() async {
    final l = context.l10n;
    final run = ++_run;
    final api = ref.read(cloudApiProvider);
    final engines = _engines;
    final level = _strictness;
    setState(() {
      _findings.clear();
      _done.clear();
      _summary = null;
      _progress = (phase: 'listing', done: 0, total: 0);
    });
    try {
      // The newest assets in a folder (with its subfolders) or the whole library.
      final assets = <CloudAsset>[];
      var total = 0;
      for (var index = 0; assets.length < scanLimit; index++) {
        final page = await api.searchStructured(const {}, index: index, limit: 100, parentBin: _bin);
        if (run != _run) return;
        total = page.total;
        assets.addAll(page.items.where((a) => a.raw['id_asset_shortcut'] == null || a.raw['id_asset_shortcut'] == 0));
        if (page.items.length < 100 || assets.length >= total) break;
      }
      final scope = assets.take(scanLimit).toList();
      setState(() {
        for (final a in scope) {
          _known[a.id] = a;
        }
        _progress = (phase: 'checking', done: 0, total: scope.length);
      });
      final checkable = [for (final a in scope) if (engineFor(a, engines) != null) a];
      var done = 0, failed = 0;
      final queue = [...checkable];
      Future<void> worker() async {
        while (queue.isNotEmpty && run == _run) {
          final a = queue.removeAt(0);
          try {
            final finding = await _check(api, a, engineFor(a, engines)!, level);
            if (run != _run || !mounted) return;
            if (finding != null && finding.$1.matches.isNotEmpty) {
              setState(() {
                for (final o in finding.$2) {
                  _known.putIfAbsent(o.id, () => o);
                }
                _findings.add(finding.$1);
              });
            }
          } on Object catch (_) {
            failed++;
          }
          done++;
          if (run == _run && mounted) setState(() => _progress = (phase: 'checking', done: done, total: checkable.length));
        }
      }

      await Future.wait([worker(), worker(), worker()]);
      if (!mounted) return;
      final cancelled = run != _run;
      final parts = [
        l.dupChecked(checkable.length),
        if (total > scope.length) l.dupOnlyNewest('$total', scanLimit),
        if (scope.length - checkable.length > 0) l.dupSkipped(scope.length - checkable.length),
        if (failed > 0) l.dupFailed(failed),
      ];
      setState(() {
        _summary = cancelled ? '${l.dupStopped} ${parts.join(' ')}' : parts.join(' ');
        if (!cancelled || _progress != null) _progress = null;
      });
    } on Object catch (e) {
      if (!mounted || run != _run) return;
      showToast(context, l.dupScanStopped, description: e is CloudException ? e.message : '$e', variant: ToastVariant.destructive);
      setState(() => _progress = null);
    }
  }

  /// Asks the server what looks like [a]; matches found outside the scope are kept too.
  Future<(Finding, List<CloudAsset>)?> _check(CloudApi api, CloudAsset a, String engine, Strictness level) async {
    if (engine == 'fingerprint') {
      final page = await api.fingerprintByAsset(a.id, level.fingerprint);
      final others = <CloudAsset>[];
      final matches = <Match>[];
      final raws = asJsonList(page.raw['assetList']);
      for (final (i, x) in page.items.indexed) {
        if (x.id == a.id) continue;
        others.add(x);
        final scores = i < raws.length ? fingerprintMatchesOf(asJsonMap(raws[i])).map((m) => m.score) : const <int>[];
        final score = scores.isEmpty ? 0 : scores.reduce(math.max);
        if (score >= level.fingerprint) matches.add((id: x.id, score: score / 100));
      }
      return ((source: a.id, matches: matches), others);
    }
    // The thumbnail is enough to find look-alikes and keeps the upload small.
    final client = ref.read(cloudClientProvider);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/dup-${a.id}.jpg');
    await client.download(client.absolute(a.thumbnailUrl!), file);
    try {
      final hits = await api.searchVisualByMedia(file, limit: 10, maxDistance: math.max(0.05, 1 - level.visual + 0.02));
      final others = [for (final h in hits) if (h.asset.id != a.id && h.asset.kind == CloudMediaKind.image) h];
      return (
        (
          source: a.id,
          matches: [
            for (final h in others)
              if (h.scores.fold(h.score, math.max) >= level.visual) (id: h.asset.id, score: h.scores.fold(h.score, math.max)),
          ],
        ),
        [for (final h in others) h.asset],
      );
    } finally {
      unawaited(file.delete().catchError((Object _) => file));
    }
  }

  void _resolve(DuplicateGroup g, List<DuplicateGroup> groups) {
    final i = groups.indexWhere((x) => x.key == g.key);
    setState(() {
      _done.add(g.key);
      _current = i + 1 < groups.length ? groups[i + 1].key : (i > 0 ? groups[i - 1].key : null);
    });
  }

  Future<void> _keepOne(DuplicateGroup g, int keepId, List<DuplicateGroup> groups) async {
    final l = context.l10n;
    final others = [for (final id in g.ids) if (id != keepId) id];
    final names = [for (final id in others) _known[id]?.name ?? '#$id'];
    final ok = await confirmAction(
      context,
      title: others.length == 1 ? l.dupMoveOne(names.first) : l.dupMoveMany(others.length),
      message: l.dupKeepStays(_known[keepId]?.name ?? ''),
      confirmLabel: l.dupMoveToBin,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(cloudApiProvider).deleteAssets(others);
      if (!mounted) return;
      showToast(
        context,
        others.length == 1 ? l.dupMovedOne(names.first) : l.dupMovedMany(others.length),
        variant: ToastVariant.success,
      );
      _resolve(g, groups);
      setState(() {
        for (final id in others) {
          _known.remove(id);
        }
      });
    } on Object catch (e) {
      if (mounted) {
        showToast(context, l.dupCouldNotMove, description: e is CloudException ? e.message : '$e', variant: ToastVariant.destructive);
      }
    }
  }

  void _notDuplicates(DuplicateGroup g, List<DuplicateGroup> groups) {
    final l = context.l10n;
    setState(() => _ignored = _addIgnored(groupPairs(g.ids)));
    showToast(context, l.dupMarkedNot, description: l.dupMarkedNotBody);
    _resolve(g, groups);
  }

  String _levelLabel(Strictness s, dynamic l) => switch (s) {
    Strictness.strict => context.l10n.dupAlmostIdentical,
    Strictness.close => context.l10n.dupVerySimilar,
    Strictness.loose => context.l10n.dupSimilar,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    ref.watch(cloudCapabilitiesProvider);
    final engines = _engines;
    final nothing = !engines.fingerprint && !engines.visual;
    final groups = _groups;
    final group = groups.where((g) => g.key == _current).firstOrNull ?? groups.firstOrNull;
    final progress = _progress;

    final toolbar = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(l.dupLookIn, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
                MamButton(
                  label: _bin != null ? (_binName ?? '…') : l.dupWholeLibrary,
                  icon: LucideIcons.folder,
                  size: MamButtonSize.sm,
                  onPressed: progress != null
                      ? null
                      : () async {
                          final b = await pickCloudFolder(context, ref, title: l.dupFindIn, confirmLabel: l.dupChoose);
                          if (b != null && mounted) {
                            setState(() => _bin = b.$1);
                            unawaited(_loadBinName());
                          }
                        },
                ),
                if (_bin != null)
                  MamButton.icon(
                    icon: LucideIcons.x,
                    tooltip: l.dupLookInWholeLibrary,
                    size: MamButtonSize.sm,
                    variant: MamButtonVariant.ghost,
                    onPressed: progress != null ? null : () => setState(() => _bin = null),
                  ),
                MamSelect<Strictness>(
                  value: _strictness,
                  width: 176,
                  tooltip: l.dupHowSimilar,
                  options: [for (final s in Strictness.values) (s, _levelLabel(s, l))],
                  onChanged: (v) => setState(() => _strictness = v),
                ),
                if (progress != null)
                  MamButton(label: l.dupStop, icon: LucideIcons.square, size: MamButtonSize.sm, onPressed: () => setState(() {
                    _run++;
                    _progress = null;
                  }))
                else
                  MamButton.primary(
                    label: _findings.isNotEmpty || _summary != null ? l.dupScanAgain : l.dupFind,
                    size: MamButtonSize.sm,
                    onPressed: nothing ? null : _start,
                  ),
              ],
            ),
          ),
          if (engines.fingerprint) ...[const SizedBox(width: 6), ToneBadge(l.dupVideoAudio, tone: Tone.muted)],
          if (engines.visual) ...[const SizedBox(width: 6), ToneBadge(l.dupPhotos, tone: Tone.muted)],
          const SizedBox(width: 8),
          MamButton.icon(icon: LucideIcons.x, tooltip: l.close, onPressed: () => Navigator.of(context).maybePop()),
        ],
      ),
    );

    final Widget body;
    if (nothing) {
      body = MamEmpty(title: l.dupNotAvailable, body: l.dupNotAvailableBody);
    } else if (groups.isEmpty) {
      body = progress != null
          ? MamEmpty(title: l.dupLooking, body: l.dupLookingBody)
          : _summary != null
          ? MamEmpty(title: l.dupNoneFound, body: l.dupNoneFoundBody(_levelLabel(_strictness, l).toLowerCase()))
          : MamEmpty(
              title: l.dupIntroTitle,
              body: engines.fingerprint && engines.visual
                  ? l.dupIntroBoth(scanLimit)
                  : engines.fingerprint
                  ? l.dupIntroFingerprint(scanLimit)
                  : l.dupIntroVisual(scanLimit),
            );
    } else {
      final phone = MamLayout.phone;
      final list = ListView(
        padding: EdgeInsets.zero,
        children: [
          for (final g in groups)
            _GroupRow(
              members: [for (final id in g.ids) ?_known[id]],
              group: g,
              on: g.key == group?.key,
              onTap: () => setState(() => _current = g.key),
            ),
        ],
      );
      final detail = group == null
          ? const SizedBox.shrink()
          : _GroupDetail(
              key: ValueKey(group.key),
              group: group,
              members: [for (final id in group.ids) ?_known[id]],
              keep: _keep[group.key],
              onKeepChange: (id) => setState(() => _keep[group.key] = id),
              onKeep: (id) => _keepOne(group, id, groups),
              onNotDuplicates: () => _notDuplicates(group, groups),
              onSkip: () => _resolve(group, groups),
            );
      body = phone
          ? Column(children: [SizedBox(height: 180, child: list), Divider(height: 1, color: c.line), Expanded(child: detail)])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 288,
                  decoration: BoxDecoration(border: BorderDirectional(end: BorderSide(color: c.line))),
                  child: Semantics(label: l.dupGroups, child: list),
                ),
                Expanded(child: detail),
              ],
            );
    }

    return Material(
      color: c.surface1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toolbar,
          if (progress != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
              child: Row(
                children: [
                  const MamSpinner(),
                  const SizedBox(width: 12),
                  Text(
                    progress.phase == 'listing' ? l.dupListing : l.dupComparing(progress.done, progress.total),
                    style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                  ),
                  if (progress.phase == 'checking' && progress.total > 0) ...[
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 192,
                      child: MamMeter(value: progress.done.toDouble(), max: progress.total.toDouble()),
                    ),
                  ],
                  const SizedBox(width: 12),
                  Text(l.dupGroupsSoFar(groups.length), style: TextStyle(fontSize: MamType.sm, color: c.fgFaint)),
                ],
              ),
            ),
          if (_summary != null && progress == null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
              child: Text(_summary!, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

KeepFacts _facts(CloudAsset a) =>
    (id: a.id, width: a.width, height: a.height, size: a.size, created: a.created, duration: a.durationSec);

class _GroupRow extends StatefulWidget {
  const _GroupRow({required this.members, required this.group, required this.on, required this.onTap});
  final List<CloudAsset> members;
  final DuplicateGroup group;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_GroupRow> createState() => _GroupRowState();
}

class _GroupRowState extends State<_GroupRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l = context.l10n;
    final shown = widget.members.take(3).toList();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: widget.on ? c.surfaceSel : (_hover ? c.surface3 : null),
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 56 + (shown.length - 1) * 44.0,
                height: 36,
                child: Stack(
                  children: [
                    for (final (i, a) in shown.indexed)
                      Positioned(
                        left: i * 44.0,
                        child: Container(
                          width: 56,
                          height: 36,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: c.surface1, width: 2),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: ColoredBox(
                              color: c.mediaBg,
                              child: IconTheme.merge(
                                data: const IconThemeData(size: 12),
                                child: CloudPicture(asset: a, fit: BoxFit.cover, width: 112),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.members.firstOrNull?.name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                    ),
                    Text(
                      l.dupCopiesAlike(widget.group.ids.length, (widget.group.score * 100).round()),
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupDetail extends StatelessWidget {
  const _GroupDetail({
    super.key,
    required this.group,
    required this.members,
    required this.keep,
    required this.onKeepChange,
    required this.onKeep,
    required this.onNotDuplicates,
    required this.onSkip,
  });

  final DuplicateGroup group;
  final List<CloudAsset> members;
  final int? keep;
  final ValueChanged<int> onKeepChange;
  final ValueChanged<int> onKeep;
  final VoidCallback onNotDuplicates;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final suggested = suggestKeep([for (final a in members) _facts(a)]);
    final chosen = keep ?? suggested ?? members.firstOrNull?.id;
    return Semantics(
      label: l.dupCompare,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(
                  l.dupLookTheSame(members.length),
                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                ),
                Text(l.dupChooseKeep, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
                MamButton(label: l.dupSkip, size: MamButtonSize.sm, onPressed: onSkip),
                MamButton(label: l.dupNotDuplicates, icon: LucideIcons.copyX, size: MamButtonSize.sm, onPressed: onNotDuplicates),
                MamButton(
                  label: members.length == 2 ? l.dupKeepBinOther : l.dupKeepBinOthers(members.length - 1),
                  icon: LucideIcons.trash2,
                  size: MamButtonSize.sm,
                  variant: MamButtonVariant.danger,
                  onPressed: chosen == null ? null : () => onKeep(chosen),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, box) {
                  final cols = math.max(1, ((box.maxWidth + 12) / (260 + 12)).floor());
                  final w = (box.maxWidth - 12 * (cols - 1)) / cols;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final a in members)
                        SizedBox(
                          width: w,
                          child: _Member(
                            asset: a,
                            chosen: chosen == a.id,
                            suggested: suggested == a.id,
                            onChoose: () => onKeepChange(a.id),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Member extends ConsumerStatefulWidget {
  const _Member({required this.asset, required this.chosen, required this.suggested, required this.onChoose});
  final CloudAsset asset;
  final bool chosen;
  final bool suggested;
  final VoidCallback onChoose;

  @override
  ConsumerState<_Member> createState() => _MemberState();
}

class _MemberState extends ConsumerState<_Member> {
  String? _folder;
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    final bin = widget.asset.binId ?? 0;
    if (bin > 0) {
      unawaited(
        ref.read(cloudApiProvider).binsById([bin]).then((b) {
          if (mounted) setState(() => _folder = b.firstOrNull?.name);
        }, onError: (Object _) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final a = widget.asset;
    final v = cloudResult(a);
    final meta = kindMeta(v.kind);
    final bin = a.binId ?? 0;
    final facts = <(String, String)>[
      (l.dupFolder, _folder ?? (bin > 0 ? '…' : l.dupCollection)),
      if (v.dimensions.isNotEmpty) (l.dupSize, v.dimensions),
      if (v.playable && a.durationSec > 0) (l.dupDuration, smpte(a.durationSec, v.fps)),
      (l.dupFile, '${formatBytesWeb(a.size)} · ${a.extension.replaceFirst('.', '').toUpperCase()}'),
      (l.dupAdded, '${formatDateTime(a.created)}${v.createdBy.isNotEmpty ? ' · ${v.createdBy}' : ''}'),
    ];
    return Semantics(
      checked: widget.chosen,
      inMutuallyExclusiveGroup: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onChoose,
          child: Container(
            decoration: BoxDecoration(
              color: c.cardBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: widget.chosen ? c.accent : (_hover ? c.lineStrong : c.line),
                width: widget.chosen ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: ColoredBox(color: c.mediaBg, child: CloudPicture(asset: a, fit: BoxFit.contain)),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: widget.chosen
                          ? ToneBadge(l.dupKeep, tone: Tone.ready)
                          : widget.suggested
                          ? ToneBadge(l.dupSuggested, tone: Tone.info)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(meta.icon, size: 14, color: meta.color(c)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Tooltip(
                              message: a.name,
                              child: Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                              ),
                            ),
                          ),
                          MamButton.icon(
                            icon: LucideIcons.externalLink,
                            tooltip: l.dupOpen(a.name),
                            size: MamButtonSize.xs,
                            variant: MamButtonVariant.ghost,
                            onPressed: () {
                              Navigator.of(context).maybePop();
                              context.go('/asset?id=${a.id}');
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (final (k, val) in facts)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 56,
                                child: Text(k, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  val,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MamType.mono(size: MamType.xs, color: c.fg),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (widget.suggested) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(LucideIcons.folderSearch, size: 12, color: c.fgFaint),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(l.dupSuggestedWhy, style: TextStyle(fontSize: MamType.xs2, color: c.fgFaint)),
                            ),
                          ],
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
