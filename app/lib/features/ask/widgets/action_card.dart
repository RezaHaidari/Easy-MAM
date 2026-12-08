import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';
import '../../cloud/cloud_clipboard.dart' show refreshCloudFrom;
import '../../cloud/cloud_results.dart';
import '../../cloud/cloud_uploads.dart';
import '../../cloud/widgets/cloud_share.dart';
import '../../cloud/widgets/cloud_widgets.dart' show pickCloudFolder;
import '../ask_actions.dart';
import '../ask_state.dart';
import '../image_edit.dart';
import '../logic/act.dart';
import '../logic/command.dart';
import '../logic/names.dart';
import '../logic/reply.dart';
import '../logic/run.dart';
import '../logic/session.dart';
import '../logic/folders.dart';
import '../logic/topics.dart';
import 'ask_kit.dart';
import 'results.dart' show AskThumb;
import 'name_suggestions.dart';
import 'slot_suggestions.dart' show recentTagsProvider;
import 'turn.dart' show CardScope;

/// Undo logs of actions run in this run of the app (not kept).
final _undo = <String, List<Future<void> Function()>>{};

/// Actions that started on their own, so a rebuild never runs one twice.
final _started = <String>{};

/// "1:20", "1:02:03", "1:20.5": the way the reader reads them back.
String clock(double s) {
  final whole = s.floor();
  final frac = s - whole >= 0.05 ? '.${((s - whole) * 10).round()}' : '';
  final h = whole ~/ 3600;
  final m = (whole % 3600) ~/ 60;
  final sec = '${whole % 60}'.padLeft(2, '0');
  return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:$sec$frac' : '$m:$sec$frac';
}

String _timeText(CommandTime? t, double? here) => switch (t) {
  null => '',
  AtTime(:final seconds) => clock(seconds),
  TcTime(:final value) => value,
  HereTime() => here != null ? clock(here) : '',
};

IconData kindIcon(CommandKind k) => switch (k) {
  CommandKind.tag || CommandKind.untag || CommandKind.label => LucideIcons.tag,
  CommandKind.marker => LucideIcons.flag,
  CommandKind.trim => LucideIcons.brackets,
  CommandKind.cut => LucideIcons.scissors,
  CommandKind.image => LucideIcons.image,
  CommandKind.rate => LucideIcons.star,
  CommandKind.open => LucideIcons.play,
  CommandKind.download => LucideIcons.download,
  CommandKind.share => LucideIcons.share2,
  CommandKind.move => LucideIcons.folderInput,
  CommandKind.delete => LucideIcons.trash2,
  CommandKind.field => LucideIcons.edit3,
  CommandKind.rename => LucideIcons.textCursorInput,
  CommandKind.bookmark => LucideIcons.bookmark,
  CommandKind.proxy => LucideIcons.cpu,
  CommandKind.sheet => LucideIcons.layoutGrid,
  CommandKind.csv => LucideIcons.fileSpreadsheet,
  CommandKind.transfer => LucideIcons.send,
  CommandKind.summarize => LucideIcons.fileText,
  CommandKind.translate => LucideIcons.languages,
  CommandKind.suggest => LucideIcons.sparkles,
  CommandKind.chapters => LucideIcons.listTree,
};

/// Runs at once (no card to confirm): one result, a small change that Undo reverses.
const _quick = {
  CommandKind.tag,
  CommandKind.untag,
  CommandKind.marker,
  CommandKind.trim,
  CommandKind.rate,
  CommandKind.open,
  CommandKind.download,
  CommandKind.share,
  CommandKind.label,
  CommandKind.bookmark,
  CommandKind.rename,
  CommandKind.field,
  CommandKind.proxy,
  CommandKind.sheet,
  CommandKind.csv,
};

enum _Status { idle, running, done, partial, failed, cancelled, undone }

_Status _statusOf(OutcomeStatus s) => switch (s) {
  OutcomeStatus.done => _Status.done,
  OutcomeStatus.partial => _Status.partial,
  OutcomeStatus.failed => _Status.failed,
  OutcomeStatus.cancelled => _Status.cancelled,
  OutcomeStatus.undone => _Status.undone,
};

/// An action asked for in Work (`ActionCard`): what will happen, to which results (switchable),
/// with the details it needs (tags, name, times, where to save), a preview of each clip's
/// moments, and Run. Small changes to one result run at once; the rest wait for Run (or "yes"
/// typed in the box). Afterwards it says what was done, with Undo while the app is open.
class ActionCard extends ConsumerStatefulWidget {
  const ActionCard({
    super.key,
    required this.topicId,
    required this.turn,
    required this.results,
    required this.resultsReady,
    required this.scope,
    required this.sourceTurn,
  });

  final String topicId;
  final AskTurn turn;
  final List<AskHit> results;
  final bool resultsReady;
  final CardScope scope;
  final String? sourceTurn;

  @override
  ConsumerState<ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends ConsumerState<ActionCard> {
  AskCommand get cmd => widget.turn.command!;
  CommandAction get a => cmd.action;

  TargetChoice? _choice;
  late List<String> _tags = switch (a) {
    TagAction(:final tags) || UntagAction(:final tags) => [...tags],
    _ => <String>[],
  };
  final _tagDraft = TextEditingController();
  late final _name = TextEditingController(text: _actionName ?? '');
  late var _named = (_actionName ?? '').trim().isNotEmpty;
  late final _at = TextEditingController();
  late final _in = TextEditingController();
  late final _out = TextEditingController();
  late var _output = a is CutAction ? (a as CutAction).output : CutOutput.asset;
  var _keepTrim = true;
  late var _share = a is CutAction && (a as CutAction).share;
  late var _join = a is CutAction && (a as CutAction).share && _moments != null;
  late var _edit = a is ImageAction ? (a as ImageAction).edit : const ImageEdit();
  ({int id, String name, String? path})? _folder;
  late final _pattern = TextEditingController(text: a is RenameAction ? (a as RenameAction).pattern : '');
  late final _fieldName = TextEditingController();
  late final _fieldValue = TextEditingController(text: a is FieldAction ? ((a as FieldAction).value ?? '') : '');

  late var _status = widget.turn.outcome == null ? _Status.idle : _statusOf(widget.turn.outcome!.status);
  int? _seenOutcome;
  (int, int)? _progress;
  String? _error;
  AskCancel? _cancel;
  List<PlanItem>? _plan;
  var _planning = false;
  String _planKey = '';
  late final bool _fresh = DateTime.now().millisecondsSinceEpoch - widget.turn.at < 5000;

  String? get _actionName => switch (a) {
    MarkerAction(:final name) || TrimAction(:final name) || CutAction(:final name) => name,
    _ => null,
  };

  MomentSpec? get _moments => switch (a) {
    MarkerAction(:final moments) || TrimAction(:final moments) || CutAction(:final moments) => moments,
    _ => null,
  };

  CommandSpan? get _initialSpan => switch (a) {
    TrimAction(:final span) || CutAction(:final span) => span,
    _ => null,
  };

  bool get _typedRange =>
      _initialSpan is RangeSpan || (_initialSpan == null && _moments == null && (a is TrimAction || a is CutAction));

  bool get _planned => a is MarkerAction || a is TrimAction || a is CutAction || a is ImageAction;

  @override
  void initState() {
    super.initState();
    _seenOutcome = widget.turn.outcome?.at;
    final here = _here?.time;
    if (a case MarkerAction(:final at)) _at.text = _timeText(at, here);
    if (_initialSpan case RangeSpan(:final from, :final to)) {
      _in.text = _timeText(from, here);
      _out.text = _timeText(to, here);
    }
    if (a case FieldAction(:final field)) {
      _fieldName.text = field == 'description' ? sayIn(widget.turn.lang ?? cmd.lang.name)('Description') : field;
    }
    for (final c in [_at, _in, _out, _name, _pattern, _fieldName, _fieldValue, _tagDraft]) {
      c.addListener(_changed);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_at, _in, _out, _name, _pattern, _fieldName, _fieldValue, _tagDraft]) {
      c.dispose();
    }
    super.dispose();
  }

  Say get say => sayIn(widget.turn.lang ?? cmd.lang.name);

  Resolved get _resolved => resolveTarget(
    cmd.target,
    AskScope(
      selected: widget.scope.selected,
      open: widget.scope.open == null ? null : (hit: widget.scope.open!.hit, time: widget.scope.open!.time),
      results: widget.results,
      pickedBefore: widget.turn.scope?.selected.length,
    ),
    _choice,
  );

  ({int id, double time})? get _here {
    final open = widget.scope.open;
    if (open == null) return null;
    final hits = _resolved.hits;
    return hits.any((h) => h.asset.id == open.hit.asset.id) ? (id: open.hit.asset.id, time: open.time) : null;
  }

  /// The action as it stands with the card's fields.
  CommandAction get _effective {
    final name = _named ? _name.text : (_actionName ?? '');
    switch (a) {
      case MarkerAction(:final moments) when moments == null:
        return MarkerAction(name, at: readTime(_at.text), moments: null);
      case TrimAction(:final moments) when moments == null && _typedRange:
        final from = readTime(_in.text);
        final to = readTime(_out.text);
        return TrimAction(name, span: from != null && to != null ? RangeSpan(from, to) : null);
      case CutAction(:final moments, :final output, :final share) when moments == null && _typedRange:
        final from = readTime(_in.text);
        final to = readTime(_out.text);
        return CutAction(
          name,
          span: from != null && to != null ? RangeSpan(from, to) : null,
          output: output,
          share: share,
        );
      case MarkerAction():
        return (a as MarkerAction).copyWith(name: name);
      case TrimAction():
        return (a as TrimAction).copyWith(name: name);
      case CutAction():
        return (a as CutAction).copyWith(name: name);
      default:
        return a;
    }
  }

