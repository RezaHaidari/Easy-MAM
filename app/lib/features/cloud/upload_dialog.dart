import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/ui.dart';
import '../../shared/layout/compact_panel.dart';
import 'cloud_account.dart';
import 'cloud_folder.dart' show cloudBinsProvider;
import 'cloud_uploads.dart';
import 'widgets/cloud_folder_tree.dart';

/// A file picked for upload: where it is, and the folder it sits in relative to what was
/// chosen ("" for files chosen on their own; "Shoot/Day 1" for files of a chosen folder).
class PickedFile {
  const PickedFile(this.path, this.dir, this.size);

  final String path;
  final String dir;
  final int size;

  String get name => p.basename(path);
  String get key => '$dir/$name:$size';
}

/// Files and folders as picked or dropped: a folder brings every file in it (hidden ones
/// left out), each with its place under the folder.
Future<List<PickedFile>> pickedFrom(Iterable<String> paths) async {
  final out = <PickedFile>[];
  for (final path in paths) {
    if (FileSystemEntity.isDirectorySync(path)) {
      final root = Directory(path);
      final top = p.basename(path);
      await for (final e in root.list(recursive: true, followLinks: false)) {
        if (e is! File) continue;
        final rel = p.relative(e.path, from: path);
        if (p.split(rel).any((part) => part.startsWith('.'))) continue;
        final dir = p.dirname(rel);
        out.add(PickedFile(e.path, dir == '.' ? top : p.join(top, dir), await e.length()));
      }
    } else if (FileSystemEntity.isFileSync(path)) {
      out.add(PickedFile(path, '', File(path).lengthSync()));
    }
  }
  return out;
}

/// The folders [files] need, parents before children ("A", "A/B" …).
List<String> folderPaths(List<PickedFile> files) {
  final out = <String>{};
  for (final f in files) {
    if (f.dir.isEmpty) continue;
    final parts = p.split(f.dir);
    for (var i = 1; i <= parts.length; i++) {
      out.add(p.joinAll(parts.take(i)));
    }
  }
  return out.toList()..sort((a, b) => p.split(a).length.compareTo(p.split(b).length));
}

/// Opens "Upload files" (the web's upload dialog): a destination folder on the left, the
/// files to send on the right (chosen, or dropped as files and whole folders), the folder
/// structure kept or not, then the uploads start.
Future<void> showUploadDialog(BuildContext context, {List<String> paths = const [], (int, String)? folder}) =>
    showMamDialog<void>(
      context,
      builder: (_) => _UploadDialog(paths: paths, folder: folder),
    );

class _UploadDialog extends ConsumerStatefulWidget {
  const _UploadDialog({required this.paths, this.folder});
  final List<String> paths;
  final (int, String)? folder;

  @override
  ConsumerState<_UploadDialog> createState() => _UploadDialogState();
}

class _UploadDialogState extends ConsumerState<_UploadDialog> {
  /// Rows drawn in the list; the rest are summarised.
  static const listLimit = 400;

  var _files = <PickedFile>[];
  late (int, String)? _folder = widget.folder;
  late bool _showDestination = widget.folder == null;
  var _treePath = <CloudBin>[];
  var _keep = true;
  var _over = false;
  var _reading = false;
  String? _busy;

  @override
  void initState() {
    super.initState();
    if (widget.paths.isNotEmpty) unawaited(_read(widget.paths));
  }

  void _add(List<PickedFile> picked) => setState(() {
    final seen = {for (final f in _files) f.key};
    _files = [..._files, ...picked.where((f) => seen.add(f.key))];
  });

