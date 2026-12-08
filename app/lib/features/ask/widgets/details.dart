import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../domain/services/media_player.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/ui/ui.dart';
import '../../ai/about_clip.dart';
import '../../cloud/cloud_capabilities.dart';
import '../../cloud/cloud_media.dart';
import '../../cloud/cloud_results.dart';
import '../../cloud/widgets/cloud_details_panels.dart';
import '../ask_state.dart';
import '../logic/query.dart';
import '../logic/reply.dart';
import '../logic/run.dart';
import '../logic/session.dart';
import 'ask_kit.dart';
import 'results.dart';

/// A result up close (the web's `Details`, 400 px beside the conversation from 1024 px wide,
/// full screen below): a compact player that starts at the moment that answered, each finding
/// with its moments (a click plays from there), and the asset's actions: open, download, share.
class AskDetails extends ConsumerStatefulWidget {
  const AskDetails({super.key, required this.open, required this.onClose, required this.say});

  final OpenResult open;
  final VoidCallback onClose;
  final Say say;

  @override
  ConsumerState<AskDetails> createState() => _AskDetailsState();
}

class _AskDetailsState extends ConsumerState<AskDetails> {
  var _tab = 'why';

  CloudAsset get _asset => widget.open.hit.asset;

  bool get _playable => _asset.kind == CloudMediaKind.video || _asset.kind == CloudMediaKind.audio;

  /// The details player, once it is there.
  MediaPlayer? get _player {
    final p = ref.read(cloudPreviewPlayerProvider);
    return p != null && p.$1 == _asset.id ? p.$2 : null;
  }

  /// Where an action opens: the player's current moment, else the first finding with a time.
  double? _here() {
    final player = _player;
    final now = _playable && player != null ? player.position.inMilliseconds / 1000 : null;
    return now != null && now > 0 ? now : widget.open.hit.at;
  }

  void _seek(double at) {
    final player = _player;
    if (player == null) return _actions.open(_asset, seconds: at);
    unawaited(player.seek(Duration(milliseconds: (at * 1000).round())));
    unawaited(player.play());
  }

  late CloudResultActions _actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final hit = widget.open.hit;
    final a = _asset;
    _actions = CloudResultActions(context, ref);
    final caps = ref.watch(cloudCapabilitiesProvider).value;
    final hearable = _playable && (caps?.speechModule ?? false);
    final groups = [
      for (final kind in evidenceOrder)
        if (hit.evidence.where((e) => e.kind == kind).toList() case final items when items.isNotEmpty)
          (kind: kind, items: items),
    ];
    final fps = (a.fps * 100).round() / 100;
    final facts = [
      if (a.width > 0 && a.height > 0) '${a.width} × ${a.height}',
      if (a.raw['fps'] is num && (a.raw['fps'] as num) > 0) '${fps == fps.roundToDouble() ? fps.toInt() : fps} fps',
      if (shortDuration(a.durationSec * 1000).isNotEmpty) shortDuration(a.durationSec * 1000),
      if (a.details.format.isNotEmpty) a.details.format.toUpperCase(),
      if (a.created != null) DateFormat('d MMM y').format(a.created!),
    ];
    final why = ListView(
      padding: EdgeInsets.all(tw(12)),
      children: [
        if (hearable) ...[AboutClip(asset: a, fps: a.fps, onPlay: _seek), SizedBox(height: tw(12))],
        if (groups.isEmpty)
          Text(
            l10n.askMatchesYourFilters(askChips(widget.open.query).map((x) => x.label).join(', ')),
            style: askText(MamType.sm, color: c.fgMuted),
          ),
        for (final g in groups) ...[
          Semantics(
            header: true,
            child: Row(
              children: [
                evidenceLook(g.kind, color: c.accent).icon,
                SizedBox(width: tw(6)),
                Text(
                  _evidenceTitle(l10n, g.kind),
                  style: askText(MamType.xs, weight: FontWeight.w600, color: c.fgMuted),
                ),
              ],
            ),
          ),
          SizedBox(height: tw(6)),
          for (final e in mergeEvidence(g.items)) ...[
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: tw(10), vertical: tw(6)),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(MamRadius.field + 2)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(_findingText(l10n, g.kind, e), style: askText(MamType.sm, color: c.fg)),
                  if (e.times.isNotEmpty) ...[
                    SizedBox(height: tw(4)),
                    Wrap(
                      spacing: tw(4),
                      runSpacing: tw(4),
                      children: [
                        for (final at in e.times)
                          PlayChip(
                            big: true,
                            label: clockAt(at),
                            semanticLabel: l10n.askPlayFrom(clockAt(at)),
                            onTap: () => _seek(at),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(height: tw(4)),
          ],
          SizedBox(height: tw(8)),
        ],
      ],
    );
    final tabs = <({String id, String label, Widget content})>[
      (id: 'why', label: l10n.askWhyItMatched, content: why),
      (
        id: 'metadata',
        label: l10n.askMetadata,
        content: ListView(
          padding: EdgeInsets.all(tw(12)),
          children: [
            TagsPanel(assetId: a.id),
            SizedBox(height: tw(12)),
            SizedBox(
              height: tw(420),
              child: MetadataPanel(assetId: a.id, asset: a),
            ),
          ],
        ),
      ),
      if (_playable) (id: 'marks', label: l10n.askTrims, content: CloudPreviewMarks(asset: a)),
    ];
    final selected = tabs.indexWhere((t) => t.id == _tab).clamp(0, tabs.length - 1);
    final ready = a.ready && a.id > 0;
    return Semantics(
      label: l10n.askWhyItMatched,
      container: true,
      child: Container(
        decoration: BoxDecoration(
          color: c.surface1,
          border: Border(left: BorderSide(color: c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The asset's actions beside Close, as icons, so the player gets the whole width.
            Container(
              height: tw(40),
              padding: EdgeInsets.only(left: tw(12), right: tw(6)),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.askWhyItMatched,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: askText(MamType.sm, weight: FontWeight.w600, color: c.fg),
                    ),
                  ),
                  _ToolIcon(
                    icon: LucideIcons.externalLink,
                    tooltip: hit.at != null ? l10n.askOpenAt(clockAt(hit.at!)) : l10n.askOpen,
                    label: l10n.askOpen,
                    onTap: () => _actions.open(a, seconds: _here()),
                  ),
                  Builder(
                    builder: (anchor) => _ToolIcon(
                      icon: LucideIcons.download,
                      tooltip: l10n.askDownload,
                      label: l10n.askDownload,
                      onTap: () =>
                          unawaited(showMamMenuAt(anchor, entries: _actions.downloadEntries([a]), alignEnd: true)),
                    ),
                  ),
                  Builder(
                    builder: (anchor) => _ToolIcon(
                      icon: LucideIcons.share2,
                      tooltip: ready ? l10n.askShare : l10n.askShareNotYet,
                      label: l10n.askShare,
                      onTap: ready ? () => _actions.share(a)?.call(anchor) : null,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: tw(16),
                    margin: EdgeInsets.symmetric(horizontal: tw(4)),
                    color: c.line,
                  ),
                  _ToolIcon(
                    icon: LucideIcons.x,
                    tooltip: l10n.askCloseEsc,
                    label: l10n.askClose,
                    onTap: widget.onClose,
                  ),
                ],
              ),
            ),
            // Quick review right here, from the moment that answered.
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ColoredBox(
                color: c.stage,
                child: CloudAssetMedia(key: ValueKey('ask-media-${a.id}-${hit.at ?? 0}'), asset: a, startAt: hit.at),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(tw(12), tw(10), tw(12), tw(8)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    a.name,
                    maxLines: 2,
                    style: askText(MamType.sm, weight: FontWeight.w600, color: c.fg, height: 1.375),
                  ),
                  SizedBox(height: tw(2)),
                  Text(facts.join(' · '), style: askText(MamType.xs, color: c.fgFaint)),
                ],
              ),
            ),
            MamTabs(
              tabs: [for (final t in tabs) MamTab(label: t.label)],
              selected: selected,
              onSelected: (i) => setState(() => _tab = tabs[i].id),
              band: false,
            ),
            Expanded(child: tabs[selected].content),
          ],
        ),
      ),
    );
  }

  String _evidenceTitle(AppLocalizations l10n, EvidenceKind kind) => evidenceTitle(l10n, kind);

  String _findingText(AppLocalizations l10n, EvidenceKind kind, MergedEvidence e) => switch (kind) {
    EvidenceKind.footage => l10n.askContainsFootage(e.text, ((e.score ?? 0) * 100).round()),
    EvidenceKind.similar => l10n.askStrengthFor(strengthText(l10n, e.score), e.text),
    EvidenceKind.visual => l10n.askStrengthForWords(strengthText(l10n, e.score), e.text),
    EvidenceKind.transcript || EvidenceKind.ocr => '“${e.text}”',
    EvidenceKind.tag => '#${e.text}',
    _ => e.text,
  };
}

