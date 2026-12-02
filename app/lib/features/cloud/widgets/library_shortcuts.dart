import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_folders.dart';
import '../../../shared/ui/lucide_icons.dart';
import '../../../shared/ui/results/workspace.dart';
import '../cloud_account.dart';
import '../cloud_favorites.dart';
import '../cloud_library.dart' show pinnedFolders;
import '../search/search_query.dart';

/// How many bookmarks there are. Servers without the bookmarks API (and this app until the
/// server's list is read here) keep them on this device: starred assets and the folders
/// pinned to the start page, as the web's `localBookmarks`.
// TODO(ws6): the server's total from `UserFavorite/GetAll` (cloud_api_favorites.dart).
final bookmarkCountProvider = Provider<int>(
  (ref) => ref.watch(cloudFavoritesProvider).length + pinnedFolders(ref.watch(workspaceProvider)).length,
);

/// What came in today: Browse filtered to today, newest first.
const todaySearch = SearchState(created: 'today', sort: SortKey.newest);

/// How many assets were created today (the web's `useSearchCount({ created: "today" })`).
final todayCountProvider = FutureProvider<int>((ref) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  if (!ref.read(cloudAccountProvider).signedIn) return 0;
  return ref.read(cloudApiProvider).searchCount(structuredBody(todaySearch));
});

/// Rows above the folder tree: the user's bookmarks, and what came in today
/// (`library/library-shortcuts.tsx`).
class LibraryShortcuts extends ConsumerWidget {
  const LibraryShortcuts({super.key, this.onNavigate});

  /// After a row was followed (closes the sheet the tree is in).
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    return Semantics(
      container: true,
      label: l10n.browseShortcuts,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Row(
              icon: Icon(LucideIcons.bookmark, size: 16, color: c.accent),
              label: l10n.browseBookmarks,
              count: ref.watch(bookmarkCountProvider),
              onTap: () {
                onNavigate?.call();
                context.go('/saved');
              },
            ),
            _Row(
              icon: Icon(LucideIcons.calendarClock, size: 16, color: c.fgMuted),
              label: l10n.browseToday,
              count: ref.watch(todayCountProvider).value ?? 0,
              onTap: () {
                onNavigate?.call();
                context.go('/search?${todaySearch.serialize()}');
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Laid out like a tree row: the icon in the chevron's place, the count at the end (none at 0).
class _Row extends StatefulWidget {
  const _Row({required this.icon, required this.label, required this.count, required this.onTap});

  final Widget icon;
  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      link: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            height: 28,
            padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
            decoration: BoxDecoration(
              color: _hover ? c.surface4 : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              children: [
                SizedBox.square(dimension: 20, child: Center(child: widget.icon)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, color: _hover ? c.fg : c.fgMuted),
                  ),
                ),
                if (widget.count > 0) ...[
                  const Spacer(),
                  Text(
                    MaterialLocalizations.of(context).formatDecimal(widget.count),
                    style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
