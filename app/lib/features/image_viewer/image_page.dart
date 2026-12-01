import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../platform/export_file.dart';
import '../../shared/layout/breakpoints.dart';
import '../../app/theme.dart';
import '../../domain/entities/model_descriptor.dart';
import '../../data/db/item_store.dart';
import '../../domain/entities/video_item.dart';
import '../../shared/widgets/notice_banner.dart';
import '../library/library_controller.dart';
import '../library/widgets/item_menu.dart';
import '../library/media_files.dart';
import '../models/models_controller.dart';
import '../settings/settings_controller.dart';
import '../setup/setup_page.dart';
import '../script/script_controller.dart';
import '../script/widgets/script_panel.dart' show depthLabel;
import 'keywords.dart';
import 'mask_art.dart';
import 'widgets/image_side_panel.dart';

/// A still image with everything the analysis found: the description, keywords and
/// every located object with its mask. Selecting a keyword or an object lights up
/// its mask and dims the rest of the image.
class ImagePage extends ConsumerStatefulWidget {
  const ImagePage({super.key, required this.imageId, this.select});
  final String imageId;

  /// Annotation id to select on open (from a search result).
  final String? select;

  @override
  ConsumerState<ImagePage> createState() => _ImagePageState();
}

class _ImagePageState extends ConsumerState<ImagePage> with SingleTickerProviderStateMixin {
  final _zoom = TransformationController();
  late final AnimationController _zoomAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  Animation<Matrix4>? _zoomTween;
  final _focus = FocusNode();

  final _arts = <String, MaskArt>{};
  List<Annotation>? _artsFor;
  Set<String> _selected = {};
  Set<String> _keywords = {};
  String? _hovered;
  bool _showAll = false;
  double _opacity = 0.75;
  bool _outlines = true;
  bool _appliedSelect = false;
  Size _view = Size.zero;
  Size _content = Size.zero;

  @override
  void initState() {
    super.initState();
    if (ref.read(libraryProvider).byId(widget.imageId) != null) {
      ref.read(libraryProvider).store.markOpened(widget.imageId); // "Recently opened"
    }
    _zoomAnim.addListener(() {
      final t = _zoomTween;
      if (t != null) _zoom.value = t.value;
    });
  }

  @override
  void dispose() {
    for (final a in _arts.values) {
      a.dispose();
    }
    _zoomAnim.dispose();
    _zoom.dispose();
    _focus.dispose();
    _sheet.dispose();
    super.dispose();
  }

  /// Builds the drawable masks of new objects (once per object).
  void _ensureArts(List<Annotation> objects) {
    if (identical(objects, _artsFor)) return;
    _artsFor = objects;
    final ids = objects.map((o) => o.id).toSet();
    for (final id in _arts.keys.where((id) => !ids.contains(id)).toList()) {
      _arts.remove(id)?.dispose();
    }
    for (final (i, o) in objects.indexed) {
      final mask = o.region?.mask;
      if (mask == null || _arts.containsKey(o.id)) continue;
      unawaited(
        MaskArt.build(mask, objectColor(i)).then((art) {
          if (!mounted || !identical(_artsFor, objects)) {
            art.dispose();
            return;
          }
          setState(() => _arts[o.id] = art);
        }),
      );
    }
  }

  void _selectObjects(Set<String> ids, {bool zoom = false, List<Annotation> objects = const []}) {
    setState(() {
      _selected = ids;
      _keywords = {};
    });
    if (zoom && ids.length == 1) {
      final o = objects.where((o) => o.id == ids.first).firstOrNull;
      if (o?.region != null) _zoomTo(o!.region!);
    }
  }

  void _toggleKeyword(String keyword, List<Annotation> objects, {required bool additive}) {
    final next = additive
        ? ({..._keywords}..toggle(keyword))
        : (_keywords.length == 1 && _keywords.contains(keyword) ? <String>{} : {keyword});
    setState(() {
      _keywords = next;
      _selected = {
        for (final k in next)
          for (final o in objects)
            if (keywordMatchesObject(k, o)) o.id,
      };
    });
  }

  void _clear() => setState(() {
    _selected = {};
    _keywords = {};
  });