  void _replan(List<AskHit> hits) {
    if (!_planned || hits.isEmpty) return;
    final effective = _effective;
    final key = '${[for (final h in hits) h.asset.id].join(',')}|${effective.toJson()}|${_here?.time}';
    if (key == _planKey) return;
    _planKey = key;
    _planning = true;
    final api = ref.read(cloudApiProvider);
    unawaited(
      planOnServer(api, cmd.copyWith(action: effective), hits, here: _here).then(
        (items) {
          if (!mounted || key != _planKey) return;
          setState(() {
            _plan = items;
            _planning = false;
          });
        },
        onError: (Object _) {
          if (mounted && key == _planKey) {
            setState(() {
              _plan = const [];
              _planning = false;
            });
          }
        },
      ),
    );
  }

  void _done(OutcomeStatus status, String text, {List<String>? ids, List<ClipLink>? links}) {
    setState(() => _status = _statusOf(status));
    ref
        .read(askTopicsProvider.notifier)
        .setOutcome(
          widget.topicId,
          widget.turn.id,
          TurnOutcome(status: status, text: text, ids: ids, links: links, at: 0),
        );
  }

  String? _missing(
    List<AskHit> hits,
    List<PlanItem> items,
    List<FolderMatch> matches,
    bool lookingForFolder,
    int renames,
  ) {
    final ready = items.where((i) => i.problem == null).toList();
    final total = ready.fold<int>(0, (n, i) => n + (a is MarkerAction ? i.points.length : i.ranges.length));
    final sharing = a is CutAction && _share && _output == CutOutput.asset;
    final clipCount = _join ? ready.length : total;
    if (hits.isEmpty) return say('Nothing to act on. Select results, open one, or search first.');
    if ((a is TagAction || a is UntagAction) && _tags.isEmpty) return say('Add a tag first.');
    if (a is MoveAction && _chosenFolder(matches) == null) {
      return lookingForFolder ? say('Looking for the folder…') : say('Choose a folder first.');
    }
    if (a is RenameAction && renames == 0) return say('Type the new name first.');
    if (a is FieldAction && _fieldName.text.trim().isEmpty) return say('Name the field first.');
    if (_planned && (_planning || _plan == null)) return say('Finding the moments…');
    if (_planned && a is! ImageAction && total == 0) {
      return _moments != null
          ? say('Not found in these results.')
          : a is MarkerAction
          ? say('Set the time first.')
          : say('Set the in and out first.');
    }
    if (a is ImageAction && ready.isEmpty) return say('These are not pictures the browser can edit.');
    if (sharing && clipCount > maxSharedClips) {
      return say(
        'That is {{n}} clips, and each needs its own link. Share up to {{max}} at a time: join the moments, pick fewer results, or untick sharing.',
        {'n': clipCount, 'max': maxSharedClips},
      );
    }
    return null;
  }

  ({int id, String name, String? path})? _chosenFolder(List<FolderMatch> matches) {
    if (_folder != null) return _folder;
    final sure = _sure(matches);
    return sure == null ? null : (id: sure.id, name: sure.name, path: sure.path);
  }

  /// One clear best match is chosen; several equally good ones are offered to pick from.
  FolderMatch? _sure(List<FolderMatch> m) =>
      m.isNotEmpty && m[0].score >= 2 && (m.length == 1 || m[1].score < m[0].score) ? m[0] : null;

