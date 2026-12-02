import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/entities/activity.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_uploads.dart';
import 'activity_controller.dart';
import 'follows.dart';
import '../library/library_controller.dart';

/// What a notice is about: the tabs of the notification centre.
enum NoticeKind { job, upload, asset, system }

/// How it went: the icon and its colour.
enum NoticeLevel { success, error, warning, info }

/// One event worth keeping after its moment (the web's notification centre,
/// `lib/notifications.ts`): a job that finished or failed, uploads, asset changes.
class Notice {
  const Notice({
    required this.id,
    required this.kind,
    required this.level,
    required this.title,
    required this.at,
    this.detail,
    this.route,
    this.read = false,
  });

  final String id;
  final NoticeKind kind;
  final NoticeLevel level;

  /// In the language shown (worked out when it is drawn).
  final String Function(AppLocalizations l10n) title;
  final DateTime at;
  final String? detail;

  /// Where a click leads.
  final String? route;
  final bool read;

  Notice copyWith({bool? read}) => Notice(
    id: id,
    kind: kind,
    level: level,
    title: title,
    at: at,
    detail: detail,
    route: route,
    read: read ?? this.read,
  );
}

class NotificationsState {
  const NotificationsState({this.items = const []});

  /// Newest first (at most 200).
  final List<Notice> items;

  int get unread => items.where((n) => !n.read).length;
  int unreadOf(NoticeKind kind) => items.where((n) => n.kind == kind && !n.read).length;
}

final notificationsProvider = NotifierProvider<Notifications, NotificationsState>(Notifications.new);

/// Collects the app's events as they happen (what finished before it started is not news):
/// analyses and other tasks on this device, and uploads, reported as one notice per batch
/// (the files finished since the queue was last idle), as the web does.
class Notifications extends Notifier<NotificationsState> {
  final _seen = <String>{};
  var _next = 0;
  final _done = <CloudUpload>[];
  final _failed = <CloudUpload>[];

  @override
  NotificationsState build() {
    for (final r in ref.read(activityProvider).records) {
      if (!r.isRunning) _seen.add('a:${r.id}');
    }
    for (final u in ref.read(cloudUploadsProvider).uploads) {
      if (u.finished || u.stage == UploadStage.failed) _seen.add('u:${u.id}');
    }
    ref.listen(activityProvider, (_, next) {
      for (final r in next.records) {
        if (r.isRunning || !_seen.add('a:${r.id}')) continue;
        final event = switch (r.kind) {
          ActivityKind.analyze || ActivityKind.image => 'analysed',
          ActivityKind.indexing => 'indexed',
          ActivityKind.download => 'downloaded',
          _ => null,
        };
        if (event == null || r.status == ActivityStatus.cancelled) continue;
        final failed = r.status == ActivityStatus.failed;
        final name = _name(r);
        push(
          kind: NoticeKind.job,
          level: failed ? NoticeLevel.error : NoticeLevel.success,
          title: (l10n) => failed
              ? l10n.notifyFailed(name)
              : switch (event) {
                  'indexed' => l10n.notifyIndexed(name),
                  'downloaded' => l10n.notifyDownloaded(name),
                  _ => l10n.notifyAnalysed(name),
                },
          at: r.endedAt,
          detail: failed ? r.errorMessage : r.summary,
          route: Uri(
            path: '/activity',
            queryParameters: {if (r.subjectPath != null) 'video': r.subjectPath},
          ).toString(),
        );
      }
    });
    ref.listen(cloudUploadsProvider, (_, next) {
      for (final u in next.uploads) {
        final over = u.stage == UploadStage.done || u.stage == UploadStage.failed;
        if (!over || !_seen.add('u:${u.id}')) continue;
        (u.stage == UploadStage.done ? _done : _failed).add(u);
      }
      if (next.activeCount == 0) _reportUploads();
    });
    return const NotificationsState();
  }