  void _animateZoom(Matrix4 to) {
    _zoomTween = Matrix4Tween(
      begin: _zoom.value,
      end: to,
    ).animate(CurvedAnimation(parent: _zoomAnim, curve: Curves.easeOutCubic));
    _zoomAnim.forward(from: 0);
  }

  void _zoomTo(ObjectRegion r) {
    if (_content.isEmpty || _view.isEmpty) return;
    final offset = Offset((_view.width - _content.width) / 2, (_view.height - _content.height) / 2);
    final box = Rect.fromLTRB(
      offset.dx + r.left * _content.width,
      offset.dy + r.top * _content.height,
      offset.dx + r.right * _content.width,
      offset.dy + r.bottom * _content.height,
    );
    final scale = (math.min(_view.width / box.width, _view.height / box.height) * 0.7).clamp(1.0, 6.0);
    final center = box.center;
    _animateZoom(
      Matrix4.identity()
        ..translateByDouble(_view.width / 2 - center.dx * scale, _view.height / 2 - center.dy * scale, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1),
    );
  }

  void _fit() => _animateZoom(Matrix4.identity());

  (DateTime, Offset)? _lastTap;

  /// The image's one-line description (the sheet's smallest state).
  String _summary(VideoAnalysisState analysis) =>
      analysis.annotations.where((a) => a.kind == 'scene').firstOrNull?.text ?? context.l10n.tabDetails;

  /// Double tap: zoom in around [point] (in the view), or back to the whole image.
  void _toggleZoomAt(Offset point) {
    if (_zoom.value.getMaxScaleOnAxis() > 1.01) return _fit();
    const scale = 2.5;
    _animateZoom(
      Matrix4.identity()
        ..translateByDouble(-point.dx * (scale - 1), -point.dy * (scale - 1), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1),
    );
  }

