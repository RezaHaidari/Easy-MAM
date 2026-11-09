import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/entities/activity.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_uploads.dart';
import 'activity_controller.dart';
import '../library/library_controller.dart';

enum NotifyKind { jobs, uploads }

/// One event worth telling (the web's notification centre): an analysis or upload that
/// finished or failed.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.subject,
    required this.event,
    required this.at,
    this.failed = false,
    this.detail,
    this.route,
  });

  final String id;
  final NotifyKind kind;
  final String subject;

  /// What happened: `analysed`, `indexed`, `downloaded`, `uploaded` (or `failed`).
  final String event;
  final DateTime at;
  final bool failed;
  final String? detail;

  /// Where a click leads.
  final String? route;

  String title(BuildContext context) {
    final l10n = context.l10n;
    if (failed) return kind == NotifyKind.uploads ? l10n.notifyUploadFailed(subject) : l10n.notifyFailed(subject);
    return switch (event) {
      'indexed' => l10n.notifyIndexed(subject),
      'downloaded' => l10n.notifyDownloaded(subject),
      'uploaded' => l10n.notifyUploaded(subject),
      _ => l10n.notifyAnalysed(subject),
    };
  }
}

class NotificationsState {
  const NotificationsState({this.items = const [], this.unread = 0});

  /// Newest first (at most 200).
  final List<AppNotification> items;
  final int unread;
}

final notificationsProvider = NotifierProvider<Notifications, NotificationsState>(Notifications.new);

/// Collects the app's events as they happen (what finished before it started is not news).
class Notifications extends Notifier<NotificationsState> {
  final _seen = <String>{};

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
        _add(
          AppNotification(
            id: 'a:${r.id}',
            kind: NotifyKind.jobs,
            subject: _name(r),
            event: event,
            at: r.endedAt ?? DateTime.now(),
            failed: r.status == ActivityStatus.failed,
            detail: r.status == ActivityStatus.failed ? r.errorMessage : r.summary,
            route: Uri(
              path: '/activity',
              queryParameters: {if (r.subjectPath != null) 'video': r.subjectPath},
            ).toString(),
          ),
        );
      }
    });
    ref.listen(cloudUploadsProvider, (_, next) {
      for (final u in next.uploads) {
        final over = u.stage == UploadStage.done || u.stage == UploadStage.failed;
        if (!over || !_seen.add('u:${u.id}')) continue;
        _add(
          AppNotification(
            id: 'u:${u.id}',
            kind: NotifyKind.uploads,
            subject: u.name,
            event: 'uploaded',
            at: DateTime.now(),
            failed: u.stage == UploadStage.failed,
            detail: u.error,
            route: u.assetId != null && u.stage == UploadStage.done ? '/cloud/asset/${u.assetId}' : '/cloud/uploads',
          ),
        );
      }
    });
    return const NotificationsState();
  }

  /// The library's name for what a record worked on (else the file's).
  String _name(ActivityRecord r) {
    final path = r.subjectPath;
    if (path == null) return r.subject;
    return ref.read(libraryProvider).store.byPath(path)?.name ?? r.subject;
  }

  void _add(AppNotification n) =>
      state = NotificationsState(items: [n, ...state.items].take(200).toList(), unread: state.unread + 1);

  void markAllRead() => state = NotificationsState(items: state.items);

  void clear() => state = const NotificationsState();
}

/// The bell of the toolbar: the number of unread events; a click opens the list.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final unread = ref.watch(notificationsProvider.select((s) => s.unread));
    return Builder(
      builder: (anchor) {
        final bell = MamButton.icon(
          icon: LucideIcons.bell,
          tooltip: l10n.notifications,
          onPressed: () => showNotifications(anchor),
        );
        if (unread == 0) return bell;
        return Badge(
          backgroundColor: c.accent,
          offset: const Offset(-2, 2),
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: bell,
        );
      },
    );
  }
}

/// Opens the notification list under [anchor] (a sheet on iPhone).
Future<void> showNotifications(BuildContext anchor) async {
  final container = ProviderScope.containerOf(anchor);
  if (!isDesktopPlatform && MediaQuery.sizeOf(anchor).shortestSide < 600) {
    await showModalBottomSheet<void>(
      context: anchor,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const SizedBox(height: 520, child: _NotificationList()),
    );
  } else {
    final box = anchor.findRenderObject()! as RenderBox;
    final overlay = Overlay.of(anchor).context.findRenderObject()! as RenderBox;
    final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    await showMenu<void>(
      context: anchor,
      position: RelativeRect.fromRect(Rect.fromLTWH(rect.right, rect.bottom + 4, 0, 0), Offset.zero & overlay.size),
      constraints: const BoxConstraints(minWidth: 400, maxWidth: 420),
      items: [const _PanelEntry()],
    );
  }
  container.read(notificationsProvider.notifier).markAllRead();
}

class _PanelEntry extends PopupMenuEntry<void> {
  const _PanelEntry();

  @override
  double get height => 480;

  @override
  bool represents(void value) => false;

  @override
  State<_PanelEntry> createState() => _PanelEntryState();
}

class _PanelEntryState extends State<_PanelEntry> {
  @override
  Widget build(BuildContext context) => const SizedBox(width: 400, height: 480, child: _NotificationList());
}

class _NotificationList extends ConsumerStatefulWidget {
  const _NotificationList();

  @override
  ConsumerState<_NotificationList> createState() => _NotificationListState();
}

class _NotificationListState extends ConsumerState<_NotificationList> {
  NotifyKind? _filter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final theme = Theme.of(context);
    final state = ref.watch(notificationsProvider);
    final items = [
      for (final n in state.items)
        if (_filter == null || n.kind == _filter) n,
    ];
    final time = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.sm, Gap.sm),
          child: Row(
            children: [
              Text(l10n.notifications, style: theme.textTheme.titleSmall),
              const Spacer(),
              MamButton(
                label: l10n.notificationsClear,
                variant: MamButtonVariant.ghost,
                size: MamButtonSize.sm,
                onPressed: state.items.isEmpty ? null : ref.read(notificationsProvider.notifier).clear,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.md),
          child: MamSegmented<NotifyKind?>(
            expand: true,
            segments: [
              MamSegment(value: null, label: l10n.notifyAll),
              MamSegment(value: NotifyKind.jobs, label: l10n.notifyJobs),
              MamSegment(value: NotifyKind.uploads, label: l10n.notifyUploads),
            ],
            selected: _filter,
            onChanged: (f) => setState(() => _filter = f),
          ),
        ),
        const SizedBox(height: Gap.sm),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.xl),
                    child: Text(
                      l10n.notificationsEmpty,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: Gap.sm),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final n = items[i];
                    final unread = state.items.indexOf(n) < state.unread;
                    return ListTile(
                      leading: Icon(
                        n.failed
                            ? Icons.error_outline_rounded
                            : n.kind == NotifyKind.uploads
                            ? Icons.cloud_done_outlined
                            : Icons.auto_awesome_outlined,
                        color: n.failed ? c.danger : c.accent,
                        size: 18,
                      ),
                      title: Text(
                        n.title(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: unread ? FontWeight.w600 : null),
                      ),
                      subtitle: Text(
                        [
                          time.formatTimeOfDay(TimeOfDay.fromDateTime(n.at)),
                          if (n.detail != null && n.detail!.isNotEmpty) n.detail!,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: n.route == null
                          ? null
                          : () {
                              Navigator.of(context).maybePop();
                              GoRouter.of(context).go(n.route!);
                            },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
