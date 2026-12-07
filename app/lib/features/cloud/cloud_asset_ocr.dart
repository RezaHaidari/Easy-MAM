import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';


import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../core/json.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/menu_entries.dart';
import 'cloud_account.dart';
import 'cloud_asset_vision.dart';
import 'cloud_clipboard.dart' show refreshCloudFrom;
import 'widgets/asset_grid.dart';
import 'cloud_asset_tabs.dart';
import 'widgets/mark_owner.dart';

/// The asset page's "Text in picture" tab and the boxes it draws on the picture: the web's
/// components/ocr/ocr-panel.tsx and components/vision/vision-overlay.tsx, with the job
/// polling of lib/ocr/queries.ts and the license check of lib/api/ocr.ts.

// ---- queries (lib/ocr/queries.ts) ---------------------------------------------------------------

Duration? _retry(int count, Object e) =>
    (e is CloudException && const [400, 403, 404, 409].contains(e.status)) || count >= 2
    ? null
    : Duration(milliseconds: 500 * (1 << count));

/// The OCR jobs of an asset, newest first. Asks again about every 5 s while the latest waits or
/// runs, and stops on a terminal state or when no one watches any more (the panel closed).
final ocrJobsProvider = FutureProvider.autoDispose.family<List<OcrJob>, int>((ref, assetId) async {
  final jobs = await ref.read(cloudApiProvider).ocrJobs(assetId);
  final latest = jobs.firstOrNull;
  if (latest != null && (latest.state == OcrJobState.pending || latest.state == OcrJobState.running)) {
    final timer = Timer(const Duration(seconds: 5), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return jobs;
}, retry: _retry);

/// The project's license as the server sends it (`Login/ProjectLicense`, with `fixedFeatures`),
/// or null when it cannot be read (no license service, no access, or it failed).
final ocrProjectLicenseProvider = FutureProvider<JsonMap?>((ref) async {
  final project = ref.watch(cloudAccountProvider.select((a) => a.signedIn ? a.project?.id : null));
  if (project == null) return null;
  try {
    return asJsonMap(await ref.read(cloudApiProvider).client.get('Login/ProjectLicense'));
  } on Object {
    return null;
  }
}, retry: (_, _) => null);

/// Whether the project's license includes OCR (`fixedFeatures` → `ocr_generation`), to offer the
/// start and retry buttons; the server checks again on every request. Without a license answer
/// the server decides (true).
bool ocrLicensed(Map<String, Object?>? license, {DateTime? now}) {
  if (license == null) return true;
  if (license['status'] != 'Valid') return false;
  final expires = license['expiresAt'];
  if (expires is String && expires.isNotEmpty) {
    final at = DateTime.tryParse(expires);
    if (at == null || !at.isAfter(now ?? DateTime.now())) return false;
  }
  final features = license['fixedFeatures'];
  Object? value;
  if (features is List) {
    for (final f in features) {
      if (f is Map && f['unique_name'] == 'ocr_generation') {
        value = f['value'];
        break;
      }
    }
  }
  if (value is bool) return value;
  if (value is num) return value > 0;
  if (value is String) {
    final v = value.trim().toLowerCase();
    return v == 'true' || (double.tryParse(v) ?? 0) > 0;
  }
  return false;
}

/// May this user start or retry OCR here: edit rights, and a license with OCR (an unknown
/// license leaves the decision to the server).
bool _startable(WidgetRef ref, bool canEdit) {
  if (!canEdit) return false;
  final license = ref.watch(ocrProjectLicenseProvider).value;
  return license == null || ocrLicensed(license);
}

int _status(Object e) => e is CloudException ? e.status : 0;
String _message(Object e) => e is CloudException ? e.message : '$e';

/// A start or retry the server refused, in plain words (a 403 is not always the license).
String _refusal(Object e, AppLocalizations l10n) {
  if (_status(e) == 409) return l10n.ocrAlreadyHasJob;
  if (_status(e) == 403) return _message(e).isNotEmpty ? _message(e) : l10n.ocrNoAccess;
  return _message(e);
}

void _toast(ScaffoldMessengerState messenger, String title, [String? body]) {
  messenger.showSnackBar(
    SnackBar(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (body != null && body.isNotEmpty) Text(body),
        ],
      ),
    ),
  );
}