  void _reportUploads() {
    if (_done.isNotEmpty) {
      final done = [..._done];
      final folders = {for (final u in done) u.binName};
      String names(List<CloudUpload> list) =>
          list.take(3).map((u) => u.name).join(', ') + (list.length > 3 ? ' +${list.length - 3}' : '');
      push(
        kind: NoticeKind.upload,
        level: NoticeLevel.success,
        title: (l10n) => folders.length == 1
            ? l10n.notifyUploadedTo(done.length, folders.first)
            : l10n.notifyUploadedFiles(done.length),
        detail: names(done),
        route: done.length == 1 && done.first.assetId != null ? '/asset?id=${done.first.assetId}' : '/uploads',
      );
    }
    if (_failed.isNotEmpty) {
      final failed = [..._failed];
      push(
        kind: NoticeKind.upload,
        level: NoticeLevel.error,
        title: (l10n) => l10n.notifyUploadsFailed(failed.length),
        detail: failed.take(3).map((u) => '${u.name}: ${u.error ?? ''}').join(' · '),
        route: '/uploads',
      );
    }
    _done.clear();
    _failed.clear();
  }

  /// The library's name for what a record worked on (else the file's).
  String _name(ActivityRecord r) {
    final path = r.subjectPath;
    if (path == null) return r.subject;
    return ref.read(libraryProvider).store.byPath(path)?.name ?? r.subject;
  }

  /// Adds a notice (the newest first).
  void push({
    required NoticeKind kind,
    required NoticeLevel level,
    required String Function(AppLocalizations l10n) title,
    DateTime? at,
    String? detail,
    String? route,
  }) {
    final n = Notice(
      id: 'n${_next++}',
      kind: kind,
      level: level,
      title: title,
      at: at ?? DateTime.now(),
      detail: detail == null || detail.trim().isEmpty ? null : detail,
      route: route,
    );
    state = NotificationsState(items: [n, ...state.items].take(200).toList());
  }

  /// Marks [ids] (or all) as read.
  void markRead([Iterable<String>? ids]) {
    final only = ids?.toSet();
    if (!state.items.any((n) => !n.read && (only == null || only.contains(n.id)))) return;
    state = NotificationsState(
      items: [for (final n in state.items) only == null || only.contains(n.id) ? n.copyWith(read: true) : n],
    );
  }

  void remove(String id) => state = NotificationsState(
    items: [
      for (final n in state.items)
        if (n.id != id) n,
    ],
  );

  /// Clears the notices of [kind] (or all).
  void clear([NoticeKind? kind]) => state = NotificationsState(
    items: kind == null
        ? const []
        : [
            for (final n in state.items)
              if (n.kind != kind) n,
          ],
  );
}

