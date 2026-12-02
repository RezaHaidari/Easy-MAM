import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../cloud/cloud_account.dart';
import '../../../shared/ui/ui.dart';

/// One colour per person, the same everywhere (`lib/vision/view.ts`: hsl(id·47 72% 62%)).
Color personColor(int id) => HSLColor.fromAHSL(1, ((id * 47) % 360).toDouble(), 0.72, 0.62).toColor();

/// A face crop (`components/face/face-image.tsx`): the picture, else the name's first letter,
/// else a person icon, on the faint backdrop.
class FaceImage extends ConsumerWidget {
  const FaceImage({super.key, this.faceId, this.url, this.fallback, this.size = 32, this.round = true});

  final int? faceId;

  /// A full or server-relative picture address (a face match's `thumbnailUrl`).
  final String? url;
  final String? fallback;
  final double size;
  final bool round;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final letter = fallback?.trim();
    final placeholder = Center(
      child: letter != null && letter.isNotEmpty
          ? Text(
              letter.substring(0, 1).toUpperCase(),
              style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.fgMuted, height: 1),
            )
          : Icon(LucideIcons.user, size: size / 2, color: c.fgMuted.withValues(alpha: 0.6)),
    );
    final path = url ?? (faceId == null ? null : 'Face/faces/$faceId/thumbnail');
    Widget child = placeholder;
    if (path != null && path.isNotEmpty) {
      final client = ref.watch(cloudClientProvider);
      final address = client.absolute(path);
      child = Image.network(
        address,
        headers: client.mediaHeaders(address),
        fit: BoxFit.cover,
        width: size,
        height: size,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
        frameBuilder: (context, img, frame, sync) => sync || frame != null ? img : placeholder,
      );
    }
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.surface4,
          borderRadius: BorderRadius.circular(round ? size : 6),
        ),
        child: child,
      ),
    );
  }
}

/// A person's round face with their colour around it (solid when named, dashed when not).
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.id, this.name, this.thumbnailFaceId, this.size = 32, this.labelled = true});

  final int id;
  final String? name;
  final int? thumbnailFaceId;
  final double size;
  final bool labelled;

  @override
  Widget build(BuildContext context) => CustomPaint(
    // The ring is drawn outside the picture (outline 2 px, offset 1 px): it takes no room.
    foregroundPainter: _Ring(personColor(id), dashed: !labelled),
    child: FaceImage(faceId: thumbnailFaceId, fallback: name, size: size),
  );
}

class _Ring extends CustomPainter {
  _Ring(this.color, {required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final center = size.center(Offset.zero);
    final r = size.width / 2 + 2;
    if (!dashed) return canvas.drawCircle(center, r, paint);
    final path = Path()..addOval(Rect.fromCircle(center: center, radius: r));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 4) {
        canvas.drawPath(m.extractPath(d, d + 2), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Ring old) => old.color != color || old.dashed != dashed;
}

