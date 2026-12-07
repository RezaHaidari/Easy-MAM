import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/entities/app_settings.dart' show FileLayout;
import '../layout/breakpoints.dart';
import '../ui/ui.dart';

/// Large icons, small icons, a list, a photo wall or a filmstrip (icons only; on phones a
/// menu). [layouts] are the ones the page offers.
class FileLayoutSwitch extends StatelessWidget {
  const FileLayoutSwitch({super.key, required this.layout, required this.onChanged, this.layouts = basic});

  final FileLayout layout;
  final ValueChanged<FileLayout> onChanged;
  final List<FileLayout> layouts;

  /// What every file view has.
  static const basic = [FileLayout.large, FileLayout.small, FileLayout.list];

  /// The library's views (the web's grid, photo wall, list and filmstrip).
  static const all = [FileLayout.large, FileLayout.small, FileLayout.wall, FileLayout.list, FileLayout.filmstrip];

  static IconData iconOf(FileLayout l) => switch (l) {
    FileLayout.large => LucideIcons.layoutGrid,
    FileLayout.small => LucideIcons.grid,
    FileLayout.list => LucideIcons.list,
    FileLayout.wall => LucideIcons.layoutDashboard,
    FileLayout.filmstrip => LucideIcons.galleryVertical,
  };

  static String labelOf(BuildContext context, FileLayout l) => switch (l) {
    FileLayout.large => context.l10n.layoutLarge,
    FileLayout.small => context.l10n.layoutSmall,
    FileLayout.list => context.l10n.layoutList,
    FileLayout.wall => context.l10n.layoutWall,
    FileLayout.filmstrip => context.l10n.layoutFilmstrip,
  };

  @override
  Widget build(BuildContext context) {
    if (WindowSize.of(context).isCompact) {
      return MamMenuButton<FileLayout>(
        tooltip: context.l10n.layoutTooltip,
        icon: Icon(iconOf(layout)),
        onSelected: onChanged,
        itemBuilder: (context) => [
          for (final l in layouts)
            NativeMenuItem(value: l, checked: l == layout, icon: iconOf(l), label: labelOf(context, l)),
        ],
      );
    }
    return MamSegmented<FileLayout>(
      segments: [for (final l in layouts) MamSegment(value: l, icon: iconOf(l), tooltip: labelOf(context, l))],
      selected: layout,
      onChanged: onChanged,
    );
  }
}

/// Grid measures for each layout: how many columns a width holds and how tall a tile is.
class FileGridMetrics {
  FileGridMetrics(this.layout, double width, {required bool compact, bool panel = false, double largeInfo = assetCardInfo})
    : spacing = layout == FileLayout.small ? Gap.sm : (compact ? Gap.md : Gap.lg) {
    final minTile = switch (layout) {
      FileLayout.large || FileLayout.wall => panel ? 124.0 : (compact ? 150.0 : 228.0),
      FileLayout.small => panel ? 78.0 : (compact ? 96.0 : 128.0),
      FileLayout.list || FileLayout.filmstrip => width,
    };
    columns = ((width + spacing) / (minTile + spacing)).floor().clamp(1, 12);
    tileWidth = (width - (columns - 1) * spacing) / columns;
    extent = switch (layout) {
      FileLayout.large || FileLayout.wall => tileWidth * 9 / 16 + largeInfo,
      FileLayout.small => tileWidth + 40,
      // (Phones: the status goes under the details.)
      FileLayout.list => compact ? 84 : listRowHeight,
      FileLayout.filmstrip => 128,
    };
  }

  /// The height under the picture of an asset card (its label and border).
  static const assetCardInfo = 56.0;

  final FileLayout layout;
  final double spacing;
  late final int columns;
  late final double tileWidth;
  late final double extent;

  static const listRowHeight = 64.0;

  SliverGridDelegate get delegate => SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    mainAxisSpacing: layout == FileLayout.list ? 0 : spacing,
    crossAxisSpacing: spacing,
    mainAxisExtent: extent,
  );
}

/// One file as a small icon or a list row (the large layout is each kind's own card):
/// thumbnail with its badges, name, details and status, and the "…" menu in the list.
class CompactFileTile extends StatelessWidget {
  const CompactFileTile({
    super.key,
    required this.layout,
    required this.thumbnail,
    required this.title,
    required this.onOpen,
    this.details,
    this.status,
    this.badge,
    this.flags,
    this.format,
    this.corner,
    this.progress,
    this.active = false,
    this.menu,
  });

  final FileLayout layout;
  final Widget thumbnail;
  final String title;
  final VoidCallback onOpen;

  /// Kind, length, size, date … (list; small icons show it under the name).
  final String? details;