/// The bell of the toolbar (the web's `NotificationCentre`): the unread count in an accent
/// capsule; a click opens the notices under it (a sheet on iPhone).
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    // Followed folders with new files count as unread too.
    final unread = ref.watch(notificationsProvider.select((s) => s.unread)) + ref.watch(newFolderCountProvider);
    return Builder(
      builder: (anchor) => Stack(
        clipBehavior: Clip.none,
        children: [
          SizedBox.square(
            dimension: isDesktopPlatform ? 32 : 40,
            child: MamButton.icon(
              icon: LucideIcons.bell,
              variant: MamButtonVariant.ghost,
              tooltip: unread > 0 ? l10n.notificationsUnread(unread) : l10n.notifications,
              onPressed: () => showNotifications(anchor),
            ),
          ),
          if (unread > 0)
            Positioned(
              top: -2,
              right: -2,
              child: IgnorePointer(
                child: Container(
                  height: 16,
                  constraints: const BoxConstraints(minWidth: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(MamRadius.capsule)),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    style: MamType.mono(size: 10, color: Colors.white, weight: FontWeight.w600).copyWith(height: 1),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens the notification centre under [anchor]; everything seen counts as read once it
/// closes.
Future<void> showNotifications(BuildContext anchor) async {
  final container = ProviderScope.containerOf(anchor);
  final size = MediaQuery.sizeOf(anchor);
  await showMamPopover<void>(
    anchor,
    // The web's `w-[min(420px,calc(100vw-16px))]`.
    width: size.width - 16 < 420 ? size.width - 16 : 420,
    maxHeight: (size.height - 80).clamp(0, 560),
    // The web keeps the bell's popover on phones too.
    sheetOnPhones: false,
    builder: (_) => const NotificationPanel(),
  );
  container.read(notificationsProvider.notifier).markRead();
}

/// The followed folders with new files, shown between the header and the filters (the web's
/// `WhatsNewList`, made by the start page's workstream); [onNavigate] closes the panel.
Widget Function(BuildContext context, VoidCallback onNavigate)? whatsNewListBuilder;

/// The notices: a header (Mark all as read, Clear), the kinds with their unread counts, and
/// the notices by day.
class NotificationPanel extends ConsumerStatefulWidget {
  const NotificationPanel({super.key});

  @override
  ConsumerState<NotificationPanel> createState() => _NotificationPanelState();
}

class _NotificationPanelState extends ConsumerState<NotificationPanel> {
  NoticeKind? _filter;

  /// Day headings: Today, Yesterday, then the date ("Mon, 3 Nov").
  static String _day(BuildContext context, DateTime at) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(at.year, at.month, at.day)).inDays;
    if (days == 0) return l10n.activityGroupToday;
    if (days == 1) return l10n.activityGroupYesterday;
    return DateFormat.MMMEd(Localizations.localeOf(context).toLanguageTag()).format(at);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final state = ref.watch(notificationsProvider);
    final notices = ref.read(notificationsProvider.notifier);
    final shown = [
      for (final n in state.items)
        if (_filter == null || n.kind == _filter) n,
    ];
    String tab(String label, NoticeKind kind) {
      final n = state.unreadOf(kind);
      return n > 0 ? '$label · $n' : label;
    }

    final groups = <(String, List<Notice>)>[];
    for (final n in shown) {
      final day = _day(context, n.at);
      if (groups.isNotEmpty && groups.last.$1 == day) {
        groups.last.$2.add(n);
      } else {
        groups.add((day, [n]));
      }
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 40,
          padding: const EdgeInsets.only(left: 12, right: 8),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Text(
                l10n.notifications,
                style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
              ),
              const Spacer(),
              SizedBox.square(
                dimension: 28,
                child: MamButton.icon(
                  icon: LucideIcons.checkCheck,
                  variant: MamButtonVariant.ghost,
                  size: MamButtonSize.sm,
                  tooltip: l10n.notificationsMarkRead,
                  onPressed: state.unread > 0 ? notices.markRead : null,
                ),
              ),
              const SizedBox(width: 8),
              MamButton(
                label: _filter == null ? l10n.notifyClearAll : l10n.notifyClearThese,
                variant: MamButtonVariant.ghost,
                size: MamButtonSize.sm,
                onPressed: shown.isEmpty ? null : () => notices.clear(_filter),
              ),
            ],
          ),
        ),
        ?whatsNewListBuilder?.call(context, () => Navigator.of(context).maybePop()),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: MamSegmented<NoticeKind?>(
                dense: true,
                segments: [
                  MamSegment(value: null, label: l10n.notifyAll),
                  MamSegment(value: NoticeKind.job, label: tab(l10n.notifyJobs, NoticeKind.job)),
                  MamSegment(value: NoticeKind.upload, label: tab(l10n.notifyUploads, NoticeKind.upload)),
                  MamSegment(value: NoticeKind.asset, label: tab(l10n.notifyAssets, NoticeKind.asset)),
                  MamSegment(value: NoticeKind.system, label: tab(l10n.notifySystem, NoticeKind.system)),
                ],
                selected: _filter,
                onChanged: (f) => setState(() => _filter = f),
              ),
            ),
          ),
        ),
        Flexible(
          child: shown.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.bellOff, size: 24, color: c.fgFaint),
                      const SizedBox(height: 8),
                      Text(
                        l10n.notificationsNone,
                        style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.notificationsNoneText,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ],
                  ),
                )
              : CustomScrollView(
                  shrinkWrap: true,
                  slivers: [
                    for (final (day, items) in groups)
                      SliverMainAxisGroup(
                        slivers: [
                          PinnedHeaderSliver(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: c.surface2,
                                border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
                              ),
                              child: Text(day, style: MamType.label(context)),
                            ),
                          ),
                          SliverList.list(
                            children: [
                              for (final n in items)
                                _NoticeRow(
                                  key: ValueKey(n.id),
                                  notice: n,
                                  onOpen: () {
                                    notices.markRead([n.id]);
                                    final route = n.route;
                                    if (route == null) return;
                                    final router = GoRouter.of(context);
                                    Navigator.of(context).maybePop();
                                    router.go(route);
                                  },
                                  onDismiss: () => notices.remove(n.id),
                                ),
                            ],
                          ),
                        ],
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _NoticeRow extends StatefulWidget {
  const _NoticeRow({super.key, required this.notice, required this.onOpen, required this.onDismiss});

  final Notice notice;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  State<_NoticeRow> createState() => _NoticeRowState();
}

class _NoticeRowState extends State<_NoticeRow> {
  bool _hover = false;

  /// "12s ago", "5m ago", "3h ago", "2d ago" (the web's `relativeAge`).
  static String _age(DateTime at) {
    final s = DateTime.now().difference(at).inSeconds.clamp(0, 1 << 31);
    if (s < 60) return '${s}s ago';
    if (s < 3600) return '${s ~/ 60}m ago';
    if (s < 86400) return '${s ~/ 3600}h ago';
    return '${s ~/ 86400}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final n = widget.notice;
    final (icon, color) = switch (n.level) {
      NoticeLevel.success => (LucideIcons.checkCircle2, c.ready),
      NoticeLevel.error => (LucideIcons.alertCircle, c.danger),
      NoticeLevel.warning => (LucideIcons.alertTriangle, c.cued),
      NoticeLevel.info => (LucideIcons.info, c.info),
    };
    final kindIcon = switch (n.kind) {
      NoticeKind.job => LucideIcons.cog,
      NoticeKind.upload => LucideIcons.upload,
      NoticeKind.asset => LucideIcons.fileStack,
      NoticeKind.system => LucideIcons.info,
    };
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onOpen,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _hover
                    ? c.surface4
                    : n.read
                    ? null
                    : c.hit.withValues(alpha: 0.4),
                border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(icon, size: 16, color: color),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          n.title(l10n),
                          style: TextStyle(
                            fontSize: MamType.sm,
                            height: 1.375,
                            color: c.fg,
                            fontWeight: n.read ? FontWeight.w400 : FontWeight.w500,
                          ),
                        ),
                        if (n.detail != null)
                          Text(
                            n.detail!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                          ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(kindIcon, size: 12, color: c.fgFaint),
                            const SizedBox(width: 4),
                            Tooltip(
                              message: DateFormat.yMd().add_jms().format(n.at),
                              child: Text(
                                _age(n.at),
                                style: TextStyle(fontSize: MamType.xs2, color: c.fgFaint),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!n.read)
                    Semantics(
                      label: l10n.notificationUnread,
                      child: Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(top: 6, left: 10),
                        decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_hover || !isDesktopPlatform)
            Positioned(
              right: 6,
              bottom: 6,
              child: SizedBox.square(
                dimension: 24,
                child: MamButton.icon(
                  icon: LucideIcons.x,
                  variant: MamButtonVariant.ghost,
                  size: MamButtonSize.xs,
                  tooltip: l10n.notificationDismiss,
                  onPressed: widget.onDismiss,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
