import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/json.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_library.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/results/asset_card.dart' show AssetTone;
import '../../shared/ui/results/preview_panel.dart';
import '../../shared/ui/results/result_asset.dart';
import '../../shared/ui/results/results_view.dart';
import '../../shared/ui/ui.dart';
import 'cloud_account.dart';
import 'cloud_asset_details.dart';
import 'cloud_clipboard.dart';
import 'cloud_downloads.dart';
import 'cloud_drag.dart';
import 'cloud_favorites.dart';
import 'cloud_media.dart';
import 'widgets/cloud_details_panels.dart';
import 'widgets/cloud_publish.dart';
import 'widgets/cloud_share.dart';
import 'widgets/cloud_widgets.dart';
import 'widgets/library_dialogs.dart';

/// A cloud asset as the result views show it (the web's facts from the server's fields).
ResultAsset cloudResult(CloudAsset a, {bool favorite = false}) {
  final r = a.raw;
  String str(String k) => r[k] == null ? '' : '${r[k]}';
  int number(String k) => r[k] is num ? (r[k] as num).toInt() : int.tryParse(str(k)) ?? 0;
  final type = str('type');
  final kind = type.isEmpty
      ? switch (a.kind) {
          CloudMediaKind.video => ResultKind.video,
          CloudMediaKind.image => ResultKind.image,
          CloudMediaKind.audio => ResultKind.audio,
          CloudMediaKind.other => ResultKind.document,
        }
      : resultKindOf(type);
  final av = kind == ResultKind.video || kind == ResultKind.audio;
  final proxy = a.proxyUrl != null || a.hlsUrls.isNotEmpty;
  final complete = r['complated'] == true || r['completed'] == true;
  final (tone, label) = r['mediaError'] == true
      ? (AssetTone.danger, 'Media error')
      : r['archived'] == true
      ? (AssetTone.info, 'Archived')
      : !a.ready || (av && !proxy && !complete)
      ? (AssetTone.cued, 'Processing')
      : complete
      ? (AssetTone.ready, 'Ready')
      : (AssetTone.neutral, 'Available');
  // The model reads 25 fps when the server says nothing; the web then shows none.
  final hasFps = r['fps'] is num && (r['fps'] as num) > 0 || double.tryParse(str('fps')) != null && double.parse(str('fps')) > 0;
  return ResultAsset(
    key: 'a${a.id}:${number('id_asset_shortcut')}',
    id: a.id,
    mediaId: str('id').isNotEmpty ? str('id') : '${a.id}',
    name: a.name,
    kind: kind,
    picture: (fit, width) => CloudPicture(asset: a, fit: fit, width: width),
    width: a.width,
    height: a.height,
    fps: hasFps ? a.fps : 0,
    channels: number('a_channels'),
    durationSec: a.durationSec,
    extension: a.extension,
    format: str('format'),
    size: a.size,
    created: a.created,
    createdBy: str('createdby'),
    updated: DateTime.tryParse(str('lastupdate')),
    updatedBy: str('updatedby'),
    description: a.description,
    bitrate: number('bitrate'),
    aspect: str('aspect'),
    tone: tone,
    toneLabel: label,
    flags: [
      if (av || kind == ResultKind.image) (letter: 'P', label: 'Proxy', ok: proxy),
      (letter: 'T', label: 'Thumbnail', ok: a.thumbnailUrl != null),
      if (av) (letter: 'F', label: 'Fingerprint', ok: r['fingerprintId'] != null && str('fingerprintId').isNotEmpty),
    ],
    favorite: favorite,
    shortcut: number('id_asset_shortcut') != 0,
    archived: r['archived'] == true,
  );
}

/// A cloud thumbnail as the web draws it: the picture (or the type's icon in its colour,
/// and a document's format badge) on the media backdrop.
class CloudPicture extends ConsumerWidget {
  const CloudPicture({super.key, required this.asset, required this.fit, this.width = 480});

