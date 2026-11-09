import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/video_item.dart';
import '../../../shared/ui/ui.dart';
import '../../script/widgets/script_panel.dart' show depthLabel;

/// A library item's picture: the poster of a video, the image itself, letterboxed (never
/// cropped) on the media background, as the web's asset cards.
class ItemPicture extends StatelessWidget {
  const ItemPicture({super.key, required this.item, this.fit = BoxFit.contain, this.full = false});

  final VideoItem item;
  final BoxFit fit;

  /// The image at full resolution (Quick Look) rather than its poster.
  final bool full;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final path = item.isImage && full ? item.path : item.posterPath ?? (item.isImage ? item.path : null);
    final placeholder = Center(
      child: Icon(
        item.isImage ? LucideIcons.image : LucideIcons.film,
        size: 32,
        color: c.fgFaint.withValues(alpha: 0.6),
      ),
    );
    return ColoredBox(
      color: c.mediaBg,
      child: path == null || !File(path).existsSync()
          ? placeholder
          : Image.file(File(path), fit: fit, cacheWidth: full ? null : 640, errorBuilder: (_, _, _) => placeholder),
    );
  }
}

/// The facts of an item, as label / value rows (the web's property list).
class ItemFacts extends StatelessWidget {
  const ItemFacts({super.key, required this.item, this.labelWidth = 96});

  final VideoItem item;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final date = MaterialLocalizations.of(context);
    final rows = <(String, String, bool)>[
      if (item.format.isNotEmpty) (l10n.infoFormat, item.format, false),
      if (item.durationSec > 0) (l10n.infoDuration, formatClock(item.durationSec), true),
      if (item.width > 0) (l10n.infoResolution, '${item.width}×${item.height}', true),
      if (item.size > 0) (l10n.infoSize, formatBytes(item.size), true),
      (l10n.infoAdded, date.formatMediumDate(item.addedAt), false),
      if (item.modified != null) (l10n.infoModified, date.formatMediumDate(item.modified!), false),
      if (item.analyzedDepth != null) (l10n.infoScript, depthLabel(context, item.analyzedDepth!), false),
      (l10n.infoPath, item.path, false),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, value, mono) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: labelWidth,
                  child: Text(label, style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint)),
                ),
                Expanded(
                  child: SelectableText(
                    value,
                    style: mono
                        ? MamType.mono(size: MamType.sm, color: c.fg)
                        : theme.textTheme.bodySmall?.copyWith(color: c.fg),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The docked panel beside the library (⌘I): the selected item's picture, its actions
/// and facts.
class ItemPreviewPanel extends StatelessWidget {
  const ItemPreviewPanel({super.key, required this.item, required this.actions, required this.onClose});

  final VideoItem? item;
  final List<Widget> actions;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final v = item;
    return ColoredBox(
      color: c.surface1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.only(left: Gap.md, right: 4),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    v?.name ?? l10n.showPreviewPanel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontSize: 12),
                  ),
                ),
                MamButton.icon(icon: Icons.close_rounded, tooltip: l10n.hidePreviewPanel, onPressed: onClose),
              ],
            ),
          ),
          Expanded(
            child: v == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(Gap.xl),
                      child: Text(
                        l10n.previewNothing,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint),
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(Gap.md),
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(MamRadius.card),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: ItemPicture(item: v),
                        ),
                      ),
                      const SizedBox(height: Gap.md),
                      Wrap(spacing: 6, runSpacing: 6, children: actions),
                      const SizedBox(height: Gap.md),
                      ItemFacts(item: v),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Quick Look (Space): the item over the whole window; ← and → step through [ids], Enter
/// opens it, Space or Esc closes.
Future<void> showQuickLook(
  BuildContext context, {
  required List<String> ids,
  required int start,
  required VideoItem? Function(String id) load,
  required void Function(VideoItem item) onOpen,
}) => Navigator.of(context).push(
  PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.95),
    transitionDuration: MamMotion.fade,
    reverseTransitionDuration: MamMotion.fade,
    pageBuilder: (context, _, _) => _QuickLook(ids: ids, start: start, load: load, onOpen: onOpen),
    transitionsBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  ),
);

class _QuickLook extends StatefulWidget {
  const _QuickLook({required this.ids, required this.start, required this.load, required this.onOpen});

  final List<String> ids;
  final int start;
  final VideoItem? Function(String id) load;
  final void Function(VideoItem item) onOpen;

  @override
  State<_QuickLook> createState() => _QuickLookState();
}

class _QuickLookState extends State<_QuickLook> {
  late int _i = widget.start.clamp(0, widget.ids.length - 1);

  void _step(int d) {
    final next = _i + d;
    if (next >= 0 && next < widget.ids.length) setState(() => _i = next);
  }

  void _open() {
    final v = widget.load(widget.ids[_i]);
    Navigator.pop(context);
    if (v != null) widget.onOpen(v);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final v = widget.load(widget.ids[_i]);
    final white = Theme.of(context).textTheme.titleSmall?.copyWith(color: Colors.white);
    Widget round(IconData icon, String tip, VoidCallback? onTap) => Tooltip(
      message: tip,
      child: Material(
        color: Colors.white.withValues(alpha: onTap == null ? 0.05 : 0.14),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 40,
            child: Icon(icon, color: Colors.white.withValues(alpha: onTap == null ? 0.3 : 1), size: 20),
          ),
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.space): () => Navigator.pop(context),
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.pop(context),
        const SingleActivator(LogicalKeyboardKey.enter): _open,
      },
      child: Focus(
        autofocus: true,
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    const SizedBox(width: Gap.lg),
                    Expanded(
                      child: Text(v?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: white),
                    ),
                    Text('${_i + 1} / ${widget.ids.length}', style: MamType.mono(size: 12, color: Colors.white70)),
                    const SizedBox(width: Gap.md),
                    TextButton(onPressed: v == null ? null : _open, child: Text(l10n.openItem)),
                    IconButton(
                      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                      color: Colors.white,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    const SizedBox(width: Gap.sm),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    const SizedBox(width: Gap.md),
                    round(Icons.chevron_left_rounded, l10n.back, _i > 0 ? () => _step(-1) : null),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(Gap.lg),
                        child: v == null
                            ? const SizedBox.shrink()
                            : GestureDetector(
                                onDoubleTap: _open,
                                child: ItemPicture(item: v, full: true),
                              ),
                      ),
                    ),
                    round(
                      Icons.chevron_right_rounded,
                      l10n.forward,
                      _i < widget.ids.length - 1 ? () => _step(1) : null,
                    ),
                    const SizedBox(width: Gap.md),
                  ],
                ),
              ),
              if (v != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.lg),
                  child: Text(
                    [
                      if (v.format.isNotEmpty) v.format,
                      if (v.durationSec > 0) formatClock(v.durationSec),
                      if (v.width > 0) '${v.width}×${v.height}',
                      if (v.size > 0) formatBytes(v.size),
                    ].join(' · '),
                    style: MamType.mono(size: 12, color: Colors.white60),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