  Future<void> _read(Iterable<String> paths) async {
    setState(() => _reading = true);
    try {
      _add(await pickedFrom(paths));
    } on FileSystemException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _chooseFiles() async {
    final platform = ref.read(platformServicesProvider);
    final paths = platform.isMobile ? await platform.pickFiles() : [for (final f in await openFiles()) f.path];
    if (paths.isNotEmpty) await _read(paths);
  }

  Future<void> _chooseFolder() async {
    final folder = await ref.read(platformServicesProvider).pickFolder();
    if (folder != null) await _read([folder]);
  }

  Future<void> _start() async {
    final folder = _folder;
    if (folder == null || _files.isEmpty || _busy != null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final paths = folderPaths(_files);
    final structured = _keep && paths.isNotEmpty;
    try {
      final ids = <String, (int, String)>{'': folder};
      if (structured) {
        setState(() => _busy = l10n.pgUploadCreatingFolders);
        final api = ref.read(cloudApiProvider);
        for (final (i, path) in paths.indexed) {
          final parent = ids[p.dirname(path) == '.' ? '' : p.dirname(path)]!;
          final id = await api.ensureBin(p.basename(path), parent: parent.$1);
          ids[path] = (id, '${folder.$2}/$path');
          if (mounted) setState(() => _busy = l10n.pgUploadCreatingFoldersN(i + 1, paths.length));
        }
        ref.invalidate(cloudBinsProvider);
      }
      final uploads = ref.read(cloudUploadsProvider.notifier);
      final groups = <String, List<String>>{};
      for (final f in _files) {
        (groups[structured ? f.dir : ''] ??= []).add(f.path);
      }
      for (final MapEntry(key: dir, value: list) in groups.entries) {
        final target = ids[dir] ?? folder;
        await uploads.uploadFiles(list, binId: target.$1, binName: target.$2);
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${l10n.pgUploadStarted(_files.length)} '
            '${structured ? l10n.pgUploadStartedToFolders(folder.$2, paths.length) : l10n.pgUploadStartedTo(folder.$2)}',
          ),
          persist: false,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: l10n.pgUploadShow, onPressed: () => unawaited(router.push('/uploads'))),
        ),
      );
      if (mounted) Navigator.pop(context);
    } on CloudException catch (e) {
      if (mounted) setState(() => _busy = null);
      messenger.showSnackBar(SnackBar(content: Text('${l10n.pgUploadNotStarted}: ${e.message}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final total = _files.fold<int>(0, (n, f) => n + f.size);
    final paths = folderPaths(_files);
    final folder = _folder;

    // Files grouped by folder, files chosen on their own first; at most [listLimit] rows.
    final groups = <String, List<PickedFile>>{};
    for (final f in _files) {
      (groups[f.dir] ??= []).add(f);
    }
    final dirs = groups.keys.toList()..sort((a, b) => a.isEmpty ? -1 : (b.isEmpty ? 1 : a.compareTo(b)));
    final rows = <Widget>[];
    var room = listLimit;
    for (final dir in dirs) {
      if (room <= 0) break;
      final list = groups[dir]!;
      if (dir.isNotEmpty) {
        rows.add(
          _ListRow(
            indent: false,
            leading: Icon(LucideIcons.folder, size: 14, color: c.typeDoc),
            name: dir,
            muted: true,
            trailing: l10n.pgUploadFilesCount(list.length),
            removeLabel: l10n.pgUploadRemoveFolder(dir),
            onRemove: () => setState(() => _files = _files.where((f) => f.dir != dir).toList()),
          ),
        );
      }
      for (final f in list.take(room)) {
        rows.add(
          _ListRow(
            indent: dir.isNotEmpty,
            name: f.name,
            trailing: formatBytes(f.size),
            removeLabel: l10n.pgUploadRemove(f.name),
            onRemove: () => setState(() => _files = _files.where((x) => x != f).toList()),
          ),
        );
      }
      room -= list.length;
    }
    if (_files.length > listLimit) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            l10n.pgUploadMore(_files.length - listLimit),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
          ),
        ),
      );
    }

