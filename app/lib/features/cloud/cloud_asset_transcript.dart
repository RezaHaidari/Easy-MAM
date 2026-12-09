import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';


import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_client.dart' show CloudException;
import '../../data/cloud/cloud_models.dart';
import '../../platform/export_file.dart';
import '../../platform/local_ai.dart' hide Transcript, TranscriptSegment;
import '../../platform/local_ai_engine.dart' show localAiProvider;
import '../../shared/layout/breakpoints.dart' show isTouchPlatform;
import '../../shared/ui/ui.dart';
import 'cloud_account.dart';
import 'cloud_asset_vision.dart';
import 'cloud_search.dart' show cloudSearchProvider;
import 'search/search_query.dart' show SearchState;
import 'cloud_asset_tabs.dart';
import 'widgets/mark_owner.dart';

/// The Transcript tab of the asset page (the web's components/speech/transcript-panel.tsx):
/// speech to text for one clip, as timecoded segments read along with the picture. The segment
/// being said is lit and kept in view, a click plays from it, and a selection (desktop) becomes
/// a trim, a marker or a quote. People who may edit the asset correct a segment's text (its
/// timecodes stay) and start or retry a transcription, which runs as a process-server job.
/// Translate and Summarize show when the on-device models are ready.

/// Speech-to-text jobs of a clip, newest first (the web's `useSpeechJobs`; the panel polls it
/// every 2 s while the latest one waits or runs).
final transcriptJobsProvider = FutureProvider.autoDispose.family<List<AssetJob>, int>((ref, assetId) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  return ref.read(cloudApiProvider).assetJobsOfType(assetId, speechJobType, 'Speech_To_Text_Generation');
});

/// "clip.mp4" → "clip".
String _baseName(String name) => name.replaceFirst(RegExp(r'\.[a-z0-9]{2,4}$', caseSensitive: false), '');

/// "4.2 s", "1 min 12 s".
String _seconds(double s) => s < 60 ? '${s.toStringAsFixed(1)} s' : '${s ~/ 60} min ${(s % 60).round()} s';

int _status(Object? e) => e is CloudException ? e.status : 0;
String _message(Object e) => switch (e) {
  CloudException(:final message) => message,
  LocalAiException(:final message) => message,
  _ => '$e',
};