  Future<void> _run(List<AskHit> hits, List<FolderMatch> matches, Map<int, String> renames, String nameValue) async {
    final items = _plan ?? const <PlanItem>[];
    final missing = _missing(hits, items, matches, false, renames.length);
    if (missing != null || _status == _Status.running) return;
    setState(() => _error = null);
    final cancel = _cancel = AskCancel();
    final ids = [for (final h in hits) '${h.asset.id}'];
    final types = [for (final h in hits) assetTypeName(h.asset)];
    final actions = CloudResultActions(context, ref);
    try {
      switch (a) {
        case OpenAction(:final at):
          final hit = hits.first;
          final time = at == null ? hit.at : (at is AtTime ? at.seconds : (at is HereTime ? _here?.time : null));
          ref
              .read(findSessionProvider.notifier)
              .setOpen(
                '${widget.sourceTurn ?? widget.turn.id}:${hit.asset.id}',
                hit.copyWith(at: time),
                widget.turn.query,
                time: time,
              );
          return _done(
            OutcomeStatus.done,
            time != null
                ? say('Playing {{name}} from {{time}}', {'name': hit.asset.name, 'time': clock(time)})
                : say('Opened {{name}}', {'name': hit.asset.name}),
            ids: ids,
          );
        case DownloadAction():
          unawaited(actions.download([for (final h in hits) h.asset]));
          return _done(
            OutcomeStatus.done,
            say('Downloading {{what}}', {'what': countOf(say, hits.length, types)}),
            ids: ids,
          );
        case ShareAction():
          final x = hits.first.asset;
          unawaited(shareCloudItem(context, id: x.id, folder: false, name: x.name));
          return _done(OutcomeStatus.done, say('Sharing {{name}}', {'name': x.name}), ids: ['${x.id}']);
        case ProxyAction() || SheetAction() || CsvAction() || TransferAction():
          final list = [for (final h in hits) h.asset];
          final title = list.length == 1 ? list.first.name : widget.turn.prompt;
          final what = countOf(say, list.length, [for (final x in list) assetTypeName(x)]);
          if (a is ProxyAction) {
            final files = [for (final x in list) ?fileIdOf(x)];
            if (files.isEmpty) throw StateError(say('These have no media file to process.'));
            await ref.read(cloudApiProvider).createJobs(files, CloudJobType.proxy);
            return _done(OutcomeStatus.done, say('Choose how to process {{what}}.', {'what': what}), ids: ids);
          }
          if (a is SheetAction) {
            unawaited(context.push('/contact-sheet', extra: (title: title, assets: list)));
            return _done(OutcomeStatus.done, say('Opened a contact sheet of {{what}}.', {'what': what}), ids: ids);
          }
          if (a is CsvAction) {
            await _saveCsv(title, list);
            return _done(
              OutcomeStatus.done,
              say('Choose the columns for the list of {{what}}.', {'what': what}),
              ids: ids,
            );
          }
          // Sending to another server is On-Prem only.
          return _done(OutcomeStatus.cancelled, say('Cancelled.'));
        default:
          break;
      }
      setState(() {
        _status = _Status.running;
        _progress = (0, a is ImageAction ? items.where((i) => i.problem == null).length : hits.length);
      });
      if (a is ImageAction) {
        final ready = [
          for (final i in items)
            if (i.problem == null) i,
        ];
        final client = ref.read(cloudClientProvider);
        final uploads = ref.read(cloudUploadsProvider.notifier);
        final folders = <int, String>{};
        final r = await runBulk<PlanItem>(
          ready,
          (i, ctx) async {
            final asset = i.hit.asset;
            final path = await editedCopyFile(client, asset, _edit);
            final bin = asset.binId ?? 0;
            await uploads.uploadFiles([path], binId: bin, binName: folders[bin] ?? say('its folder'));
            return null;
          },
          concurrency: 2,
          cancel: cancel,
          onProgress: (d, n) => setState(() => _progress = (d, n)),
        );
        final failed = r.failed.length;
        return _done(
          r.cancelled
              ? OutcomeStatus.cancelled
              : failed > 0
              ? (r.done.isNotEmpty ? OutcomeStatus.partial : OutcomeStatus.failed)
              : OutcomeStatus.done,
          [
            say('Saving {{n}} edited copies next to the originals. The originals are unchanged.', {'n': r.done.length}),
            if (failed > 0) say('{{n}} failed: {{why}}', {'n': failed, 'why': r.failed.first.reason}),
          ].join(' '),
          ids: [for (final i in r.done) '${i.hit.asset.id}'],
        );
      }
      final planned = _planned ? items : [for (final h in hits) PlanItem(hit: h, points: const [], ranges: const [])];
      final effective = _effective;
      final sharing = a is CutAction && _share && _output == CutOutput.asset;
      final chosen = _chosenFolder(matches);
      final result = await runCommand(
        ProviderScope.containerOf(context, listen: false),
        cmd.copyWith(action: effective),
        planned,
        RunOptions(
          name: nameValue.trim(),
          tags: _tags,
          keepTrim: _keepTrim,
          output: _output,
          join: _join,
          share: sharing,
          stars: a is RateAction ? (a as RateAction).stars : null,
          cancel: cancel,
          onProgress: (d, n) {
            if (mounted) setState(() => _progress = (d, n));
          },
          names: (
            marker: say('Marker'),
            trim: say('Trim'),
            clip: (asset, m) => plainClipName(asset.name, m.start, m.end),
          ),
          folder: chosen == null ? null : (id: chosen.id, name: chosen.name),
          renames: renames,
          field: a is FieldAction
              ? (
                  name: (a as FieldAction).field == 'description' && _fieldName.text == say('Description')
                      ? 'description'
                      : _fieldName.text.trim(),
                  value: _fieldValue.text.trim().isEmpty ? null : _fieldValue.text.trim(),
                )
              : null,
        ),
      );
      _undo[widget.turn.id] = result.run.undo;
      // Tags just used come first in the message box next time.
      if (a is TagAction && result.made > 0) ref.read(recentTagsProvider).remember(_tags);
      final touched = [for (final i in result.run.done) i.hit.asset];
      if (mounted) refreshCloudFrom(ref);
      final failed = result.run.failed;
      final skipped = result.run.skipped;
      final shared = result.clips;
      final text = [
        if (shared.isNotEmpty)
          shared.length == 1
              ? say('Rendering the clip in the background. Its link appears here when it is ready.')
              : say('Rendering {{n}} clips in the background. Each link appears here when its clip is ready.', {
                  'n': shared.length,
                })
        else
          _summaryOf(
            result.made,
            [for (final x in touched) assetTypeName(x)],
            effective,
            result.background,
            touched.length == 1 ? (name: touched.first.name, item: result.run.done.first) : null,
            folder: chosen?.name,
            field: _fieldName.text,
          ),
        if (skipped.isNotEmpty)
          say('{{n}} skipped ({{why}}).', {
            'n': skipped.length,
            'why': say(_skip[skipped.first.reason ?? ''] ?? 'nothing to change'),
          }),
        if (failed.isNotEmpty) say('{{n}} failed: {{why}}', {'n': failed.length, 'why': failed.first.reason}),
      ].join(' ');
      _done(
        result.run.cancelled
            ? OutcomeStatus.cancelled
            : failed.isNotEmpty
            ? (result.run.done.isNotEmpty ? OutcomeStatus.partial : OutcomeStatus.failed)
            : OutcomeStatus.done,
        text,
        ids: [for (final x in touched) '${x.id}'],
        links: shared.isEmpty ? null : [for (final c in shared) ClipLink(name: c.name, status: ClipLinkStatus.waiting)],
      );
      // The links are made while the user carries on (the card shows each as it arrives).
      if (mounted) {
        shareClips(ProviderScope.containerOf(context, listen: false), widget.topicId, widget.turn.id, shared);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describe(e);
        _status = _Status.failed;
      });
    } finally {
      if (mounted) setState(() => _progress = null);
      _cancel = null;
    }
  }

  Future<void> _saveCsv(String title, List<CloudAsset> list) async {
    String cell(Object? v) {
      final s = '${v ?? ''}';
      return RegExp(r'[",\n\r]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
    }

    final rows = [
      ['Name', 'Type', 'Duration', 'Resolution', 'Frame rate', 'Created', 'Media ID'],
      for (final a in list)
        [
          a.name,
          assetTypeName(a),
          a.durationSec > 0 ? clock(a.durationSec) : '',
          a.width > 0 ? '${a.width}×${a.height}' : '',
          a.fps > 0 ? '${a.fps}' : '',
          a.created == null ? '' : DateFormat('yyyy-MM-dd HH:mm').format(a.created!),
          a.details.mediaId,
        ],
    ];
    final csv = rows.map((r) => r.map(cell).join(',')).join('\r\n');
    final where = await getSaveLocation(suggestedName: '${title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')}.csv');
    if (where == null) return;
    await File(where.path).writeAsString('﻿$csv');
  }

  Future<void> _undoIt(List<AskHit> hits) async {
    final ops = _undo[widget.turn.id];
    if (ops == null || ops.isEmpty) return;
    setState(() => _status = _Status.running);
    final failed = await replayUndo(ops);
    _undo.remove(widget.turn.id);
    if (mounted) refreshCloudFrom(ref);
    _done(
      OutcomeStatus.undone,
      failed > 0 ? say('Undone, except {{n}} changes.', {'n': failed}) : say('Undone.'),
      ids: widget.turn.outcome?.ids,
    );
  }

  void _cancelIt() {
    if (_status == _Status.running) {
      _cancel?.cancel();
    } else {
      _done(OutcomeStatus.cancelled, say('Cancelled.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final outcome = widget.turn.outcome;
    // An outcome set from outside (a later message joined this card) shows at once.
    if (outcome?.at != _seenOutcome) {
      _seenOutcome = outcome?.at;
      if (outcome != null && _status == _Status.idle) {
        _status = _statusOf(outcome.status);
      } else if (outcome == null && _status == _Status.cancelled) {
        _status = _Status.idle;
      }
    }
    final resolved = _resolved;
    final hits = resolved.hits;
    _replan(hits);
    final items = _plan ?? const <PlanItem>[];
    final ready = [
      for (final i in items)
        if (i.problem == null) i,
    ];
    final total = ready.fold<int>(0, (n, i) => n + (a is MarkerAction ? i.points.length : i.ranges.length));
    final sharing = a is CutAction && _share && _output == CutOutput.asset;
    final clipCount = _join ? ready.length : total;
    final folderName = a is MoveAction ? (a as MoveAction).folder : '';
    final folders = a is MoveAction && folderName.trim().isNotEmpty ? ref.watch(askFoldersProvider(folderName)) : null;
    final matches = folders?.value ?? const <FolderMatch>[];
    final lookingForFolder = folders?.isLoading ?? false;
    final chosenFolder = _chosenFolder(matches);
    final renameRows = a is RenameAction && _pattern.text.trim().isNotEmpty
        ? renamePlan(_pattern.text, hits)
        : const <RenameRow>[];
    final renames = {
      for (final r in renameRows)
        if (!r.empty && !r.unchanged) r.id: r.to,
    };
    final spot = items.length == 1 && items.first.problem == null
        ? (items.first.points.firstOrNull ?? items.first.ranges.firstOrNull)
        : null;
    final q = widget.turn.query;
    final suggested = ref.watch(
      nameSuggestionsProvider((
        asset: spot == null ? null : items.first.hit.asset,
        start: spot?.start,
        end: spot != null && spot.end > spot.start ? spot.end : null,
        query: q.scene.isNotEmpty || q.said != null || q.person != null ? q : null,
        clip: a is CutAction,
      )),
    );
    // What the name box shows and the run uses: the user's name, else (one clip) the best clip name.
    final clipName = a is CutAction && !_named && _moments == null && spot != null
        ? (suggested.firstOrNull ?? plainClipName(items.first.hit.asset.name, spot.start, spot.end))
        : '';
    final nameValue = _named ? _name.text : (clipName.isNotEmpty ? clipName : _name.text);
    final missing = _missing(hits, items, matches, lookingForFolder, renames.length);

    // Small, certain changes to one result run at once (only just after the message was sent).
    final nameless = (a is MarkerAction || a is TrimAction) && (_actionName ?? '').trim().isEmpty && _moments == null;
    final auto =
        outcome == null &&
        _fresh &&
        widget.turn.spoken != true &&
        hits.length == 1 &&
        missing == null &&
        widget.resultsReady &&
        _quick.contains(a.kind) &&
        !nameless;
    if (auto && !_started.contains(widget.turn.id)) {
      _started.add(widget.turn.id);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_run(hits, matches, renames, nameValue));
      });
    }
    // "yes", "no" and "undo" typed in the box.
    ref.listen(cardBusProvider, (before, request) {
      if (request == null || request == before || request.turnId != widget.turn.id) return;
      switch (request.op) {
        case CardOp.run:
          unawaited(_run(hits, matches, renames, nameValue));
        case CardOp.cancel:
          _cancelIt();
        case CardOp.undo:
          unawaited(_undoIt(hits));
      }
    });
    // The large preview follows this card's controls while it shows one of its pictures.
    ref.read(editPreviewProvider.notifier).edits(widget.turn.id, _edit);

    final finished = const {
      _Status.done,
      _Status.partial,
      _Status.failed,
      _Status.cancelled,
      _Status.undone,
    }.contains(_status);
    final canUndo =
        (_status == _Status.done || _status == _Status.partial) && (_undo[widget.turn.id]?.isNotEmpty ?? false);
    final links = outcome?.links;
    final linksReady =
        _status == _Status.done &&
        (links?.isNotEmpty ?? false) &&
        links!.every((l) => l.status == ClipLinkStatus.ready);
    void preview(AskHit hit, double at) => ref
        .read(findSessionProvider.notifier)
        .setOpen(
          '${widget.sourceTurn ?? widget.turn.id}:${hit.asset.id}',
          hit.copyWith(at: at),
          widget.turn.query,
          time: at,
        );
    // A thumbnail opens large on the right: a picture with this card's edits (live), anything else up close.
    void look(AskHit hit) {
      if (a is! ImageAction) return preview(hit, hit.at ?? 0);
      ref.read(findSessionProvider.notifier).close();
      ref
          .read(editPreviewProvider.notifier)
          .open(ImageEditShown(asset: hit.asset, edit: _edit, turnId: widget.turn.id));
    }

    final choices = <MamSegment<TargetChoice>>[
      if (widget.scope.selected.isNotEmpty)
        MamSegment(value: TargetChoice.selected, label: say('Selected ({{n}})', {'n': widget.scope.selected.length})),
      if (widget.scope.open != null) MamSegment(value: TargetChoice.open, label: say('Open one')),
      if (widget.results.isNotEmpty)
        MamSegment(value: TargetChoice.results, label: say('All results ({{n}})', {'n': widget.results.length})),
      if (resolved.choice == TargetChoice.some)
        MamSegment(
          value: TargetChoice.some,
          label: cmd.target is FirstTarget
              ? say('First {{n}}', {'n': hits.length})
              : say('Result {{n}}', {
                  'n': switch (cmd.target) {
                    NthTarget(:final index) => index < 0 ? widget.results.length : index + 1,
                    _ => 1,
                  },
                }),
        ),
    ];

    final body = <Widget>[
      if (choices.length > 1 && _status == _Status.idle)
        Wrap(
          spacing: tw(8),
          runSpacing: tw(6),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(say('Apply to'), style: askText(MamType.xs, color: c.fgFaint)),
            MamSegmented<TargetChoice>(
              dense: true,
              segments: choices,
              selected: resolved.choice,
              onChanged: (v) => setState(() => _choice = v),
            ),
          ],
        ),
      if (a is TagAction || a is UntagAction) _tagsEditor(c),
      if (a is MarkerAction || a is TrimAction || a is CutAction)
        Wrap(
          spacing: tw(12),
          runSpacing: tw(8),
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            _Labelled(
              label: a is CutAction ? say('Clip name') : say('Name'),
              minWidth: tw(160),
              child: _Input(
                controller: _named ? _name : TextEditingController(text: nameValue),
                placeholder: _moments != null
                    ? say('What was found')
                    : a is CutAction
                    ? say('Clip name and times')
                    : a is MarkerAction
                    ? say('Marker')
                    : say('Trim'),
                onChanged: (v) {
                  if (!_named) {
                    _name.text = v;
                    setState(() => _named = true);
                  }
                },
              ),
            ),
            if (a is MarkerAction && _moments == null)
              _TimeField(label: say('At'), controller: _at, here: _here?.time, say: say),
            if ((a is TrimAction || a is CutAction) && _moments == null && _typedRange) ...[
              _TimeField(label: say('In'), controller: _in, here: _here?.time, say: say),
              _TimeField(label: say('Out'), controller: _out, here: _here?.time, say: say),
            ],
          ],
        ),
      // One clip and one moment: names from what happens there, to pick instead of typing.
      if ((a is MarkerAction || a is TrimAction || a is CutAction) &&
          _moments == null &&
          hits.length == 1 &&
          _status == _Status.idle)
        NameChips(
          names: suggested,
          current: nameValue,
          say: say,
          onPick: (n) => setState(() {
            _name.text = n;
            _named = true;
          }),
        ),
      if (_moments != null) Text(_momentsText(_moments!), style: askText(MamType.xs, color: c.fgMuted)),
      if (a is CutAction)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MamSegmented<CutOutput>(
              dense: true,
              segments: [
                MamSegment(value: CutOutput.asset, label: say('New clip in the library')),
                MamSegment(value: CutOutput.file, label: say('Download a file')),
              ],
              selected: _output,
              onChanged: (v) => setState(() => _output = v),
            ),
            SizedBox(height: tw(8)),
            Wrap(
              spacing: tw(16),
              runSpacing: tw(6),
              children: [
                _Check(
                  value: _keepTrim,
                  label: say('Also keep it as a trim on the source'),
                  onChanged: (v) => setState(() => _keepTrim = v),
                ),
                if (_moments != null)
                  _Check(
                    value: _join,
                    label: say('Join the moments into one clip'),
                    onChanged: (v) => setState(() => _join = v),
                  ),
                if (_output == CutOutput.asset)
                  _Check(
                    value: _share,
                    label: say('Share a link when it is ready'),
                    onChanged: (v) => setState(() => _share = v),
                  ),
              ],
            ),
            SizedBox(height: tw(8)),
            Text(
              sharing
                  ? say(
                      'It renders in the background, then gets a public link for viewing, valid for 7 days. Keep this page open until the link shows here.',
                    )
                  : say('It renders in the background. You can keep working; a notification says when it is ready.'),
              style: askText(MamType.xs2, color: c.fgFaint),
            ),
          ],
        ),
      if (a is ImageAction) _ImageControls(edit: _edit, onChange: (e) => setState(() => _edit = e), say: say),
      if (a case RateAction(:final stars))
        Semantics(
          label: say('{{n}} of 5 stars', {'n': stars ?? 0}),
          child: Row(
            children: [
              for (var n = 1; n <= 5; n++)
                Padding(
                  padding: EdgeInsets.only(right: tw(2)),
                  child: Icon(LucideIcons.star, size: tw(16), color: n <= (stars ?? 0) ? c.warn : c.fgFaint),
                ),
              if (stars == null) ...[
                SizedBox(width: tw(8)),
                Text(say('Clears the rating'), style: askText(MamType.xs, color: c.fgMuted)),
              ],
            ],
          ),
        ),
      if (a is MoveAction) _folderPicker(c, matches, lookingForFolder, chosenFolder, hits.length),
      if (a is RenameAction) _renameEditor(c, renameRows),
      if (a is FieldAction)
        Wrap(
          spacing: tw(12),
          runSpacing: tw(8),
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            _Labelled(
              label: say('Field'),
              width: tw(160),
              child: _Input(controller: _fieldName),
            ),
            _Labelled(
              label: say('Value'),
              minWidth: tw(192),
              child: _Input(controller: _fieldValue, placeholder: say('Empty clears it')),
            ),
          ],
        ),
      if (a is DeleteAction)
        Text(
          say('They go to the recycle bin. You can restore them there, or Undo here.'),
          style: askText(MamType.xs, color: c.fgMuted),
        ),
      if (a case LabelAction(:final color))
        Row(
          children: [
            if (ColorLabel.tryParse(color) case final label?)
              ColorLabelDot(label, size: tw(14))
            else
              Icon(LucideIcons.x, size: tw(14), color: c.fgFaint),
            SizedBox(width: tw(8)),
            Text(
              ColorLabel.tryParse(color)?.label(context) ?? say('No colour'),
              style: askText(MamType.sm, color: c.fg),
            ),
            SizedBox(width: tw(8)),
            Flexible(
              child: Text(say('Colour labels are kept on this device.'), style: askText(MamType.xs2, color: c.fgFaint)),
            ),
          ],
        ),
      if (a is! RenameAction)
        _Preview(
          kind: a.kind,
          hits: hits,
          items: _planned ? items : null,
          loading: _planned && _planning,
          edit: _edit,
          say: say,
          onPlay: preview,
          onLook: look,
        ),
    ];

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: tw(768)),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.surface1,
            borderRadius: BorderRadius.circular(tw(12)),
            border: Border.all(color: _status == _Status.failed ? c.danger.withValues(alpha: 0.5) : c.line),
            boxShadow: const [
              BoxShadow(color: Color(0x80000000), offset: Offset(0, 6), blurRadius: 24, spreadRadius: -14),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: tw(12), vertical: tw(10)),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: tw(32),
                      height: tw(32),
                      decoration: BoxDecoration(
                        color: (_status == _Status.done ? c.ready : c.accent).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(tw(8)),
                      ),
                      child: Icon(kindIcon(a.kind), size: tw(16), color: _status == _Status.done ? c.ready : c.accent),
                    ),
                    SizedBox(width: tw(10)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _titleOf(hits.length),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: askText(MamType.sm, weight: FontWeight.w600, color: c.fg),
                          ),
                          Text(
                            _targetText(resolved.choice, hits),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: askText(MamType.xs, color: c.fgFaint),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: tw(8)),
                    _StatusPill(status: _status, progress: _progress, say: say),
                  ],
                ),
              ),
              if (!finished)
                Padding(
                  padding: EdgeInsets.all(tw(12)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, w) in body.indexed) ...[if (i > 0) SizedBox(height: tw(12)), w],
                    ],
                  ),
                ),
              if (finished && outcome != null)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tw(12), vertical: tw(10)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(top: tw(2)),
                        child: Icon(
                          _status == _Status.failed
                              ? LucideIcons.alertCircle
                              : _status == _Status.cancelled || _status == _Status.undone
                              ? LucideIcons.undo2
                              : LucideIcons.checkCircle2,
                          size: tw(16),
                          color: _status == _Status.failed
                              ? c.danger
                              : _status == _Status.cancelled || _status == _Status.undone
                              ? c.fgFaint
                              : c.ready,
                        ),
                      ),
                      SizedBox(width: tw(8)),
                      Expanded(
                        child: Text(
                          linksReady
                              ? (links.length == 1
                                    ? say('The clip is ready to share.')
                                    : say('{{n}} clips are ready to share.', {'n': links.length}))
                              : outcome.text,
                          style: askText(
                            MamType.sm,
                            color: _status == _Status.cancelled || _status == _Status.undone ? c.fgMuted : c.fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (finished && _status != _Status.undone && (links?.isNotEmpty ?? false))
                _ClipLinks(links: links!, live: sharingNow(widget.turn.id), say: say),
              if (_error != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(tw(12), 0, tw(12), tw(8)),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_error!, style: askText(MamType.sm, color: c.danger)),
                  ),
                ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: tw(12), vertical: tw(8)),
                decoration: BoxDecoration(
                  color: c.surface2.withValues(alpha: 0.4),
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: Wrap(
                  spacing: tw(8),
                  runSpacing: tw(6),
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.end,
                  children: [
                    if (_status == _Status.idle) ...[
                      _footerText(missing ?? say('Or type “yes” to run it.')),
                      _small(say('Cancel'), _cancelIt, variant: AskVariant.ghost),
                      if (a is ImageAction && hits.length == 1 && ready.length == 1)
                        _small(
                          say('Save a copy now'),
                          missing == null ? () => unawaited(_run(hits, matches, renames, nameValue)) : null,
                        )
                      else
                        _small(
                          a is MoveAction && (a as MoveAction).copy
                              ? (hits.length == 1 ? say('Copy') : say('Copy {{n}}', {'n': hits.length}))
                              : _runLabel(
                                  _planned
                                      ? (a is ImageAction ? ready.length : (sharing ? clipCount : total))
                                      : hits.length,
                                  ready.isNotEmpty ? ready.length : hits.length,
                                  sharing,
                                ),
                          missing == null ? () => unawaited(_run(hits, matches, renames, nameValue)) : null,
                          icon: kindIcon(a.kind),
                          variant: a is DeleteAction ? AskVariant.solidDanger : AskVariant.primary,
                        ),
                    ],
                    if (_status == _Status.running) ...[
                      _footerText(
                        _progress != null
                            ? say('{{i}} of {{n}}', {'i': _progress!.$1, 'n': _progress!.$2})
                            : say('Working…'),
                      ),
                      _small(say('Stop'), _cancelIt, variant: AskVariant.ghost),
                    ],
                    if (finished) ...[
                      _footerText(
                        outcome == null ? '' : DateFormat.Hm().format(DateTime.fromMillisecondsSinceEpoch(outcome.at)),
                        size: MamType.xs2,
                      ),
                      if (a is CutAction && _status != _Status.undone && _status != _Status.cancelled)
                        _small(
                          say('See exports'),
                          () => context.go('/activity?tab=exports'),
                          icon: LucideIcons.externalLink,
                          variant: AskVariant.ghost,
                        ),
                      if ((a is MarkerAction || a is TrimAction) &&
                          _status != _Status.undone &&
                          outcome?.ids?.length == 1 &&
                          hits.isNotEmpty)
                        _small(
                          say('Open the asset'),
                          () => CloudResultActions(context, ref).open(
                            hits.where((h) => '${h.asset.id}' == outcome!.ids!.first).firstOrNull?.asset ??
                                hits.first.asset,
                          ),
                          icon: LucideIcons.externalLink,
                          variant: AskVariant.ghost,
                        ),
                      if (canUndo) _small(say('Undo'), () => unawaited(_undoIt(hits)), icon: LucideIcons.undo2),
                      if ((_status == _Status.failed || _status == _Status.cancelled) && outcome?.joined != true)
                        _small(say('Try again'), () {
                          _started.add(widget.turn.id);
                          setState(() {
                            _status = _Status.idle;
                            _error = null;
                          });
                        }),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footerText(String text, {double? size}) => LayoutBuilder(
    builder: (context, _) => ConstrainedBox(
      constraints: BoxConstraints(minWidth: tw(120), maxWidth: tw(520)),
      child: Text(text, style: askText(size ?? MamType.xs, color: context.mam.fgFaint)),
    ),
  );

  Widget _small(String label, VoidCallback? onTap, {IconData? icon, AskVariant variant = AskVariant.standard}) =>
      AskButton(
        label: label,
        icon: icon,
        variant: variant,
        height: tw(24),
        padding: EdgeInsets.symmetric(horizontal: tw(8)),
        onPressed: onTap,
      );

  Widget _tagsEditor(dynamic c) {
    final colors = context.mam;
    void add() {
      final v = _tagDraft.text.trim().replaceFirst(RegExp('^#'), '');
      if (v.isNotEmpty && !_tags.any((y) => y.toLowerCase() == v.toLowerCase())) setState(() => _tags = [..._tags, v]);
      _tagDraft.clear();
    }

    return Wrap(
      spacing: tw(6),
      runSpacing: tw(6),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final x in _tags)
          Container(
            height: tw(24),
            padding: EdgeInsets.only(left: tw(10), right: tw(4)),
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.accent.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('#$x', style: askText(MamType.xs, color: colors.fg, height: 1.2)),
                SizedBox(width: tw(4)),
                AskButton(
                  icon: LucideIcons.x,
                  iconSize: tw(12),
                  height: tw(16),
                  radius: tw(8),
                  variant: AskVariant.ghost,
                  semanticLabel: say('Remove {{what}}', {'what': x}),
                  onPressed: () => setState(
                    () => _tags = [
                      for (final y in _tags)
                        if (y != x) y,
                    ],
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          width: tw(128),
          height: tw(24),
          child: _Input(controller: _tagDraft, placeholder: say('Add a tag'), round: true, onSubmitted: (_) => add()),
        ),
        if (_tagDraft.text.trim().isNotEmpty)
          AskButton(
            icon: LucideIcons.plus,
            variant: AskVariant.ghost,
            height: tw(24),
            semanticLabel: say('Add'),
            onPressed: add,
          ),
      ],
    );
  }

  Widget _folderPicker(
    dynamic _,
    List<FolderMatch> matches,
    bool looking,
    ({int id, String name, String? path})? chosen,
    int n,
  ) {
    final c = context.mam;
    final copy = (a as MoveAction).copy;
    final name = (a as MoveAction).folder;
    final sure = _sure(matches);
    Future<void> choose() async {
      final bin = await pickCloudFolder(
        context,
        ref,
        title: copy ? say('Copy {{n}} to', {'n': n}) : say('Move {{n}} to', {'n': n}),
        confirmLabel: copy ? say('Copy here') : say('Move here'),
      );
      if (bin != null && mounted) setState(() => _folder = (id: bin.$1, name: bin.$2, path: null));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chosen != null)
          Row(
            children: [
              Icon(LucideIcons.folder, size: tw(16), color: c.accent),
              SizedBox(width: tw(8)),
              Flexible(
                child: Tooltip(
                  message: chosen.path ?? chosen.name,
                  child: Text(
                    chosen.path ?? chosen.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: askText(MamType.sm, weight: FontWeight.w500, color: c.fg),
                  ),
                ),
              ),
              SizedBox(width: tw(8)),
              _small(say('Change'), () => unawaited(choose()), variant: AskVariant.ghost),
            ],
          )
        else if (looking)
          SpinLine(say('Looking for “{{name}}”…', {'name': name}), iconSize: tw(12), gap: tw(6))
        else if (matches.isNotEmpty)
          Text(say('Which folder?'), style: askText(MamType.xs, color: c.fgMuted))
        else if (name.isNotEmpty)
          Text(say('No folder is called “{{name}}”.', {'name': name}), style: askText(MamType.xs, color: c.warn)),
        if (_folder == null && matches.length > (sure != null ? 1 : 0)) ...[
          SizedBox(height: tw(6)),
          Wrap(
            spacing: tw(4),
            runSpacing: tw(4),
            children: [
              for (final x in matches.where((x) => x.id != sure?.id))
                AskPill(
                  label: x.path,
                  icon: LucideIcons.folder,
                  iconColor: c.fgMuted,
                  maxWidth: tw(288),
                  padding: tw(8),
                  onTap: () => setState(() => _folder = (id: x.id, name: x.name, path: x.path)),
                ),
            ],
          ),
        ],
        if (chosen == null && !looking) ...[
          SizedBox(height: tw(6)),
          _small(say('Choose a folder'), () => unawaited(choose()), icon: LucideIcons.folderSearch),
        ],
      ],
    );
  }

  Widget _renameEditor(dynamic _, List<RenameRow> rows) {
    final c = context.mam;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Labelled(
          label: say('New name'),
          child: _Input(controller: _pattern),
        ),
        SizedBox(height: tw(8)),
        Text(say('### numbers them, {name} keeps the old name.'), style: askText(MamType.xs2, color: c.fgFaint)),
        if (rows.isNotEmpty) ...[
          SizedBox(height: tw(8)),
          for (final r in rows.take(5))
            Row(
              children: [
                Flexible(
                  child: Text(
                    r.from,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: askText(MamType.xs, color: c.fgFaint),
                  ),
                ),
                SizedBox(width: tw(6)),
                Text('→', style: askText(MamType.xs, color: c.fgFaint)),
                SizedBox(width: tw(6)),
                Flexible(
                  child: Text(
                    r.to,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: askText(MamType.xs, color: r.duplicate ? c.warn : c.fg),
                  ),
                ),
              ],
            ),
          if (rows.length > 5)
            Text(say('and {{n}} more', {'n': rows.length - 5}), style: askText(MamType.xs, color: c.fgFaint)),
          if (rows.any((r) => r.duplicate))
            Text(
              say('Some names would be the same. Add ### to number them.'),
              style: askText(MamType.xs, color: c.warn),
            ),
        ],
      ],
    );
  }

  String _momentsText(MomentSpec m) {
    if (m.said != null) return say('Where “{{words}}” is said', {'words': m.said});
    if (m.text != null) return say('Where “{{words}}” is on screen', {'words': m.text});
    if (m.person != null) return say('Where {{name}} is on screen', {'name': m.person!.name});
    return say('At the moments the search found');
  }

  String _labelName(String? color) => say(switch (color) {
    'red' => 'Red',
    'orange' => 'Orange',
    'yellow' => 'Yellow',
    'green' => 'Green',
    'blue' => 'Blue',
    'purple' => 'Purple',
    'grey' => 'Grey',
    _ => 'No colour',
  });

  String _titleOf(int n) => switch (a) {
    TagAction(:final tags) =>
      tags.isNotEmpty
          ? say('Add {{tags}}', {
              'tags': listOf(say, [for (final x in tags) '#$x']),
            })
          : say('Add tags'),
    UntagAction(:final tags) => say('Remove {{tags}}', {
      'tags': tags.isEmpty ? say('tags') : listOf(say, [for (final x in tags) '#$x']),
    }),
    MarkerAction(:final moments) => moments != null ? say('Add markers') : say('Add a marker'),
    TrimAction(:final moments) => moments != null ? say('Add trims') : say('Add a trim'),
    CutAction(:final output, :final share) =>
      output == CutOutput.file ? say('Cut and download') : (share ? say('Cut and share') : say('Cut and export')),
    ImageAction() => n > 1 ? say('Edit pictures') : say('Edit the picture'),
    RateAction(:final stars) =>
      stars != null && stars > 0 ? say('Rate {{n}} of 5', {'n': stars}) : say('Clear the rating'),
    OpenAction() => say('Open'),
    DownloadAction() => say('Download'),
    ShareAction() => say('Share'),
    MoveAction(:final copy, :final folder) =>
      copy
          ? say('Copy to {{folder}}', {'folder': folder.isNotEmpty ? folder : say('a folder')})
          : say('Move to {{folder}}', {'folder': folder.isNotEmpty ? folder : say('a folder')}),
    DeleteAction() => say('Move to the recycle bin'),
    FieldAction(:final field, :final value) =>
      value == null
          ? say('Clear {{field}}', {'field': field == 'description' ? say('the description') : field})
          : say('Set {{field}}', {'field': field == 'description' ? say('the description') : field}),
    RenameAction() => n > 1 ? say('Rename {{n}}', {'n': n}) : say('Rename'),
    LabelAction(:final color) =>
      color != null ? say('Label {{colour}}', {'colour': _labelName(color)}) : say('Clear the colour label'),
    BookmarkAction(:final on) => on ? say('Bookmark') : say('Remove the bookmark'),
    ProxyAction() => say('Make proxies'),
    SheetAction() => say('Contact sheet'),
    CsvAction() => say('Export a list (CSV)'),
    TransferAction() => say('Send to a server'),
    SummarizeAction() => say('Summary'),
    TranslateAction() => say('Translate'),
    SuggestAction() => say('Suggestions'),
    ChaptersAction(:final key) => key ? say('Mark the key moments') : say('Mark the chapters'),
  };

  String _targetText(TargetChoice choice, List<AskHit> hits) {
    if (hits.isEmpty) return say('No results to act on');
    if (hits.length == 1) return hits.first.asset.name;
    final what = countOf(say, hits.length, [for (final h in hits) assetTypeName(h.asset)]);
    return choice == TargetChoice.selected
        ? say('{{what}}, selected', {'what': what})
        : choice == TargetChoice.results
        ? say('{{what}}, all results', {'what': what})
        : what;
  }

  String _runLabel(int n, int clips, bool share) => switch (a.kind) {
    CommandKind.tag => say('Add to {{n}}', {'n': n}),
    CommandKind.untag => say('Remove from {{n}}', {'n': n}),
    CommandKind.marker => n == 1 ? say('Add marker') : say('Add {{n}} markers', {'n': n}),
    CommandKind.trim => n == 1 ? say('Add trim') : say('Add {{n}} trims', {'n': n}),
    CommandKind.cut =>
      share
          ? (n == 1 ? say('Export and share') : say('Export and share {{n}} clips', {'n': n}))
          : (n == 1 ? say('Export clip') : say('Export {{n}} clips', {'n': n})),
    CommandKind.image => n == 1 ? say('Save edited copy') : say('Save {{n}} edited copies', {'n': n}),
    CommandKind.rate => say('Rate {{n}}', {'n': n}),
    CommandKind.move => n == 1 ? say('Move') : say('Move {{n}}', {'n': n}),
    CommandKind.delete => n == 1 ? say('Move to recycle bin') : say('Move {{n}} to recycle bin', {'n': n}),
    CommandKind.rename => n == 1 ? say('Rename') : say('Rename {{n}}', {'n': n}),
    CommandKind.field => n == 1 ? say('Save') : say('Save on {{n}}', {'n': n}),
    _ => clips > 1 ? say('Run on {{n}}', {'n': clips}) : say('Run'),
  };

  String _summaryOf(
    int made,
    List<String> types,
    CommandAction effective,
    bool background,
    ({String name, PlanItem item})? one, {
    String? folder,
    String? field,
  }) {
    // One clip: by its name, with the time ("Added a marker at 1:20 to Final.mov").
    final what = one != null ? '“${one.name}”' : countOf(say, types.length, types);
    final first = one?.item.points.firstOrNull ?? one?.item.ranges.firstOrNull;
    if (one != null && first != null && made == 1 && a is MarkerAction) {
      return say('Added a marker at {{time}} to {{what}}.', {'time': clock(first.start), 'what': what});
    }
    if (one != null && first != null && made == 1 && a is TrimAction) {
      return say('Added a trim from {{from}} to {{to}} to {{what}}.', {
        'from': clock(first.start),
        'to': clock(first.end),
        'what': what,
      });
    }
    final list = listOf(say, [for (final x in _tags) '#$x']);
    return switch (a) {
      TagAction() =>
        made > 0
            ? say('Added {{tags}} to {{what}}.', {'tags': list, 'what': what})
            : say('Nothing to add: {{what}} already have it.', {
                'what': countOf(say, types.isEmpty ? 1 : types.length, types),
              }),
      UntagAction() => say('Removed {{tags}} from {{what}}.', {'tags': list, 'what': what}),
      MarkerAction() =>
        made == 1
            ? say('Added a marker to {{what}}.', {'what': what})
            : say('Added {{n}} markers to {{what}}.', {'n': made, 'what': what}),
      TrimAction() =>
        made == 1
            ? say('Added a trim to {{what}}.', {'what': what})
            : say('Added {{n}} trims to {{what}}.', {'n': made, 'what': what}),
      CutAction() =>
        made == 1
            ? (_output == CutOutput.file
                  ? say('Rendering the clip in the background. The download starts when it is ready.')
                  : say('Rendering the clip in the background. It appears next to {{what}} when it is ready.', {
                      'what': one != null ? what : say('its source'),
                    }))
            : (_output == CutOutput.file
                  ? say('Rendering {{n}} clips in the background. The download starts when each is ready.', {'n': made})
                  : say('Rendering {{n}} clips in the background. Each appears next to its source when it is ready.', {
                      'n': made,
                    })),
      RateAction(:final stars) =>
        stars != null && stars > 0
            ? say('Rated {{what}} {{n}} of 5.', {'what': what, 'n': stars})
            : say('Cleared the rating of {{what}}.', {'what': what}),
      MoveAction(:final copy) =>
        copy
            ? say('Copied {{what}} to {{folder}}.', {'what': what, 'folder': folder ?? ''})
            : say('Moved {{what}} to {{folder}}.', {'what': what, 'folder': folder ?? ''}),
      DeleteAction() => say('Moved {{what}} to the recycle bin. Undo puts them back.', {'what': what}),
      RenameAction() =>
        made == 1 ? say('Renamed {{what}}.', {'what': what}) : say('Renamed {{n}} assets.', {'n': made}),
      FieldAction(:final value) =>
        value == null
            ? say('Cleared {{field}} on {{what}}.', {'field': field ?? '', 'what': what})
            : say('Set {{field}} on {{what}}.', {'field': field ?? '', 'what': what}),
      LabelAction(:final color) =>
        color != null
            ? say('Labelled {{what}} {{colour}}.', {'what': what, 'colour': _labelName(color).toLowerCase()})
            : say('Cleared the colour label of {{what}}.', {'what': what}),
      BookmarkAction(:final on) =>
        on ? say('Bookmarked {{what}}.', {'what': what}) : say('Removed {{what}} from bookmarks.', {'what': what}),
      _ => say('Done.'),
    };
  }
}