    final dropZone = DropTarget(
      onDragEntered: (_) => setState(() => _over = true),
      onDragExited: (_) => setState(() => _over = false),
      onDragDone: (d) {
        setState(() => _over = false);
        unawaited(_read(d.files.map((f) => f.path)));
      },
      child: CustomPaint(
        painter: _DashedBorder(color: _over ? c.accent : c.lineStrong),
        child: Container(
          color: _over ? c.hit : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            children: [
              if (_reading) const MamSpinner(size: 24) else Icon(LucideIcons.fileUp, size: 24, color: c.fgFaint),
              const SizedBox(height: 8),
              Text(
                _reading ? l10n.pgUploadReading : l10n.pgUploadDrop,
                style: TextStyle(fontSize: MamType.sm, color: c.fg),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  MamButton(
                    label: l10n.pgUploadChooseFiles,
                    icon: LucideIcons.fileUp,
                    size: MamButtonSize.sm,
                    onPressed: () => unawaited(_chooseFiles()),
                  ),
                  MamButton(
                    label: l10n.pgUploadChooseFolder,
                    icon: LucideIcons.folderOpen,
                    size: MamButtonSize.sm,
                    onPressed: () => unawaited(_chooseFolder()),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                l10n.pgUploadHint,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ],
          ),
        ),
      ),
    );

    final panel = CompactPanelHost.active(context);
    final fileControls = [
      dropZone,
      if (paths.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.folderTree, size: 14, color: c.fgFaint),
              const SizedBox(width: 8),
              MamCheckbox(
                value: _keep,
                onChanged: (v) => setState(() => _keep = v),
                label: l10n.pgUploadKeepStructure(paths.length),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _keep ? l10n.pgUploadReused : l10n.pgUploadAllInto(folder?.$2 ?? l10n.pgUploadTheDestination),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 8),
    ];
    final filesSide = Padding(
      padding: const EdgeInsets.all(12),
      child: panel
          ? ListView(children: [...fileControls, ...rows])
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...fileControls,
                Expanded(child: ListView(children: rows)),
              ],
            ),
    );

    final destination = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!panel)
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.folder, size: 12, color: c.fgFaint),
                const SizedBox(width: 6),
                Text(l10n.pgUploadDestination, style: MamType.label(context)),
              ],
            ),
          ),
        Expanded(
          child: CloudFolderTree(
            rootName: ref.watch(cloudAccountProvider).project?.name ?? l10n.navCloud,
            selected: _treePath,
            onSelect: (path) => setState(() {
              _treePath = path;
              _folder = path.isEmpty ? null : (path.last.id, path.last.name);
            }),
          ),
        ),
      ],
    );

    final summary = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: _files.isEmpty
                ? l10n.pgUploadNoFiles
                : paths.isNotEmpty
                ? l10n.pgUploadSummaryFolders(_files.length, paths.length, formatBytes(total))
                : l10n.pgUploadSummary(_files.length, formatBytes(total)),
          ),
          if (folder != null) ...[
            TextSpan(text: ' · ${l10n.pgUploadTo} '),
            TextSpan(
              text: folder.$2,
              style: TextStyle(color: c.fgMuted, fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
    );

    final ready = folder != null && _files.isNotEmpty && _busy == null && !_reading;
    return MamDialog(
      title: l10n.pgUploadTitle,
      icon: LucideIcons.uploadCloud,
      size: MamDialogSize.lg,
      padBody: false,
      scrollable: false,
      onClose: _busy != null ? () {} : null,
      footerLeading: summary,
      actions: [
        MamButton(label: l10n.cancel, onPressed: _busy != null ? null : () => Navigator.pop(context)),
        MamButton.primary(
          label: _busy ?? l10n.pgUploadStart,
          icon: LucideIcons.uploadCloud,
          tooltip: folder == null ? l10n.pgUploadChooseDestination : (_files.isEmpty ? l10n.pgUploadAddFirst : null),
          onPressed: ready ? () => unawaited(_start()) : null,
        ),
      ],
      body: LayoutBuilder(
        builder: (context, box) {
          if (panel) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: MamSegmented<bool>(
                    expand: true,
                    selected: _showDestination,
                    onChanged: (value) => setState(() => _showDestination = value),
                    segments: [
                      MamSegment(value: true, label: l10n.pgUploadDestination, icon: LucideIcons.folder),
                      MamSegment(
                        value: false,
                        label: l10n.overviewFiles,
                        icon: LucideIcons.fileUp,
                        count: _files.length,
                      ),
                    ],
                  ),
                ),
                Expanded(child: _showDestination ? destination : filesSide),
              ],
            );
          }
          final wide = box.maxWidth >= 600 && isDesktopPlatform;
          final height = wide ? 420.0 : MediaQuery.sizeOf(context).height * 0.7;
          if (wide) {
            return SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 260,
                    decoration: BoxDecoration(
                      border: Border(right: BorderSide(color: c.line)),
                    ),
                    child: destination,
                  ),
                  Expanded(child: filesSide),
                ],
              ),
            );
          }
          return SizedBox(
            height: height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 256,
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.line)),
                  ),
                  child: destination,
                ),
                Expanded(child: filesSide),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// One row of the file list: a name, its size (or a folder's file count) and ✕.
class _ListRow extends StatelessWidget {
  const _ListRow({
    required this.indent,
    required this.name,
    required this.trailing,
    required this.removeLabel,
    required this.onRemove,
    this.leading,
    this.muted = false,
  });

  final bool indent;
  final Widget? leading;
  final String name;
  final bool muted;
  final String trailing;
  final String removeLabel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: 28,
      padding: EdgeInsets.only(left: indent ? 20 : 0),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
      ),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: muted ? MamType.xs : MamType.sm, color: muted ? c.fgMuted : c.fg),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trailing,
            style: MamType.mono(size: MamType.xs, color: c.fgFaint),
          ),
          _RemoveButton(label: removeLabel, onTap: onRemove),
        ],
      ),
    );
  }
}

class _RemoveButton extends StatefulWidget {
  const _RemoveButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  State<_RemoveButton> createState() => _RemoveButtonState();
}

class _RemoveButtonState extends State<_RemoveButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    child: MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: 24,
          height: 24,
          child: Icon(LucideIcons.x, size: 14, color: _hover ? context.mam.danger : context.mam.fgFaint),
        ),
      ),
    ),
  );
}

/// The dashed edge of the drop zone.
class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dash = 4.0, gap = 3.0;
    void line(Offset a, Offset b) {
      final length = (b - a).distance;
      final dir = (b - a) / length;
      for (var d = 0.0; d < length; d += dash + gap) {
        canvas.drawLine(a + dir * d, a + dir * (d + dash).clamp(0, length), paint);
      }
    }

    final r = Offset.zero & size;
    final rect = r.deflate(0.5);
    line(rect.topLeft, rect.topRight);
    line(rect.topRight, rect.bottomRight);
    line(rect.bottomRight, rect.bottomLeft);
    line(rect.bottomLeft, rect.topLeft);
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}
