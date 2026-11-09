import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/layout/breakpoints.dart';
import '../cloud_account.dart';
import '../../../shared/ui/ui.dart';
import '../../../app/providers.dart';

/// Shares a cloud file or folder by a public link: view only (downloads optional), until
/// it expires (at most 30 days), with an optional label and limits; then the link to copy.
Future<void> shareCloudItem(BuildContext context, {required int id, required bool folder, required String name}) =>
    _present(context, _ShareDialog(id: id, folder: folder, name: name));

/// Every link of the project: active, revoked and expired.
Future<void> showSharedLinks(BuildContext context) => _present(context, const _LinksDialog());

Future<void> _present(BuildContext context, Widget child) {
  if (WindowSize.of(context).isCompact) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: child,
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640), child: child),
    ),
  );
}

Future<void> _copy(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  final copied = context.l10n.shareCopied;
  await Clipboard.setData(ClipboardData(text: url));
  messenger.showSnackBar(SnackBar(content: Text(copied), duration: const Duration(seconds: 2)));
}

class _ShareDialog extends ConsumerStatefulWidget {
  const _ShareDialog({required this.id, required this.folder, required this.name});
  final int id;
  final bool folder;
  final String name;

  @override
  ConsumerState<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends ConsumerState<_ShareDialog> {
  var _downloads = false;
  var _days = 1;
  final _label = TextEditingController();
  final _plays = TextEditingController();
  final _maxDownloads = TextEditingController();
  var _advanced = false;
  var _busy = false;
  String? _error;
  SharedLink? _created;

  @override
  void dispose() {
    for (final c in [_label, _plays, _maxDownloads]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _limit(TextEditingController c) => c.text.trim().isEmpty ? null : int.tryParse(c.text.trim());

  Future<void> _create() async {
    final l10n = context.l10n;
    final plays = _limit(_plays), downloads = _limit(_maxDownloads);
    if ((_plays.text.trim().isNotEmpty && (plays == null || plays < 1)) ||
        (_maxDownloads.text.trim().isNotEmpty && (downloads == null || downloads < 1))) {
      setState(() => _error = l10n.shareLimitInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final link = await ref
          .read(cloudApiProvider)
          .share(
            id: widget.id,
            folder: widget.folder,
            policy: SharePolicy(
              expiresAt: DateTime.now().add(Duration(days: _days)),
              allowDownload: _downloads,
              maxPlays: plays,
              maxDownloads: downloads,
              label: _label.text,
            ),
          );
      if (!mounted) return;
      setState(() => _created = link);
      if (link.url != null) unawaited(_copy(context, link.url!));
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final created = _created;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.shareTitle(widget.name),
            style: theme.textTheme.titleMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: Gap.lg),
          if (created != null) ...[
            Row(
              children: [
                Icon(Icons.check_circle_rounded, color: context.mam.ready),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(l10n.shareCreated(MaterialLocalizations.of(context).formatMediumDate(created.expiresAt))),
                ),
              ],
            ),
            const SizedBox(height: Gap.md),
            if (created.url != null) ...[
              _UrlField(url: created.url!),
              const SizedBox(height: Gap.md),
              _ShareRow(url: created.url!, name: widget.name),
            ] else
              Text(l10n.shareNoUrl, style: theme.textTheme.bodySmall),
            const SizedBox(height: Gap.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => unawaited(showSharedLinks(context)), child: Text(l10n.shareManage)),
                const SizedBox(width: Gap.sm),
                FilledButton(onPressed: () => Navigator.pop(context), child: Text(l10n.done)),
              ],
            ),
          ] else ...[
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.visibility_outlined),
                    title: Text(l10n.shareAnyoneCanView),
                    subtitle: Text(l10n.shareNoSignIn),
                    trailing: Icon(Icons.check_rounded, color: theme.colorScheme.primary),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.download_outlined),
                    title: Text(l10n.shareAllowDownloads),
                    subtitle: Text(l10n.shareAllowDownloadsText),
                    value: _downloads,
                    onChanged: _busy ? null : (v) => setState(() => _downloads = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.lg),
            DropdownButtonFormField<int>(
              initialValue: _days,
              decoration: InputDecoration(
                labelText: l10n.shareExpires,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final (d, label) in [
                  (1, l10n.share24Hours),
                  (3, l10n.shareDays(3)),
                  (7, l10n.shareDays(7)),
                  (30, l10n.shareDays(30)),
                ])
                  DropdownMenuItem(value: d, child: Text(label)),
              ],
              onChanged: _busy ? null : (v) => setState(() => _days = v ?? 1),
            ),
            const SizedBox(height: Gap.xs),
            Text(
              l10n.shareExpiryNote,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: Gap.sm),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(l10n.shareAdvanced),
              initiallyExpanded: _advanced,
              onExpansionChanged: (v) => _advanced = v,
              children: [
                TextField(
                  controller: _label,
                  decoration: InputDecoration(
                    labelText: l10n.shareLabel,
                    hintText: l10n.shareLabelHint,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _plays,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: l10n.sharePlayLimit,
                          hintText: l10n.shareUnlimited,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: TextField(
                        controller: _maxDownloads,
                        enabled: _downloads,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: l10n.shareDownloadLimit,
                          hintText: l10n.shareUnlimited,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.folder) ...[
                  const SizedBox(height: Gap.sm),
                  Text(l10n.shareFolderLimits, style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: Gap.md),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: Gap.sm),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: Gap.lg),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => unawaited(showSharedLinks(context)),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: Text(l10n.shareManage),
                ),
                const Spacer(),
                TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(l10n.cancel)),
                const SizedBox(width: Gap.sm),
                FilledButton.icon(
                  onPressed: _busy ? null : () => unawaited(_create()),
                  icon: _busy
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.link_rounded, size: 18),
                  label: Text(l10n.shareCreate),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _UrlField extends StatelessWidget {
  const _UrlField({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.only(left: Gap.md),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(child: SelectableText(url, maxLines: 1, style: theme.textTheme.bodySmall)),
          IconButton(
            tooltip: l10n.shareCopy,
            icon: const Icon(Icons.content_copy_rounded, size: 18),
            onPressed: () => unawaited(_copy(context, url)),
          ),
          IconButton(
            tooltip: l10n.shareOpen,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            onPressed: () => unawaited(launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)),
          ),
        ],
      ),
    );
  }
}

