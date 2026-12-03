import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../people/face_data.dart' show ToastVariant, showToast;
import 'image_save.dart';
import 'image_transform.dart';

export 'image_transform.dart' show Adjust, Edits, isEditableImage;

/// What the editor starts with (Find: "rotate it left", "crop to square", "make it brighter").
class EditorPreset {
  const EditorPreset({this.edits, this.aspect});
  final Edits? edits;

  /// A crop shape of [aspects], applied once the picture is loaded.
  final String? aspect;
}

/// Whether the editor can open [asset]: a picture the platform can decode, its upload done.
bool isEditableAsset(CloudAsset asset) =>
    asset.kind == CloudMediaKind.image && asset.ready && isEditableImage('Image', asset.extension, asset.name);

/// Opens the image editor (the web's `components/image-edit/image-editor.tsx`) for [asset]:
/// crop, turn, mirror, light and colour; saved as a new picture next to the original or in its
/// collection, with its tags and metadata.
Future<void> openImageEditor(BuildContext context, CloudAsset asset, {EditorPreset? preset}) =>
    showMamDialog<void>(context, builder: (_) => ImageEditor(asset: asset, preset: preset));

class ImageEditor extends ConsumerStatefulWidget {
  const ImageEditor({super.key, required this.asset, this.preset});
  final CloudAsset asset;
  final EditorPreset? preset;

  @override
  ConsumerState<ImageEditor> createState() => _ImageEditorState();
}

