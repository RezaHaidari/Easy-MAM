import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

/// Wraps [child] so video and image files (and folders) can be dropped anywhere
/// on it; shows an overlay while dragging.
class VideoDropTarget extends StatefulWidget {
  const VideoDropTarget({super.key, required this.onFiles, required this.child, required this.hint});

  final void Function(List<String> paths) onFiles;
  final Widget child;
  final String hint;

  @override
  State<VideoDropTarget> createState() => _VideoDropTargetState();
}

class _VideoDropTargetState extends State<VideoDropTarget> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        widget.onFiles(details.files.map((f) => f.path).toList());
      },
      child: Stack(
        children: [
          widget.child,
          if (_dragging)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: scheme.primary, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    widget.hint,
                    style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600, fontSize: 16),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Large empty-state call to action.
class EmptyLibrary extends StatelessWidget {
  const EmptyLibrary({
    super.key,
    required this.title,
    required this.subtitle,
    required this.button,
    required this.onBrowse,
    this.secondary,
    this.tertiary,
  });

  final String title;
  final String subtitle;
  final String button;
  final VoidCallback onBrowse;

  /// Further ways to add (e.g. a folder, images), shown under the main button.
  final Widget? secondary;
  final Widget? tertiary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onBrowse,
          child: CustomPaint(
            painter: _DashedBorderPainter(color: scheme.outline, radius: 20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 56),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
                    child: Icon(Icons.movie_creation_outlined, size: 30, color: scheme.primary),
                  ),
                  const SizedBox(height: 20),
                  Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(onPressed: onBrowse, icon: const Icon(Icons.add, size: 18), label: Text(button)),
                  if (secondary != null || tertiary != null) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, alignment: WrapAlignment.center, children: [?tertiary, ?secondary]),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 12) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color;
}
