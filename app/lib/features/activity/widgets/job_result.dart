import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_activity.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/ui/ui.dart';

/// A CSS `oklch(l c h / alpha)` colour in sRGB.
Color oklch(double l, double c, double hue, [double alpha = 1]) {
  final h = hue * math.pi / 180;
  final a = c * math.cos(h), b = c * math.sin(h);
  double cube(double v) => v * v * v;
  final lms = (
    cube(l + 0.3963377774 * a + 0.2158037573 * b),
    cube(l - 0.1055613458 * a - 0.0638541728 * b),
    cube(l - 0.0894841775 * a - 1.2914855480 * b),
  );
  double encode(double x) {
    final v = x.clamp(0.0, 1.0);
    return v <= 0.0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4) - 0.055;
  }

  final r = 4.0767416621 * lms.$1 - 3.3077115913 * lms.$2 + 0.2309699292 * lms.$3;
  final g = -1.2684380046 * lms.$1 + 2.6097574011 * lms.$2 - 0.3413193965 * lms.$3;
  final bl = -0.0041960863 * lms.$1 - 0.7034186147 * lms.$2 + 1.7076147010 * lms.$3;
  return Color.from(alpha: alpha, red: encode(r), green: encode(g), blue: encode(bl));
}

/// A job type's name in the language shown.
String jobTypeText(AppLocalizations l10n, Object? type) => switch (jobType(type)?.value) {
  1 => l10n.pgJobTypeThumbnail,
  2 => l10n.pgJobTypeProxy,
  3 => l10n.pgJobTypeTranscode,
  4 => l10n.pgJobTypeQuality,
  5 => l10n.pgJobTypeVisual,
  6 => l10n.pgJobTypeSpeech,
  7 => l10n.pgJobTypeFingerprint,
  8 => l10n.pgJobTypeFace,
  9 => l10n.pgJobTypeOcr,
  _ => formatJobToken('${type ?? ''}'),
};

/// Each kind of job: an icon and a quiet hue, so a long list reads at a glance.
final _kinds = <(RegExp, IconData, double)>[
  (RegExp('thumb'), LucideIcons.image, 285),
  (RegExp('proxy'), LucideIcons.film, 250),
  (RegExp('transcod'), LucideIcons.repeat2, 215),
  (RegExp('quality|^qc'), LucideIcons.shieldCheck, 165),
  (RegExp('ocr|text_?in'), LucideIcons.scanLine, 195),
  (RegExp('face'), LucideIcons.scanFace, 345),
  (RegExp('vector|visual|index'), LucideIcons.scan, 315),
  (RegExp('speech|transcri'), LucideIcons.waves, 45),
  (RegExp('fingerprint'), LucideIcons.fingerprint, 95),
];

/// A job's kind: a small tinted icon, then its name in words (the web's `JobTypeLabel`).
class JobTypeLabel extends StatelessWidget {
  const JobTypeLabel({super.key, required this.type});
  final Object? type;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final key = (jobType(type)?.name ?? '${type ?? ''}').toLowerCase();
    final kind = _kinds.where((k) => k.$1.hasMatch(key)).firstOrNull;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (fg, bg) = kind == null
        ? (c.fgMuted, c.surface3)
        : dark
        ? (oklch(0.8, 0.11, kind.$3), oklch(0.8, 0.11, kind.$3, 0.13))
        : (oklch(0.5, 0.14, kind.$3), oklch(0.5, 0.14, kind.$3, 0.1));
    return Row(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(MamRadius.menuItem)),
          child: Icon(kind?.$2 ?? LucideIcons.cog, size: 14, color: fg),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(jobTypeText(context.l10n, type), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

/// A job's result in words: the outcome, then what the server said about it (the web's
/// `JobResultText`).
class JobResultText extends StatelessWidget {
  const JobResultText({super.key, required this.result});
  final String? result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final r = jobResult(result);
    if (r.label.isEmpty && r.detail.isEmpty) return Text('—', style: TextStyle(color: c.fgFaint));
    final head = switch (r.outcome) {
      JobOutcome.succeeded => l10n.pgJobSucceeded,
      JobOutcome.failed => l10n.pgJobFailed,
      JobOutcome.canceled => l10n.pgJobCanceled,
      null => r.label,
    };
    final (icon, tone) = switch (r.outcome) {
      JobOutcome.succeeded => (LucideIcons.checkCircle, c.ready),
      JobOutcome.failed => (LucideIcons.xCircle, c.danger),
      JobOutcome.canceled => (LucideIcons.ban, c.fgFaint),
      null => (null, c.fg),
    };
    return Tooltip(
      message: <String>[head, r.detail].where((s) => s.isNotEmpty).join(': '),
      child: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: tone), const SizedBox(width: 6)],
          Text(head, style: TextStyle(color: r.outcome == JobOutcome.failed ? c.danger : c.fg)),
          if (r.detail.isNotEmpty) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                r.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.fgMuted),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The processing-window dialog (the web's `ScheduleDialog`): [ids] run only between two times
/// each day (server time). True when it changed something.
Future<bool> showScheduleDialog(
  BuildContext context, {
  required List<int> ids,
  required Future<void> Function({int? start, int? end}) save,
  ({int start, int end})? initial,
}) async =>
    await showMamDialog<bool>(
      context,
      builder: (_) => _ScheduleDialog(ids: ids, save: save, initial: initial),
    ) ??
    false;

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog({required this.ids, required this.save, this.initial});
  final List<int> ids;
  final Future<void> Function({int? start, int? end}) save;
  final ({int start, int end})? initial;

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  late final _start = TextEditingController(text: widget.initial == null ? '22:00' : toClock(widget.initial!.start));
  late final _end = TextEditingController(text: widget.initial == null ? '06:00' : toClock(widget.initial!.end));
  var _busy = false;

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Future<void> _save({int? start, int? end}) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.save(start: start, end: end);
      messenger.showSnackBar(SnackBar(content: Text(start == null ? l10n.pgWindowCleared : l10n.pgWindowSet)));
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.pgWindowFailed}: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = fromClock(_start.text), e = fromClock(_end.text);
    return MamDialog(
      title: l10n.pgWindowTitle,
      icon: LucideIcons.clock,
      description: l10n.pgWindowBody(widget.ids.length),
      body: Row(
        children: [
          Expanded(
            child: MamField(
              label: l10n.pgWindowFrom,
              stacked: true,
              child: MamInput(controller: _start, mono: true, onChanged: (_) => setState(() {})),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: MamField(
              label: l10n.pgWindowTo,
              stacked: true,
              child: MamInput(controller: _end, mono: true, onChanged: (_) => setState(() {})),
            ),
          ),
        ],
      ),
      actions: [
        MamButton(
          label: l10n.pgWindowAnyTime,
          onPressed: _busy ? null : () => _save(),
        ),
        MamButton.primary(
          label: l10n.pgWindowSave,
          onPressed: _busy || s == null || e == null || s == e ? null : () => _save(start: s, end: e),
        ),
      ],
    );
  }
}
