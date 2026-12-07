import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/ui.dart';
import 'cloud_account.dart';
import 'cloud_downloads.dart';

/// The stills and documents of the asset page: the web's components/media/image-viewer.tsx and
/// document-viewer.tsx.

/// A media address the app may show on Cloud (the web's `publicMediaUrl`): on the API's own
/// origin under `/api/`, or a signed https MediaAccess / watch ticket. Storage paths never are.
bool isPublicMediaUrl(String raw, String server) {
  final base = Uri.tryParse(server);
  final url = Uri.tryParse(raw.startsWith('/') ? '$server$raw' : raw);
  if (base == null ||
      url == null ||
      !url.hasAuthority ||
      !(url.isScheme('https') || url.isScheme('http')) ||
      url.userInfo.isNotEmpty) {
    return false;
  }
  final sameOrigin = url.origin == base.origin && url.path.startsWith('/api/');
  final ticket =
      url.scheme == 'https' && RegExp(r'^/api/(MediaAccess|watch)/', caseSensitive: false).hasMatch(url.path);
  return sameOrigin || ticket;
}

/// "The preview is currently unavailable." when the asset's thumbnail (or an image's proxy) is
/// not a public media address (the web's `normalizeObjectAsset`).
bool hasMediaError(CloudAsset a, String server) {
  final thumb = a.thumbnailUrl;
  if (thumb != null && thumb.isNotEmpty && !isPublicMediaUrl(thumb, server)) return true;
  final proxy = a.proxyUrl;
  return a.isImage && proxy != null && proxy.isNotEmpty && !isPublicMediaUrl(proxy, server);
}

/// The best still of an image (the web's `imageSrc`): on shared storage its proxy or the file
/// itself, on object storage the thumbnail.
String? imageSource(CloudAsset asset, {required bool objectStorage}) {
  if (!objectStorage && asset.isImage) {
    final file = asset.raw['fileUrl'];
    return asset.proxyUrl ?? (file is String && file.isNotEmpty ? file : null) ?? asset.thumbnailUrl;
  }
  return asset.thumbnailUrl;
}

/// Photo viewer: fit to the frame, wheel / buttons / double-click to zoom, drag to pan, 1:1 pixel
/// view for checking focus. Shows the thumbnail at once and swaps in the full image when loaded.
class AssetImageViewer extends ConsumerStatefulWidget {
  const AssetImageViewer({super.key, required this.asset});
  final CloudAsset asset;

  @override
  ConsumerState<AssetImageViewer> createState() => _AssetImageViewerState();
}

class _AssetImageViewerState extends ConsumerState<AssetImageViewer> {
  double _zoom = 1;
  Offset _pan = Offset.zero;
  bool _dragging = false;
  bool _hover = false;
  bool _loaded = false;
  bool _failed = false;
  Size? _natural;
  Size _box = Size.zero;
  double _pinchFrom = 1;

  void _zoomTo(double z) => setState(() {
    _zoom = z.clamp(1.0, 8.0);
    if (_zoom == 1) _pan = Offset.zero;
  });

  /// Zoom factor at which one image pixel is one screen pixel.
  double _actualSize() {
    final n = _natural;
    if (n == null || n.width == 0 || _box.isEmpty) return 2;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final fit = math.min(_box.width / n.width, _box.height / n.height) * dpr;
    return fit > 0 ? math.max(1, 1 / fit) : 2;
  }