class _ImageEditorState extends ConsumerState<ImageEditor> {
  ui.Image? _image;
  bool _preview = false;
  String? _loadError;
  late Edits _edits = widget.preset?.edits ?? noEdits;
  late String _aspect = widget.preset?.aspect ?? 'free';
  bool _fitted = false;
  bool _compare = false;
  SaveMode _mode = SaveMode.copy;
  bool _copyInfo = true;
  bool _saving = false;
  String? _folder;
  bool _canWrite = true;
  final _focus = FocusNode(debugLabel: 'image-editor');
  int _load = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_open(false));
    final bin = widget.asset.binId ?? 0;
    if (bin > 0) {
      unawaited(
        ref.read(cloudApiProvider).binsById([bin]).then((b) {
          if (!mounted) return;
          setState(() {
            _folder = b.firstOrNull?.name;
            _canWrite = b.firstOrNull?.canWrite ?? true;
          });
        }, onError: (Object _) {}),
      );
    }
  }

  Future<void> _open(bool preview) async {
    final mine = ++_load;
    try {
      final image = await decodePicture(ref.read(cloudApiProvider), widget.asset, preview: preview);
      if (!mounted || mine != _load) return image.dispose();
      setState(() {
        _image?.dispose();
        _image = image;
        _preview = preview;
      });
      // A preset crop shape is fitted once the picture's size is known.
      final aspect = widget.preset?.aspect;
      if (!_fitted && aspect != null) {
        _fitted = true;
        final o = orientedSize(image.width, image.height, _edits.rotate);
        setState(() => _edits = _edits.copyWith(crop: cropToAspect(fullCrop, _ratio(aspect, o), o)));
      }
    } on Object catch (e) {
      if (mounted && mine == _load) setState(() => _loadError = e is CloudException ? e.message : '$e');
    }
  }

  @override
  void dispose() {
    _load++;
    _image?.dispose();
    _focus.dispose();
    super.dispose();
  }

  ({int w, int h})? get _oriented =>
      _image == null ? null : orientedSize(_image!.width, _image!.height, _edits.rotate);

  double? _ratio(String id, [({int w, int h})? o]) {
    final a = aspects.firstWhere((x) => x.$1 == id, orElse: () => ('free', null)).$2;
    final size = o ?? _oriented;
    return a == -1 && size != null ? size.w / size.h : a;
  }

  void _turn(int dir) {
    final image = _image;
    if (image == null) return;
    setState(() {
      final next = rotateEdits(_edits, dir);
      // A fixed shape stays that shape on the turned picture.
      final o = orientedSize(image.width, image.height, next.rotate);
      _edits = _aspect != 'free' ? next.copyWith(crop: cropToAspect(next.crop, _ratio(_aspect, o), o)) : next;
    });
  }

  void _chooseAspect(String id) {
    final o = _oriented;
    setState(() {
      _aspect = id;
      if (o != null && id != 'free') _edits = _edits.copyWith(crop: cropToAspect(_edits.crop, _ratio(id, o), o));
    });
  }

  void _reset() => setState(() {
    _edits = noEdits;
    _aspect = 'free';
  });

  void _setAdjust(Adjust Function(Adjust a) change) =>
      setState(() => _edits = _edits.copyWith(adjust: change(_edits.adjust ?? noAdjust)));

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e.logicalKey == LogicalKeyboardKey.backslash) {
      if (e is KeyDownEvent && _image != null) setState(() => _compare = true);
      if (e is KeyUpEvent) setState(() => _compare = false);
      return KeyEventResult.handled;
    }
    if (e is! KeyDownEvent || _image == null) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) return KeyEventResult.ignored;
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.keyR:
        _turn(keys.isShiftPressed ? -1 : 1);
      case LogicalKeyboardKey.keyH:
        setState(() => _edits = flipEdits(_edits, 'h'));
      case LogicalKeyboardKey.keyV:
        setState(() => _edits = flipEdits(_edits, 'v'));
      case LogicalKeyboardKey.keyC:
        _chooseAspect(_aspect == 'free' ? 'original' : 'free');
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _save() async {
    final image = _image;
    if (image == null) return;
    final l = context.l10n;
    final api = ref.read(cloudApiProvider);
    final asset = widget.asset;
    final mode = _mode, copyInfo = _copyInfo, edits = _edits;
    setState(() => _saving = true);
    try {
      final file = await renderEdited(image, edits, asset);
      if (!mounted) return;
      showToast(
        context,
        l.iedSaving(file.name),
        description: mode == SaveMode.copy ? l.iedSavingCopy : l.iedSavingCollection,
        variant: ToastVariant.success,
      );
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      // The upload and the tags and metadata go on after the editor closes.
      unawaited(() async {
        void say(String title, [String? body, bool warn = false]) => messenger?.showSnackBar(
          SnackBar(content: Text(body == null ? title : '$title\n$body'), backgroundColor: warn ? const Color(0xFFB45309) : null),
        );
        try {
          final id = await uploadEdited(api, file.bytes, file.name, file.type, asset, mode);
          if (!copyInfo) return;
          if (id == null || id == asset.id) {
            say(l.iedSaved, l.iedInfoNotCopied, true);
            return;
          }
          try {
            await copyTagsAndMetadata(api, asset.id, id);
            say(l.iedInfoCopied(file.name));
          } on Object catch (e) {
            say(l.iedSavedInfoFailed, e is CloudException ? e.message : '$e', true);
          }
        } on Object catch (e) {
          say(l.iedCouldNotSave, e is CloudException ? e.message : '$e', true);
        }
      }());
    } on Object catch (e) {
      if (mounted) {
        showToast(context, l.iedCouldNotSave, description: e is CloudException ? e.message : '$e', variant: ToastVariant.destructive);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final image = _image;
    final adjust = _edits.adjust ?? noAdjust;
    final out = image == null ? null : cropPixels(_edits, (w: image.width, h: image.height));
    final output = outputFor(widget.asset.name, widget.asset.extension);
    final canSave = image != null && !isUnchanged(_edits) && _canWrite;
    final blocked = image != null && !_canWrite;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 768;

    final stage = Container(
      constraints: const BoxConstraints(minHeight: 240),
      color: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: image != null
                ? _Stage(
                    image: image,
                    edits: _compare ? noEdits : _edits,
                    cropping: !_compare,
                    aspect: _ratio(_aspect),
                    onCrop: (crop) => setState(() => _edits = _edits.copyWith(crop: crop)),
                  )
                : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l.iedCouldNotOpen(_loadError!),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: MamType.sm, color: Colors.white.withValues(alpha: 0.8)),
                          ),
                          const SizedBox(height: 12),
                          MamButton(
                            label: l.iedEditPreview,
                            onPressed: () {
                              setState(() => _loadError = null);
                              unawaited(_open(true));
                            },
                          ),
                        ],
                      ),
                    ),
                  )
                : const Center(child: MamSpinner(size: 16, color: Colors.white)),
          ),
          if (_compare)
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(6)),
                child: Text(l.iedOriginal, style: TextStyle(fontSize: MamType.xs, color: Colors.white)),
              ),
            ),
        ],
      ),
    );

    Widget section(String title, List<Widget> children, {Widget? trailing}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: MamType.label(context))),
            ?trailing,
          ],
        ),
        const SizedBox(height: 8),
        for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 8), w],
      ],
    );

    Widget slider(String label, IconData icon, double value, bool enabled, ValueChanged<double> onChanged) => Row(
      children: [
        Icon(icon, size: 14, color: c.fgFaint),
        const SizedBox(width: 8),
        SizedBox(width: 80, child: Text(label, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted))),
        Expanded(
          child: GestureDetector(
            onDoubleTap: enabled ? () => onChanged(0) : null,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                activeTrackColor: c.accent,
                inactiveTrackColor: c.surface4,
                thumbColor: Colors.white,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: Semantics(
                label: label,
                child: Slider(
                  min: -100,
                  max: 100,
                  divisions: 200,
                  value: value,
                  onChanged: enabled ? onChanged : null,
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text(
            value > 0 ? '+${value.round()}' : '${value.round()}',
            textAlign: TextAlign.end,
            style: MamType.mono(size: MamType.xs, color: c.fgFaint),
          ),
        ),
      ],
    );

    final tools = SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Semantics(
        label: l.iedTools,
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            section(l.iedCrop, [
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final (id, _) in aspects)
                    _ShapeButton(
                      label: _aspectLabel(id, l),
                      on: _aspect == id,
                      onTap: image == null ? null : () => _chooseAspect(id),
                    ),
                ],
              ),
              Text(l.iedCropHint, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
            ]),
            const SizedBox(height: 20),
            section(l.iedRotateMirror, [
              Row(
                children: [
                  Expanded(
                    child: MamButton(
                      label: l.iedLeft,
                      icon: LucideIcons.rotateCcw,
                      size: MamButtonSize.sm,
                      tooltip: 'Shift+R',
                      expand: true,
                      onPressed: image == null ? null : () => _turn(-1),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: MamButton(
                      label: l.iedRight,
                      icon: LucideIcons.rotateCw,
                      size: MamButtonSize.sm,
                      tooltip: 'R',
                      expand: true,
                      onPressed: image == null ? null : () => _turn(1),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: MamButton(
                      label: l.iedMirror,
                      icon: LucideIcons.flipHorizontal2,
                      size: MamButtonSize.sm,
                      tooltip: 'H',
                      expand: true,
                      active: _edits.flipH,
                      onPressed: image == null ? null : () => setState(() => _edits = flipEdits(_edits, 'h')),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: MamButton(
                      label: l.iedFlip,
                      icon: LucideIcons.flipVertical2,
                      size: MamButtonSize.sm,
                      tooltip: 'V',
                      expand: true,
                      active: _edits.flipV,
                      onPressed: image == null ? null : () => setState(() => _edits = flipEdits(_edits, 'v')),
                    ),
                  ),
                ],
              ),
              Listener(
                onPointerDown: image == null || isUnchanged(_edits) ? null : (_) => setState(() => _compare = true),
                onPointerUp: (_) => setState(() => _compare = false),
                onPointerCancel: (_) => setState(() => _compare = false),
                child: MamButton(
                  label: l.iedHoldToCompare,
                  icon: LucideIcons.splitSquareHorizontal,
                  size: MamButtonSize.sm,
                  variant: MamButtonVariant.ghost,
                  tooltip: l.iedHoldToCompareHint,
                  expand: true,
                  onPressed: image == null || isUnchanged(_edits) ? null : () {},
                ),
              ),
            ]),
            const SizedBox(height: 20),
            section(
              l.iedLightColour,
              [
                slider(l.iedBrightness, LucideIcons.sun, adjust.brightness, image != null,
                    (v) => _setAdjust((a) => a.copyWith(brightness: v.roundToDouble()))),
                slider(l.iedContrast, LucideIcons.contrast, adjust.contrast, image != null,
                    (v) => _setAdjust((a) => a.copyWith(contrast: v.roundToDouble()))),
                slider(l.iedSaturation, LucideIcons.droplet, adjust.saturation, image != null && !adjust.grayscale,
                    (v) => _setAdjust((a) => a.copyWith(saturation: v.roundToDouble()))),
                MamCheckbox(
                  value: adjust.grayscale,
                  label: l.iedBlackWhite,
                  onChanged: (v) => _setAdjust((a) => a.copyWith(grayscale: v)),
                ),
              ],
              trailing: isNeutral(_edits.adjust)
                  ? null
                  : GestureDetector(
                      onTap: () => setState(() => _edits = _edits.copyWith(clearAdjust: true)),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Text(l.iedReset, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
                      ),
                    ),
            ),
            const SizedBox(height: 20),
            section(l.iedSave, [
              for (final (value, label) in [
                (SaveMode.copy, l.iedAsNewIn(_folder ?? l.iedSameFolder)),
                (SaveMode.collection, l.iedInCollection),
              ])
                _RadioRow(label: label, on: _mode == value, onTap: () => setState(() => _mode = value)),
              MamCheckbox(value: _copyInfo, label: l.iedCopyInfo, onChanged: (v) => setState(() => _copyInfo = v)),
              if (out != null)
                Text(
                  '${out.w} × ${out.h} px · ${output.type.split('/')[1].toUpperCase()} · ${output.name}',
                  style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                ),
              if (_preview) Text(l.iedPreviewWarning, style: TextStyle(fontSize: MamType.xs, color: c.warn)),
            ]),
            const SizedBox(height: 20),
            Text(l.iedKeys, style: MamType.label(context)),
            const SizedBox(height: 4),
            Text(l.iedKeysHint, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
          ],
        ),
      ),
    );

    final height = MamLayout.phone ? size.height * 0.85 : math.max(360.0, size.height - 48 - 140);
    final body = SizedBox(
      height: height,
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: stage),
                Container(
                  width: 288,
                  decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: c.line))),
                  child: tools,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [Expanded(child: stage), SizedBox(height: height * 0.45, child: tools)],
            ),
    );

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: MamDialog(
        title: l.iedTitle(widget.asset.name),
        icon: LucideIcons.crop,
        size: MamDialogSize.xl,
        padBody: false,
        scrollable: false,
        body: body,
        footerLeading: Row(
          children: [
            MamButton(
              label: l.iedReset,
              icon: LucideIcons.undo2,
              variant: MamButtonVariant.ghost,
              onPressed: isUnchanged(_edits) ? null : _reset,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                blocked ? l.iedCannotAdd : l.iedOriginalStays,
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ),
          ],
        ),
        actions: [
          MamButton(label: l.cancel, onPressed: () => Navigator.of(context).pop()),
          MamButton.primary(
            label: l.iedSaveCopy,
            icon: _saving ? LucideIcons.loader2 : LucideIcons.save,
            onPressed: !canSave || _saving ? null : _save,
          ),
        ],
      ),
    );
  }

  static String _aspectLabel(String id, AppLocalizations l) => switch (id) {
    'free' => l.iedFree,
    'original' => l.iedOriginal,
    _ => id,
  };
}