  /// The file's state (pills), in the list.
  final Widget? status;

  /// Top right of the thumbnail (the cloud badge).
  final Widget? badge;

  /// Top left: the file's T/P/D letters.
  final List<FileFlag>? flags;

  /// Bottom left: the format (MP4, JPG …).
  final String? format;

  /// Bottom right of the thumbnail (length, kind).
  final Widget? corner;

  /// The bar of the file being worked on (null: none; NaN: unknown how far).
  final double? progress;
  final bool active;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget thumb({required double radius}) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: scheme.surfaceContainerHigh, child: thumbnail),
          if (badge != null) Positioned(top: 4, right: 4, child: badge!),
          if (flags != null && flags!.isNotEmpty)
            Positioned(
              top: 4,
              left: 4,
              child: FileFlags(flags: flags!, size: layout == FileLayout.list ? 13 : 15),
            ),
          if (format != null && layout == FileLayout.small)
            Positioned(bottom: 4, left: 4, child: ThumbLabel(text: format)),
          if (corner != null) Positioned(bottom: 4, right: 4, child: corner!),
          if (progress != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: LinearProgressIndicator(value: progress!.isNaN ? null : progress, minHeight: 3),
            ),
        ],
      ),
    );

    if (layout == FileLayout.small) {
      return Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: thumb(radius: 8)),
                const SizedBox(height: 4),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (details != null)
                  Text(
                    details!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final wide = !WindowSize.of(context).isCompact;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
          ),
          padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 6),
          child: Row(
            children: [
              SizedBox(width: 92, height: 52, child: thumb(radius: 6)),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (details != null)
                      Text(
                        details!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    // Phones: the status under the details (no room beside them).
                    if (!wide && status != null) ...[const SizedBox(height: 2), status!],
                  ],
                ),
              ),
              if (wide && status != null) ...[
                const SizedBox(width: Gap.md),
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 280), child: status!),
              ],
              ?menu,
            ],
          ),
        ),
      ),
    );
  }
}

/// A folder as a small icon or a list row.
class CompactFolderTile extends StatelessWidget {
  const CompactFolderTile({
    super.key,
    required this.layout,
    required this.name,
    required this.onOpen,
    this.details,
    this.icon = Icons.folder_rounded,
    this.trailing,
  });

  final FileLayout layout;
  final String name;
  final String? details;
  final IconData icon;
  final VoidCallback onOpen;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (layout == FileLayout.small) {
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            children: [
              Expanded(
                child: FittedBox(child: Icon(icon, color: scheme.primary)),
              ),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (details != null)
                Text(
                  details!,
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      );
    }
    return InkWell(
      onTap: onOpen,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
        ),
        padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 6),
        child: Row(
          children: [
            SizedBox(width: 92, height: 52, child: Icon(icon, size: 36, color: scheme.primary)),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (details != null)
                    Text(details!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            ?trailing,
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// Badge laid over a thumbnail corner (length, size, kind).
class ThumbLabel extends StatelessWidget {
  const ThumbLabel({super.key, this.text, this.icon});
  final String? text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(4)),
    child: text != null
        ? Text(
            text!,
            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
          )
        : Icon(icon, size: 12, color: Colors.white),
  );
}

/// One state of a file shown as a letter: T thumbnail, P proxy, D described.
class FileFlag {
  const FileFlag(this.letter, {required this.ok, required this.tooltip});
  final String letter;
  final bool ok;
  final String tooltip;
}

/// Small letters over a thumbnail's top-left corner, green when that part is ready and
/// red when it is not; each explains itself on hover (or touch and hold).
class FileFlags extends StatelessWidget {
  const FileFlags({super.key, required this.flags, this.size = 16});

  final List<FileFlag> flags;
  final double size;

  static const ready = StatusPalette.success;
  static const missing = StatusPalette.error;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, f) in flags.indexed) ...[
        if (i > 0) const SizedBox(width: 3),
        Tooltip(
          message: f.tooltip,
          waitDuration: const Duration(milliseconds: 300),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (f.ok ? ready : missing).withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 0.8),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 2)],
            ),
            child: Text(
              f.letter,
              style: TextStyle(color: Colors.white, fontSize: size * 0.62, fontWeight: FontWeight.w800, height: 1),
            ),
          ),
        ),
      ],
    ],
  );
}

/// The star of a favourite, as a media chip over a thumbnail.
class FavoriteStar extends StatelessWidget {
  const FavoriteStar({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.78),
      borderRadius: BorderRadius.circular(MamRadius.mediaChip),
    ),
    child: Icon(Icons.star_rounded, size: 13, color: context.mam.warn),
  );
}
