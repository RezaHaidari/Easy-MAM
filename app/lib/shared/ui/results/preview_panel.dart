import 'dart:async';

import '../../../shared/ui/strings.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../lucide_glyph.dart';
import '../lucide_icons.dart';
import '../mam_menu.dart';
import 'asset_card.dart' show AssetTone;
import 'result_asset.dart';
import 'result_cards.dart' show formatBytesWeb;
import 'results_view.dart';
import 'workspace.dart';

/// A tab of the preview after Info.
class PreviewTab {
  const PreviewTab({required this.id, required this.label, required this.content, this.badge});
  final String id;
  final String label;
  final int? badge;
  final Widget content;
}

/// The docked inspector beside the results (`preview/preview-panel.tsx`): a 36-pt header
/// with the asset's actions, the 16:9 player on the stage, and tabs (Info, Metadata, Trims
/// …); the chosen tab follows from asset to asset.
class PreviewPanel<T> extends ConsumerStatefulWidget {
  const PreviewPanel({
    super.key,
    required this.item,
    required this.asset,
    required this.count,
    required this.actions,
    required this.media,
    required this.onClose,
    required this.onQuickLook,
    this.startAt,
  });

  final T item;
  final ResultAsset asset;
  final int count;
  final ResultActions<T> actions;
  final ResultMedia<T> media;
  final VoidCallback onClose;
  final VoidCallback onQuickLook;
  final double? startAt;

  @override
  ConsumerState<PreviewPanel<T>> createState() => _PreviewPanelState<T>();
}

class _PreviewPanelState<T> extends ConsumerState<PreviewPanel<T>> with SingleTickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: MamMotion.slide)..forward();

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final a = widget.asset;
    final meta = kindMeta(a.kind);
    final similar = widget.actions.findSimilar(widget.item);
    final tabs = [
      PreviewTab(
        id: 'info',
        label: tr.libInfo,
        content: PreviewInfo(asset: a),
      ),
      ...widget.media.tabs(context, widget.item),
    ];
    final chosen = ref.watch(workspaceProvider).value('preview.tab') ?? 'info';
    final tab = tabs.firstWhere((t) => t.id == chosen, orElse: () => tabs.first);
    final slide = CurvedAnimation(parent: _in, curve: Curves.easeOut);
    return FadeTransition(
      opacity: slide,
      child: AnimatedBuilder(
        animation: slide,
        builder: (context, child) => Transform.translate(offset: Offset(12 * (1 - slide.value), 0), child: child),
        child: Semantics(
          container: true,
          label: tr.libPreview,
          child: ColoredBox(
            color: c.surface1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 36,
                  padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.line)),
                  ),
                  child: Row(
                    children: [
                      Icon(meta.icon, size: 14, color: meta.color(c)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Tooltip(
                          message: a.name,
                          waitDuration: MamMotion.tooltip,
                          child: Text(
                            a.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                          ),
                        ),
                      ),
                      if (widget.count > 1) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            tr.libNSelected2(widget.count - 1),
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            softWrap: false,
                            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      ToolIcon(
                        icon: LucideIcons.externalLink,
                        tooltip: tr.libOpenEnter,
                        onTap: () => widget.actions.open(widget.item),
                      ),
                      const SizedBox(width: 8),
                      Builder(
                        builder: (b) => ToolIcon(
                          icon: LucideIcons.download,
                          tooltip: tr.libDownload,
                          onTap: () => unawaited(
                            showMamMenuAt(b, entries: widget.actions.downloadEntries([widget.item]), alignEnd: true),
                          ),
                        ),
                      ),
                      if (similar != null) ...[
                        const SizedBox(width: 8),
                        ToolIcon(
                          glyph: LucideGlyph.scanSearch,
                          tooltip: tr.libFindAssetsContainingThisMedia,
                          onTap: similar,
                        ),
                      ],
                      Container(
                        width: 1,
                        height: 16,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        color: c.line,
                      ),
                      ToolIcon(icon: LucideIcons.maximize2, tooltip: tr.libQuickLookSpace, onTap: widget.onQuickLook),
                      const SizedBox(width: 8),
                      ToolIcon(icon: LucideIcons.x, tooltip: tr.libClosePreviewI, onTap: widget.onClose),
                    ],
                  ),
                ),
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ColoredBox(
                    color: c.stage,
                    child: widget.media.media(context, widget.item, quickLook: false, startAt: widget.startAt),
                  ),
                ),
                PreviewTabStrip(
                  tabs: tabs,
                  selected: tab.id,
                  onSelected: (id) => unawaited(ref.setPagePref('preview.tab', id)),
                ),
                Expanded(
                  child: KeyedSubtree(key: ValueKey(tab.id), child: tab.content),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A 24-pt toolbar icon button (`variant="toolbar" size="icon"`).
class ToolIcon extends StatefulWidget {
  const ToolIcon({
    super.key,
    this.icon,
    this.glyph,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.size = 24,
  });

  final IconData? icon;
  final LucideGlyph? glyph;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;
  final double size;

  @override
  State<ToolIcon> createState() => _ToolIconState();
}

class _ToolIconState extends State<ToolIcon> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final lit = (_hover && widget.onTap != null) || widget.active;
    final color = lit ? c.fg : c.fgMuted;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: MamMotion.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: widget.active ? c.fg.withValues(alpha: 0.10) : (lit ? c.surface4 : Colors.transparent),
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.center,
              child: widget.glyph != null
                  ? LucideIcon(widget.glyph!, size: 14, color: color)
                  : Icon(widget.icon, size: 14, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

/// The compact pill tabs of the Apple skin on a 28-pt band (`Tabs`, not equal-width).
class PreviewTabStrip extends StatelessWidget {
  const PreviewTabStrip({super.key, required this.tabs, required this.selected, required this.onSelected});

  final List<PreviewTab> tabs;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final t in tabs) ...[
              _TabButton(tab: t, on: t.id == selected, onTap: () => onSelected(t.id)),
              const SizedBox(width: 2),
            ],
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatefulWidget {
  const _TabButton({required this.tab, required this.on, required this.onTap});
  final PreviewTab tab;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final on = widget.on;
    return Semantics(
      button: true,
      selected: on,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? c.fg.withValues(alpha: 0.11) : (_hover ? c.fg.withValues(alpha: 0.06) : Colors.transparent),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: widget.tab.label),
                  if ((widget.tab.badge ?? 0) > 0)
                    TextSpan(
                      text: '  ${widget.tab.badge}',
                      style: TextStyle(color: c.fgFaint, fontWeight: FontWeight.w400),
                    ),
                ],
              ),
              style: TextStyle(
                fontSize: MamType.sm,
                color: on || _hover ? c.fg : c.fgMuted,
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A capsule state label of the Apple skin (`Pill`): tinted per tone, 11-pt semibold.
class TonePill extends StatelessWidget {
  const TonePill({super.key, required this.label, this.tone, this.dot = false, this.info = false});

  final String label;

  /// null: the muted look.
  final AssetTone? tone;
  final bool dot;
  final bool info;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final (bg, fg) = info
        ? (c.info.withValues(alpha: 0.1), c.info)
        : switch (tone) {
            AssetTone.ready => (c.readyBg, c.ready),
            AssetTone.cued => (c.cuedBg, c.cued),
            AssetTone.danger => (c.onairBg, c.danger),
            AssetTone.info => (c.info.withValues(alpha: 0.1), c.info),
            _ => (c.fg.withValues(alpha: 0.09), c.fgMuted),
          };
    return Container(
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg, height: 1),
          ),
        ],
      ),
    );
  }
}