const _skip = {
  'already-tagged': 'already tagged',
  'no-such-tag': 'did not have the tag',
  'already-rated': 'already rated so',
  'already-there': 'already in that folder',
  'same-name': 'the name would not change',
  'already-set': 'already set so',
  'no-field': 'no such field in its metadata',
  'not-for-type': 'the field is not used for its media type',
  'no-permission': 'no permission',
};

const _problem = {
  PlanProblem.notMedia: 'Not a video or sound: left out',
  PlanProblem.notImage: 'Not a picture: left out',
  PlanProblem.noMoments: 'Not found in this one',
  PlanProblem.needsTime: 'Needs a time',
  PlanProblem.noFile: 'Has no media file',
};

/// The server's type name of an asset ("Video", "Image" …) for counts.
String assetTypeName(CloudAsset a) {
  final t = a.raw['type'];
  if (t is String && t.isNotEmpty) return t;
  return switch (a.kind) {
    CloudMediaKind.video => 'Video',
    CloudMediaKind.image => 'Image',
    CloudMediaKind.audio => 'Audio',
    CloudMediaKind.other => 'Document',
  };
}

/// One asset's new name in a rename.
class RenameRow {
  const RenameRow({
    required this.id,
    required this.from,
    required this.to,
    required this.empty,
    required this.unchanged,
    required this.duplicate,
  });
  final int id;
  final String from;
  final String to;
  final bool empty;
  final bool unchanged;
  final bool duplicate;
}

