import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../library/library_controller.dart';
import '../../settings/settings_controller.dart';
import '../cloud_account.dart';
import '../cloud_uploads.dart';

/// A cloud file's thumbnail (through the server, with the account's token).
class CloudThumbnail extends ConsumerWidget {
  const CloudThumbnail({super.key, required this.asset, this.fit = BoxFit.cover, this.width = 480});

  final CloudAsset asset;
  final BoxFit fit;
  final int width;

  static IconData iconFor(CloudMediaKind kind) => switch (kind) {
    CloudMediaKind.video => Icons.movie_outlined,
    CloudMediaKind.image => Icons.image_outlined,
    CloudMediaKind.audio => Icons.graphic_eq_rounded,
    CloudMediaKind.other => Icons.insert_drive_file_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHigh,
      child: Center(
        child: asset.ready
            ? Icon(iconFor(asset.kind), size: 32, color: scheme.onSurfaceVariant.withValues(alpha: 0.5))
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(height: Gap.sm),
                  Text(context.l10n.cloudProcessing, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                ],
              ),
      ),
    );
    final raw = asset.isImage ? asset.proxyUrl ?? asset.thumbnailUrl : asset.thumbnailUrl;
    if (raw == null || !asset.ready) return placeholder;
    final client = ref.watch(cloudClientProvider);
    final url = client.absolute(raw);
    return Image.network(
      url,
      headers: client.mediaHeaders(url),
      fit: fit,
      cacheWidth: width,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => placeholder,
      loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
    );
  }
}

/// On a library card: the file is in the cloud (or on its way there).
class CloudBadge extends ConsumerWidget {
  const CloudBadge({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final upload = ref.watch(cloudUploadsProvider.select((s) => s.byItem(itemId)));
    final link = ref.watch(libraryProvider.select((s) => (s.store.versionOf(itemId), s.store.cloudLink(itemId)))).$2;
    final server = ref.watch(cloudClientProvider.select((c) => c.server));
    final active = upload != null && !upload.finished && upload.stage != UploadStage.failed;
    final failed = upload?.stage == UploadStage.failed;
    if (!active && !failed && (link == null || link.server != server)) return const SizedBox.shrink();
    final (icon, tip) = active
        ? (
            Icons.cloud_upload_outlined,
            upload.stage == UploadStage.checking
                ? l10n.cloudBadgeChecking
                : l10n.cloudBadgeUploading(formatPercent(upload.fraction)),
          )
        : failed
        ? (Icons.cloud_off_outlined, l10n.cloudBadgeFailed)
        : (Icons.cloud_done_rounded, l10n.cloudBadgeUploaded);
    return Tooltip(
      message: tip,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(6)),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: 16, color: failed ? StatusPalette.error : Colors.white),
            if (active && upload.stage == UploadStage.sending)
              SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  value: upload.fraction,
                  strokeWidth: 1.5,
                  color: Colors.white,
                  backgroundColor: Colors.white24,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// While files go to the cloud: how far along they are, opening the uploads page.
class UploadProgressChip extends ConsumerWidget {
  const UploadProgressChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(cloudUploadsProvider);
    final active = state.activeCount;
    final failed = state.failedCount;
    if (active == 0 && failed == 0) return const SizedBox.shrink();
    final (sent, size) = state.totals;
    final fraction = size == 0 ? null : sent / size;
    return ActionChip(
      avatar: active > 0
          ? SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, value: fraction))
          : Icon(Icons.error_outline, size: 18, color: Theme.of(context).colorScheme.error),
      label: Text(active > 0 ? l10n.uploadsActive(active, formatPercent(fraction ?? 0)) : l10n.uploadsFailed(failed)),
      onPressed: () => context.push('/cloud/uploads'),
    );
  }
}

/// Asks where uploads go: a cloud folder (the default one first). Null when dismissed.
Future<(int, String)?> pickCloudFolder(BuildContext context, WidgetRef ref, {String? title, String? confirmLabel}) =>
    chooseCloudFolder(context, title: title, confirmLabel: confirmLabel);

