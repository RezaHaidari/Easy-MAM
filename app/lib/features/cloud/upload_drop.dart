import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../shared/layout/upload_button.dart' show uploadScopeProvider;
import '../../shared/ui/ui.dart';
import 'upload_dialog.dart';

/// Files and folders dropped anywhere in the window go up to the cloud (the web's `useFileDrop`
/// and `DropOverlay` in `app-frame.tsx`): the upload dialog opens with them, aimed at the
/// library folder open now (a dropped folder keeps its structure). While they are dragged over
/// the window, an overlay says where they will go.
class UploadDropTarget extends ConsumerStatefulWidget {
  const UploadDropTarget({super.key, required this.child, this.nativeDragging});

  final Widget child;

  /// Phones and tablets: whether files are dragged over the app (from the platform).
  final Stream<bool>? nativeDragging;

  @override
  ConsumerState<UploadDropTarget> createState() => _UploadDropTargetState();
}

class _UploadDropTargetState extends ConsumerState<UploadDropTarget> {
  var _active = false;
  StreamSubscription<bool>? _native;

  @override
  void initState() {
    super.initState();
    _native = widget.nativeDragging?.listen((v) {
      if (mounted && v != _active) setState(() => _active = v);
    });
  }

  @override
  void dispose() {
    unawaited(_native?.cancel());
    super.dispose();
  }

  void _drop(List<String> paths) {
    setState(() => _active = false);
    if (paths.isEmpty) return;
    unawaited(showUploadDialog(context, paths: paths, folder: ref.read(uploadScopeProvider)));
  }

  @override
  Widget build(BuildContext context) {
    final content = Stack(
      children: [
        widget.child,
        if (_active) const Positioned.fill(child: IgnorePointer(child: UploadDropOverlay())),
      ],
    );
    if (widget.nativeDragging != null) return content;
    return DropTarget(
      onDragEntered: (_) => setState(() => _active = true),
      onDragExited: (_) => setState(() => _active = false),
      onDragDone: (details) => _drop([for (final f in details.files) f.path]),
      child: content,
    );
  }
}

/// While files are dragged over the window: where they will go.
class UploadDropOverlay extends ConsumerWidget {
  const UploadDropOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final scope = ref.watch(uploadScopeProvider);
    return Semantics(
      excludeSemantics: true,
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: c.accent.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(MamRadius.card),
                border: Border.all(color: c.accent, width: 2),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 32,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(MamRadius.capsule),
                  border: Border.all(color: c.accent.withValues(alpha: 0.5)),
                  boxShadow: c.shadowPop,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.uploadCloud, size: 20, color: c.accent),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(fontSize: MamType.sm, color: c.fg),
                          children: [
                            if (scope != null) ...[
                              TextSpan(text: '${l10n.pgDropTo} '),
                              TextSpan(
                                text: scope.$2,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ] else
                              TextSpan(text: l10n.pgDropChooseNext),
                            TextSpan(
                              text: '  ${scope != null ? l10n.pgDropKeepStructure : l10n.pgDropFilesAndFolders}',
                              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