/// "Election ###" → Election 01, Election 02…; several results always get a number
/// (`renamePlan` with the web's `renamePreview`: `{n}` the number, `{name}` the old name).
List<RenameRow> renamePlan(String pattern, List<AskHit> hits) {
  final digits = RegExp('#+').firstMatch(pattern)?.group(0)?.length ?? 0;
  var p = pattern.replaceFirst(RegExp('#+'), '{n}');
  if (hits.length > 1 && !p.contains('{n}') && !p.contains('{name}')) p = '$p {n}';
  final width = digits > 0 ? digits : (hits.length >= 100 ? 3 : 2);
  final rows = <RenameRow>[];
  final seen = <String, int>{};
  for (final (i, h) in hits.indexed) {
    final a = h.asset;
    final dot = a.name.lastIndexOf('.');
    final base = dot > 0 ? a.name.substring(0, dot) : a.name;
    final ext = dot > 0 ? a.name.substring(dot) : '';
    final to = '${p.replaceAll('{n}', '${i + 1}'.padLeft(width, '0')).replaceAll('{name}', base).trim()}$ext';
    seen[to.toLowerCase()] = (seen[to.toLowerCase()] ?? 0) + 1;
    rows.add(
      RenameRow(
        id: a.id,
        from: a.name,
        to: to,
        empty: to.trim().isEmpty || to == ext,
        unchanged: to == a.name,
        duplicate: false,
      ),
    );
  }
  return [
    for (final r in rows)
      RenameRow(
        id: r.id,
        from: r.from,
        to: r.to,
        empty: r.empty,
        unchanged: r.unchanged,
        duplicate: (seen[r.to.toLowerCase()] ?? 0) > 1,
      ),
  ];
}