// ---- the panel ---------------------------------------------------------------------------------

/// Text in the picture of this asset, read by OCR: what it says and when it is on screen. A row
/// plays from the frame it was read on; the text can become a marker, the description or a
/// search. The text is read once per file, as a job; its progress shows here until it is ready.
class AssetOcrPanel extends ConsumerStatefulWidget {
  const AssetOcrPanel({
    super.key,
    required this.asset,
    required this.fps,
    required this.time,
    required this.onSeek,
    required this.canEdit,
    this.focus,
    required this.onInOut,
    this.onDescriptionSaved,
  });

  final CloudAsset asset;
  final double fps;
  final ValueListenable<double> time;
  final ValueChanged<double> onSeek;
  final bool canEdit;

  /// Text picked elsewhere (the timeline): its id, and a counter that changes with every pick.
  final ({int id, int n})? focus;

  /// Uses a text's time as in and out.
  final void Function(double inS, double outS) onInOut;

  /// After "Use as description" saved (the page reloads the asset).
  final VoidCallback? onDescriptionSaved;

  @override
  ConsumerState<AssetOcrPanel> createState() => _AssetOcrPanelState();
}

class _AssetOcrPanelState extends ConsumerState<AssetOcrPanel> {
  int? _picked;
  int _shownFocus = 0;
  bool _starting = false;
  ({int id, OcrJobState state})? _seen;
  List<OcrSegment> _rows = const [];
  Set<int> _here = const {};

  bool get _video => widget.asset.isVideo;
  int? get _fileId => fileIdOf(widget.asset.raw);

  @override
  void initState() {
    super.initState();
    _takeFocus();
    final latest = ref.read(ocrJobsProvider(widget.asset.id)).value?.firstOrNull;
    _seen = latest == null ? null : (id: latest.id, state: latest.state);
    widget.time.addListener(_tick);
  }

  @override
  void didUpdateWidget(AssetOcrPanel old) {
    super.didUpdateWidget(old);
    if (old.time != widget.time) {
      old.time.removeListener(_tick);
      widget.time.addListener(_tick);
    }
    _takeFocus();
  }

  @override
  void dispose() {
    widget.time.removeListener(_tick);
    super.dispose();
  }

  void _takeFocus() {
    final f = widget.focus;
    if (f != null && f.n != _shownFocus) {
      _shownFocus = f.n;
      _picked = f.id;
    }
  }

  Set<int> _hereAt(double t) => !_video
      ? const {}
      : {
          for (final l in _rows)
            if (t >= l.start && t <= math.max(l.end, l.start + 0.5)) l.id,
        };

  /// The rows on screen now get the "hit" fill; rebuilt only when that set changes.
  void _tick() {
    final next = _hereAt(widget.time.value);
    if (!setEquals(next, _here)) setState(() => _here = next);
  }

  // ---- actions ----

  Future<void> _start() async {
    final fileId = _fileId;
    if (fileId == null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _starting = true);
    try {
      await ref.read(cloudApiProvider).startOcr([fileId]);
      _toast(messenger, l10n.ocrStarted, l10n.ocrStartedBody);
    } on Object catch (e) {
      _toast(messenger, _status(e) == 409 ? l10n.ocrAlreadyBeingRead : l10n.ocrCouldNotStart, _refusal(e, l10n));
    } finally {
      if (mounted) setState(() => _starting = false);
      ref.invalidate(ocrJobsProvider(widget.asset.id));
    }
  }