  final CloudAsset asset;
  final BoxFit fit;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final v = cloudResult(asset);
    final meta = kindMeta(v.kind);
    final placeholder = Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(meta.icon, size: 32, color: meta.color(c)),
          if (v.kind == ResultKind.document || v.kind == ResultKind.file)
            if (v.kindLabel.isNotEmpty && v.kindLabel.length <= 5) ...[
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: _badgeColor(v.kindLabel), borderRadius: BorderRadius.circular(6)),
                child: Text(v.kindLabel, style: MamType.mono(size: 10, color: Colors.white, weight: FontWeight.w600)),
              ),
            ],
        ],
      ),
    );
    final raw = asset.isImage ? asset.proxyUrl ?? asset.thumbnailUrl : asset.thumbnailUrl;
    if (raw == null || !asset.ready) return placeholder;
    final client = ref.watch(cloudClientProvider);
    final url = client.absolute(raw);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Image.network(
      url,
      headers: client.mediaHeaders(url),
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: (width * dpr).clamp(64, 2048).round(),
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => placeholder,
      frameBuilder: (context, child, frame, sync) => sync || frame != null ? child : placeholder,
    );
  }

  /// Word blue, Excel green, PowerPoint orange, PDF red (the web's `fileBadge`).
  static Color _badgeColor(String ext) {
    final e = ext.toLowerCase();
    if (RegExp(r'^(docx?|docm|dotx|rtf|odt)$').hasMatch(e)) return const Color(0xFF2B6CC4);
    if (RegExp(r'^(xlsx?|xlsm|xlsb|ods|csv|tsv)$').hasMatch(e)) return const Color(0xFF1F8A4C);
    if (RegExp(r'^(pptx?|pptm|ppsx|odp|key)$').hasMatch(e)) return const Color(0xFFD2552B);
    if (e == 'pdf') return const Color(0xFFC8211C);
    return const Color(0xFF5B6472);
  }
}

/// Metadata copied from one asset, waiting to be pasted onto others.
class CopiedMetadata {
  const CopiedMetadata({required this.source, required this.pages});
  final String source;
  final List<MetadataPage> pages;
}

final copiedMetadataProvider = NotifierProvider<_CopiedMetadata, CopiedMetadata?>(_CopiedMetadata.new);

class _CopiedMetadata extends Notifier<CopiedMetadata?> {
  @override
  CopiedMetadata? build() => null;
  void put(CopiedMetadata? m) => state = m;
}

/// Asks the library to open [bin] with [asset] selected ("Show in folder").
final cloudRevealProvider = NotifierProvider<_Reveal, (int bin, int asset)?>(_Reveal.new);

class _Reveal extends Notifier<(int, int)?> {
  @override
  (int, int)? build() => null;
  void show(int bin, int asset) => state = (bin, asset);
  void done() => state = null;
}

/// "Paste metadata": greyed out until metadata was copied; then all of it, or one of the
/// copied groups (`pasteMetadataEntry`).
MamMenuEntry pasteMetadataEntry(CopiedMetadata? copied, void Function(int? group) onPaste, {int count = 1, String? label}) {
  final title = label ?? (count > 1 ? 'Paste metadata onto $count assets' : 'Paste metadata');
  if (copied == null) {
    return MamMenuItem(label: title, icon: LucideIcons.clipboardPaste, disabled: true, title: 'Copy metadata from an asset first');
  }
  int fields(MetadataPage g) => g.fields.length;
  final all = copied.pages.fold(0, (n, g) => n + fields(g));
  return MamSubmenu(
    label: title,
    icon: LucideIcons.clipboardPaste,
    items: [
      MamMenuLabel('From “${copied.source}”'),
      MamMenuItem(label: 'All metadata ($all fields)', onSelect: () => onPaste(null)),
      if (copied.pages.length > 1) ...[
        const MamMenuSeparator(),
        for (final g in copied.pages)
          MamMenuItem(label: '${g.title.isEmpty ? 'Group' : g.title} (${fields(g)} fields)', onSelect: () => onPaste(g.id)),
      ],
    ],
  );
}