class _LinksDialog extends ConsumerStatefulWidget {
  const _LinksDialog();

  @override
  ConsumerState<_LinksDialog> createState() => _LinksDialogState();
}

class _LinksDialogState extends ConsumerState<_LinksDialog> {
  List<SharedLink>? _links;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final links = await ref.read(cloudApiProvider).sharedLinks();
      links.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) {
        setState(() {
          _links = links;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } on CloudException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final links = _links ?? const <SharedLink>[];
    final groups = [
      (l10n.shareActive, links.where((l) => l.active).toList()),
      (l10n.shareRevoked, links.where((l) => l.revoked).toList()),
      (l10n.shareExpired, links.where((l) => !l.revoked && l.expired).toList()),
    ];
    return DefaultTabController(
      length: 3,
      child: SizedBox(
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.sm, 0),
              child: Row(
                children: [
                  Expanded(child: Text(l10n.shareManage, style: theme.textTheme.titleMedium)),
                  IconButton(
                    tooltip: l10n.refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: () => unawaited(_load()),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            TabBar(tabs: [for (final (label, list) in groups) Tab(text: '$label (${list.length})')]),
            Expanded(
              child: _error != null && _links == null
                  ? Center(child: Text(_error!))
                  : _links == null
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      children: [
                        for (final (_, list) in groups)
                          list.isEmpty
                              ? Center(child: Text(l10n.shareNone, style: theme.textTheme.bodyMedium))
                              : ListView.separated(
                                  padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                                  itemCount: list.length,
                                  separatorBuilder: (_, _) => const Divider(height: 1),
                                  itemBuilder: (context, i) => _linkRow(list[i]),
                                ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _linkRow(SharedLink link) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final date = MaterialLocalizations.of(context).formatMediumDate(link.expiresAt);
    final usage = [
      l10n.sharePlays(link.plays, link.maxPlays == null ? '' : ' / ${link.maxPlays}'),
      if (link.allowDownload)
        l10n.shareDownloads(link.downloads, link.maxDownloads == null ? '' : ' / ${link.maxDownloads}'),
    ].join(' · ');
    return ListTile(
      leading: Icon(link.folder ? Icons.folder_rounded : Icons.movie_outlined, color: theme.colorScheme.primary),
      title: Text(link.label ?? link.targetName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [if (link.label != null) link.targetName, link.active ? l10n.shareExpiresOn(date) : date, usage].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: link.active
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (link.url != null)
                  IconButton(
                    tooltip: l10n.shareCopy,
                    icon: const Icon(Icons.content_copy_rounded, size: 18),
                    onPressed: () => unawaited(_copy(context, link.url!)),
                  ),
                IconButton(
                  tooltip: l10n.shareNewAddress,
                  icon: const Icon(Icons.autorenew_rounded, size: 18),
                  onPressed: () => unawaited(
                    _run(() async {
                      final next = await ref.read(cloudApiProvider).rotateShare(link.id);
                      if (next.url != null && mounted) await _copy(context, next.url!);
                    }),
                  ),
                ),
                IconButton(
                  tooltip: l10n.shareRevoke,
                  icon: Icon(Icons.link_off_rounded, size: 18, color: theme.colorScheme.error),
                  onPressed: () => unawaited(_run(() => ref.read(cloudApiProvider).revokeShare(link.id))),
                ),
              ],
            )
          : null,
    );
  }
}

/// The link to the system's share sheet, or straight to a social network or mail (the
/// web's share row).
class _ShareRow extends ConsumerWidget {
  const _ShareRow({required this.url, required this.name});
  final String url;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final link = Uri.encodeComponent(url);
    final text = Uri.encodeComponent(name);
    final networks = <(String, IconData, String)>[
      ('X', LucideIcons.twitter, 'https://twitter.com/intent/tweet?url=$link&text=$text'),
      ('Facebook', LucideIcons.facebook, 'https://www.facebook.com/sharer/sharer.php?u=$link'),
      ('LinkedIn', LucideIcons.linkedin, 'https://www.linkedin.com/sharing/share-offsite/?url=$link'),
      ('WhatsApp', LucideIcons.messageCircle, 'https://wa.me/?text=$text%20$link'),
      ('Telegram', LucideIcons.send, 'https://t.me/share/url?url=$link&text=$text'),
      ('Email', LucideIcons.mail, 'mailto:?subject=$text&body=$link'),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Builder(
          builder: (button) => MamButton(
            icon: LucideIcons.share,
            label: l10n.shareSystem,
            onPressed: () async {
              final box = button.findRenderObject() as RenderBox?;
              final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
              final shared = await ref.read(platformServicesProvider).shareText(url, origin: origin);
              if (!shared && button.mounted) await _copy(button, url);
            },
          ),
        ),
        for (final (network, icon, address) in networks)
          MamButton.icon(
            icon: icon,
            tooltip: l10n.shareOn(network),
            variant: MamButtonVariant.standard,
            onPressed: () => unawaited(launchUrl(Uri.parse(address), mode: LaunchMode.externalApplication)),
          ),
      ],
    );
  }
}