  Future<void> _retry(int jobId) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(cloudApiProvider).retryAssetJob(jobId);
      _toast(messenger, l10n.ocrTryingAgain);
    } on Object catch (e) {
      _toast(messenger, l10n.ocrCouldNotRetry, _refusal(e, l10n));
    } finally {
      ref.invalidate(ocrJobsProvider(widget.asset.id));
    }
  }

  Future<void> _addMarker(OcrSegment l) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final error = await saveMarkOf(
      ref,
      CloudMarkOwner(widget.asset.id),
      CloudMark(
        id: 0,
        name: l.text,
        description: l10n.searchTextInPicture,
        start: (l.at * 1000).round() / 1000,
        marker: true,
      ),
    );
    if (error == null) {
      _toast(messenger, l10n.ocrMarkerAdded(timecode(l.at, widget.fps)));
    } else {
      _toast(messenger, l10n.ocrCouldNotAddMarker, error);
    }
  }

  Future<void> _setAsDescription(OcrSegment l) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(cloudApiProvider).renameAsset(widget.asset.id, widget.asset.name, description: l.text);
      if (!mounted) return;
      refreshCloudFrom(ref);
      widget.onDescriptionSaved?.call();
      _toast(messenger, l10n.ocrDescriptionUpdated);
    } on Object catch (e) {
      _toast(messenger, l10n.ocrCouldNotUpdateDescription, _message(e));
    }
  }

  Future<void> _copy(String text) async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.l10n.copied;
    await Clipboard.setData(ClipboardData(text: text));
    _toast(messenger, copied);
  }

  void _find(String text) => context.go(Uri(path: '/search', queryParameters: {'ocr': text}).toString());

  void _onJobs(AsyncValue<List<OcrJob>>? _, AsyncValue<List<OcrJob>> next) {
    if (!next.hasValue) return;
    final latest = next.value!.firstOrNull;
    final before = _seen;
    _seen = latest == null ? null : (id: latest.id, state: latest.state);
    final fileId = _fileId;
    // Reload the text once a job is newly done.
    if (latest?.state == OcrJobState.done &&
        before != null &&
        (before.id != latest!.id || before.state != OcrJobState.done) &&
        fileId != null) {
      ref.invalidate(ocrSegmentsProvider(fileId));
    }
  }

  // ---- view ----

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final fileId = _fileId;
    if (fileId == null) return MamEmpty(title: l10n.ocrNothingToRead, body: l10n.ocrNoMediaFile);

    final segments = ref.watch(ocrSegmentsProvider(fileId));
    final jobs = ref.watch(ocrJobsProvider(widget.asset.id));
    ref.listen(ocrJobsProvider(widget.asset.id), _onJobs);
    final startable = _startable(ref, widget.canEdit);

    if (segments.hasError) {
      final e = segments.error!;
      if (_status(e) == 403) {
        return PaneMessage(icon: LucideIcons.scanLine, title: l10n.ocrNotAvailableToYou, body: _message(e));
      }
      return MamErrorState(
        message: _message(e),
        what: l10n.ocrWhat,
        onRetry: () => ref.invalidate(ocrSegmentsProvider(fileId)),
      );
    }

    final rows = segments.value ?? const <OcrSegment>[];
    if (!identical(rows, _rows)) {
      _rows = rows;
      _here = _hereAt(widget.time.value);
    }
    final latest = jobs.value?.firstOrNull;
    final banner = _OcrJobBanner(job: latest, pending: _starting, onRetry: startable ? _retry : null);

    if (!segments.hasValue || (jobs.isLoading && !jobs.hasValue && rows.isEmpty)) {
      return Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                MamSpinner(size: 14, color: c.fgMuted),
                const SizedBox(width: 8),
                Text(
                  l10n.ocrLoading,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (rows.isEmpty) {
      // What the empty list means depends on the job.
      final working = _starting || latest?.state == OcrJobState.pending || latest?.state == OcrJobState.running;
      return Column(
        key: const ValueKey('ocr-panel'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          banner,
          if (!working && latest?.state == OcrJobState.done)
            Expanded(
              child: MamEmpty(title: l10n.ocrNoTextFound, body: l10n.ocrNothingReadable),
            ),
          if (!working && latest == null)
            Expanded(
              child: SingleChildScrollView(child: _NotAnalysed(onStart: startable ? () => unawaited(_start()) : null)),
            ),
        ],
      );
    }

    final chosen = rows.where((l) => l.id == _picked).firstOrNull;
    final model = rows.first.model;
    String tc(double s) => timecode(s, widget.fps);
    final xs = TextStyle(fontSize: MamType.xs, color: c.fgMuted);
    final header = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.scanLine, size: 14, color: c.fgFaint),
          const SizedBox(width: 8),
          Flexible(
            child: Text(l10n.ocrPieces(rows.length), maxLines: 1, overflow: TextOverflow.ellipsis, style: xs),
          ),
          if (model != null && model.isNotEmpty) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '· $model',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: xs.copyWith(color: c.fgFaint),
              ),
            ),
          ],
          const Spacer(),
          MamButton(
            label: l10n.transcriptCopyAll,
            icon: LucideIcons.clipboardCopy,
            size: MamButtonSize.xs,
            variant: MamButtonVariant.ghost,
            tooltip: l10n.ocrCopyAllTip,
            onPressed: () =>
                unawaited(_copy(rows.map((l) => _video ? '${tc(l.start)}\t${l.text}' : l.text).join('\n'))),
          ),
        ],
      ),
    );

    return Column(
      key: const ValueKey('ocr-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        banner,
        if (AssetTabTools.visibleOf(context)) header,
        if (chosen != null) _focusCard(chosen),
        Expanded(
          child: AssetGrid<OcrSegment>(
            rows: rows,
            rowId: (l) => '${l.id}',
            exportName: '${widget.asset.name} text',
            selected: _picked == null ? null : '$_picked',
            highlight: (l) => _here.contains(l.id),
            onSelect: (l) {
              setState(() => _picked = l.id);
              if (_video) widget.onSeek(l.at);
            },
            onActivate: (l) {
              if (_video) widget.onSeek(l.at);
            },
            rowMenu: _rowMenu,
            columns: [
              if (_video) GridColumn(id: 'at', header: l10n.pgColTime, width: 92, mono: true, text: (l) => tc(l.start)),
              GridColumn(
                id: 'text',
                header: l10n.metaText,
                width: 280,
                text: (l) => l.text,
                cell: (context, l) => Text(
                  l.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.fg),
                ),
              ),
              GridColumn(
                id: 'confidence',
                header: l10n.ocrColSure,
                width: 64,
                alignEnd: true,
                text: (l) => '${(l.confidence * 100).round()}%',
                cell: (context, l) =>
                    ToneBadge('${(l.confidence * 100).round()}%', tone: l.confidence >= 0.9 ? Tone.ready : Tone.info),
              ),
              if (_video)
                GridColumn(
                  id: 'seen',
                  header: l10n.ocrColSeen,
                  width: 64,
                  mono: true,
                  alignEnd: true,
                  text: (l) => '${l.observations}',
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<MenuEntry> _rowMenu(OcrSegment l) {
    final l10n = context.l10n;
    return [
      if (_video) MenuItem(label: l10n.playFromHere, icon: LucideIcons.play, onSelect: () => widget.onSeek(l.at)),
      MenuItem(label: l10n.copyText, icon: LucideIcons.copy, onSelect: () => unawaited(_copy(l.text))),
      MenuItem(label: l10n.ocrFindClips, icon: LucideIcons.search, onSelect: () => _find(l.text)),
      if (widget.canEdit) ...[
        const MenuSeparator(),
        if (_video)
          MenuItem(label: l10n.ocrAddAsMarker, icon: LucideIcons.bookmark, onSelect: () => unawaited(_addMarker(l))),
        MenuItem(
          label: l10n.ocrUseAsDescription,
          icon: LucideIcons.fileText,
          onSelect: () => unawaited(_setAsDescription(l)),
        ),
      ],
    ];
  }

  /// The picked text in full, with what can be done with it.
  Widget _focusCard(OcrSegment l) {
    final c = context.mam;
    final l10n = context.l10n;
    Widget button(String label, IconData icon, VoidCallback onPressed) => MamButton(
      label: label,
      icon: icon,
      size: MamButtonSize.xs,
      variant: MamButtonVariant.ghost,
      onPressed: onPressed,
    );
    return Container(
      key: const ValueKey('ocr-focus'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: c.accent.withValues(alpha: 0.06),
        border: Border(bottom: BorderSide(color: c.accent.withValues(alpha: 0.4))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (_video)
                Text(
                  '${timecode(l.start, widget.fps)} – ${timecode(l.end, widget.fps)}',
                  style: MamType.mono(size: MamType.xs2, color: c.fgFaint),
                ),
              const Spacer(),
              _CloseButton(tooltip: l10n.close, onTap: () => setState(() => _picked = null)),
            ],
          ),
          const SizedBox(height: 2),
          SelectableText(
            l.text,
            style: TextStyle(fontSize: MamType.sm, color: c.fg),
          ),
          const SizedBox(height: 6),
          Transform.translate(
            offset: const Offset(-6, 0),
            child: Wrap(
              spacing: 2,
              runSpacing: 2,
              children: [
                if (_video) button(l10n.playerPlay, LucideIcons.play, () => widget.onSeek(l.at)),
                if (_video && widget.canEdit && l.end > l.start)
                  button(l10n.ocrUseAsInOut, LucideIcons.scissors, () => widget.onInOut(l.start, l.end)),
                if (_video && widget.canEdit)
                  button(l10n.ocrAddAsMarker, LucideIcons.bookmark, () => unawaited(_addMarker(l))),
                if (widget.canEdit)
                  button(l10n.ocrUseAsDescription, LucideIcons.fileText, () => unawaited(_setAsDescription(l))),
                button(l10n.cloudCopy, LucideIcons.copy, () => unawaited(_copy(l.text))),
                button(l10n.ocrFindElsewhere, LucideIcons.search, () => _find(l.text)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A 20-pt ✕ that fills on hover.
class _CloseButton extends StatefulWidget {
  const _CloseButton({required this.tooltip, required this.onTap});
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_CloseButton> createState() => _CloseButtonState();
}

class _CloseButtonState extends State<_CloseButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(color: _hover ? c.surface3 : null, borderRadius: BorderRadius.circular(6)),
            child: Icon(LucideIcons.x, size: 14, color: _hover ? c.fg : c.fgFaint),
          ),
        ),
      ),
    );
  }
}

/// "This file has not been analysed yet", with the button that starts reading.
class _NotAnalysed extends StatelessWidget {
  const _NotAnalysed({required this.onStart});
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Padding(
      key: const ValueKey('ocr-not-analysed'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: c.surface3,
              shape: BoxShape.circle,
              border: Border.all(color: c.line),
            ),
            child: Icon(LucideIcons.scanLine, size: 20, color: c.accent),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.ocrNotAnalysed,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              l10n.ocrNotAnalysedBody,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.xs, color: c.fgMuted, height: 1.35),
            ),
          ),
          if (onStart != null) ...[
            const SizedBox(height: 12),
            MamButton.primary(label: l10n.ocrReadTheText, icon: LucideIcons.scanLine, onPressed: onStart),
          ],
        ],
      ),
    );
  }
}