class _ShapeButton extends StatelessWidget {
  const _ShapeButton({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      selected: on,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: Opacity(
            opacity: onTap == null ? 0.5 : 1,
            child: Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? c.accent : c.surface3,
                border: Border.all(color: on ? c.accent : c.lineStrong),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(label, style: TextStyle(fontSize: MamType.sm, color: on ? Colors.white : c.fgMuted)),
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioRow extends StatelessWidget {
  const _RadioRow({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      checked: on,
      inMutuallyExclusiveGroup: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? c.accent : c.surface3,
                border: on ? null : Border.all(color: c.lineStrong),
              ),
              child: on
                  ? Center(child: Container(width: 6, height: 6, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)))
                  : null,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: TextStyle(fontSize: MamType.sm, color: c.fg))),
          ],
        ),
      ),
    );
  }
}

/// The turned picture fitted to the stage, with the crop frame over it.
class _Stage extends StatefulWidget {
  const _Stage({required this.image, required this.edits, required this.cropping, required this.aspect, required this.onCrop});
  final ui.Image image;
  final Edits edits;
  final bool cropping;
  final double? aspect;
  final ValueChanged<CropRect> onCrop;

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  ({String handle, Offset at, CropRect start})? _drag;
  final _frameFocus = FocusNode(debugLabel: 'crop-frame');