  /// Phones: mask options in a sheet instead of a row of controls under the image.
  void _maskOptions(List<Annotation> objects) => unawaited(
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          void both(VoidCallback f) {
            setState(f);
            setSheet(() {});
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
              child: _CanvasControls(
                objects: objects.length,
                masks: _arts.length,
                showAll: _showAll,
                opacity: _opacity,
                outlines: _outlines,
                selected: _selected.length,
                onShowAll: (v) => both(() => _showAll = v),
                onOpacity: (v) => both(() => _opacity = v),
                onOutlines: (v) => both(() => _outlines = v),
                onClear: _selected.isEmpty ? null : () => both(_clear),
                onFit: () {
                  _fit();
                  Navigator.pop(context);
                },
              ),
            ),
          );
        },
      ),
    ),
  );

  final _sheet = DraggableScrollableController();

  /// The object under a point (0..1 of the image): the smallest one containing it.
  String? _hit(Offset normalized, List<Annotation> objects) {
    Annotation? best;
    var bestArea = double.infinity;
    for (final o in objects) {
      final r = o.region;
      if (r == null) continue;
      final art = _arts[o.id];
      final inside = art != null
          ? art.contains(normalized.dx, normalized.dy)
          : normalized.dx >= r.left && normalized.dx <= r.right && normalized.dy >= r.top && normalized.dy <= r.bottom;
      if (!inside) continue;
      final area = art?.coverage ?? r.width * r.height;
      if (area < bestArea) {
        best = o;
        bestArea = area;
      }
    }
    return best?.id;
  }

  Future<void> _export(VideoItem image, VideoAnalysis analysis) async {
    final scene = analysis.annotations.where((a) => a.kind == 'scene').firstOrNull;
    final doc = {
      'image': image.path,
      'width': image.width,
      'height': image.height,
      if (scene != null) 'description': scene.text,
      if (scene?.scene != null) 'details': scene!.scene!.toJson(),
      'keywords': [for (final k in analysis.keywords) k.keyword],
      'objects': [
        for (final o in analysis.annotations.where((a) => a.kind == 'object'))
          {
            'label': o.label,
            'keywords': o.keywords,
            if (o.region != null) 'box': [o.region!.left, o.region!.top, o.region!.right, o.region!.bottom],
            if (o.region?.mask != null)
              'mask': {'width': o.region!.mask!.width, 'height': o.region!.mask!.height, 'rle': o.region!.mask!.rle},
          },
      ],
    };
    await exportTextFile(
      context,
      '${p.basenameWithoutExtension(image.name)}.analysis.json',
      const JsonEncoder.withIndent('  ').convert(doc),
    );
  }

  static const _images = LibraryQuery(kind: KindFilter.images);

  /// The next (+1) or previous (-1) image of the library, wrapping around.
  void _go(ItemStore store, VideoItem current, int step) {
    final next =
        store.neighbour(current.id, _images, step) ??
        (step > 0 ? store.ids(_images, limit: 1) : store.ids(_images, offset: store.count(_images) - 1, limit: 1))
            .firstOrNull;
    if (next == null || next == current.id) return;
    context.pushReplacement('/local/image/$next');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final library = watchLibraryItem(ref, widget.imageId);
    final controller = ref.read(libraryProvider.notifier);
    final image = library.byId(widget.imageId);
    if (image == null) return Center(child: Text(l10n.videoNotFound));
    final analysis = ref.watch(videoAnalysisProvider(widget.imageId));
    final objects = analysis.of('object');
    _ensureArts(objects);
    if (!_appliedSelect && widget.select != null && objects.isNotEmpty) {
      _appliedSelect = true;
      final id = widget.select!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && objects.any((o) => o.id == id)) _selectObjects({id}, zoom: true, objects: objects);
      });
    }
    final status = controller.analysisStateOf(image);
    final progress = library.analysis[image.id];
    final running = status == AnalysisState.analyzing || status == AnalysisState.queued;
    final store = library.store;
    final imageCount = store.count(_images);
    final hasVlm = ref.watch(activeModelProvider(ModelRole.verifier)) != null;
    final hasSegmenter = ref.watch(activeModelProvider(ModelRole.segmenter)) != null;
    final missingModels = !hasVlm || !hasSegmenter;
    // Which notice explains the missing objects: only what is actually missing, and no
    // "install" advice when no vision-language model fits this device at all.
    final vlmFits =
        recommendedModelId(
          ref.watch(modelsProvider).catalog,
          ModelRole.verifier,
          ref.watch(deviceMemoryLimitProvider),
        ) !=
        null;
    final String noticeText;
    if (!hasVlm && !vlmFits) {
      noticeText = l10n.deviceTooSmallForVlm;
    } else if (!hasVlm && hasSegmenter) {
      noticeText = l10n.objectsNeedVlm;
    } else if (hasVlm && !hasSegmenter) {
      noticeText = l10n.masksNeedSegmenter;
    } else {
      noticeText = l10n.masksNeedModels;
    }
    // Photos items and HEIC/RAW photos are shown from a written-out copy (the poster
    // stands in while it is made).
    final local = MediaFiles.isCached(image) ? ref.watch(localMediaProvider(image)) : AsyncData<String?>(image.path);
    final shown = local.value ?? (local.isLoading ? image.posterPath : null);
    final file = shown == null ? null : File(shown);
    final readable = file != null && file.existsSync();

    final canvas = LayoutBuilder(
      builder: (context, c) {
        _view = c.biggest;
        final aspect = image.width > 0 && image.height > 0 ? image.width / image.height : 16 / 9;
        var w = c.maxWidth, h = c.maxWidth / aspect;
        if (h > c.maxHeight) {
          h = c.maxHeight;
          w = h * aspect;
        }
        _content = Size(w, h);
        return ClipRect(
          child: InteractiveViewer(
            transformationController: _zoom,
            minScale: 0.5,
            maxScale: 12,
            // Not zoomed in: a swipe goes to the next or previous image.
            onInteractionEnd: (d) {
              final vx = d.velocity.pixelsPerSecond.dx;
              if (_zoom.value.getMaxScaleOnAxis() <= 1.01 && d.pointerCount <= 1 && vx.abs() > 700) {
                _go(store, image, vx < 0 ? 1 : -1);
              }
            },
            child: SizedBox(
              width: c.maxWidth,
              height: c.maxHeight,
              child: Center(
                child: SizedBox(
                  width: w,
                  height: h,
                  child: MouseRegion(
                    cursor: _hovered != null ? SystemMouseCursors.click : MouseCursor.defer,
                    onHover: (e) {
                      final id = _hit(Offset(e.localPosition.dx / w, e.localPosition.dy / h), objects);
                      if (id != _hovered) setState(() => _hovered = id);
                    },
                    onExit: (_) {
                      if (_hovered != null) setState(() => _hovered = null);
                    },
                    child: GestureDetector(
                      onTapUp: (d) {
                        // A second tap soon after: zoom in there (or back out). Taps act at
                        // once (no waiting to see whether a double tap follows).
                        final now = DateTime.now();
                        final last = _lastTap;
                        _lastTap = (now, d.localPosition);
                        if (last != null &&
                            now.difference(last.$1) < const Duration(milliseconds: 300) &&
                            (last.$2 - d.localPosition).distance < 40) {
                          _lastTap = null;
                          _toggleZoomAt(d.localPosition + Offset((c.maxWidth - w) / 2, (c.maxHeight - h) / 2));
                          return;
                        }
                        final id = _hit(Offset(d.localPosition.dx / w, d.localPosition.dy / h), objects);
                        if (id == null) {
                          _clear();
                        } else {
                          final additive =
                              HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isControlPressed;
                          _selectObjects(additive ? ({..._selected}..toggle(id)) : {id});
                        }
                      },
                      // Touch: hold to add an object to the selection (or take it out).
                      onLongPressStart: (d) {
                        final id = _hit(Offset(d.localPosition.dx / w, d.localPosition.dy / h), objects);
                        if (id == null) return;
                        unawaited(HapticFeedback.selectionClick());
                        _selectObjects({..._selected}..toggle(id));
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (readable)
                            Image.file(
                              file,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                              cacheWidth: image.width > 0 ? math.min(image.width, 3000) : null,
                              gaplessPlayback: true,
                            )
                          else
                            ColoredBox(color: theme.colorScheme.surfaceContainerHigh),
                          RepaintBoundary(
                            child: CustomPaint(
                              painter: MaskPainter(
                                objects: objects,
                                arts: Map.of(_arts),
                                selected: _selected,
                                hovered: _hovered,
                                showAll: _showAll,
                                opacity: _opacity,
                                outlines: _outlines,
                                labelStyle: (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    final Widget? notice = !readable && !local.isLoading
        ? NoticeBanner(tone: NoticeTone.error, message: l10n.fileMissing(image.path))
        : status == AnalysisState.analyzed && objects.isEmpty && missingModels
        ? NoticeBanner(
            tone: NoticeTone.info,
            icon: Icons.select_all_rounded,
            message: noticeText,
            action: !hasVlm && !vlmFits
                ? null
                : FilledButton.tonal(
                    onPressed: () => openModelSetup(context, ref),
                    child: Text(ref.read(settingsProvider).developerMode ? l10n.openModels : l10n.setupShowProgress),
                  ),
          )
        : null;

    Widget mainWith({required bool withNotice}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (withNotice && notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.md),
            child: notice,
          ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ItemContextMenu(
              item: image,
              child: ColoredBox(color: Colors.black, child: canvas),
            ),
          ),
        ),
        const SizedBox(height: Gap.sm),
        _CanvasControls(
          objects: objects.length,
          masks: _arts.length,
          showAll: _showAll,
          opacity: _opacity,
          outlines: _outlines,
          selected: _selected.length,
          onShowAll: (v) => setState(() => _showAll = v),
          onOpacity: (v) => setState(() => _opacity = v),
          onOutlines: (v) => setState(() => _outlines = v),
          onClear: _selected.isEmpty ? null : _clear,
          onFit: _fit,
        ),
      ],
    );

    final side = ImageSidePanel(
      image: image,
      analysis: analysis,
      objects: objects,
      status: status,
      progress: progress,
      error: library.analysisFailed[image.id],
      selectedObjects: _selected,
      selectedKeywords: _keywords,
      hovered: _hovered,
      onKeyword: (k, additive) => _toggleKeyword(k, objects, additive: additive),
      onObject: (id, additive) =>
          _selectObjects(additive ? ({..._selected}..toggle(id)) : {id}, zoom: !additive, objects: objects),
      onHoverObject: (id) => setState(() => _hovered = id),
      onAnalyze: (depth) => unawaited(controller.analyze(image.id, depth: depth)),
      onCancel: () => controller.cancelAnalysis(image.id),
    );

    // A page of its own (the route behind it must not show through).
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _clear,
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(store, image, -1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(store, image, 1),
          const SingleActivator(LogicalKeyboardKey.keyM): () => setState(() => _showAll = !_showAll),
          const SingleActivator(LogicalKeyboardKey.digit0): _fit,
        },
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                image: image,
                running: running,
                progress: progress,
                canExport: analysis.analysis != null && analysis.annotations.isNotEmpty,
                position: store.positionOf(image.id, _images),
                count: imageCount,
                onBack: () => context.canPop() ? context.pop() : context.go('/local'),
                onPrevious: imageCount > 1 ? () => _go(store, image, -1) : null,
                onNext: imageCount > 1 ? () => _go(store, image, 1) : null,
                onExport: () => unawaited(_export(image, analysis.analysis!)),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    // Phones: the image fills the page; details, keywords and objects are in a
                    // sheet over it that can be pulled up.
                    if (MediaQuery.sizeOf(context).shortestSide < 600) {
                      const peek = 0.34;
                      return Stack(
                        children: [
                          Positioned.fill(
                            bottom: c.maxHeight * 0.14,
                            child: ItemContextMenu(
                              item: image,
                              child: ColoredBox(color: Colors.black, child: canvas),
                            ),
                          ),
                          if (notice != null) Positioned(top: Gap.sm, left: Gap.md, right: Gap.md, child: notice),
                          if (objects.isNotEmpty)
                            Positioned(
                              top: notice == null ? Gap.sm : null,
                              bottom: notice == null ? null : c.maxHeight * peek + Gap.sm,
                              right: Gap.sm,
                              child: IconButton.filledTonal(
                                tooltip: l10n.maskOptions,
                                onPressed: () => _maskOptions(objects),
                                icon: const Icon(Icons.layers_outlined),
                              ),
                            ),
                          DraggableScrollableSheet(
                            controller: _sheet,
                            initialChildSize: peek,
                            minChildSize: 0.14,
                            maxChildSize: 0.92,
                            snap: true,
                            snapSizes: const [peek, 0.6],
                            builder: (context, scroll) => Material(
                              elevation: 6,
                              color: theme.colorScheme.surface,
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  // The handle drags the sheet (its own lists scroll inside).
                                  SingleChildScrollView(
                                    controller: scroll,
                                    physics: const ClampingScrollPhysics(),
                                    child: SizedBox(
                                      height: 22,
                                      width: double.infinity,
                                      child: Center(
                                        child: Container(
                                          width: 36,
                                          height: 4,
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.outlineVariant,
                                            borderRadius: BorderRadius.circular(2),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Pulled down to its smallest: a line to pull it up again.
                                  Expanded(
                                    child: LayoutBuilder(
                                      builder: (context, sheet) => sheet.maxHeight < 150
                                          ? Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                                              child: Text(
                                                image.analyzedDepth == null ? l10n.tabDetails : _summary(analysis),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodyMedium,
                                              ),
                                            )
                                          : side,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    }
                    if (c.maxWidth >= 980) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.lg, Gap.xl),
                              child: mainWith(withNotice: true),
                            ),
                          ),
                          const VerticalDivider(width: 1),
                          SizedBox(width: 380, child: side),
                        ],
                      );
                    }
                    // Stacked (phones, narrow windows): the image takes the height it needs (with its
                    // controls) up to about half the screen; the details panel gets the rest.
                    final aspect = image.width > 0 && image.height > 0 ? image.width / image.height : 16 / 9;
                    final imageHeight = math.min(c.maxHeight * 0.55, (c.maxWidth - 2 * Gap.lg) / aspect + 118);
                    // A notice sits above the image here, so it never squeezes the picture.
                    return Column(
                      children: [
                        if (notice != null)
                          Padding(padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.sm), child: notice),
                        SizedBox(
                          height: imageHeight,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.sm),
                            child: mainWith(withNotice: false),
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(child: side),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension<T> on Set<T> {
  void toggle(T value) {
    if (!remove(value)) add(value);
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.image,
    required this.running,
    required this.progress,
    required this.canExport,
    required this.position,
    required this.count,
    required this.onBack,
    required this.onPrevious,
    required this.onNext,
    required this.onExport,
  });

  final VideoItem image;
  final bool running;
  final IndexProgress? progress;
  final bool canExport;
  final int position;
  final int count;
  final VoidCallback onBack;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final meta = [
      if (image.width > 0) '${image.width}×${image.height}',
      if (image.objectCount > 0) l10n.statusObjects(image.objectCount),
      if (image.analyzedDepth != null) depthLabel(context, image.analyzedDepth!),
    ].join('  ·  ');
    final compact = WindowSize.of(context).isCompact;
    final touch = isTouchPlatform(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(Gap.xs, Gap.sm, compact ? Gap.xs : Gap.xl, Gap.sm),
          child: Row(
            children: [
              IconButton(tooltip: l10n.back, onPressed: onBack, icon: const Icon(Icons.arrow_back_rounded)),
              const SizedBox(width: Gap.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(image.name, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      running ? l10n.imageAnalyzingStage(imageStageLabel(context, progress?.stage ?? 'queued')) : meta,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (count > 1) ...[
                IconButton(
                  tooltip: touch ? l10n.previousImage : '${l10n.previousImage} (←)',
                  onPressed: onPrevious,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                if (!compact)
                  Text(
                    '${position + 1} / $count',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                IconButton(
                  tooltip: touch ? l10n.nextImage : '${l10n.nextImage} (→)',
                  onPressed: onNext,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                if (!compact) const SizedBox(width: Gap.sm),
              ],
              if (compact)
                IconButton(
                  tooltip: l10n.export,
                  onPressed: canExport ? onExport : null,
                  icon: const Icon(Icons.ios_share_rounded),
                )
              else
                OutlinedButton.icon(
                  onPressed: canExport ? onExport : null,
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: Text(l10n.export),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 2,
          child: running
              ? LinearProgressIndicator(value: progress?.stage == 'queued' ? null : progress?.fraction)
              : null,
        ),
      ],
    );
  }
}

class _CanvasControls extends StatelessWidget {
  const _CanvasControls({
    required this.objects,
    required this.masks,
    required this.showAll,
    required this.opacity,
    required this.outlines,
    required this.selected,
    required this.onShowAll,
    required this.onOpacity,
    required this.onOutlines,
    required this.onClear,
    required this.onFit,
  });

  final int objects;
  final int masks;
  final bool showAll;
  final double opacity;
  final bool outlines;
  final int selected;
  final ValueChanged<bool> onShowAll;
  final ValueChanged<double> onOpacity;
  final ValueChanged<bool> onOutlines;
  final VoidCallback? onClear;
  final VoidCallback onFit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final touch = isTouchPlatform(context); // no keyboard shortcuts to mention
    return Wrap(
      spacing: Gap.md,
      runSpacing: Gap.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilterChip(
          avatar: const Icon(Icons.layers_outlined, size: 16),
          label: Text(touch ? l10n.showAllMasks : '${l10n.showAllMasks} (M)'),
          selected: showAll,
          onSelected: objects == 0 ? null : onShowAll,
        ),
        FilterChip(
          avatar: const Icon(Icons.border_style_rounded, size: 16),
          label: Text(l10n.maskOutlines),
          selected: outlines,
          onSelected: masks == 0 ? null : onOutlines,
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.opacity_rounded, size: 16, color: muted),
            SizedBox(
              width: 120,
              child: Slider(value: opacity, min: 0.2, max: 1, onChanged: masks == 0 ? null : onOpacity),
            ),
          ],
        ),
        if (onClear != null)
          TextButton.icon(
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 16),
            label: Text(l10n.clearSelection(selected)),
          ),
        IconButton(
          tooltip: touch ? l10n.fitImage : '${l10n.fitImage} (0)',
          onPressed: onFit,
          icon: const Icon(Icons.fit_screen_outlined, size: 20),
        ),
        Text(
          objects == 0 ? l10n.noObjectsYet : l10n.objectsAndMasks(objects, masks),
          style: TextStyle(color: muted, fontSize: 12.5),
        ),
      ],
    );
  }
}

/// Plain name of an image analysis step.
String imageStageLabel(BuildContext context, String stage) {
  final l10n = context.l10n;
  return switch (stage) {
    'queued' => l10n.statusQueued,
    'decoding' => l10n.stageDecoding,
    'embedding' => l10n.stageEmbedding,
    'tags' => l10n.stageTags,
    'loading_describer' => l10n.stageLoadingVlm,
    'describing' => l10n.stageDescribing,
    'loading_segmenter' => l10n.stageLoadingSegmenter,
    'masking' => l10n.stageMasking,
    _ => l10n.stagePreparing,
  };
}