/// The detail of a job's result ("Failed: no audio" → "no audio"), as the web's `jobResult`.
String transcriptJobDetail(String raw) {
  final text = raw.trim();
  final m =
      RegExp(r'^L[*\d]?\s*([A-Za-z_ ]+?)\s*L[*\d]?\s*[:\-–]?\s*([\s\S]*)$').firstMatch(text) ??
      RegExp(
        r'^(success(?:ed|ful)?|succeeded|completed?|finished|fail(?:ed|ure)?|error|cancell?ed)\b\s*[:\-–.]?\s*([\s\S]*)$',
        caseSensitive: false,
      ).firstMatch(text);
  if (m == null) return '';
  return m[2]!.replaceAllMapped(RegExp(r'L[*\d]([^*]+?)L[*\d]'), (x) => x[1]!).replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// The transcript panel. [time] is the playhead (seconds); [focus] a segment picked on the
/// timeline (shown, and opened for correction when allowed; `n` changes with every pick).
class AssetTranscriptPanel extends ConsumerStatefulWidget {
  const AssetTranscriptPanel({
    super.key,
    required this.asset,
    required this.fps,
    required this.time,
    required this.canEdit,
    this.focus,
    required this.onSeek,
    required this.onPlay,
    required this.onInOut,
  });

  final CloudAsset asset;
  final double fps;
  final ValueListenable<double> time;
  final bool canEdit;
  final ({int id, int n})? focus;
  final ValueChanged<double> onSeek;
  final ValueChanged<double> onPlay;
  final void Function(double inS, double outS) onInOut;

  @override
  ConsumerState<AssetTranscriptPanel> createState() => _AssetTranscriptPanelState();
}

typedef _Selection = ({double start, double end, String text});

class _AssetTranscriptPanelState extends ConsumerState<AssetTranscriptPanel> {
  final _query = TextEditingController();
  final _queryFocus = FocusNode();
  final _scroll = ScrollController();
  final _viewport = GlobalKey();
  final _rowKeys = <int, GlobalKey>{};

  /// The segment being said (-1 between segments): rows listen, so playback does not rebuild
  /// the list.
  final _lit = ValueNotifier<int>(-1);
  int _hitAt = 0;
  int? _editing;
  _Selection? _sel;

  /// Phones: the find field shows under the tools once its icon is tapped.
  bool _findOpen = false;

  /// Follow pauses while someone scrolls the transcript themselves.
  bool _paused = false;
  bool _starting = false;

  /// Corrections saved but not reloaded yet (segment id → text).
  final _fixes = <int, String>{};
  List<TranscriptSegment>? _data;
  List<({double start, double end})> _spans = const [];
  List<TranscriptSegment> _segments = const [];

  int _shownFocus = 0;
  int _lastHit = -1;
  (int, AssetJobState)? _seenJob;
  Timer? _poll;

  // The selection (desktop): the rows that hold part of it, and its text.
  final _selRows = <int>{};
  String? _selText;
  bool _selQueued = false;

  late final _TextTools _tools;

  @override
  void initState() {
    super.initState();
    final lang = LocalAiPrompts.baseLanguage(WidgetsBinding.instance.platformDispatcher.locale.languageCode);
    _tools = _TextTools(ref.read(localAiProvider), lang.isEmpty ? 'en' : lang)
      ..addListener(_toolsChanged)
      ..onError = _aiError;
    widget.time.addListener(_onTime);
    ref.listenManual(transcriptJobsProvider(widget.asset.id), _onJobs, fireImmediately: true);
  }

  @override
  void didUpdateWidget(AssetTranscriptPanel old) {
    super.didUpdateWidget(old);
    if (old.time != widget.time) {
      old.time.removeListener(_onTime);
      widget.time.addListener(_onTime);
    }
  }

  @override
  void dispose() {
    widget.time.removeListener(_onTime);
    _poll?.cancel();
    _tools
      ..removeListener(_toolsChanged)
      ..dispose();
    _query.dispose();
    _queryFocus.dispose();
    _scroll.dispose();
    _lit.dispose();
    super.dispose();
  }

  int get _assetId => widget.asset.id;
  bool get _locked => widget.asset.raw['locked'] == true;

  /// Corrections need edit rights on an unlocked asset; the server checks again.
  bool get _editable => widget.canEdit && !_locked;

  void _toolsChanged() {
    if (mounted) setState(() {});
  }

  void _say(String title, [String? body]) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(body == null || body.isEmpty ? title : '$title\n$body')));
  }

  void _aiError(bool translating, Object e) {
    if (e is LocalAiException && e.cancelled) return;
    final l10n = context.l10n;
    if (e is LocalAiException && e.availability != null) return _say(e.message);
    _say(translating ? l10n.transcriptTranslateFailed : l10n.transcriptSummarizeFailed, _message(e));
  }

  // ---- jobs ------------------------------------------------------------------------------------

  /// Polls while the latest job waits or runs, and reloads the transcript when one finishes:
  /// segment ids and text change with every run.
  void _onJobs(AsyncValue<List<AssetJob>>? before, AsyncValue<List<AssetJob>> now) {
    if (now.isLoading) return;
    final latest = now.value?.firstOrNull;
    final seen = _seenJob;
    _seenJob = latest == null ? null : (latest.id, latest.state);
    if (latest?.state == AssetJobState.completed &&
        seen != null &&
        (seen.$1 != latest!.id || seen.$2 != AssetJobState.completed)) {
      ref.invalidate(transcriptProvider(_assetId));
    }
    _poll?.cancel();
    if (latest != null && (latest.state == AssetJobState.pending || latest.state == AssetJobState.active)) {
      _poll = Timer(const Duration(seconds: 2), () {
        if (mounted) ref.invalidate(transcriptJobsProvider(_assetId));
      });
    }
  }

  /// Starts transcription of the clip, or retries its failed run. A successful run replaces
  /// the transcript there is now, corrections included, so that is confirmed first.
  Future<void> _start([int? failedJob]) async {
    if (_starting) return;
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    setState(() => _starting = true);
    try {
      final impact = await api.transcriptRegenerationImpact(_assetId);
      if (impact.replaces || impact.existing > 0) {
        if (!mounted) return;
        final ok = await confirmAction(
          context,
          title: l10n.transcriptReplaceTitle,
          message: l10n.transcriptReplaceBody(impact.existing),
          confirmLabel: l10n.transcriptAgain,
          destructive: true,
        );
        if (!ok) return;
      }
      if (failedJob != null) {
        await api.retryAssetJob(failedJob);
      } else {
        final file = fileIdOf(widget.asset.raw);
        if (file == null) throw CloudException(l10n.transcriptNoMediaFile);
        await api.startTranscription([file]);
      }
      _say(l10n.transcriptQueued, l10n.transcriptQueuedBody);
    } on Object catch (e) {
      _say(_status(e) == 403 ? l10n.transcriptNoLicenseTitle : l10n.transcriptStartFailed, _message(e));
    } finally {
      if (mounted) {
        setState(() => _starting = false);
        ref.invalidate(transcriptJobsProvider(_assetId));
      }
    }
  }

  // ---- edits, marks, copies ----------------------------------------------------------------------

  Future<void> _saveEdit(TranscriptSegment s, String text) async {
    setState(() => _editing = null);
    if (text.trim() == s.text.trim()) return;
    final l10n = context.l10n;
    setState(() => _fixes[s.id] = text.trim());
    try {
      await ref.read(cloudApiProvider).editTranscriptSegment(_assetId, s, text);
      _say(l10n.transcriptCorrected);
    } on Object catch (e) {
      if (mounted) setState(() => _fixes.remove(s.id));
      _say(
        l10n.transcriptSaveFailed,
        _status(e) == 403
            ? l10n.transcriptEditForbidden
            : _status(e) == 404
            ? l10n.transcriptSegmentGone
            : e is CloudException && e.code == 'transcript_text_required'
            ? l10n.transcriptTextRequired
            : _message(e),
      );
    } finally {
      // Refreshed either way: after a 403 or 404 the transcript may have changed.
      if (mounted) ref.invalidate(transcriptProvider(_assetId));
    }
  }

  Future<void> _mark({required bool marker, required double from, required double to, required String text}) async {
    final l10n = context.l10n;
    String tc(double s) => timecode(s, widget.fps);
    final error = await saveMarkOf(
      ref,
      CloudMarkOwner(_assetId),
      CloudMark(
        id: 0,
        name: text.length > 60 ? '${text.substring(0, 57)}…' : text,
        description: l10n.transcriptMarkDescription,
        start: from,
        end: marker ? 0 : to,
        marker: marker,
      ),
    );
    if (error != null) {
      _say(marker ? l10n.transcriptMarkerFailed : l10n.transcriptTrimFailed, error);
    } else {
      _say(marker ? l10n.transcriptMarkerAdded(tc(from)) : l10n.transcriptTrimAdded(tc(from), tc(to)));
    }
  }

  String _quote(double from, double to, String text) =>
      '[${timecode(from, widget.fps)} – ${timecode(to, widget.fps)}] “$text”';

  Future<void> _copy(String text) async {
    final copied = context.l10n.copied;
    await Clipboard.setData(ClipboardData(text: text));
    _say(copied);
  }

  Future<void> _save(String name, String body) => exportTextFile(context, name, body);

  /// Search: the first words of the segment, spoken, across the library.
  void _findSaid(TranscriptSegment s) {
    final words = s.text.trim().split(RegExp(r'\s+')).take(6).join(' ').replaceFirst(RegExp(r'[.,!?;:]+$'), '');
    unawaited(ref.read(cloudSearchProvider.notifier).go(SearchState.empty.copyWith(q: words, transcript: true)));
    context.go('/search');
  }

  /// Right-click (or touch and hold): the segment under the pointer, or the whole transcript.
  List<MamMenuEntry> _segmentMenu(int? index) {
    final l10n = context.l10n;
    final s = index != null && index < _segments.length ? _segments[index] : null;
    final copyAll = MamMenuItem(
      label: l10n.transcriptCopyWhole,
      icon: LucideIcons.clipboardCopy,
      onSelect: () => unawaited(_copy(toText(_segments, widget.fps))),
    );
    if (s == null) return [copyAll];
    // Copied as read (the translation while it is shown).
    final said = _tools.translations?[s.text] ?? s.text;
    return [
      MamMenuItem(label: l10n.playFromHere, icon: LucideIcons.play, onSelect: () => widget.onPlay(s.start)),
      MamMenuItem(
        label: l10n.transcriptSetInOut,
        icon: LucideIcons.scissors,
        onSelect: () => widget.onInOut(s.start, s.end),
      ),
      if (_editable) ...[
        const MamMenuSeparator(),
        MamMenuItem(
          label: l10n.transcriptCorrect,
          icon: LucideIcons.pencil,
          shortcut: l10n.transcriptDoubleClick,
          onSelect: () => setState(() => _editing = s.id),
        ),
      ],
      if (widget.canEdit) ...[
        const MamMenuSeparator(),
        MamMenuItem(
          label: l10n.transcriptAddMarkerHere,
          icon: LucideIcons.bookmark,
          onSelect: () => unawaited(_mark(marker: true, from: s.start, to: s.end, text: s.text)),
        ),
        MamMenuItem(
          label: l10n.transcriptMakeTrimOf,
          icon: LucideIcons.scissors,
          onSelect: () => unawaited(_mark(marker: false, from: s.start, to: s.end, text: s.text)),
        ),
      ],
      const MamMenuSeparator(),
      MamMenuItem(label: l10n.transcriptCopyText, icon: LucideIcons.copy, onSelect: () => unawaited(_copy(said))),
      MamMenuItem(
        label: l10n.transcriptCopyQuote,
        icon: LucideIcons.copy,
        onSelect: () => unawaited(_copy(_quote(s.start, s.end, said))),
      ),
      MamMenuItem(label: l10n.transcriptFindClips, icon: LucideIcons.search, onSelect: () => _findSaid(s)),
    ];
  }

  List<MamMenuEntry> _exportItems() {
    final l10n = context.l10n;
    final name = _baseName(widget.asset.name);
    final segments = _segments;
    final fps = widget.fps;
    return [
      MamMenuLabel(l10n.download),
      MamMenuItem(
        label: l10n.transcriptSrt,
        icon: LucideIcons.subtitles,
        onSelect: () => unawaited(_save('$name.srt', toSrt(segments))),
      ),
      MamMenuItem(
        label: l10n.transcriptVtt,
        icon: LucideIcons.subtitles,
        onSelect: () => unawaited(_save('$name.vtt', toVtt(segments))),
      ),
      MamMenuItem(
        label: l10n.transcriptTxtTimecodes,
        icon: LucideIcons.fileClock,
        onSelect: () => unawaited(_save('$name transcript.txt', toText(segments, fps))),
      ),
      MamMenuItem(
        label: l10n.transcriptTxtPlain,
        icon: LucideIcons.fileText,
        onSelect: () => unawaited(_save('$name transcript.txt', toText(segments, fps, timecodes: false))),
      ),
      MamMenuItem(
        label: l10n.transcriptJson,
        icon: LucideIcons.braces,
        onSelect: () => unawaited(_save('$name transcript.json', toJsonText(segments))),
      ),
      const MamMenuSeparator(),
      MamMenuItem(
        label: l10n.transcriptCopyWhole,
        icon: LucideIcons.clipboardCopy,
        onSelect: () => unawaited(_copy(toText(segments, fps))),
      ),
    ];
  }

  // ---- read along, find, selection ---------------------------------------------------------------

  GlobalKey _keyOf(int id) => _rowKeys.putIfAbsent(id, GlobalKey.new);

  void _onTime() {
    final i = segmentAt(_spans, widget.time.value);
    if (i == _lit.value) return;
    _lit.value = i;
    final view = ref.read(transcriptViewProvider);
    if (i >= 0 && view.follow && !_paused && _editing == null && _sel == null) {
      _scrollTo(i, smooth: true, onlyIfOut: true);
    }
  }

  /// Brings row [i] to the middle of the list ([onlyIfOut]: only when it is near an edge).
  void _scrollTo(int i, {bool smooth = false, bool onlyIfOut = false}) {
    if (i < 0 || i >= _segments.length) return;
    final row = _keyOf(_segments[i].id).currentContext;
    final box = row?.findRenderObject();
    final view = _viewport.currentContext?.findRenderObject();
    if (row == null || box is! RenderBox || view is! RenderBox || !box.attached || !view.attached) return;
    if (onlyIfOut) {
      final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
      final bottom = top + box.size.height;
      if (top >= 24 && bottom <= view.size.height - 48) return;
    }
    unawaited(
      Scrollable.ensureVisible(
        row,
        alignment: 0.5,
        duration: smooth ? const Duration(milliseconds: 250) : Duration.zero,
        curve: Curves.easeInOut,
      ),
    );
  }

  void _pause() {
    if (ref.read(transcriptViewProvider).follow && !_paused) setState(() => _paused = true);
  }

  void _backToPlayhead() {
    setState(() => _paused = false);
    _scrollTo(_lit.value, smooth: true);
  }

  void _seek(double s) {
    if (_sel != null) return;
    setState(() => _paused = false);
    widget.onSeek(s);
  }

  void _step(int dir, int hits) {
    if (hits == 0) return;
    setState(() {
      _paused = true;
      _hitAt = (math.min(_hitAt, hits - 1) + dir + hits) % hits;
    });
  }

  void _clearQuery() => setState(() {
    _query.clear();
    _hitAt = 0;
  });

  /// Phones: shows the find field (and puts the cursor in it), or hides and clears it.
  void _toggleFind() {
    if (_findOpen) {
      _queryFocus.unfocus();
      _clearQuery();
      setState(() => _findOpen = false);
      return;
    }
    setState(() => _findOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _queryFocus.requestFocus();
    });
  }

  void _rowSelection(int index, bool selected) {
    if (selected ? _selRows.add(index) : _selRows.remove(index)) _queueSelection();
  }

  void _queueSelection() {
    if (_selQueued) return;
    _selQueued = true;
    scheduleMicrotask(() {
      _selQueued = false;
      if (!mounted) return;
      final text = (_selText ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      _Selection? next;
      if (_selRows.isNotEmpty && text.isNotEmpty) {
        final a = _selRows.reduce(math.min), b = _selRows.reduce(math.max);
        if (b < _segments.length) next = (start: _segments[a].start, end: _segments[b].end, text: text);
      }
      if (next != _sel) setState(() => _sel = next);
    });
  }

  // ---- data ---------------------------------------------------------------------------------------

  /// The transcript as loaded, with corrections not reloaded yet.
  void _take(List<TranscriptSegment> data) {
    if (!identical(data, _data)) {
      _data = data;
      _fixes.clear();
      _selRows.clear();
      _sel = null;
    }
    _segments = [
      for (final s in data)
        if (_fixes[s.id] case final text?) s.copyWith(text: text) else s,
    ];
    _spans = spans(_segments);
    _lit.value = segmentAt(_spans, widget.time.value);
    _tools.setLines([for (final s in _segments) s.text]);
  }

  /// Picked on the timeline: into view, and open for correction.
  void _takeFocus() {
    final focus = widget.focus;
    if (focus == null || focus.n == _shownFocus || _segments.isEmpty) return;
    _shownFocus = focus.n;
    final i = _segments.indexWhere((x) => x.id == focus.id);
    if (i < 0) return;
    if (_editable) _editing = focus.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollTo(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final transcript = ref.watch(transcriptProvider(_assetId));
    final jobs = ref.watch(transcriptJobsProvider(_assetId));
    final view = ref.watch(transcriptViewProvider);
    final latest = jobs.value?.firstOrNull;
    final running = latest?.state == AssetJobState.pending || latest?.state == AssetJobState.active;

    if (transcript.hasError && !transcript.isLoading) {
      final status = _status(transcript.error);
      if (status == 403) {
        return PaneMessage(
          icon: LucideIcons.lock,
          title: l10n.transcriptNoLicenseTitle,
          body: l10n.transcriptNoLicenseBody,
        );
      }
      if (status == 404) return MamEmpty(title: l10n.transcriptNothingTitle, body: l10n.transcriptNoMediaBody);
      return MamErrorState(
        message: _message(transcript.error!),
        what: l10n.transcriptWhat,
        onRetry: () => ref.invalidate(transcriptProvider(_assetId)),
      );
    }
    if (!transcript.hasValue) return const _Loading();

    _take(transcript.requireValue);
    _takeFocus();
    final segments = _segments;
    final banner = _JobBanner(
      job: latest,
      starting: _starting,
      canRetry: _editable,
      onRetry: (id) => unawaited(_start(id)),
      hasTranscript: segments.isNotEmpty,
    );

    if (segments.isEmpty) {
      return ListView(
        key: const ValueKey('transcript'),
        padding: EdgeInsets.zero,
        children: [banner, if (!running && !_starting) const _NoTranscript()],
      );
    }

    // Translate and Summarize: a translation is only shown; corrections, trims, markers and
    // exports keep the original words.
    final translations = _tools.translations;
    final shown = translations == null
        ? segments
        : [for (final s in segments) s.copyWith(text: translations[s.text] ?? s.text)];
    final toolsVisible = AssetTabTools.visibleOf(context);
    final query = toolsVisible ? _query.text : '';
    final hits = findHits(shown, query);
    final hitSet = hits.toSet();
    final current = hits.isEmpty ? -1 : hits[math.min(_hitAt, hits.length - 1)];
    if (current != _lastHit) {
      _lastHit = current;
      if (current >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollTo(current);
        });
      }
    }

    final touch = isTouchPlatform(context);
    Widget list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < segments.length; i++)
          _SegmentRow(
            key: _keyOf(segments[i].id),
            index: i,
            segment: segments[i],
            translation: translations?[segments[i].text],
            fps: widget.fps,
            query: query,
            hit: hitSet.contains(i),
            currentHit: current == i,
            editing: _editing == segments[i].id,
            editable: _editable,
            touch: touch,
            lit: _lit,
            onSeek: _seek,
            onEdit: (id) => setState(() => _editing = id),
            onSave: (s, text) => unawaited(_saveEdit(s, text)),
            onSelected: touch ? null : _rowSelection,
            menu: () => _segmentMenu(i),
          ),
      ],
    );
    if (!touch) {
      list = SelectionArea(
        contextMenuBuilder: null,
        onSelectionChanged: (content) {
          _selText = content?.plainText;
          _queueSelection();
        },
        child: list,
      );
    }

    final c = context.mam;
    return Stack(
      key: const ValueKey('transcript'),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            banner,
            if (toolsVisible) _header(context, segments, latest, view, hits),
            _TextToolNotes(tools: _tools),
            Expanded(
              child: Semantics(
                label: l10n.tabTranscript,
                container: true,
                child: MamContextMenu(
                  items: () => _segmentMenu(null),
                  child: Listener(
                    onPointerSignal: (e) {
                      if (e is PointerScrollEvent) _pause();
                    },
                    onPointerMove: (e) {
                      if (e.kind == PointerDeviceKind.touch) _pause();
                    },
                    child: SingleChildScrollView(
                      key: _viewport,
                      controller: _scroll,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: list,
                    ),
                  ),
                ),
              ),
            ),
            if (_sel case final sel?)
              _SelectionBar(
                selection: sel,
                fps: widget.fps,
                canEdit: widget.canEdit,
                onPlay: () => widget.onPlay(sel.start),
                onInOut: () => widget.onInOut(sel.start, sel.end),
                onTrim: () => unawaited(_mark(marker: false, from: sel.start, to: sel.end, text: sel.text)),
                onMarker: () => unawaited(_mark(marker: true, from: sel.start, to: sel.end, text: sel.text)),
                onQuote: () => unawaited(_copy(_quote(sel.start, sel.end, sel.text))),
              ),
          ],
        ),
        if (view.follow && _paused && _sel == null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: Center(
              child: _Pill(
                onTap: _backToPlayhead,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.locateFixed, size: 14, color: c.accent),
                    const SizedBox(width: 6),
                    Text(
                      l10n.transcriptBackToPlayhead,
                      style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.fg),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Phones: the tools as one row of icons (find, follow, captions, translate, summarize, then
  /// export and ⋯), no counts line; find opens its field under the row.
  Widget _phoneTools(BuildContext context, AssetJob? latest, TranscriptView view, List<int> hits) {
    final c = context.mam;
    final l10n = context.l10n;
    final running = latest?.state == AssetJobState.pending || latest?.state == AssetJobState.active;
    final lang = LocalAiPrompts.languageName(_tools.to);
    Widget tool(IconData icon, String tip, VoidCallback onTap, {bool active = false}) => MamButton.icon(
      icon: icon,
      size: MamButtonSize.sm,
      active: active,
      tooltip: tip,
      onPressed: onTap,
    );
    final open = _findOpen || _query.text.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              tool(LucideIcons.search, open ? l10n.assetPhoneHideFind : l10n.transcriptFind, _toggleFind, active: open),
              tool(
                LucideIcons.locateFixed,
                view.follow ? l10n.transcriptFollowing : l10n.transcriptFollowPlayhead,
                () {
                  ref.read(transcriptViewProvider.notifier).set(follow: !view.follow);
                  setState(() => _paused = false);
                },
                active: view.follow,
              ),
              tool(
                LucideIcons.subtitles,
                view.onVideo ? l10n.transcriptHideOnPicture : l10n.transcriptShowOnPicture,
                () => ref.read(transcriptViewProvider.notifier).set(onVideo: !view.onVideo),
                active: view.onVideo,
              ),
              if (_tools.canTranslate)
                tool(
                  LucideIcons.languages,
                  _tools.translating ? l10n.transcriptShowOriginalHint : l10n.transcriptTranslateInto(lang),
                  _tools.toggleTranslate,
                  active: _tools.translating,
                ),
              if (_tools.canSummarize)
                tool(
                  LucideIcons.sparkles,
                  _tools.summaryOpen ? l10n.transcriptHideSummary : l10n.transcriptSummarize,
                  () => unawaited(_tools.toggleSummary()),
                  active: _tools.summaryOpen,
                ),
              const Spacer(),
              if (_locked)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Tooltip(
                    message: l10n.transcriptLockedHint,
                    child: Icon(LucideIcons.lock, size: 14, color: c.fgFaint),
                  ),
                ),
              Builder(
                builder: (anchor) => tool(
                  LucideIcons.download,
                  l10n.export,
                  () => unawaited(showMamMenuAt(anchor, entries: _exportItems(), alignEnd: true)),
                ),
              ),
              if (_editable && fileIdOf(widget.asset.raw) != null)
                Builder(
                  builder: (anchor) => tool(
                    LucideIcons.moreHorizontal,
                    l10n.transcriptMoreOptions,
                    () => unawaited(
                      showMamMenuAt(
                        anchor,
                        alignEnd: true,
                        entries: [
                          MamMenuItem(
                            label: l10n.transcriptAgain,
                            icon: LucideIcons.rotateCcw,
                            disabled: running || _starting,
                            onSelect: () => unawaited(_start()),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (open) ...[
            const SizedBox(height: 4),
            SizedBox(
              height: 32,
              child: _FindField(
                controller: _query,
                focusNode: _queryFocus,
                hits: hits.length,
                at: hits.isEmpty ? 0 : math.min(_hitAt, hits.length - 1),
                onChanged: () => setState(() => _hitAt = 0),
                onStep: (dir) => _step(dir, hits.length),
                onClear: _clearQuery,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// What this is, then the tools: find, follow, captions on the picture, export.
  Widget _header(
    BuildContext context,
    List<TranscriptSegment> segments,
    AssetJob? latest,
    TranscriptView view,
    List<int> hits,
  ) {
    if (assetPhone(context)) return _phoneTools(context, latest, view, hits);
    final c = context.mam;
    final l10n = context.l10n;
    final done = latest?.state == AssetJobState.completed ? DateTime.tryParse(latest?.completeTime ?? '') : null;
    final about = [
      l10n.transcriptSegments(segments.length),
      if (done != null) l10n.transcriptTranscribedOn(formatDateTime(done, seconds: false)),
    ].join(' · ');
    final running = latest?.state == AssetJobState.pending || latest?.state == AssetJobState.active;
    final lang = LocalAiPrompts.languageName(_tools.to);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _AudioLinesIcon(size: 14, color: c.fgFaint),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  about,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
              ),
              if (_locked) ...[
                Tooltip(
                  message: l10n.transcriptLockedHint,
                  child: Icon(LucideIcons.lock, size: 14, color: c.fgFaint),
                ),
                const SizedBox(width: 8),
              ],
              if (_tools.canTranslate)
                MamButton.icon(
                  icon: LucideIcons.languages,
                  size: MamButtonSize.sm,
                  active: _tools.translating,
                  tooltip: _tools.translating ? l10n.transcriptShowOriginalHint : l10n.transcriptTranslateInto(lang),
                  onPressed: _tools.toggleTranslate,
                ),
              if (_tools.canSummarize)
                MamButton.icon(
                  icon: LucideIcons.sparkles,
                  size: MamButtonSize.sm,
                  active: _tools.summaryOpen,
                  tooltip: _tools.summaryOpen ? l10n.transcriptHideSummary : l10n.transcriptSummarize,
                  onPressed: () => unawaited(_tools.toggleSummary()),
                ),
              const SizedBox(width: 2),
              MamButton.icon(
                icon: LucideIcons.locateFixed,
                size: MamButtonSize.sm,
                active: view.follow,
                tooltip: view.follow ? l10n.transcriptFollowing : l10n.transcriptFollowPlayhead,
                onPressed: () {
                  ref.read(transcriptViewProvider.notifier).set(follow: !view.follow);
                  setState(() => _paused = false);
                },
              ),
              const SizedBox(width: 2),
              MamButton.icon(
                icon: LucideIcons.subtitles,
                size: MamButtonSize.sm,
                active: view.onVideo,
                tooltip: view.onVideo ? l10n.transcriptHideOnPicture : l10n.transcriptShowOnPicture,
                onPressed: () => ref.read(transcriptViewProvider.notifier).set(onVideo: !view.onVideo),
              ),
              const SizedBox(width: 2),
              Builder(
                builder: (anchor) => MamButton(
                  label: l10n.export,
                  icon: LucideIcons.download,
                  size: MamButtonSize.xs,
                  variant: MamButtonVariant.ghost,
                  onPressed: () => unawaited(showMamMenuAt(anchor, entries: _exportItems(), alignEnd: true)),
                ),
              ),
              if (_editable && fileIdOf(widget.asset.raw) != null) ...[
                const SizedBox(width: 2),
                Builder(
                  builder: (anchor) => MamButton.icon(
                    icon: LucideIcons.moreHorizontal,
                    size: MamButtonSize.sm,
                    variant: MamButtonVariant.ghost,
                    tooltip: l10n.transcriptMoreOptions,
                    onPressed: () => unawaited(
                      showMamMenuAt(
                        anchor,
                        alignEnd: true,
                        entries: [
                          MamMenuItem(
                            label: l10n.transcriptAgain,
                            icon: LucideIcons.rotateCcw,
                            disabled: running || _starting,
                            onSelect: () => unawaited(_start()),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          _FindField(
            controller: _query,
            focusNode: _queryFocus,
            hits: hits.length,
            at: hits.isEmpty ? 0 : math.min(_hitAt, hits.length - 1),
            onChanged: () => setState(() => _hitAt = 0),
            onStep: (dir) => _step(dir, hits.length),
            onClear: _clearQuery,
          ),
        ],
      ),
    );
  }
}

// ---- pieces ------------------------------------------------------------------------------------

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const MamSpinner(size: 14),
          const SizedBox(width: 8),
          Text(
            context.l10n.transcriptLoading,
            style: TextStyle(fontSize: MamType.xs, color: context.mam.fgMuted),
          ),
        ],
      ),
    ),
  );
}

/// No transcript yet: what one is for.
class _NoTranscript extends StatelessWidget {
  const _NoTranscript();

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Padding(
      key: const ValueKey('transcript-empty'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surface3,
              shape: BoxShape.circle,
              border: Border.all(color: c.line),
            ),
            child: _AudioLinesIcon(size: 20, color: c.accent),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.transcriptNoneYet,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              l10n.transcriptNoneYetBody,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// The latest transcription job while it waits or runs, or why it failed (with Retry).
class _JobBanner extends StatelessWidget {
  const _JobBanner({
    required this.job,
    required this.starting,
    required this.canRetry,
    required this.onRetry,
    required this.hasTranscript,
  });

  final AssetJob? job;
  final bool starting;
  final bool canRetry;
  final ValueChanged<int> onRetry;
  final bool hasTranscript;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final job = this.job;
    if (starting || job?.state == AssetJobState.pending || job?.state == AssetJobState.active) {
      final progress = job?.state == AssetJobState.active ? job!.progress : 0;
      return Container(
        key: const ValueKey('transcript-progress'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                MamSpinner(size: 14, color: c.accent),
                const SizedBox(width: 8),
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      text: job?.state == AssetJobState.active
                          ? l10n.transcriptRunning(progress)
                          : l10n.transcriptWaiting,
                      children: [
                        if (hasTranscript)
                          TextSpan(
                            text: '  · ${l10n.transcriptStaysNote}',
                            style: TextStyle(color: c.fgFaint),
                          ),
                      ],
                    ),
                    style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Semantics(
              label: l10n.transcriptProgress,
              value: '$progress%',
              child: MamMeter(value: progress.toDouble(), max: 100),
            ),
          ],
        ),
      );
    }
    if (job == null || job.state != AssetJobState.failed) return const SizedBox.shrink();
    final detail = transcriptJobDetail(job.result);
    return Container(
      key: const ValueKey('transcript-failed'),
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
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: l10n.transcriptLastFailed,
                        style: TextStyle(fontWeight: FontWeight.w500, color: c.fg),
                      ),
                      if (hasTranscript)
                        TextSpan(
                          text: ' ${l10n.transcriptKept}',
                          style: TextStyle(color: c.fgMuted),
                        ),
                    ],
                  ),
                  style: TextStyle(fontSize: MamType.xs),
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
          if (canRetry) ...[
            const SizedBox(width: 8),
            MamButton(
              label: l10n.retry,
              icon: LucideIcons.rotateCcw,
              size: MamButtonSize.xs,
              onPressed: () => onRetry(job.id),
            ),
          ],
        ],
      ),
    );
  }
}

/// Find in transcript: a 28-pt field with the match count, previous / next and clear. Enter
/// goes to the next match (Shift+Enter the previous), Esc clears.
class _FindField extends StatefulWidget {
  const _FindField({
    required this.controller,
    required this.focusNode,
    required this.hits,
    required this.at,
    required this.onChanged,
    required this.onStep,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int hits;
  final int at;
  final VoidCallback onChanged;
  final ValueChanged<int> onStep;
  final VoidCallback onClear;

  @override
  State<_FindField> createState() => _FindFieldState();
}

class _FindFieldState extends State<_FindField> {
  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_refocus);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_refocus);
    super.dispose();
  }

  void _refocus() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final query = widget.controller.text;
    Widget small(IconData icon, String tip, VoidCallback? onTap) => _TinyButton(icon: icon, tooltip: tip, onTap: onTap);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): () => widget.onStep(1),
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): () => widget.onStep(-1),
        if (query.isNotEmpty) const SingleActivator(LogicalKeyboardKey.escape): widget.onClear,
      },
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: c.field,
          borderRadius: BorderRadius.circular(MamRadius.control),
          border: Border.all(color: widget.focusNode.hasFocus ? c.accent : c.line),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.search, size: 14, color: c.fgFaint),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: widget.focusNode,
                onChanged: (_) => widget.onChanged(),
                style: TextStyle(fontSize: MamType.sm, color: c.fg),
                cursorHeight: 14,
                decoration: InputDecoration.collapsed(
                  hintText: l10n.transcriptFind,
                  hintStyle: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                ),
              ),
            ),
            if (query.isNotEmpty) ...[
              const SizedBox(width: 6),
              Semantics(
                liveRegion: true,
                child: Text(
                  widget.hits > 0 ? '${widget.at + 1}/${widget.hits}' : l10n.transcriptNoMatch,
                  style: MamType.mono(size: MamType.xs2, color: c.fgMuted),
                ),
              ),
              const SizedBox(width: 6),
              small(LucideIcons.chevronUp, l10n.transcriptPrevMatch, widget.hits > 0 ? () => widget.onStep(-1) : null),
              small(LucideIcons.chevronDown, l10n.transcriptNextMatch, widget.hits > 0 ? () => widget.onStep(1) : null),
              small(LucideIcons.x, l10n.clear, widget.onClear),
            ],
          ],
        ),
      ),
    );
  }
}