/// A labelled field (`flex flex-col gap-1 text-xs text-faint`).
class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child, this.width, this.minWidth});

  final String label;
  final Widget child;
  final double? width;
  final double? minWidth;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: askText(MamType.xs, color: context.mam.fgFaint)),
        SizedBox(height: tw(4)),
        child,
      ],
    );
    if (width != null) return SizedBox(width: width, child: column);
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: minWidth ?? 0, maxWidth: minWidth == null ? double.infinity : 360),
      child: IntrinsicWidth(stepWidth: minWidth, child: column),
    );
  }
}

/// A 28 px text box (`Input className="h-7"`).
class _Input extends StatelessWidget {
  const _Input({
    required this.controller,
    this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.round = false,
    this.invalid = false,
    this.mono = false,
  });

  final TextEditingController controller;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool round;
  final bool invalid;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final style = mono ? askMono(MamType.sm, color: c.fg) : askText(MamType.sm, color: c.fg, height: 1.2);
    return SizedBox(
      height: round ? 24 : 28,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: style,
        cursorHeight: 14,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: c.surface3,
          hintText: placeholder,
          hintStyle: style.copyWith(color: c.fgFaint),
          contentPadding: EdgeInsets.symmetric(horizontal: round ? tw(10) : tw(8), vertical: round ? tw(5) : tw(7)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(round ? 999 : 6),
            borderSide: BorderSide(color: invalid ? c.danger : c.lineStrong),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(round ? 999 : 6),
            borderSide: BorderSide(color: invalid ? c.danger : c.accent),
          ),
        ),
      ),
    );
  }
}