/// A 24 px toolbar icon button (`Button variant="toolbar" size="icon"`).
class _ToolIcon extends StatelessWidget {
  const _ToolIcon({required this.icon, required this.tooltip, required this.label, required this.onTap});

  final IconData icon;
  final String tooltip;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AskButton(
    icon: icon,
    variant: AskVariant.toolbar,
    height: tw(24),
    iconSize: tw(14),
    tooltip: tooltip,
    semanticLabel: label,
    onPressed: onTap,
  );
}

/// Keeps the session's player time in step with the details player (for "here" in commands).
class DetailsClock extends ConsumerStatefulWidget {
  const DetailsClock({super.key, required this.assetId, required this.child});

  final int assetId;
  final Widget child;

  @override
  ConsumerState<DetailsClock> createState() => _DetailsClockState();
}

class _DetailsClockState extends ConsumerState<DetailsClock> {
  StreamSubscription<Duration>? _sub;

  @override
  Widget build(BuildContext context) {
    ref.listen(cloudPreviewPlayerProvider, (_, p) {
      unawaited(_sub?.cancel());
      _sub = null;
      if (p == null || p.$1 != widget.assetId) return;
      _sub = p.$2.positionStream.listen((d) => ref.read(findSessionProvider.notifier).setTime(d.inMilliseconds / 1000));
    });
    return widget.child;
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }
}

/// A finding's kind in the app's words.
String evidenceTitle(AppLocalizations l10n, EvidenceKind kind) => switch (kind) {
  EvidenceKind.footage => l10n.askSameFootage,
  EvidenceKind.similar => l10n.askLooksLikeYourFile,
  EvidenceKind.person => l10n.askEvidencePeople,
  EvidenceKind.visual => l10n.askEvidenceVisual,
  EvidenceKind.transcript => l10n.askEvidenceTranscript,
  EvidenceKind.ocr => l10n.askEvidenceOcr,
  EvidenceKind.title => l10n.askEvidenceTitle,
  EvidenceKind.description => l10n.askEvidenceDescription,
  EvidenceKind.tag => l10n.askEvidenceTags,
  EvidenceKind.marker => l10n.askEvidenceMarkers,
  EvidenceKind.metadata => l10n.askMetadata,
};

/// "Strong match", "Good match", "Possible match".
String strengthText(AppLocalizations l10n, double? score) => (score ?? 0) >= 0.8
    ? l10n.askStrongMatch
    : (score ?? 0) >= 0.6
    ? l10n.askGoodMatch
    : l10n.askPossibleMatch;