/// Everything that can be done with cloud assets (the web's `useAssetActions`), for the
/// result views' menus, batch bar and keys.
class CloudResultActions extends ResultActions<CloudAsset> {
  CloudResultActions(this.context, this.ref, {this.currentBin, this.onDeleted});

  final BuildContext context;
  final WidgetRef ref;

  /// The folder on screen (no "Show in folder" for its assets).
  final int? currentBin;
  final VoidCallback? onDeleted;

  void _say(String message) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Runs a change on the server, says how it went, and reads the folders again.
  Future<bool> run(String failure, Future<void> Function() job, {String? success}) async {
    try {
      await job();
      if (success != null) _say(success);
      return true;
    } on CloudException catch (e) {
      _say('$failure: ${e.message}');
      return false;
    } finally {
      if (context.mounted) refreshCloudFrom(ref);
    }
  }

  @override
  void open(CloudAsset item, {double? seconds}) => unawaited(context.push('/cloud/asset/${item.id}', extra: item));

  void showInFolder(CloudAsset a) {
    if (a.binId == null) return;
    ref.read(cloudRevealProvider.notifier).show(a.binId!, a.id);
    context.go('/cloud');
  }

  Future<void> _copy(String text, String done) async {
    await Clipboard.setData(ClipboardData(text: text));
    _say(done);
  }

  String _mediaId(CloudAsset a) => cloudResult(a).mediaId;

  Future<void> download(List<CloudAsset> list, {bool proxy = false}) async {
    final downloads = ref.read(cloudDownloadsProvider.notifier);
    if (proxy) {
      final ready = list.where((a) => a.hasPreview).toList();
      if (ready.isEmpty) return _say('No proxy to download — proxies are made after upload; this asset has none yet.');
      list = ready;
    }
    for (final a in list) {
      final path = await downloads.download(a, proxy: proxy);
      if (path == null) {
        final failed = ref.read(cloudDownloadsProvider).lastOrNull?.error;
        if (failed != null) _say('Download failed: ${a.name}');
      }
    }
  }

  @override
  List<MamMenuEntry> downloadEntries(List<CloudAsset> items) {
    final many = items.length > 1;
    final hasProxy = items.any((a) => a.hasPreview);
    return [
      MamMenuItem(
        label: many ? '${items.length} originals' : 'Original file',
        icon: LucideIcons.fileVideo,
        onSelect: () => unawaited(download(items)),
      ),
      MamMenuItem(
        label: many ? '${items.length} proxies' : 'Proxy (preview quality)',
        icon: LucideIcons.film,
        disabled: !hasProxy,
        title: hasProxy ? null : 'No proxy yet',
        onSelect: () => unawaited(download(items, proxy: true)),
      ),
    ];
  }

  @override
  void toggleFavorite(List<CloudAsset> items) {
    final favorites = ref.read(cloudFavoritesProvider.notifier);
    final allOn = items.every((a) => favorites.has(a.id));
    favorites.set(items, !allOn);
    _say(allOn ? 'Removed from favorites' : (items.length == 1 ? 'Added to favorites' : '${items.length} assets added to favorites'));
  }

  @override
  Future<void> rename(CloudAsset item) async {
    final name = await promptText(context, title: 'Rename asset', hint: 'Name', initial: item.name, confirmLabel: 'Rename');
    if (name == null || name.isEmpty || name == item.name || !context.mounted) return;
    await run(
      'Could not rename',
      () => ref.read(cloudApiProvider).renameAsset(item.id, name, description: item.description),
      success: 'Renamed',
    );
  }

  @override
  void cut(List<CloudAsset> items) {
    ref.read(cloudClipboardProvider.notifier).put(assets: [for (final a in items) a.id], cut: true, names: [for (final a in items) a.name]);
    _say(items.length == 1 ? 'Cut “${items.single.name}”' : 'Cut ${items.length} assets');
  }

