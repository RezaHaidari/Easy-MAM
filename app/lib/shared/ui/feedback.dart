import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'lucide_icons.dart';
import 'mam_button.dart';

/// The web's state tones (`components/ui/feedback.tsx`).
enum Tone { onair, cued, ready, info, warn, danger, neutral, muted }

extension ToneColors on Tone {
  /// Fill and text of a pill in this tone (the Apple skin's capsules).
  (Color, Color) pill(MamColors c) => switch (this) {
    Tone.onair => (c.onair, Colors.white),
    Tone.cued => (c.cuedBg, c.cued),
    Tone.ready => (c.readyBg, c.ready),
    Tone.info => (c.info.withValues(alpha: 0.1), c.info),
    Tone.warn => (c.cuedBg, c.warn),
    Tone.danger => (c.onairBg, c.danger),
    Tone.neutral || Tone.muted => (c.fg.withValues(alpha: 0.09), c.fgMuted),
  };

  /// The solid colour of a meter or a dot in this tone.
  Color solid(MamColors c) => switch (this) {
    Tone.onair => c.onair,
    Tone.cued => c.cued,
    Tone.ready => c.ready,
    Tone.info => c.info,
    Tone.warn => c.warn,
    Tone.danger => c.danger,
    Tone.neutral || Tone.muted => c.fgFaint,
  };
}

/// A state label (the web's `Pill`): an 18-pt capsule, 11-pt semibold, tinted by [tone];
/// the text always says the state, colour is never the only signal.
class ToneBadge extends StatelessWidget {
  const ToneBadge(this.label, {super.key, this.tone = Tone.neutral, this.dot = false});

  final String label;
  final Tone tone;

  /// A 6-pt dot before the label (running, live).
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final (bg, fg) = tone.pill(c);
    return Container(
      height: isDesktopPlatform ? 18 : 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(MamRadius.capsule)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

/// The web's `Spinner`: a small turning ring in the faint colour.
class MamSpinner extends StatelessWidget {
  const MamSpinner({super.key, this.size = 14, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Padding(
      padding: EdgeInsets.all(size / 8),
      child: CircularProgressIndicator(strokeWidth: math.max(1.5, size / 9), color: color ?? context.mam.fgFaint),
    ),
  );
}

/// A full-pane centred message for empty, loading, error and permission states (the web's
/// `PaneMessage`): a faint 24-pt icon, the title, a line of explanation and an action.
class PaneMessage extends StatelessWidget {
  const PaneMessage({super.key, this.icon, this.iconWidget, required this.title, this.body, this.action});

  final IconData? icon;
  final Widget? iconWidget;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 128 - 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (iconWidget != null) iconWidget! else if (icon != null) Icon(icon, size: 24, color: c.fgFaint),
              if (icon != null || iconWidget != null) const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fgMuted),
              ),
              if (body != null) ...[
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 448),
                  child: Text(
                    body!,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: MamType.sm, color: c.fgFaint, height: 1.35),
                  ),
                ),
              ],
              if (action != null) ...[const SizedBox(height: 12), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Nothing here" (the web's `Empty`, with the circle-slash icon).
class MamEmpty extends StatelessWidget {
  const MamEmpty({super.key, required this.title, this.body, this.action});

  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) =>
      PaneMessage(icon: LucideIcons.circleSlash, title: title, body: body, action: action);
}

/// "Loading…" with a spinner (the web's `Loading`).
class MamLoading extends StatelessWidget {
  const MamLoading({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) =>
      PaneMessage(iconWidget: const MamSpinner(size: 20), title: label ?? context.l10n.pgLoading);
}

/// "Could not load …" with the reason and Retry (the web's `ErrorState`); a refused
/// permission (403) says so instead.
class MamErrorState extends StatelessWidget {
  const MamErrorState({super.key, required this.message, required this.what, this.onRetry, this.forbidden = false});

  final String message;

  /// What could not be loaded ("the recycle bin").
  final String what;
  final VoidCallback? onRetry;
  final bool forbidden;

  @override
  Widget build(BuildContext context) {
    if (forbidden) {
      return PaneMessage(
        icon: LucideIcons.lock,
        title: context.l10n.pgNotPermitted,
        body: context.l10n.pgNotPermittedBody(what),
      );
    }
    return PaneMessage(
      iconWidget: Icon(LucideIcons.alertTriangle, size: 24, color: context.mam.warn),
      title: context.l10n.pgCouldNotLoad(what),
      body: message,
      action: onRetry == null
          ? null
          : MamButton(
              label: context.l10n.retry,
              icon: LucideIcons.refreshCw,
              size: MamButtonSize.sm,
              onPressed: onRetry,
            ),
    );
  }
}

/// A thin bar of [value] out of [max] (the web's `Meter`: 6 pt on surface-4).
class MamMeter extends StatelessWidget {
  const MamMeter({super.key, required this.value, this.max = 1, this.tone = Tone.info, this.height = 6});

  final double value;
  final double max;
  final Tone tone;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final f = max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0;
    return Container(
      height: height,
      color: c.surface4,
      alignment: AlignmentDirectional.centerStart,
      child: AnimatedFractionallySizedBox(
        duration: MamMotion.of(context, MamMotion.meter),
        widthFactor: f,
        heightFactor: 1,
        child: ColoredBox(color: tone.solid(c)),
      ),
    );
  }
}

/// A horizontal notice inside a pane (the web's `Banner`): a warning triangle, the text and
/// an optional action, tinted by [tone].
class MamBanner extends StatelessWidget {
  const MamBanner({super.key, required this.text, this.tone = Tone.warn, this.action, this.rounded = false});

  final String text;
  final Tone tone;
  final Widget? action;

  /// A bordered, rounded box instead of a band across the pane.
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final (bg, fg) = tone.pill(c);
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: rounded ? BorderRadius.circular(MamRadius.card) : null,
        border: rounded
            ? Border.all(color: fg.withValues(alpha: 0.7))
            : Border(bottom: BorderSide(color: fg.withValues(alpha: 0.7))),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.alertTriangle, size: 14, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: MamType.sm, color: fg),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
