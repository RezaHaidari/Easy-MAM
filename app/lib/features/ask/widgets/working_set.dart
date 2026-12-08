import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_favorites.dart';
import '../../cloud/cloud_results.dart';
import '../ask_state.dart';
import '../logic/reply.dart';
import '../logic/run.dart';
import '../logic/session.dart';
import 'ask_kit.dart';
import 'results.dart' show AskThumb;

/// Where the next action's results come from.
enum WorkingFrom { picked, open, results, none }

/// What the next action in Work is for, in the order the action card picks it.
class WorkingSet {
  const WorkingSet(this.hits, this.from);
  final List<AskHit> hits;
  final WorkingFrom from;
}

/// The picked results, else the open one, else the whole last answer (`useWorkingSet`).
WorkingSet workingSetOf(FindSessionState session, List<AskHit> results) {
  final chosen = pickedHits(session.picked);
  if (chosen.isNotEmpty) return WorkingSet(chosen, WorkingFrom.picked);
  if (session.open != null) return WorkingSet([session.open!.hit], WorkingFrom.open);
  if (results.isNotEmpty) return WorkingSet(results, WorkingFrom.results);
  return const WorkingSet([], WorkingFrom.none);
}

typedef _Quick = ({String label, IconData icon, String text});

/// Work: one quiet bar above the message box (`WorkingSetBar`). It says what the next action is
/// for (with a way to drop the picks or close the open one), and offers the usual actions as
/// sentences to finish: nothing runs from here, except Bookmark.
class WorkingSetBar extends ConsumerStatefulWidget {
  const WorkingSetBar({super.key, required this.set, this.about, this.lang});

  final WorkingSet set;
  final String? about;
  final String? lang;

  @override
  ConsumerState<WorkingSetBar> createState() => _WorkingSetBarState();
}

class _WorkingSetBarState extends ConsumerState<WorkingSetBar> {
  var _bookmarking = false;