/// A 14-pt glyph that darkens on hover (the find field's buttons, a row's pencil).
class _TinyButton extends StatefulWidget {
  const _TinyButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  State<_TinyButton> createState() => _TinyButtonState();
}

class _TinyButtonState extends State<_TinyButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.onTap != null;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Opacity(
              opacity: on ? 1 : 0.4,
              child: Icon(widget.icon, size: 14, color: _hover && on ? c.fg : c.fgMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// One timecoded segment: click to play from it, double-click (or the pencil) to correct it.
class _SegmentRow extends StatefulWidget {
  const _SegmentRow({
    super.key,
    required this.index,
    required this.segment,
    required this.translation,
    required this.fps,
    required this.query,
    required this.hit,
    required this.currentHit,
    required this.editing,
    required this.editable,
    required this.touch,
    required this.lit,
    required this.onSeek,
    required this.onEdit,
    required this.onSave,
    required this.onSelected,
    required this.menu,
  });

  final int index;
  final TranscriptSegment segment;

  /// The text in the reader's language, while the translation is shown.
  final String? translation;
  final double fps;
  final String query;
  final bool hit;
  final bool currentHit;
  final bool editing;
  final bool editable;
  final bool touch;
  final ValueListenable<int> lit;
  final ValueChanged<double> onSeek;
  final ValueChanged<int?> onEdit;
  final void Function(TranscriptSegment segment, String text) onSave;

  /// Whether part of the panel's text selection is in this row (desktop).
  final void Function(int index, bool selected)? onSelected;
  final List<MamMenuEntry> Function() menu;

  @override
  State<_SegmentRow> createState() => _SegmentRowState();
}

class _SegmentRowState extends State<_SegmentRow> {
  late bool _lit = widget.lit.value == widget.index;
  bool _hover = false;
  bool _tcHover = false;
  final _selection = SelectionListenerNotifier();

  @override
  void initState() {
    super.initState();
    widget.lit.addListener(_litChanged);
    _selection.addListener(_selectionChanged);
  }

  @override
  void didUpdateWidget(_SegmentRow old) {
    super.didUpdateWidget(old);
    if (old.lit != widget.lit) {
      old.lit.removeListener(_litChanged);
      widget.lit.addListener(_litChanged);
    }
    _lit = widget.lit.value == widget.index;
  }

  @override
  void dispose() {
    widget.lit.removeListener(_litChanged);
    widget.onSelected?.call(widget.index, false);
    _selection.dispose();
    super.dispose();
  }

  void _litChanged() {
    final lit = widget.lit.value == widget.index;
    if (lit != _lit) setState(() => _lit = lit);
  }

  void _selectionChanged() {
    if (!_selection.registered) return;
    widget.onSelected?.call(widget.index, _selection.selection.status == SelectionStatus.uncollapsed);
  }

  /// The query found in the text, marked (case-insensitive).
  List<InlineSpan> _marked(String text, Color mark) {
    final q = widget.query.trim().toLowerCase();
    if (q.isEmpty) return [TextSpan(text: text)];
    final lower = text.toLowerCase();
    if (lower.length != text.length) return [TextSpan(text: text)];
    final out = <InlineSpan>[];
    var from = 0;
    for (var at = lower.indexOf(q); at >= 0; at = lower.indexOf(q, at + q.length)) {
      out
        ..add(TextSpan(text: text.substring(from, at)))
        ..add(
          TextSpan(
            text: text.substring(at, at + q.length),
            style: TextStyle(backgroundColor: mark),
          ),
        );
      from = at + q.length;
    }
    out.add(TextSpan(text: text.substring(from)));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final s = widget.segment;
    final lit = _lit;
    final tc = timecode(s.start, widget.fps);
    final bg = lit
        ? c.accent.withValues(alpha: 0.10)
        : widget.currentHit
        ? c.warn.withValues(alpha: 0.25)
        : widget.hit
        ? c.warn.withValues(alpha: 0.10)
        : null;

    Widget text = Text.rich(
      TextSpan(children: _marked(widget.translation ?? s.text, c.warn.withValues(alpha: 0.4))),
      style: TextStyle(fontSize: 15, height: 24 / 15, color: c.fg.withValues(alpha: 0.9)),
    );
    if (widget.onSelected != null) text = SelectionListener(selectionNotifier: _selection, child: text);
    if (widget.translation != null) text = Tooltip(message: s.text, waitDuration: MamMotion.tooltip, child: text);

    return MamContextMenu(
      items: widget.menu,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            border: BorderDirectional(start: BorderSide(color: lit ? c.accent : Colors.transparent, width: 2)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectionContainer.disabled(
                child: Tooltip(
                  message: l10n.playFromHere,
                  waitDuration: MamMotion.tooltip,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => setState(() => _tcHover = true),
                    onExit: (_) => setState(() => _tcHover = false),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onSeek(s.start),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          tc,
                          style: MamType.mono(size: MamType.xs, color: lit || _tcHover ? c.accent : c.fgFaint),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: widget.editing
                    ? _SegmentEditor(
                        initial: s.text,
                        onDone: (text) => text == null ? widget.onEdit(null) : widget.onSave(s, text),
                      )
                    : MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => widget.onSeek(s.start),
                          onDoubleTap: widget.editable ? () => widget.onEdit(s.id) : null,
                          child: text,
                        ),
                      ),
              ),
              if (widget.editable && !widget.editing) ...[
                const SizedBox(width: 12),
                SelectionContainer.disabled(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5),
                    // Shown on hover, as on the web (touch and hold has Correct in the line's menu).
                    child: Opacity(
                      opacity: _hover ? 1 : 0,
                      child: _TinyButton(
                        icon: LucideIcons.pencil,
                        tooltip: l10n.transcriptCorrectAt(tc),
                        onTap: () => widget.onEdit(s.id),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Corrects a segment's text: Enter saves, Shift+Enter breaks the line, Esc cancels.
class _SegmentEditor extends StatefulWidget {
  const _SegmentEditor({required this.initial, required this.onDone});

  final String initial;

  /// The new text, or null to cancel.
  final ValueChanged<String?> onDone;

  @override
  State<_SegmentEditor> createState() => _SegmentEditorState();
}

class _SegmentEditorState extends State<_SegmentEditor> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final blank = _text.text.trim().isEmpty;
    final rows = math.min(4, math.max(1, (_text.text.length / 48).ceil()));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (!blank) widget.onDone(_text.text);
        },
        const SingleActivator(LogicalKeyboardKey.escape): () => widget.onDone(null),
      },
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: c.surface2,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: c.accent),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: l10n.transcriptCorrect,
              child: TextField(
                controller: _text,
                autofocus: true,
                minLines: rows,
                maxLines: rows,
                keyboardType: TextInputType.multiline,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: MamType.sm, height: 24 / MamType.sm, color: c.fg),
                decoration: const InputDecoration.collapsed(hintText: null),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Text(
                    blank ? l10n.transcriptTextRequired : l10n.transcriptEditHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.xs2, color: blank ? c.danger : c.fgFaint),
                  ),
                ),
                const SizedBox(width: 8),
                MamButton(
                  label: l10n.cancel,
                  size: MamButtonSize.xs,
                  variant: MamButtonVariant.ghost,
                  onPressed: () => widget.onDone(null),
                ),
                const SizedBox(width: 8),
                MamButton.primary(
                  label: l10n.save,
                  size: MamButtonSize.xs,
                  onPressed: blank ? null : () => widget.onDone(_text.text),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Under the list, while text is selected: its time range and what can be made of it.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.selection,
    required this.fps,
    required this.canEdit,
    required this.onPlay,
    required this.onInOut,
    required this.onTrim,
    required this.onMarker,
    required this.onQuote,
  });

  final _Selection selection;
  final double fps;
  final bool canEdit;
  final VoidCallback onPlay;
  final VoidCallback onInOut;
  final VoidCallback onTrim;
  final VoidCallback onMarker;
  final VoidCallback onQuote;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final sel = selection;
    Widget button(String label, IconData icon, VoidCallback onTap, [String? tip]) => MamButton(
      label: label,
      icon: icon,
      size: MamButtonSize.xs,
      variant: MamButtonVariant.ghost,
      tooltip: tip,
      onPressed: onTap,
    );
    return Semantics(
      key: const ValueKey('transcript-selection'),
      label: l10n.transcriptSelectedText,
      container: true,
      child: SelectionContainer.disabled(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text.rich(
                    TextSpan(
                      text: '${timecode(sel.start, fps)} – ${timecode(sel.end, fps)} ',
                      children: [
                        TextSpan(
                          text: '· ${_seconds(math.max(0, sel.end - sel.start))}',
                          style: TextStyle(color: c.fgFaint),
                        ),
                      ],
                    ),
                    style: MamType.mono(size: MamType.xs, color: c.fgMuted),
                  ),
                ),
              ),
              button(l10n.playerPlay, LucideIcons.play, onPlay),
              button(l10n.transcriptInOut, LucideIcons.scissors, onInOut, l10n.transcriptInOutHint),
              if (canEdit) button(l10n.markMakeTrim, LucideIcons.scissors, onTrim),
              if (canEdit) button(l10n.playerMarker, LucideIcons.bookmark, onMarker),
              button(l10n.transcriptQuote, LucideIcons.copy, onQuote, l10n.transcriptCopyQuote),
            ],
          ),
        ),
      ),
    );
  }
}

