import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/ui/lucide_icons.dart';
import '../cloud_folder_follow.dart';

/// Opens what is new in a followed folder (Browse, newest first) and counts it as seen.
void _openNew(BuildContext context, WidgetRef ref, FollowedFolder f) {
  final href = whatsNewHref(f);
  ref.read(followsProvider.notifier).markSeen(f.id);
  context.go(href);
}

/// How many followed folders have something new (for the bell's badge).
final newFolderCountProvider = Provider<int>((ref) => ref.watch(whatsNewProvider).value?.length ?? 0);

/// "What's new" at the top of the notification panel; nothing when no followed folder has news
/// (`follow/whats-new.tsx` WhatsNewList).
class WhatsNewList extends ConsumerWidget {
  const WhatsNewList({super.key, this.onNavigate});

  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(whatsNewProvider).value ?? const [];
    if (news.isEmpty) return const SizedBox.shrink();
    final c = context.mam;
    final l10n = context.l10n;
    return Semantics(
      container: true,
      label: l10n.browseWhatsNewInFolders,
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
              ),
              child: Text(l10n.browseWhatsNew, style: MamType.label(context)),
            ),
            for (final n in news)
              InkWell(
                onTap: () {
                  _openNew(context, ref, n.folder);
                  onNavigate?.call();
                },
                hoverColor: c.surface3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Icon(LucideIcons.folder, size: 16, color: c.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          n.folder.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.sm, color: c.fg),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          l10n.browseNNew(MaterialLocalizations.of(context).formatDecimal(n.count)),
                          style: TextStyle(fontSize: MamType.xs2, fontWeight: FontWeight.w600, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A slim band on the start page; hidden when there is nothing new (WhatsNewBand).
class WhatsNewBand extends ConsumerWidget {
  const WhatsNewBand({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(whatsNewProvider).value ?? const [];
    if (news.isEmpty) return const SizedBox.shrink();
    final c = context.mam;
    final l10n = context.l10n;
    return Semantics(
      container: true,
      label: l10n.browseWhatsNewInFolders,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(LucideIcons.bellRing, size: 16, color: c.accent),
          Text(l10n.browseNewSinceYouLastLooked, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
          for (final n in news)
            _Pill(
              name: n.folder.name,
              count: MaterialLocalizations.of(context).formatDecimal(n.count),
              onTap: () => _openNew(context, ref, n.folder),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatefulWidget {
  const _Pill({required this.name, required this.count, required this.onTap});
  final String name;
  final String count;
  final VoidCallback onTap;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  var _hover = false;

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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _hover ? c.accent : c.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.folder, size: 14, color: c.accent),
              const SizedBox(width: 6),
              Text(widget.name, style: TextStyle(fontSize: MamType.sm, color: c.fg)),
              const SizedBox(width: 6),
              Text(
                widget.count,
                style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