  @override
  void copyToClipboard(List<CloudAsset> items) {
    ref.read(cloudClipboardProvider.notifier).put(assets: [for (final a in items) a.id], cut: false, names: [for (final a in items) a.name]);
    unawaited(Clipboard.setData(ClipboardData(text: items.map(_mediaId).join('\n'))));
    _say(items.length == 1 ? 'Copied “${items.single.name}”' : 'Copied ${items.length} assets');
  }

  Future<void> _transfer(List<CloudAsset> items, {required bool copy}) async {
    final n = items.length;
    final target = await pickCloudFolder(
      context,
      ref,
      title: copy ? 'Copy $n assets to' : 'Move $n assets to',
      confirmLabel: copy ? 'Copy here' : 'Move here',
    );
    if (target == null || !context.mounted) return;
    final api = ref.read(cloudApiProvider);
    final ids = [for (final a in items) a.id];
    await run(
      copy ? 'Could not copy' : 'Could not move',
      () => copy ? api.copyAssets(ids, target.$1) : api.moveAssets(ids, target.$1),
      success: '${copy ? 'Copied' : 'Moved'} to ${target.$2}',
    );
  }

  @override
  Future<void> move(List<CloudAsset> items) => _transfer(items, copy: false);

  @override
  Future<void> copyTo(List<CloudAsset> items) => _transfer(items, copy: true);

  /// Moves or copies dropped assets into a folder.
  Future<void> moveTo(List<int> ids, int bin, String name, {required bool copy}) {
    final api = ref.read(cloudApiProvider);
    return run(
      copy ? 'Could not copy' : 'Could not move',
      () => copy ? api.copyAssets(ids, bin) : api.moveAssets(ids, bin),
      success: '${copy ? 'Copied' : 'Moved'} to $name',
    );
  }

  Future<void> sendTo(List<CloudAsset> items) async {
    final target = await pickTransferTarget(context, items.length);
    if (target == null || !context.mounted) return;
    await run(
      'Could not start the transfer',
      () => ref.read(cloudApiProvider).createTransferJobs([for (final a in items) a.id], target),
      success: 'Sending to ${target.name}',
    );
  }

  Future<void> process(List<CloudAsset> items) async {
    final job = await pickCloudJob(context);
    if (job == null || !context.mounted) return;
    await run('Could not create the jobs', () => ref.read(cloudApiProvider).createJobs([for (final a in items) a.id], job));
  }

  Future<void> copyMetadata(CloudAsset a) async {
    try {
      final pages = await ref.read(cloudApiProvider).metadata(a.id);
      ref.read(copiedMetadataProvider.notifier).put(CopiedMetadata(source: a.name, pages: pages));
      _say('Metadata of “${a.name}” copied');
    } on CloudException catch (e) {
      _say('Could not copy the metadata: ${e.message}');
    }
  }

  /// The copied values onto [targets]: fields with a value are filled in, the rest kept.
  Future<void> pasteMetadata(List<CloudAsset> targets, int? group) async {
    final copied = ref.read(copiedMetadataProvider);
    if (copied == null) return;
    final api = ref.read(cloudApiProvider);
    final ok = await run('Could not paste metadata', () async {
      for (final t in targets) {
        final pages = await api.metadata(t.id);
        for (final from in copied.pages) {
          if (group != null && from.id != group) continue;
          final page = pages.where((p) => p.id == from.id).firstOrNull;
          if (page == null || !page.canEdit) continue;
          final values = {
            for (final f in from.fields)
              if (f.value.isNotEmpty) f.metadataId: f.value,
          };
          if (values.isNotEmpty) await api.saveMetadata(t.id, page, values);
        }
      }
    });
    if (ok) {
      for (final t in targets) {
        ref.invalidate(cloudAssetDetailsProvider(t.id));
      }
      _say(targets.length == 1 ? 'Metadata pasted' : 'Metadata pasted onto ${targets.length} assets');
    }
  }