  @override
  Widget build(BuildContext context) {
    final set = widget.set;
    if (set.from == WorkingFrom.none) return const SizedBox.shrink();
    final c = context.mam;
    final say = sayIn(widget.lang);
    final draft = ref.read(composerDraftProvider.notifier);
    final tr = widget.lang == 'tr';
    final assets = [for (final h in set.hits) h.asset];
    ref.watch(cloudFavoritesProvider);
    final bookmarked = assets.isNotEmpty && assets.every((a) => ref.read(cloudFavoritesProvider.notifier).has(a.id));
    final one = set.hits.length == 1;
    final open = set.from == WorkingFrom.open;
    final timed = set.hits.any((h) => h.asset.kind == CloudMediaKind.video || h.asset.kind == CloudMediaKind.audio);
    final images = set.hits.any((h) => h.asset.kind == CloudMediaKind.image);
    // The words the action reader takes for exactly this set ("these" is the whole answer).
    final these = set.from == WorkingFrom.picked
        ? (tr ? 'seçilenleri' : 'the selected')
        : open || one
        ? (tr ? 'bunu' : 'this')
        : (tr ? 'bunları' : 'these');
    final quick = <_Quick>[
      (label: say('Tag'), icon: LucideIcons.tag, text: tr ? "$these '|' olarak etiketle" : 'tag $these as |'),
      if (timed && open) ...[
        (label: say('Marker'), icon: LucideIcons.flag, text: tr ? 'burayı işaretle: |' : 'mark here as |'),
        (
          label: say('Trim'),
          icon: LucideIcons.brackets,
          text: tr ? 'buradan | kadar kesit ekle' : 'trim from here to |',
        ),
        (label: say('Cut'), icon: LucideIcons.scissors, text: tr ? 'buradan | kadar kes' : 'cut from here to |'),
      ] else if (timed) ...[
        (
          label: say('Marker'),
          icon: LucideIcons.flag,
          text: tr ? "'|' dediği yerleri işaretle" : 'mark where they say |',
        ),
        (label: say('Cut'), icon: LucideIcons.scissors, text: tr ? "'|' dediği yerleri kes" : 'cut where they say |'),
      ],
      (label: say('Move'), icon: LucideIcons.folderInput, text: tr ? '$these | klasörüne taşı' : 'move $these to |'),
      (label: say('Summarise'), icon: LucideIcons.fileText, text: tr ? '$these özetle|' : 'summarise $these|'),
      (
        label: say('Suggest tags'),
        icon: LucideIcons.sparkles,
        text: tr ? '$these için etiket öner|' : 'suggest tags for $these|',
      ),
    ];
    final bookmarkAt = quick.indexWhere((x) => x.label == say('Move'));
    VoidCallback put(String en, String trText) =>
        () => draft.put(tr ? trText : en);
    final more = <MamMenuEntry>[
      MamMenuItem(
        label: say('Copy to a folder'),
        icon: LucideIcons.folderInput,
        onSelect: put('copy $these to |', '$these | klasörüne kopyala'),
      ),
      MamMenuItem(
        label: say('Rename'),
        icon: LucideIcons.textCursorInput,
        onSelect: put('rename $these to |', "$these '|' olarak yeniden adlandır"),
      ),
      MamMenuItem(
        label: say('Set the description'),
        icon: LucideIcons.edit3,
        onSelect: put('set the description of $these to |', "$these açıklamasını '|' yap"),
      ),
      MamMenuItem(
        label: say('Colour label'),
        icon: LucideIcons.palette,
        onSelect: put('label $these |', '$these | renk ver'),
      ),
      MamMenuItem(
        label: say('Rate'),
        icon: LucideIcons.star,
        onSelect: put('rate $these | stars', '$these | yıldız ver'),
      ),
      const MamMenuSeparator(),
      MamMenuItem(
        label: say('Translate the transcript'),
        icon: LucideIcons.languages,
        onSelect: put('translate the transcript of $these to |', '$these transkriptini | çevir'),
      ),
      MamMenuItem(
        label: say('Suggest names'),
        icon: LucideIcons.sparkles,
        onSelect: put('suggest titles for $these', '$these için başlık öner'),
      ),
      MamMenuItem(
        label: say('Write a description'),
        icon: LucideIcons.edit3,
        onSelect: put('write a description for $these', '$these için açıklama yaz'),
      ),
      if (timed) ...[
        MamMenuItem(
          label: say('Mark the chapters'),
          icon: LucideIcons.listTree,
          onSelect: put('mark the chapters of $these', '$these bölümlerini işaretle'),
        ),
        MamMenuItem(
          label: say('Mark the key moments'),
          icon: LucideIcons.flag,
          onSelect: put('mark the key moments of $these', '$these önemli anlarını işaretle'),
        ),
      ],
      const MamMenuSeparator(),
      if (images)
        MamMenuItem(
          label: say('Edit the picture'),
          icon: LucideIcons.crop,
          onSelect: put('edit $these', '$these düzenle'),
        ),
      MamMenuItem(label: say('Download'), icon: LucideIcons.download, onSelect: put('download $these', '$these indir')),
      MamMenuItem(
        label: say('Share'),
        icon: LucideIcons.share2,
        onSelect: put('share ${open || one ? 'it' : 'the first one'}', '$these paylaş'),
      ),
      MamMenuItem(
        label: say('Contact sheet'),
        icon: LucideIcons.layoutGrid,
        onSelect: put('make a contact sheet of $these', '$these kontak baskısı oluştur'),
      ),
      MamMenuItem(
        label: say('Export a list (CSV)'),
        icon: LucideIcons.fileSpreadsheet,
        onSelect: put('export $these as CSV', '$these csv olarak dışa aktar'),
      ),
      MamMenuItem(
        label: say('Make proxies'),
        icon: LucideIcons.cpu,
        onSelect: put('make proxies for $these', '$these proxy oluştur'),
      ),
      const MamMenuSeparator(),
      MamMenuItem(
        label: say('Move to the recycle bin'),
        icon: LucideIcons.trash2,
        danger: true,
        onSelect: put('delete $these', '$these sil'),
      ),
    ];
    final label = set.from == WorkingFrom.picked
        ? say('{{n}} picked', {'n': set.hits.length})
        : open
        ? set.hits.first.asset.name
        : one
        ? say('1 result')
        : say('{{n}} results', {'n': set.hits.length});
    // Labels show from 1280 px when there are more than five actions (`hidden lg:inline`).
    final labels = quick.length <= 5 || MediaQuery.sizeOf(context).width >= 1024;
    Widget action(
      IconData icon,
      String text,
      VoidCallback? onTap, {
      bool on = false,
      Widget? iconWidget,
      String? tooltip,
    }) => AskButton(
      icon: icon,
      iconWidget: iconWidget,
      label: labels ? text : null,
      semanticLabel: text,
      tooltip: tooltip ?? (labels ? null : text),
      variant: AskVariant.ghost,
      height: tw(28),
      width: labels ? null : 28,
      radius: 999,
      fontSize: MamType.xs,
      padding: EdgeInsets.symmetric(horizontal: tw(10)),
      foreground: on ? c.accent : c.fgMuted,
      hoverForeground: on ? c.accent : c.fg,
      onPressed: onTap,
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: usesDesktopSizes ? tw(32) : tw(16)),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: tw(6)),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: tw(4),
              runSpacing: tw(4),
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: tw(36) + (set.hits.take(3).length - 1).clamp(0, 2) * tw(28),
                      height: tw(24),
                      child: Stack(
                        children: [
                          for (final (i, h) in set.hits.take(3).indexed)
                            Positioned(
                              left: i * tw(28),
                              child: Container(
                                width: tw(36),
                                height: tw(24),
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  color: c.mediaBg,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: c.surface0,
                                    width: 2,
                                    strokeAlign: BorderSide.strokeAlignOutside,
                                  ),
                                ),
                                child: AskThumb(asset: h.asset, fit: BoxFit.cover, width: tw(72), iconSize: tw(12)),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(width: tw(8)),
                    Icon(
                      set.from == WorkingFrom.picked ? LucideIcons.checkSquare : LucideIcons.layers,
                      size: tw(14),
                      color: set.from == WorkingFrom.picked ? c.accent : c.fgMuted,
                    ),
                    SizedBox(width: tw(4)),
                    Text(say('Working on'), style: askText(MamType.xs, color: c.fgMuted)),
                    SizedBox(width: tw(4)),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: tw(224)),
                      child: Tooltip(
                        message: label,
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: askText(MamType.xs, weight: FontWeight.w500, color: c.fg),
                        ),
                      ),
                    ),
                    if (set.from == WorkingFrom.results && (widget.about?.isNotEmpty ?? false)) ...[
                      SizedBox(width: tw(4)),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: tw(192)),
                        child: Tooltip(
                          message: widget.about!,
                          child: Text(
                            '· ${widget.about}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: askText(MamType.xs, color: c.fgFaint),
                          ),
                        ),
                      ),
                    ],
                    if (set.from == WorkingFrom.picked || open) ...[
                      SizedBox(width: tw(4)),
                      AskButton(
                        icon: LucideIcons.x,
                        iconSize: tw(12),
                        height: tw(20),
                        radius: 10,
                        variant: AskVariant.ghost,
                        foreground: c.fgFaint,
                        hoverForeground: c.fg,
                        tooltip: set.from == WorkingFrom.picked ? say('Clear the selection') : say('Close'),
                        onPressed: () => set.from == WorkingFrom.picked
                            ? ref.read(findSessionProvider.notifier).clearPicked()
                            : ref.read(findSessionProvider.notifier).close(),
                      ),
                    ],
                  ],
                ),
                Semantics(
                  label: say('Quick actions'),
                  container: true,
                  child: Wrap(
                    spacing: 2,
                    runSpacing: 2,
                    children: [
                      for (final (i, x) in quick.indexed) ...[
                        // Bookmark after the first group (Tag and, for one clip, Marker / Trim / Cut).
                        if (i == bookmarkAt)
                          action(
                            bookmarked ? LucideIcons.bookmarkMinus : LucideIcons.bookmark,
                            bookmarked ? say('Bookmarked') : say('Bookmark'),
                            _bookmarking ? null : () => unawaited(_bookmark(assets, bookmarked)),
                            on: bookmarked,
                            iconWidget: _bookmarking ? Spin(size: tw(14), color: c.fgMuted) : null,
                            tooltip: bookmarked
                                ? say('Remove from bookmarks')
                                : assets.length > 1
                                ? say('Bookmark all {{n}}', {'n': assets.length})
                                : say('Add to bookmarks'),
                          ),
                        action(x.icon, x.label, () => draft.put(x.text)),
                      ],
                      Builder(
                        builder: (anchor) => AskButton(
                          icon: LucideIcons.moreHorizontal,
                          variant: AskVariant.ghost,
                          height: tw(28),
                          width: tw(28),
                          radius: 999,
                          semanticLabel: say('More actions'),
                          onPressed: () => unawaited(showMamMenuAt(anchor, entries: more, alignEnd: true)),
                        ),
                      ),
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

  /// Bookmark needs nothing more, so it acts at once (as in the library).
  Future<void> _bookmark(List<CloudAsset> assets, bool on) async {
    setState(() => _bookmarking = true);
    try {
      await CloudResultActions(context, ref).toggleFavorite(assets);
    } finally {
      if (mounted) setState(() => _bookmarking = false);
    }
  }
}