/// A time field: type a time, or take the player's.
class _TimeField extends StatelessWidget {
  const _TimeField({required this.label, required this.controller, required this.here, required this.say});

  final String label;
  final TextEditingController controller;
  final double? here;
  final Say say;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final bad = controller.text.trim().isNotEmpty && readTime(controller.text) == null;
    return SizedBox(
      width: tw(112),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: askText(MamType.xs, color: c.fgFaint)),
              ),
              if (here != null)
                Hover(
                  onTap: () => controller.text = clock(here!),
                  builder: (context, hover) => Text(
                    say('Player'),
                    style: askText(MamType.xs2, color: c.accent, decoration: hover ? TextDecoration.underline : null),
                  ),
                ),
            ],
          ),
          SizedBox(height: tw(4)),
          _Input(controller: controller, placeholder: '0:00', invalid: bad, mono: true),
        ],
      ),
    );
  }
}

/// A checkbox with its label.
class _Check extends StatelessWidget {
  const _Check({required this.value, required this.label, required this.onChanged});

  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      checked: value,
      label: label,
      child: Hover(
        onTap: () => onChanged(!value),
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: value ? c.accent : c.controlBg,
                borderRadius: BorderRadius.circular(tw(4)),
                boxShadow: c.controlEdge,
              ),
              child: value ? const Icon(LucideIcons.check, size: 11, color: Colors.white) : null,
            ),
            SizedBox(width: tw(6)),
            if (label.isNotEmpty)
              ExcludeSemantics(
                child: Text(label, style: askText(MamType.sm, color: c.fg)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Turn, mirror, crop shape, black and white, and light and colour for the pictures.
class _ImageControls extends StatelessWidget {
  const _ImageControls({required this.edit, required this.onChange, required this.say});

  final ImageEdit edit;
  final ValueChanged<ImageEdit> onChange;
  final Say say;

  static const _shapes = ['', '1:1', '4:5', '16:9', '9:16', '3:2'];

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    void turn(int dir) {
      final t = (((edit.turns ?? 0) + dir) % 4 + 4) % 4;
      onChange(edit.copyWith(turns: t == 0 ? null : t));
    }

    Widget tool(IconData icon, String label, VoidCallback onTap, {bool on = false}) => AskButton(
      icon: icon,
      variant: AskVariant.ghost,
      height: tw(32),
      semanticLabel: label,
      tooltip: label,
      active: on,
      onPressed: onTap,
    );
    Widget divider() => Container(
      width: 1,
      height: tw(20),
      margin: EdgeInsets.symmetric(horizontal: tw(4)),
      color: c.line,
    );
    Widget slider(String key, String label, int? value, ValueChanged<int?> set, {bool disabled = false}) => Row(
      children: [
        SizedBox(
          width: tw(80),
          child: Text(label, style: askText(MamType.xs, color: c.fgMuted)),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(trackHeight: 3, overlayShape: SliderComponentShape.noOverlay),
            child: Slider(
              min: -100,
              max: 100,
              value: (value ?? 0).toDouble(),
              activeColor: c.accent,
              label: label,
              onChanged: disabled ? null : (v) => set(v.round() == 0 ? null : v.round()),
            ),
          ),
        ),
        SizedBox(
          width: tw(28),
          child: Text(
            (value ?? 0) > 0 ? '+$value' : '${value ?? 0}',
            textAlign: TextAlign.end,
            style: askMono(MamType.xs2, color: c.fgFaint),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: tw(4),
          runSpacing: tw(4),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            tool(LucideIcons.rotateCcw, say('Rotate left'), () => turn(-1)),
            tool(LucideIcons.rotateCw, say('Rotate right'), () => turn(1)),
            tool(
              LucideIcons.flipHorizontal2,
              say('Mirror'),
              () => onChange(edit.copyWith(flipH: !(edit.flipH ?? false))),
              on: edit.flipH ?? false,
            ),
            tool(
              LucideIcons.flipVertical2,
              say('Flip'),
              () => onChange(edit.copyWith(flipV: !(edit.flipV ?? false))),
              on: edit.flipV ?? false,
            ),
            divider(),
            MamSegmented<String>(
              dense: true,
              segments: [for (final s in _shapes) MamSegment(value: s, label: s.isEmpty ? say('Uncropped') : s)],
              selected: edit.aspect ?? '',
              onChanged: (v) => onChange(edit.copyWith(aspect: v.isEmpty ? null : v)),
            ),
            divider(),
            _Check(
              value: edit.grayscale ?? false,
              label: say('Black and white'),
              onChanged: (v) => onChange(edit.copyWith(grayscale: v ? true : null)),
            ),
          ],
        ),
        SizedBox(height: tw(10)),
        LayoutBuilder(
          builder: (context, box) {
            final sliders = [
              slider('brightness', say('Brightness'), edit.brightness, (v) => onChange(edit.copyWith(brightness: v))),
              slider('contrast', say('Contrast'), edit.contrast, (v) => onChange(edit.copyWith(contrast: v))),
              slider(
                'saturation',
                say('Saturation'),
                edit.saturation,
                (v) => onChange(edit.copyWith(saturation: v)),
                disabled: edit.grayscale ?? false,
              ),
            ];
            if (box.maxWidth < 640) return Column(children: sliders);
            return Row(
              children: [
                for (final (i, s) in sliders.indexed) ...[if (i > 0) SizedBox(width: tw(16)), Expanded(child: s)],
              ],
            );
          },
        ),
      ],
    );
  }
}

/// The results it acts on: what each one gets (its moments, the range), or why it is left out.
class _Preview extends StatefulWidget {
  const _Preview({
    required this.kind,
    required this.hits,
    required this.items,
    required this.loading,
    required this.edit,
    required this.say,
    required this.onPlay,
    required this.onLook,
  });