  @override
  void dispose() {
    _frameFocus.dispose();
    super.dispose();
  }

  static const _handles = ['nw', 'n', 'ne', 'e', 'se', 's', 'sw', 'w'];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final e = widget.edits;
    final o = orientedSize(widget.image.width, widget.image.height, e.rotate);
    return LayoutBuilder(
      builder: (context, box) {
        const pad = 32.0;
        final scale = math.min(math.min((box.maxWidth - pad * 2) / o.w, (box.maxHeight - pad * 2) / o.h), 1.0);
        if (scale <= 0) return const SizedBox.shrink();
        final vw = math.max(1.0, (o.w * scale).roundToDouble()), vh = math.max(1.0, (o.h * scale).roundToDouble());
        final cr = e.crop;
        final frame = Rect.fromLTWH(cr.x * vw, cr.y * vh, cr.w * vw, cr.h * vh);

        void start(String handle, DragStartDetails d) =>
            _drag = (handle: handle, at: d.globalPosition, start: e.crop);
        void update(DragUpdateDetails d) {
          final g = _drag;
          if (g == null) return;
          final delta = d.globalPosition - g.at;
          widget.onCrop(dragCrop(g.start, g.handle, delta.dx / vw, delta.dy / vh, widget.aspect, o));
        }

        Widget handle(String h) {
          final x = h.contains('w') ? frame.left : (h.contains('e') ? frame.right : frame.center.dx);
          final y = h.contains('n') ? frame.top : (h.contains('s') ? frame.bottom : frame.center.dy);
          final cursor = switch (h) {
            'nw' || 'se' => SystemMouseCursors.resizeUpLeftDownRight,
            'ne' || 'sw' => SystemMouseCursors.resizeUpRightDownLeft,
            'n' || 's' => SystemMouseCursors.resizeUpDown,
            _ => SystemMouseCursors.resizeLeftRight,
          };
          return Positioned(
            left: x - 10,
            top: y - 10,
            width: 20,
            height: 20,
            child: MouseRegion(
              cursor: cursor,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (d) => start(h, d),
                onPanUpdate: update,
                onPanEnd: (_) => _drag = null,
                child: Center(
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: Colors.black.withValues(alpha: 0.4)),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Center(
          child: SizedBox(
            width: vw,
            height: vh,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Semantics(
                    image: true,
                    label: l.iedEditedPicture,
                    child: CustomPaint(painter: _PicturePainter(widget.image, e.copyWith(crop: fullCrop), scale)),
                  ),
                ),
                if (widget.cropping) ...[
                  Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _ShadePainter(frame)))),
                  Positioned.fromRect(
                    rect: frame,
                    child: Focus(
                      focusNode: _frameFocus,
                      onKeyEvent: (_, k) {
                        if (k is! KeyDownEvent && k is! KeyRepeatEvent) return KeyEventResult.ignored;
                        final step = HardwareKeyboard.instance.isShiftPressed ? 0.05 : 0.01;
                        final d = switch (k.logicalKey) {
                          LogicalKeyboardKey.arrowLeft => (-step, 0.0),
                          LogicalKeyboardKey.arrowRight => (step, 0.0),
                          LogicalKeyboardKey.arrowUp => (0.0, -step),
                          LogicalKeyboardKey.arrowDown => (0.0, step),
                          _ => null,
                        };
                        if (d == null) return KeyEventResult.ignored;
                        widget.onCrop(clampRect(CropRect(cr.x + d.$1, cr.y + d.$2, cr.w, cr.h)));
                        return KeyEventResult.handled;
                      },
                      child: Semantics(
                        slider: true,
                        label: l.iedCropFrame,
                        value: l.iedCropValue((cr.h * 100).round(), (cr.w * 100).round()),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.move,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (_) => _frameFocus.requestFocus(),
                            onPanStart: (d) => start('move', d),
                            onPanUpdate: update,
                            onPanEnd: (_) => _drag = null,
                            child: DecoratedBox(
                              decoration: BoxDecoration(border: Border.all(color: Colors.white)),
                              child: CustomPaint(painter: _ThirdsPainter()),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  for (final h in _handles) handle(h),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PicturePainter extends CustomPainter {
  _PicturePainter(this.image, this.edits, this.scale);
  final ui.Image image;
  final Edits edits;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) => paintEdited(canvas, image, edits, scale: scale, withCrop: false);

  @override
  bool shouldRepaint(_PicturePainter old) => old.image != image || old.edits != edits || old.scale != scale;
}

/// Darkens the picture outside the crop frame.
class _ShadePainter extends CustomPainter {
  _ShadePainter(this.frame);
  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(frame);
    canvas.drawPath(path, Paint()..color = const Color(0x8C000000));
  }

  @override
  bool shouldRepaint(_ShadePainter old) => old.frame != frame;
}

/// The rule of thirds inside the crop frame.
class _ThirdsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x59FFFFFF)
      ..strokeWidth = 1;
    for (final f in [1 / 3, 2 / 3]) {
      canvas
        ..drawLine(Offset(size.width * f, 0), Offset(size.width * f, size.height), p)
        ..drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), p);
    }
  }

  @override
  bool shouldRepaint(_ThirdsPainter old) => false;
}