/// [pickCloudFolder] where no [WidgetRef] is at hand.
Future<(int, String)?> chooseCloudFolder(BuildContext context, {String? title, String? confirmLabel}) =>
    showDialog<(int, String)>(
      context: context,
      builder: (_) => _FolderPicker(title: title, confirmLabel: confirmLabel),
    );

class _FolderPicker extends ConsumerStatefulWidget {
  const _FolderPicker({this.title, this.confirmLabel});
  final String? title;

  /// The button that picks the open folder ("Upload here" when null).
  final String? confirmLabel;

  @override
  ConsumerState<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends ConsumerState<_FolderPicker> {
  final _path = <CloudBin>[];
  List<CloudBin>? _bins;
  String? _error;
  var _busy = false;

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _bins = null;
      _error = null;
    });
    try {
      final bins = await _api.bins(parent: _path.lastOrNull?.id);
      bins.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      if (mounted) setState(() => _bins = bins);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _useDefault() async {
    setState(() => _busy = true);
    try {
      final destination = await ref.read(cloudUploadsProvider.notifier).defaultDestination();
      if (mounted) Navigator.pop(context, destination);
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final current = _path.lastOrNull;
    return AlertDialog(
      title: Text(widget.title ?? l10n.cloudUploadTo),
      content: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (current == null)
              ListTile(
                leading: const Icon(Icons.auto_awesome_rounded),
                title: Text(ref.watch(settingsProvider.select((s) => s.cloudUploadFolder))),
                subtitle: Text(l10n.cloudDefaultFolderHint),
                onTap: _busy ? null : _useDefault,
              )
            else
              ListTile(
                leading: const Icon(Icons.arrow_back_rounded),
                title: Text(current.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () {
                  _path.removeLast();
                  _load();
                },
              ),
            const Divider(height: 1),
            Expanded(
              child: _error != null
                  ? Center(
                      child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                    )
                  : _bins == null
                  ? const Center(child: CircularProgressIndicator())
                  : _bins!.isEmpty
                  ? Center(
                      child: Text(l10n.cloudNoFolders, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                    )
                  : ListView(
                      children: [
                        for (final b in _bins!)
                          ListTile(
                            leading: const Icon(Icons.folder_rounded),
                            title: Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            enabled: b.canWrite,
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () {
                              _path.add(b);
                              _load();
                            },
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        if (current != null)
          FilledButton(
            onPressed: current.canWrite ? () => Navigator.pop(context, (current.id, current.name)) : null,
            child: Text(widget.confirmLabel ?? l10n.cloudUploadHere),
          ),
      ],
    );
  }
}

/// "3 GB of 100 GB" storage bar.
class StorageMeter extends StatelessWidget {
  const StorageMeter({super.key, required this.quota});
  final ProjectQuota quota;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final capacity = quota.capacityBytes;
    final fraction = capacity == null || capacity == 0 ? null : (quota.usedBytes / capacity).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          capacity == null
              ? l10n.cloudStorageUnlimited(formatBytes(quota.usedBytes))
              : l10n.cloudStorageUsed(formatBytes(quota.usedBytes), formatBytes(capacity)),
          style: theme.textTheme.bodySmall,
        ),
        if (fraction != null) ...[
          const SizedBox(height: Gap.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              color: fraction > 0.9 ? theme.colorScheme.error : null,
            ),
          ),
        ],
      ],
    );
  }
}

/// The account's initials in a circle.
class CloudAvatar extends StatelessWidget {
  const CloudAvatar({super.key, required this.name, this.radius = 20});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child: Text(
        initials,
        style: TextStyle(fontSize: radius * 0.75, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// The account, by the state of its session.
extension CloudAccountLabels on CloudAccountState {
  String get displayName => session?.profile?.name ?? user?.displayName ?? '';
  String? get email => session?.profile?.email;
}