  final CommandKind kind;
  final List<AskHit> hits;
  final List<PlanItem>? items;
  final bool loading;
  final ImageEdit edit;
  final Say say;
  final void Function(AskHit hit, double at) onPlay;
  final ValueChanged<AskHit> onLook;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final say = widget.say;
    if (widget.hits.isEmpty) return const SizedBox.shrink();
    final rows = widget.items ?? [for (final h in widget.hits) PlanItem(hit: h, points: const [], ranges: const [])];
    final image = widget.kind == CommandKind.image;
    final shown = _all ? rows : rows.take(image ? 8 : 5).toList();
    if (image || widget.items == null) {
      final big = image && widget.hits.length == 1;
      final filter = editFilter(widget.edit);
      final turns = widget.edit.turns ?? 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: tw(6),
            runSpacing: tw(6),
            children: [
              for (final i in shown)
                Semantics(
                  button: true,
                  label: image ? say('Preview {{name}} large', {'name': i.hit.asset.name}) : i.hit.asset.name,
                  child: Hover(
                    cursor: i.problem == null ? SystemMouseCursors.zoomIn : SystemMouseCursors.basic,
                    onTap: i.problem == null ? () => widget.onLook(i.hit) : null,
                    builder: (context, hover) {
                      Widget pic = AskThumb(
                        asset: i.hit.asset,
                        fit: image ? BoxFit.contain : BoxFit.cover,
                        width: big ? 384 : 192,
                        iconSize: tw(16),
                      );
                      if (image) {
                        final s = turns.isOdd ? 0.56 : 1.0;
                        pic = Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..rotateZ(turns * 3.14159265 / 2)
                            ..scaleByDouble(
                              ((widget.edit.flipH ?? false) ? -1 : 1) * s,
                              ((widget.edit.flipV ?? false) ? -1 : 1) * s,
                              1,
                              1,
                            ),
                          child: pic,
                        );
                        if (filter != null) pic = ColorFiltered(colorFilter: filter, child: pic);
                      }
                      return Opacity(
                        opacity: i.problem != null ? 0.4 : 1,
                        child: Container(
                          width: big ? 192 : 96,
                          height: big ? 112 : 56,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(color: c.stage, borderRadius: BorderRadius.circular(6)),
                          foregroundDecoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: hover && i.problem == null ? c.accent : c.line,
                              width: hover && i.problem == null ? 2 : 1,
                            ),
                          ),
                          child: pic,
                        ),
                      );
                    },
                  ),
                ),
              if (rows.length > shown.length)
                Hover(
                  onTap: () => setState(() => _all = true),
                  builder: (context, hover) => CustomPaint(
                    foregroundPainter: DashedCapsule(c.line, radius: 6),
                    child: SizedBox(
                      width: tw(96),
                      height: tw(56),
                      child: Center(
                        child: Text(
                          '+${rows.length - shown.length}',
                          style: askText(MamType.xs, color: hover ? c.fg : c.fgFaint),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (image && rows.any((i) => i.problem != null)) ...[
            SizedBox(height: tw(6)),
            Text(
              say('{{n}} are not pictures and are left out.', {'n': rows.where((i) => i.problem != null).length}),
              style: askText(MamType.xs2, color: c.fgFaint),
            ),
          ],
        ],
      );
    }
    final marker = widget.kind == CommandKind.marker;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tw(8)),
        border: Border.all(color: c.line),
      ),
      child: Column(
        children: [
          for (final (n, i) in shown.indexed) ...[
            if (n > 0) Divider(height: 1, thickness: 1, color: c.line),
            Opacity(
              opacity: i.problem != null ? 0.6 : 1,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: tw(8), vertical: tw(6)),
                child: Row(
                  children: [
                    Container(
                      width: tw(64),
                      height: tw(36),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: c.mediaBg, borderRadius: BorderRadius.circular(tw(4))),
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(tw(4)),
                        border: Border.all(color: c.line),
                      ),
                      child: AskThumb(asset: i.hit.asset, fit: BoxFit.cover, width: tw(128), iconSize: tw(14)),
                    ),
                    SizedBox(width: tw(10)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i.hit.asset.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: askText(MamType.xs, color: c.fg),
                          ),
                          if (i.problem != null)
                            Text(say(_problem[i.problem]!), style: askText(MamType.xs2, color: c.fgFaint))
                          else if ((marker ? i.points : i.ranges).firstOrNull?.label case final label?
                              when label.isNotEmpty)
                            Text(
                              '“$label”',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: askText(MamType.xs2, color: c.fgFaint),
                            ),
                        ],
                      ),
                    ),
                    if (i.problem == null)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.3),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: tw(4),
                          runSpacing: tw(4),
                          children: [
                            for (final m in (marker ? i.points : i.ranges).take(4))
                              PlayChip(
                                label: marker ? clock(m.start) : '${clock(m.start)}–${clock(m.end)}',
                                semanticLabel: say('Play from {{time}}', {'time': clock(m.start)}),
                                onTap: () => widget.onPlay(i.hit, m.start),
                              ),
                            if ((marker ? i.points : i.ranges).length > 4)
                              Text(
                                '+${(marker ? i.points : i.ranges).length - 4}',
                                style: askText(MamType.xs2, color: c.fgFaint),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (rows.length > shown.length || widget.loading) ...[
            Divider(height: 1, thickness: 1, color: c.line),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tw(8), vertical: tw(6)),
              child: Row(
                children: [
                  if (widget.loading) ...[Spin(size: tw(12), color: c.fgFaint), SizedBox(width: tw(8))],
                  if (rows.length > shown.length)
                    Hover(
                      onTap: () => setState(() => _all = true),
                      builder: (context, hover) => Text(
                        say('Show {{n}} more', {'n': rows.length - shown.length}),
                        style: askText(MamType.xs2, color: hover ? c.fg : c.fgFaint),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.progress, required this.say});

  final _Status status;
  final (int, int)? progress;
  final Say say;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    if (status == _Status.idle) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: tw(8), vertical: tw(2)),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.line),
        ),
        child: Text(say('Ready'), style: askText(MamType.xs2, color: c.fgFaint)),
      );
    }
    if (status == _Status.running) {
      final p = progress;
      return Semantics(
        liveRegion: true,
        child: p != null && p.$2 > 1
            ? ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  width: tw(80),
                  height: tw(4),
                  child: LinearProgressIndicator(
                    value: (p.$1 / p.$2).clamp(0.04, 1),
                    backgroundColor: c.surface3,
                    color: c.accent,
                  ),
                ),
              )
            : Spin(size: tw(14), color: c.fgFaint),
      );
    }
    final label = switch (status) {
      _Status.done => 'Done',
      _Status.partial => 'Partly done',
      _Status.failed => 'Failed',
      _Status.cancelled => 'Cancelled',
      _ => 'Undone',
    };
    final (bg, fg) = status == _Status.done
        ? (c.ready.withValues(alpha: 0.15), c.ready)
        : status == _Status.failed || status == _Status.partial
        ? (c.danger.withValues(alpha: 0.15), c.danger)
        : (c.surface3, c.fgFaint);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: tw(8), vertical: tw(2)),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        say(label),
        style: askText(MamType.xs2, weight: FontWeight.w500, color: fg),
      ),
    );
  }
}

/// "Cut … and share": each new clip with its link, as it becomes ready.
class _ClipLinks extends ConsumerWidget {
  const _ClipLinks({required this.links, required this.live, required this.say});

  final List<ClipLink> links;
  final bool live;
  final Say say;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    return Container(
      margin: EdgeInsets.fromLTRB(tw(12), 0, tw(12), tw(10)),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tw(8)),
        border: Border.all(color: c.line),
      ),
      child: Column(
        children: [
          for (final (i, link) in links.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
            Container(
              constraints: BoxConstraints(minHeight: tw(36)),
              padding: EdgeInsets.symmetric(horizontal: tw(10), vertical: tw(6)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          link.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: askText(MamType.xs, color: c.fg),
                        ),
                        switch (link.status) {
                          ClipLinkStatus.ready => Text(
                            link.url ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: askText(MamType.xs2, color: c.fgFaint),
                          ),
                          ClipLinkStatus.failed => Text(
                            link.error ?? say('The link could not be made.'),
                            style: askText(MamType.xs2, color: c.danger),
                          ),
                          ClipLinkStatus.waiting => Row(
                            children: [
                              if (live) ...[Spin(size: tw(12), color: c.fgFaint), SizedBox(width: tw(6))],
                              Flexible(
                                child: Text(
                                  live
                                      ? say('Rendering, then making the link')
                                      : say(
                                          'The page was reloaded before the link was made. Share the clip from its own menu when it is ready.',
                                        ),
                                  style: askText(MamType.xs2, color: c.fgFaint),
                                ),
                              ),
                            ],
                          ),
                        },
                      ],
                    ),
                  ),
                  if (link.status == ClipLinkStatus.ready && link.url != null) ...[
                    SizedBox(width: tw(8)),
                    AskButton(
                      icon: LucideIcons.copy,
                      label: say('Copy link'),
                      height: tw(24),
                      padding: EdgeInsets.symmetric(horizontal: tw(8)),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: link.url!));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(say('Link copied'))));
                        }
                      },
                    ),
                    if (link.assetId != null) ...[
                      SizedBox(width: tw(4)),
                      AskButton(
                        icon: LucideIcons.share2,
                        label: say('Manage link'),
                        variant: AskVariant.ghost,
                        height: tw(24),
                        padding: EdgeInsets.symmetric(horizontal: tw(8)),
                        onPressed: () =>
                            unawaited(shareCloudItem(context, id: link.assetId!, folder: false, name: link.name)),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