  @override
  Future<void> remove(List<CloudAsset> items) async {
    if (items.isEmpty) return;
    final ok = await confirmAction(
      context,
      title: items.length == 1 ? 'Move “${items.single.name}” to the recycle bin?' : 'Move ${items.length} assets to the recycle bin?',
      message: 'You can restore them from the recycle bin.',
      confirmLabel: 'Move to recycle bin',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final done = await run(
      'Could not delete',
      () => ref.read(cloudApiProvider).deleteAssets([for (final a in items) a.id]),
      success: items.length == 1 ? 'Moved to the recycle bin' : '${items.length} assets moved to the recycle bin',
    );
    if (done) {
      ref.read(cloudFavoritesProvider.notifier).set(items, false);
      onDeleted?.call();
    }
  }

  void _share(CloudAsset a) => unawaited(shareCloudItem(context, id: a.id, folder: false, name: a.name));

  @override
  void Function(BuildContext button)? share(CloudAsset item) => (button) {
    if (!item.ready) return;
    if (item.isVideo) {
      unawaited(showMamMenuAt(button, entries: _shareEntries(item), alignEnd: true));
    } else {
      _share(item);
    }
  };

  List<MamMenuEntry> _shareEntries(CloudAsset a) => [
    MamMenuItem(label: 'Share link', icon: LucideIcons.link2, onSelect: () => _share(a)),
    if (a.isVideo)
      MamMenuItem(
        label: 'Publish to social media',
        icon: LucideIcons.megaphone,
        title: 'YouTube, Instagram, Facebook, LinkedIn or TikTok',
        onSelect: () => unawaited(showPublishDialog(context, asset: a)),
      ),
  ];

  @override
  Widget draggable(CloudAsset item, List<CloudAsset> selection, Widget child) => CloudDraggable(
    enabled: isDesktopPlatform,
    items: CloudDragItems(assets: [for (final a in selection) a.id]),
    child: child,
  );

  @override
  List<MamMenuEntry> menu(CloudAsset asset, List<CloudAsset> selection, {VoidCallback? quickLook}) {
    final list = selection.length > 1 && selection.any((a) => a.id == asset.id) ? selection : [asset];
    final many = list.length > 1;
    final favorites = ref.read(cloudFavoritesProvider.notifier);
    final starred = list.every((a) => favorites.has(a.id));
    final hasProxy = list.any((a) => a.hasPreview);
    final metadata = ref.read(copiedMetadataProvider);
    return [
      if (many) MamMenuLabel('${list.length} assets selected'),
      if (!many) ...[
        MamMenuItem(label: 'Open', icon: LucideIcons.externalLink, shortcut: 'Enter', onSelect: () => open(asset)),
        if (quickLook != null) MamMenuItem(label: 'Quick look', icon: LucideIcons.eye, shortcut: 'Space', onSelect: quickLook),
        if (asset.isVideo)
          MamSubmenu(label: 'Share', icon: LucideIcons.share2, disabled: !asset.ready, items: _shareEntries(asset))
        else
          MamMenuItem(label: 'Share link', icon: LucideIcons.link2, disabled: !asset.ready, onSelect: () => _share(asset)),
        if ((asset.binId ?? 0) > 0 && asset.binId != currentBin)
          MamMenuItem(label: 'Show in folder', icon: LucideIcons.folderOpen, onSelect: () => showInFolder(asset)),
        MamMenuItem(
          label: 'Collection & CC',
          icon: LucideIcons.subtitles,
          onSelect: () => unawaited(context.push('/cloud/asset/${asset.id}?tab=collection', extra: asset)),
        ),
      ],
      const MamMenuSeparator(),
      MamMenuItem(
        label: starred ? 'Remove from favorites' : 'Add to favorites',
        icon: starred ? LucideIcons.starOff : LucideIcons.star,
        shortcut: 'S',
        onSelect: () => toggleFavorite(list),
      ),
      MamSubmenu(
        label: 'Download',
        icon: LucideIcons.download,
        items: [
          MamMenuItem(label: many ? '${list.length} originals' : 'Original file', onSelect: () => unawaited(download(list))),
          MamMenuItem(
            label: many ? '${list.length} proxies' : 'Proxy (preview quality)',
            disabled: !hasProxy,
            onSelect: () => unawaited(download(list, proxy: true)),
          ),
        ],
      ),
      MamSubmenu(
        label: 'Copy',
        icon: LucideIcons.copy,
        items: [
          MamMenuItem(
            label: many ? 'Media IDs' : 'Media ID',
            onSelect: () => unawaited(
              _copy(list.map(_mediaId).join('\n'), many ? '${list.length} media IDs copied' : 'Media ID copied'),
            ),
          ),
          MamMenuItem(label: many ? 'Names' : 'Name', onSelect: () => unawaited(_copy(list.map((a) => a.name).join('\n'), 'Names copied'))),
          if (!many)
            MamMenuItem(
              label: 'Link',
              icon: LucideIcons.link2,
              onSelect: () => unawaited(_copy('easymam://asset/${asset.id}', 'Link copied')),
            ),
        ],
      ),
      if (!many) MamMenuItem(label: 'Copy metadata', icon: LucideIcons.clipboardCopy, onSelect: () => unawaited(copyMetadata(asset))),
      pasteMetadataEntry(metadata, (group) => unawaited(pasteMetadata(list, group)), count: list.length),
      const MamMenuSeparator(),
      if (!many) MamMenuItem(label: 'Rename', icon: LucideIcons.pencil, shortcut: 'F2', onSelect: () => unawaited(rename(asset))),
      MamMenuItem(label: 'Cut', icon: LucideIcons.scissors, shortcut: 'Ctrl+X', onSelect: () => cut(list)),
      MamMenuItem(label: 'Copy for pasting', icon: LucideIcons.files, shortcut: 'Ctrl+C', onSelect: () => copyToClipboard(list)),
      MamMenuItem(label: 'Move to', icon: LucideIcons.folderInput, onSelect: () => unawaited(move(list))),
      MamMenuItem(label: 'Copy to', icon: LucideIcons.files, onSelect: () => unawaited(copyTo(list))),
      MamMenuItem(label: 'Send to', icon: LucideIcons.send, onSelect: () => unawaited(sendTo(list))),
      MamMenuItem(label: 'Process', icon: LucideIcons.cpu, onSelect: () => unawaited(process(list))),
      const MamMenuSeparator(),
      MamMenuItem(
        label: 'Move to recycle bin',
        icon: LucideIcons.trash2,
        danger: true,
        shortcut: 'Del',
        onSelect: () => unawaited(remove(list)),
      ),
    ];
  }
}

/// The player, picture or document of a cloud asset in the preview and quick look, and the
/// preview's tabs after Info (Metadata, Trims).
class CloudResultMedia extends ResultMedia<CloudAsset> {
  CloudResultMedia(this.ref);
  final WidgetRef ref;