/// A floating capsule over the list ("Back to the playhead").
class _Pill extends StatefulWidget {
  const _Pill({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _hover ? c.surface4 : c.surface3,
            borderRadius: BorderRadius.circular(MamRadius.capsule),
            border: Border.all(color: c.lineStrong),
            boxShadow: c.shadowPop,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

// ---- Translate and Summarize ---------------------------------------------------------------------

/// Under the toolbar: the summary, and one line saying the text below is a translation.
class _TextToolNotes extends StatelessWidget {
  const _TextToolNotes({required this.tools});

  final _TextTools tools;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final lang = LocalAiPrompts.languageName(tools.to);
    final (:done, :total) = tools.progress;
    final summary = tools.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tools.summaryOpen)
          Container(
            key: const ValueKey('text-summary'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: summary != null && summary.isNotEmpty
                      ? ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 160),
                          child: SingleChildScrollView(
                            child: SelectableText.rich(
                              TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: const EdgeInsetsDirectional.only(end: 4),
                                      child: Icon(LucideIcons.sparkles, size: 12, color: c.accent),
                                    ),
                                  ),
                                  TextSpan(text: summary),
                                ],
                              ),
                              style: TextStyle(fontSize: MamType.sm, height: 1.625, color: c.fg.withValues(alpha: 0.9)),
                            ),
                          ),
                        )
                      : Row(
                          children: [
                            MamSpinner(size: 14, color: c.accent),
                            const SizedBox(width: 6),
                            Text(
                              l10n.transcriptSummarizing,
                              style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                            ),
                          ],
                        ),
                ),
                if (summary != null && summary.isNotEmpty && !tools.summarizing)
                  MamButton.icon(
                    icon: LucideIcons.copy,
                    size: MamButtonSize.sm,
                    variant: MamButtonVariant.ghost,
                    tooltip: l10n.transcriptCopySummary,
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      await Clipboard.setData(ClipboardData(text: summary));
                      messenger?.showSnackBar(SnackBar(content: Text(l10n.copied)));
                    },
                  ),
                MamButton.icon(
                  icon: LucideIcons.x,
                  size: MamButtonSize.sm,
                  variant: MamButtonVariant.ghost,
                  tooltip: l10n.transcriptHideSummary,
                  onPressed: () => unawaited(tools.toggleSummary()),
                ),
              ],
            ),
          ),
        if (tools.translating)
          Container(
            key: const ValueKey('text-translated'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                if (done < total)
                  MamSpinner(size: 14, color: c.accent)
                else
                  Icon(LucideIcons.sparkles, size: 12, color: c.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    done < total ? l10n.transcriptTranslating(lang, done, total) : l10n.transcriptTranslated(lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                  ),
                ),
                const SizedBox(width: 6),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: tools.toggleTranslate,
                    child: Text(
                      l10n.transcriptShowOriginal,
                      style: TextStyle(fontSize: MamType.xs, color: c.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Translate and Summarize for the transcript's lines, offered only when the on-device models
/// are ready (the web's `useTextTools`): nothing is shown without them. Translate shows the lines
/// in the reader's language [to] and is offered only for text in another language; Summarize
/// writes a short summary in that language. Nothing is saved: the original text stays.
class _TextTools extends ChangeNotifier {
  _TextTools(this.ai, this.to);

  final LocalAi ai;

  /// The reader's language (base code).
  final String to;

  /// Called when a request fails (true: translating).
  void Function(bool translating, Object error)? onError;

  bool _translator = false;
  bool _summarizer = false;
  String? _from;
  List<String> _texts = const [];
  String _joined = '';

  bool _wanted = false;
  Map<String, String> _map = const {};
  Completer<void>? _translateStop;
  Timer? _flush;

  bool summaryOpen = false;
  String? summary;
  bool summarizing = false;
  Completer<void>? _summaryStop;
  bool _disposed = false;

  static const _context = 'The transcript of a clip in a broadcast archive.';

  bool get canTranslate => _translator && _texts.isNotEmpty && _from != null && !LocalAiPrompts.sameLanguage(_from, to);
  bool get translating => _wanted && canTranslate;

  /// The translation of each line's text so far; null while the original is shown.
  Map<String, String>? get translations => translating ? _map : null;
  ({int done, int total}) get progress => (done: _texts.where(_map.containsKey).length, total: _texts.length);
  bool get canSummarize => _summarizer && _joined.length >= 400;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setLines(List<String> lines) {
    final texts = {
      for (final x in lines)
        if (x.trim().isNotEmpty) x,
    }.toList();
    final joined = lines.map((l) => l.trim()).where((x) => x.isNotEmpty).join(' ');
    if (joined == _joined && listEquals(texts, _texts)) return;
    final first = _joined.isEmpty;
    _texts = texts;
    _joined = joined;
    // A changed text closes its summary: it no longer says what the text says.
    if (summaryOpen) {
      _stop(_summaryStop);
      summaryOpen = false;
      summarizing = false;
      summary = null;
    }
    unawaited(_probe(first));
    if (_wanted && canTranslate) _translate();
  }

  /// Which models are ready, and the text's language.
  Future<void> _probe(bool first) async {
    final joined = _joined;
    try {
      final t = await ai.availability(LocalAiCapability.translate) == LocalAiAvailability.available;
      final s = await ai.availability(LocalAiCapability.summarize) == LocalAiAvailability.available;
      String? from;
      if (t && joined.trim().isNotEmpty) {
        try {
          from = (await ai.detectLanguage(joined.substring(0, math.min(1500, joined.length))))?.language;
        } on Object {
          from = null;
        }
      }
      if (_disposed || joined != _joined) return;
      _translator = t;
      _summarizer = s;
      _from = from;
      _notify();
    } on Object {
      // No models here: neither tool shows.
    }
  }

  void toggleTranslate() {
    if (translating) {
      _wanted = false;
      _stop(_translateStop);
      _map = const {};
    } else {
      _wanted = true;
      _translate();
    }
    _notify();
  }

  /// Line by line; shown in small batches, so a long transcript does not re-render per line.
  void _translate() {
    _stop(_translateStop);
    final stop = _translateStop = Completer<void>();
    final from = _from!;
    final texts = _texts;
    final found = <String, String>{};
    _map = const {};
    void flush() {
      _flush?.cancel();
      _flush = null;
      if (stop.isCompleted) return;
      _map = Map.of(found);
      _notify();
    }

    () async {
      for (final text in texts) {
        if (stop.isCompleted) return;
        try {
          final out = await ai.translate(text, from: from, to: to, abort: stop.future);
          if (stop.isCompleted) return;
          found[text] = out;
          _flush ??= Timer(const Duration(milliseconds: 150), flush);
        } on Object catch (e) {
          if (stop.isCompleted) return;
          _stop(stop);
          _wanted = false;
          _map = const {};
          _notify();
          onError?.call(true, e);
          return;
        }
      }
      flush();
    }();
  }

  Future<void> toggleSummary() async {
    _stop(_summaryStop);
    if (summaryOpen) {
      summaryOpen = false;
      summarizing = false;
      _notify();
      return;
    }
    final stop = _summaryStop = Completer<void>();
    summaryOpen = true;
    summary = null;
    summarizing = true;
    _notify();
    try {
      final text = await ai.summarize(
        _joined,
        type: SummaryType.tldr,
        length: SummaryLength.medium,
        context: _context,
        outputLanguage: to,
        abort: stop.future,
        onPartial: (v) {
          if (stop.isCompleted) return;
          summary = v;
          _notify();
        },
      );
      if (!stop.isCompleted) summary = text;
    } on Object catch (e) {
      if (stop.isCompleted) return;
      summaryOpen = false;
      onError?.call(false, e);
    } finally {
      if (identical(_summaryStop, stop)) summarizing = false;
      _notify();
    }
  }

  static void _stop(Completer<void>? c) {
    if (c != null && !c.isCompleted) c.complete();
  }

  @override
  void dispose() {
    _disposed = true;
    _flush?.cancel();
    _stop(_translateStop);
    _stop(_summaryStop);
    super.dispose();
  }
}

/// Lucide's `audio-lines` (the vendored icon font predates it).
class _AudioLinesIcon extends StatelessWidget {
  const _AudioLinesIcon({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _AudioLinesPainter(color)),
  );
}

class _AudioLinesPainter extends CustomPainter {
  _AudioLinesPainter(this.color);

  final Color color;

  // x, y from, y to on the 24-unit grid.
  static const _bars = [
    (2.0, 10.0, 13.0),
    (6.0, 6.0, 17.0),
    (10.0, 3.0, 21.0),
    (14.0, 8.0, 15.0),
    (18.0, 5.0, 18.0),
    (22.0, 10.0, 13.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2 * k
      ..strokeCap = StrokeCap.round;
    for (final (x, a, b) in _bars) {
      canvas.drawLine(Offset(x * k, a * k), Offset(x * k, b * k), paint);
    }
  }

  @override
  bool shouldRepaint(_AudioLinesPainter old) => old.color != color;
}