/// The latest text-reading job while it waits or runs, or why it stopped (with Retry).
class _OcrJobBanner extends StatelessWidget {
  const _OcrJobBanner({required this.job, required this.pending, this.onRetry});
  final OcrJob? job;
  final bool pending;
  final void Function(int id)? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final job = this.job;
    final border = Border(bottom: BorderSide(color: c.line));
    final xs = TextStyle(fontSize: MamType.xs, color: c.fgMuted);
    if (pending || job?.state == OcrJobState.pending || job?.state == OcrJobState.running) {
      final running = job?.state == OcrJobState.running;
      final progress = running ? job!.progress : 0;
      return Container(
        key: const ValueKey('ocr-progress'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(border: border),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                MamSpinner(size: 14, color: c.accent),
                const SizedBox(width: 8),
                Expanded(child: Text(running ? l10n.ocrReadingProgress(progress) : l10n.ocrReadSoon, style: xs)),
              ],
            ),
            const SizedBox(height: 6),
            Semantics(
              label: l10n.ocrProgressLabel,
              value: '$progress%',
              child: MamMeter(value: progress.toDouble(), max: 100),
            ),
          ],
        ),
      );
    }
    if (job?.state == OcrJobState.disabled) {
      return Container(
        key: const ValueKey('ocr-disabled'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(border: border),
        child: Row(
          children: [
            Icon(LucideIcons.pauseCircle, size: 14, color: c.warn),
            const SizedBox(width: 8),
            Expanded(child: Text(l10n.ocrDisabled, style: xs)),
          ],
        ),
      );
    }
    if (job == null || (job.state != OcrJobState.failed && job.state != OcrJobState.canceled)) {
      return const SizedBox.shrink();
    }
    final failed = job.state == OcrJobState.failed;
    return Container(
      key: const ValueKey('ocr-failed'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: c.danger.withValues(alpha: 0.05), border: border),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              failed ? LucideIcons.alertTriangle : LucideIcons.ban,
              size: 14,
              color: failed ? c.danger : c.fgMuted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  failed ? l10n.ocrFailed : l10n.ocrCanceled,
                  style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.fg),
                ),
                if (job.error != null) ...[
                  const SizedBox(height: 2),
                  Tooltip(
                    message: job.error!,
                    child: Text(
                      job.error!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 8),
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

// ---- boxes on the picture (components/vision/vision-overlay.tsx) --------------------------------

/// Boxes around the text on screen at [time], drawn over the picture. [picture] is where the
/// picture sits in the stage (letterbox excluded), in the overlay's own coordinates.
///
/// Dashed, faintly filled, the text on hover; hidden while "Text (OCR)" is off in the player's
/// view menu. Photos pass time 0 (their text has no time, so all of it shows). Taps go through
/// to the player underneath.
class OcrBoxesOverlay extends StatelessWidget {
  const OcrBoxesOverlay({super.key, required this.lines, required this.time, required this.picture});
  final List<OcrSegment> lines;
  final double time;
  final Rect picture;

  @override
  Widget build(BuildContext context) => Consumer(
    builder: (context, ref, _) {
      final show = ref.watch(visionViewProvider.select((v) => v.showText));
      final visible = show
          ? [
              for (final l in linesAt(lines, time))
                if (l.box != null) l,
            ]
          : const <OcrSegment>[];
      return _OcrBoxes(
        key: const ValueKey('vision-overlay'),
        boxes: [for (final l in visible) (id: l.id, text: l.text, rect: ocrBoxRect(l.box!, picture))],
      );
    },
  );
}

/// A normalised box placed on the picture.
Rect ocrBoxRect(VisionBox b, Rect picture) => Rect.fromLTWH(
  picture.left + b.x * picture.width,
  picture.top + b.y * picture.height,
  b.w * picture.width,
  b.h * picture.height,
);

typedef _Box = ({int id, String text, Rect rect});

class _OcrBoxes extends StatefulWidget {
  const _OcrBoxes({super.key, required this.boxes});
  final List<_Box> boxes;

  @override
  State<_OcrBoxes> createState() => _OcrBoxesState();
}

class _OcrBoxesState extends State<_OcrBoxes> {
  Offset? _mouse;

  @override
  Widget build(BuildContext context) {
    final mouse = _mouse;
    final over = mouse == null ? null : widget.boxes.lastWhereOrNull((b) => b.rect.contains(mouse));
    // Translucent: the boxes see the mouse, the player underneath still gets every click.
    return MouseRegion(
      opaque: false,
      hitTestBehavior: HitTestBehavior.translucent,
      onHover: (e) => setState(() => _mouse = e.localPosition),
      onExit: (_) => setState(() => _mouse = null),
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            clipBehavior: Clip.none,
            children: [
              for (final b in widget.boxes)
                Positioned.fromRect(
                  key: ValueKey('ocr-box-${b.id}'),
                  rect: b.rect,
                  child: const CustomPaint(painter: _DashedBoxPainter()),
                ),
              if (over != null && mouse != null && over.text.isNotEmpty)
                Positioned(
                  left: mouse.dx > box.maxWidth / 2 ? null : mouse.dx + 12,
                  right: mouse.dx > box.maxWidth / 2 ? box.maxWidth - mouse.dx + 4 : null,
                  top: mouse.dy + 18,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: math.max(120, box.maxWidth / 2)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xE6202020), borderRadius: BorderRadius.circular(4)),
                      child: Text(over.text, style: const TextStyle(fontSize: 11, color: Colors.white)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

extension<T> on List<T> {
  T? lastWhereOrNull(bool Function(T) test) {
    for (var i = length - 1; i >= 0; i--) {
      if (test(this[i])) return this[i];
    }
    return null;
  }
}

/// `rounded-[3px] border border-dashed border-white/80 bg-white/5
/// shadow-[0_0_0_1px_rgba(0,0,0,0.35)]`.
class _DashedBoxPainter extends CustomPainter {
  const _DashedBoxPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(3));
    // The 1-px dark ring just outside, so the box reads on light pictures too.
    canvas.drawRRect(
      rrect.inflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x59000000),
    );
    canvas.drawRRect(rrect, Paint()..color = const Color(0x0DFFFFFF));
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xCCFFFFFF);
    final path = Path()..addRRect(rrect.deflate(0.5));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 6) {
        canvas.drawPath(metric.extractPath(d, math.min(d + 3, metric.length)), dash);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBoxPainter old) => false;
}
