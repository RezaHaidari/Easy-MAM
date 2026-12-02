import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../cloud/cloud_account.dart';
import '../../../shared/ui/ui.dart';
import '../ask_state.dart';
import '../image_edit.dart';
import '../logic/command.dart';
import 'ask_kit.dart';

/// A large, live preview of a picture edit (`components/ask/edit-preview.tsx`): turned, mirrored,
/// the crop shape framed and the light and colour applied as the card's controls move. Hold
/// "Original" to compare.
class AskEditPreview extends ConsumerStatefulWidget {
  const AskEditPreview({super.key});

  @override
  ConsumerState<AskEditPreview> createState() => _AskEditPreviewState();
}

class _AskEditPreviewState extends ConsumerState<AskEditPreview> {
  var _original = false;
  Size? _natural;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  String? _url;

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  void _stopListening() {
    if (_stream != null && _listener != null) _stream!.removeListener(_listener!);
    _stream = null;
  }

  void _measure(ImageProvider image, String url) {
    if (_url == url) return;
    _url = url;
    _natural = null;
    _stopListening();
    final stream = image.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener((info, _) {
      if (mounted) setState(() => _natural = Size(info.image.width.toDouble(), info.image.height.toDouble()));
    });
    stream.addListener(_listener!);
    _stream = stream;
  }

  @override
  Widget build(BuildContext context) {
    final shown = ref.watch(editPreviewProvider);
    if (shown == null) return const SizedBox.shrink();
    final c = context.mam;
    final l10n = context.l10n;
    final asset = shown.asset;
    final edit = _original ? const ImageEdit() : shown.edit;
    final client = ref.watch(cloudClientProvider);
    final source = imageSource(asset);
    final url = source == null ? null : client.absolute(source);
    final image = url == null ? null : NetworkImage(url, headers: client.mediaHeaders(url));
    if (image != null) _measure(image, url!);
    final nat = _natural ?? const Size(16, 9);
    final turns = edit.turns ?? 0;
    final turned = turns.isOdd;
    final ow = turned ? nat.height : nat.width;
    final oh = turned ? nat.width : nat.height;
    final ratio = aspectRatioOf(edit.aspect);
    return Semantics(
      label: l10n.askEditPreview,
      container: true,
      child: Container(
        decoration: BoxDecoration(
          color: c.surface1,
          border: Border(left: BorderSide(color: c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 44,
              padding: EdgeInsets.symmetric(horizontal: tw(12)),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.image, size: tw(16), color: c.accent),
                  SizedBox(width: tw(8)),
                  Expanded(
                    child: Tooltip(
                      message: asset.name,
                      child: Text(
                        asset.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: askText(MamType.sm, weight: FontWeight.w500, color: c.fg),
                      ),
                    ),
                  ),
                  SizedBox(width: tw(8)),
                  Tooltip(
                    message: l10n.askHoldOriginal,
                    child: Listener(
                      onPointerDown: (_) => setState(() => _original = true),
                      onPointerUp: (_) => setState(() => _original = false),
                      onPointerCancel: (_) => setState(() => _original = false),
                      child: AskButton(
                        icon: LucideIcons.eye,
                        label: l10n.askOriginal,
                        variant: AskVariant.ghost,
                        active: _original,
                        height: tw(24),
                        padding: EdgeInsets.symmetric(horizontal: tw(8)),
                        onPressed: () {},
                      ),
                    ),
                  ),
                  SizedBox(width: tw(4)),
                  AskButton(
                    icon: LucideIcons.x,
                    variant: AskVariant.ghost,
                    height: tw(28),
                    tooltip: l10n.askCloseEsc,
                    semanticLabel: l10n.askClose,
                    onPressed: () => ref.read(editPreviewProvider.notifier).close(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                constraints: BoxConstraints(minHeight: tw(320)),
                color: c.stage,
                child: LayoutBuilder(
                  builder: (context, box) {
                    const pad = 24.0;
                    final scale = math.min((box.maxWidth - pad * 2) / ow, (box.maxHeight - pad * 2) / oh);
                    if (image == null || scale <= 0) return const SizedBox.expand();
                    final fw = ow * scale;
                    final fh = oh * scale;
                    // The crop shape, as large as it fits inside the turned picture.
                    final frame = ratio == null
                        ? null
                        : (fw / fh > ratio ? Size(fh * ratio, fh) : Size(fw, fw / ratio));
                    Widget picture = Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..rotateZ(turns * math.pi / 2)
                        ..scaleByDouble((edit.flipH ?? false) ? -1.0 : 1.0, (edit.flipV ?? false) ? -1.0 : 1.0, 1, 1),
                      child: Image(
                        image: image,
                        width: nat.width * scale,
                        height: nat.height * scale,
                        fit: BoxFit.fill,
                      ),
                    );
                    final filter = editFilter(edit);
                    if (filter != null) picture = ColorFiltered(colorFilter: filter, child: picture);
                    return Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Center(
                          child: OverflowBox(maxWidth: double.infinity, maxHeight: double.infinity, child: picture),
                        ),
                        if (frame != null) Positioned.fill(child: CustomPaint(painter: _CropFrame(frame))),
                      ],
                    );
                  },
                ),
              ),
            ),
            Container(
              padding: EdgeInsets.symmetric(horizontal: tw(12), vertical: tw(8)),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: Text(
                _original ? l10n.askTheOriginal : l10n.askEditPreviewNote,
                style: askText(MamType.xs2, color: c.fgFaint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The crop shape: a white outline with the rest darkened.
class _CropFrame extends CustomPainter {
  _CropFrame(this.frame);
  final Size frame;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(center: size.center(Offset.zero), width: frame.width, height: frame.height);
    canvas
      ..drawPath(
        Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRect(rect)),
        Paint()..color = const Color(0x8C000000),
      )
      ..drawRect(
        rect,
        Paint()
          ..color = const Color(0xCCFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
  }

  @override
  bool shouldRepaint(_CropFrame old) => old.frame != frame;
}