  ImageProvider? _provider(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final client = ref.read(cloudClientProvider);
    if (!isPublicMediaUrl(raw, client.server)) return null;
    final url = client.absolute(raw);
    return NetworkImage(url, headers: client.mediaHeaders(url));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final objectStorage = ref.watch(cloudAccountProvider.select((s) => s.project?.objectStorage ?? true));
    final asset = widget.asset;
    final thumb = _provider(asset.thumbnailUrl);
    final fullRaw = imageSource(asset, objectStorage: objectStorage);
    final full = _provider(!_failed ? fullRaw : asset.thumbnailUrl);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: _zoom > 1
          ? (_dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab)
          : SystemMouseCursors.zoomIn,
      child: ColoredBox(
        color: c.stage,
        child: LayoutBuilder(
          builder: (context, box) {
            _box = box.biggest;
            return Stack(
              fit: StackFit.expand,
              children: [
                Listener(
                  onPointerSignal: (e) {
                    if (e is PointerScrollEvent) _zoomTo(_zoom * (e.scrollDelta.dy < 0 ? 1.15 : 1 / 1.15));
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: () => _zoomTo(_zoom > 1 ? 1 : _actualSize()),
                    onScaleStart: (d) => setState(() {
                      _pinchFrom = _zoom;
                      _dragging = _zoom > 1;
                    }),
                    onScaleUpdate: (d) => setState(() {
                      if (d.pointerCount > 1) {
                        _zoom = (_pinchFrom * d.scale).clamp(1.0, 8.0);
                        if (_zoom == 1) _pan = Offset.zero;
                      } else if (_zoom > 1) {
                        _pan += d.focalPointDelta / _zoom;
                      }
                    }),
                    onScaleEnd: (_) => setState(() => _dragging = false),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (thumb != null && !_loaded)
                          ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(sigmaX: 1, sigmaY: 1),
                            child: Image(
                              image: thumb,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) => const SizedBox(),
                            ),
                          ),
                        if (full != null)
                          AnimatedOpacity(
                            opacity: _loaded ? 1 : 0,
                            duration: MamMotion.of(context, const Duration(milliseconds: 150)),
                            child: AnimatedScale(
                              scale: _zoom,
                              duration: _dragging ? Duration.zero : const Duration(milliseconds: 120),
                              curve: Curves.easeOut,
                              child: Transform.translate(
                                offset: _pan,
                                child: Image(
                                  image: full,
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                  frameBuilder: (context, child, frame, sync) {
                                    if (frame != null && !_loaded) {
                                      WidgetsBinding.instance.addPostFrameCallback((_) {
                                        if (mounted) setState(() => _loaded = true);
                                      });
                                    }
                                    return child;
                                  },
                                  errorBuilder: (_, _, _) {
                                    if (!_failed) {
                                      WidgetsBinding.instance.addPostFrameCallback((_) {
                                        if (mounted) setState(() => _failed = true);
                                      });
                                    }
                                    return const SizedBox();
                                  },
                                ),
                              ),
                            ),
                          ),
                        if (full != null) _NaturalSize(image: full, onSize: (s) => _natural = s),
                      ],
                    ),
                  ),
                ),
                PositionedDirectional(
                  end: 8,
                  bottom: 8,
                  child: IgnorePointer(
                    ignoring: !(_hover || !isDesktopPlatform),
                    child: AnimatedOpacity(
                      opacity: _hover ? 1 : 0,
                      duration: MamMotion.of(context, MamMotion.fast),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ZoomButton(
                              icon: LucideIcons.minus,
                              tip: l10n.assetZoomOut,
                              onTap: () => _zoomTo(_zoom / 1.5),
                            ),
                            SizedBox(
                              width: 44,
                              child: Text(
                                '${(_zoom * 100).round()}%',
                                textAlign: TextAlign.center,
                                style: MamType.mono(size: 11, color: Colors.white),
                              ),
                            ),
                            _ZoomButton(
                              icon: LucideIcons.plus,
                              tip: l10n.assetZoomIn,
                              onTap: () => _zoomTo(_zoom * 1.5),
                            ),
                            _ZoomButton(
                              icon: LucideIcons.searchCheck,
                              tip: l10n.assetActualPixels,
                              onTap: () => _zoomTo(_actualSize()),
                            ),
                            _ZoomButton(icon: LucideIcons.maximize, tip: l10n.assetFit, onTap: () => _zoomTo(1)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Reports an image's pixel size once it is known.
class _NaturalSize extends StatefulWidget {
  const _NaturalSize({required this.image, required this.onSize});
  final ImageProvider image;
  final ValueChanged<Size> onSize;

  @override
  State<_NaturalSize> createState() => _NaturalSizeState();
}

class _NaturalSizeState extends State<_NaturalSize> {
  ImageStream? _stream;
  late final _listener = ImageStreamListener((info, _) {
    widget.onSize(Size(info.image.width.toDouble(), info.image.height.toDouble()));
  }, onError: (_, _) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream?.removeListener(_listener);
    _stream = widget.image.resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _ZoomButton extends StatefulWidget {
  const _ZoomButton({required this.icon, required this.tip, required this.onTap});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  State<_ZoomButton> createState() => _ZoomButtonState();
}

class _ZoomButtonState extends State<_ZoomButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: widget.tip,
    waitDuration: MamMotion.tooltip,
    child: Semantics(
      button: true,
      label: widget.tip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 28,
            height: 28,
            color: _hover ? Colors.white.withValues(alpha: 0.1) : Colors.transparent,
            child: Icon(widget.icon, size: 16, color: Colors.white),
          ),
        ),
      ),
    ),
  );
}

// ---- documents ----------------------------------------------------------------------------------

const _textKinds = {
  'txt',
  'srt',
  'vtt',
  'stl',
  'scc',
  'ttml',
  'dfxp',
  'xml',
  'json',
  'md',
  'log',
  'ass',
  'ssa',
  'sub',
  'edl',
  'ale',
};
const _maxText = 2000000;

/// What can be shown inline: text formats as text; PDFs and Office files in Quick Look (the web
/// shows them in the browser's PDF viewer and its Office viewers).
enum DocumentKind { pdf, text, office }

DocumentKind? documentKind(CloudAsset a) {
  final e = a.format.toLowerCase();
  if (e == 'pdf') return DocumentKind.pdf;
  final type = '${a.raw['type'] ?? ''}';
  if (_textKinds.contains(e) || type == 'Subtitle' || type == 'Closed_Caption') return DocumentKind.text;
  if (const {
    'docx',
    'docm',
    'dotx',
    'dotm',
    'xlsx',
    'xlsm',
    'xlsb',
    'xls',
    'xltx',
    'ods',
    'csv',
    'tsv',
    'pptx',
    'pptm',
    'ppsx',
    'potx',
  }.contains(e)) {
    return DocumentKind.office;
  }
  return null;
}

/// Inline document preview: caption, XML and other text files are read as text; anything else
/// shows its thumbnail with a download button, and Quick Look where the system has it.
class AssetDocumentViewer extends ConsumerStatefulWidget {
  const AssetDocumentViewer({super.key, required this.asset, required this.onDownload});
  final CloudAsset asset;
  final VoidCallback onDownload;

  @override
  ConsumerState<AssetDocumentViewer> createState() => _AssetDocumentViewerState();
}

class _AssetDocumentViewerState extends ConsumerState<AssetDocumentViewer> {
  String? _text;
  String? _error;
  var _busy = false;

  /// The address the file is read from is known (or there is nothing to read).
  var _ready = false;

  DocumentKind? get _kind => documentKind(widget.asset);

  @override
  void initState() {
    super.initState();
    final kind = _kind;
    if (kind == null) {
      _ready = true;
    } else if (kind == DocumentKind.text) {
      unawaited(_readText());
    } else {
      unawaited(_resolve());
    }
  }

  /// Asks for the file's address first, as the web does before it shows it.
  Future<void> _resolve() async {
    try {
      if (widget.asset.proxyUrl == null) await ref.read(cloudApiProvider).downloadLink(widget.asset.id);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _ready = true);
    }
  }

  Future<void> _readText() async {
    setState(() => _busy = true);
    try {
      final path = await ref.read(cloudDownloadsProvider.notifier).fetchForPreview(widget.asset);
      var body = await File(path)
          .readAsString()
          .catchError((Object _) async => String.fromCharCodes(await File(path).readAsBytes()));
      if (body.length > _maxText) body = '${body.substring(0, _maxText)}\n\n…';
      if (mounted) setState(() => _text = body);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on FileSystemException {
      if (mounted) setState(() => _error = context.l10n.assetFileUnreadable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Reads the file (once, into a cache) and shows it in Quick Look.
  Future<void> _quickLook() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final path = await ref.read(cloudDownloadsProvider.notifier).fetchForPreview(widget.asset);
      await ref.read(platformServicesProvider).quickLook([path]);
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on FileSystemException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.cloudDownloadFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final kind = _kind;
    if (kind == DocumentKind.text && _error == null) {
      if (_text == null) {
        return ColoredBox(
          color: c.mediaBg,
          child: const Center(child: MamSpinner(size: 24)),
        );
      }
      return ColoredBox(
        color: c.surface1,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            _text!,
            style: MamType.mono(size: MamType.xs, color: c.fg).copyWith(height: 1.625),
          ),
        ),
      );
    }
    if (!_ready) {
      return ColoredBox(
        color: c.mediaBg,
        child: const Center(child: MamSpinner(size: 24)),
      );
    }
    final quickLook = isApplePlatform && kind != null && kind != DocumentKind.text && _error == null;
    return CallbackShortcuts(
      bindings: {if (quickLook) const SingleActivator(LogicalKeyboardKey.space): () => unawaited(_quickLook())},
      child: Focus(
        autofocus: quickLook,
        child: ColoredBox(
          color: c.mediaBg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(opacity: 0.3, child: AssetThumb(asset: widget.asset, iconSize: 64)),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.fileText, size: 24, color: Colors.white.withValues(alpha: 0.9)),
                        const SizedBox(height: 8),
                        Text(
                          _error ?? (quickLook ? l10n.cloudQuickLookHint : l10n.assetCannotPreviewApp),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: MamType.sm, color: Colors.white.withValues(alpha: 0.9)),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (quickLook) ...[
                              MamButton(
                                size: MamButtonSize.sm,
                                icon: _busy ? null : LucideIcons.eye,
                                label: l10n.assetQuickLook,
                                onPressed: _busy ? null : () => unawaited(_quickLook()),
                              ),
                              const SizedBox(width: 6),
                            ],
                            MamButton(
                              size: MamButtonSize.sm,
                              icon: LucideIcons.download,
                              label: l10n.assetDownload,
                              onPressed: widget.onDownload,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The web's `Thumb`: the asset's thumbnail on the media background, or its type icon in the
/// type's colour (with the format badge for documents) when there is none.
class AssetThumb extends ConsumerWidget {
  const AssetThumb({super.key, required this.asset, this.iconSize = 32, this.cover = false});
  final CloudAsset asset;
  final double iconSize;
  final bool cover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final (icon, tone) = switch (asset.kind) {
      CloudMediaKind.video => (LucideIcons.film, c.typeVideo),
      CloudMediaKind.image => (LucideIcons.image, c.typeImage),
      CloudMediaKind.audio => (LucideIcons.music, c.typeAudio),
      CloudMediaKind.other => (LucideIcons.fileText, c.typeDoc),
    };
    final badge = asset.kind == CloudMediaKind.other ? _badge(asset.format) : null;
    final fallback = Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: tone),
          if (badge != null) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: badge.$2, borderRadius: BorderRadius.circular(4)),
              child: Text(
                badge.$1,
                style: MamType.mono(size: 10, color: Colors.white, weight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
    final raw = asset.thumbnailUrl;
    final client = ref.watch(cloudClientProvider);
    final usable = raw != null && asset.ready && isPublicMediaUrl(raw, client.server);
    return ColoredBox(
      color: c.mediaBg,
      child: !usable
          ? fallback
          : Image.network(
              client.absolute(raw),
              headers: client.mediaHeaders(client.absolute(raw)),
              fit: cover ? BoxFit.cover : BoxFit.contain,
              errorBuilder: (_, _, _) => fallback,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : Opacity(opacity: 0.4, child: fallback),
            ),
    );
  }

  /// Format label and the colour people know it by (the web's `fileBadge`).
  static (String, Color)? _badge(String format) {
    final e = format.toLowerCase();
    if (e.isEmpty || e.length > 5) return null;
    final color = RegExp(r'^(docx?|docm|dotx|rtf|odt)$').hasMatch(e)
        ? const Color(0xFF2B6CC4)
        : RegExp(r'^(xlsx?|xlsm|xlsb|ods|csv|tsv)$').hasMatch(e)
        ? const Color(0xFF1F8A4C)
        : RegExp(r'^(pptx?|pptm|ppsx|odp|key)$').hasMatch(e)
        ? const Color(0xFFD2552B)
        : e == 'pdf'
        ? const Color(0xFFC8211C)
        : const Color(0xFF5B6472);
    return (e.toUpperCase(), color);
  }
}