/// The Info tab: pills, the name and description, then the technical data.
class PreviewInfo extends StatelessWidget {
  const PreviewInfo({super.key, required this.asset});
  final ResultAsset asset;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final a = asset;
    Widget label(String text) => Text(text, style: MamType.label(context));
    String by(DateTime? t, String who) => '${formatDateTime(t)}${who.isNotEmpty ? ' · $who' : ''}';
    final rows = <(String, String, bool)>[
      (tr.libMediaId, a.mediaId, true),
      if (a.playable) (tr.libDuration, smpte(a.durationSec, a.fps), true),
      if (a.dimensions.isNotEmpty) (tr.libFrame, '${a.dimensions}${a.aspect.isNotEmpty ? ' · ${a.aspect}' : ''}', true),
      if (a.fps > 0) (tr.libFrameRate, '${fpsLabel(a.fps)} fps', true),
      if (a.channels > 0) (tr.libAudio, '${a.channels} ch', false),
      (tr.libFormat, [a.format, a.extension].where((s) => s.isNotEmpty).join(' · ').ifEmpty('—'), false),
      if (a.bitrate > 0) (tr.libBitrate, formatBitrate(a.bitrate), false),
      (tr.libFileSize, formatBytesWeb(a.size), false),
      (tr.libCreated, by(a.created, a.createdBy), false),
      (tr.libUpdated, by(a.updated, a.updatedBy), false),
    ];
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (a.tone != AssetTone.neutral) TonePill(label: a.toneLabel, tone: a.tone, dot: true),
              TonePill(label: kindMeta(a.kind).label),
              if (a.resolution.isNotEmpty) TonePill(label: a.resolution),
              if (a.archived && a.toneLabel != tr.libArchived) TonePill(label: tr.libArchived, info: true),
            ],
          ),
          const SizedBox(height: 16),
          label(tr.libName),
          const SizedBox(height: 4),
          Text(
            a.name,
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
          ),
          const SizedBox(height: 12),
          label(tr.libDescription),
          const SizedBox(height: 4),
          a.description.isNotEmpty
              ? Text(
                  a.description,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted, height: 1.6),
                )
              : Text(
                  tr.libNoDescription,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                ),
          const SizedBox(height: 16),
          label(tr.libTechnical),
          const SizedBox(height: 6),
          for (final (i, (k, v, mono)) in rows.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(
                      k,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      v.ifEmpty('—'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mono
                          ? MamType.mono(size: MamType.sm, color: c.fg)
                          : TextStyle(
                              fontSize: MamType.sm,
                              color: c.fg,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