  @override
  Widget media(BuildContext context, CloudAsset item, {required bool quickLook, double? startAt}) =>
      CloudAssetMedia(key: ValueKey('media-${item.id}-$quickLook'), asset: item, autoPlay: quickLook, startAt: startAt);

  @override
  List<PreviewTab> tabs(BuildContext context, CloudAsset item) {
    // The details load when their tab is first opened; then the tabs show their counts.
    final details = cloudAssetDetailsProvider(item.id);
    final loaded = ref.exists(details);
    final tags = loaded ? ref.watch(details.select((d) => d.tags.value?.length)) : null;
    final playable = item.kind == CloudMediaKind.video || item.kind == CloudMediaKind.audio;
    final marks = loaded ? ref.watch(details.select((d) => d.marks.value?.length)) : null;
    return [
      PreviewTab(
        id: 'metadata',
        label: 'Metadata',
        badge: tags,
        content: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            TagsPanel(assetId: item.id),
            const SizedBox(height: 12),
            SizedBox(height: 420, child: MetadataPanel(assetId: item.id)),
          ],
        ),
      ),
      if (playable) PreviewTab(id: 'marks', label: 'Trims', badge: marks, content: CloudPreviewMarks(asset: item)),
    ];
  }
}

/// JSON of [a] for tests and debugging.
JsonMap describeResult(CloudAsset a) => {'id': a.id, 'name': a.name, ...a.raw};
