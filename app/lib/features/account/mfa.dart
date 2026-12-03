import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_manage.dart' show MfaSetup;
import '../../data/cloud/cloud_client.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/ui.dart';

// The authenticator pieces shared by Settings → Security and the approval dialog (the web's
// `components/auth/{otp-input,authenticator-setup}.tsx` and `lib/auth/mfa.ts` messages).

/// "1:05" / "45 s".
String formatWait(int seconds) =>
    seconds >= 60 ? '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}' : '$seconds s';

/// Until when a rate-limited code form stays locked (the server's Retry-After, else 10 s);
/// null when [e] is not a rate limit.
DateTime? mfaRetryAt(CloudException e) => e.status == 429
    ? DateTime.now().add(e.retryAfter > Duration.zero ? e.retryAfter : const Duration(seconds: 10))
    : null;

/// What went wrong, in words that say what to do (the web's `mfaErrorMessage`); [load] for the
/// steps that read the status or start the setup rather than check a code.
String mfaErrorMessage(AppLocalizations l10n, CloudException e, {bool load = false}) => switch (e.code) {
  'mfa_invalid_code' => l10n.secErrInvalidCode,
  'mfa_rate_limited' => l10n.secErrRateLimited,
  'mfa_setup_expired' => l10n.secErrSetupExpired,
  'mfa_setup_required' => l10n.secErrSetupRequired,
  'mfa_already_enabled' => l10n.secAlreadyOn,
  'mfa_session_changed' => l10n.secErrSessionChanged,
  'mfa_proof_invalid' => l10n.secErrProofInvalid,
  'mfa_proof_reused' => l10n.secErrProofReused,
  'mfa_required' => l10n.secErrRequired,
  _ =>
    e.status == 0
        ? l10n.secErrUnreachable
        : e.status == 401
        ? l10n.secErrSession
        : e.status == 403
        ? l10n.secErrForbidden
        : e.status == 404 && load
        ? l10n.secErrNoService
        : e.status >= 500
        ? l10n.secErrServer(e.status)
        : '${e.message.isEmpty ? l10n.secErrFailed : e.message} (HTTP ${e.status})',
};

/// Rebuilds every half second while [active] (countdowns).
class Ticker extends StatefulWidget {
  const Ticker({super.key, this.active = true, required this.builder});

  final bool active;
  final WidgetBuilder builder;

  @override
  State<Ticker> createState() => _TickerState();
}

class _TickerState extends State<Ticker> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(Ticker old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active && _timer == null) {
      _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
    } else if (!widget.active) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// A six-digit authenticator code shown as six boxes over one ordinary text field, so typing,
/// pasting ("123 456" works too), one-time-code autofill and screen readers behave as for any
/// field (the web's `OtpInput`).
class OtpInput extends StatefulWidget {
  const OtpInput({
    super.key,
    required this.controller,
    required this.label,
    this.onComplete,
    this.invalid = false,
    this.disabled = false,
    this.autofocus = false,
    this.focusNode,
    this.length = 6,
  });

  final TextEditingController controller;
  final String label;

  /// Called once the last digit is typed or pasted.
  final ValueChanged<String>? onComplete;
  final bool invalid;

  /// Read-only while a code is checked, so focus stays for the next try.
  final bool disabled;
  final bool autofocus;
  final FocusNode? focusNode;
  final int length;

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  var _last = '';

  @override
  void initState() {
    super.initState();
    _last = widget.controller.text;
    _focus.addListener(_changed);
    widget.controller.addListener(_text);
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    widget.controller.removeListener(_text);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  void _text() {
    final c = widget.controller;
    final digits = c.text.replaceAll(RegExp(r'\D'), '');
    final next = digits.length > widget.length ? digits.substring(0, widget.length) : digits;
    if (next != c.text) {
      c.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
      return;
    }
    if (next == _last) return;
    _last = next;
    setState(() {});
    if (next.length == widget.length) widget.onComplete?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final value = widget.controller.text;
    final wide = MediaQuery.sizeOf(context).width >= 640;
    final half = (widget.length / 2).ceil();
    final focused = _focus.hasFocus;
    final radius = usesDesktopSizes ? 10.0 : 12.0;
    return Opacity(
      opacity: widget.disabled ? 0.5 : 1,
      child: Stack(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.length; i++) ...[
                if (i > 0) SizedBox(width: i == half ? 16 : 6),
                Builder(
                  builder: (context) {
                    final active = focused && !widget.disabled && i == (value.length).clamp(0, widget.length - 1);
                    final border = widget.invalid
                        ? c.danger
                        : active
                        ? c.accent
                        : i < value.length
                        ? c.lineStrong
                        : c.line;
                    return Container(
                      width: wide ? 40 : 36,
                      height: wide ? 48 : 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.controlBg,
                        borderRadius: BorderRadius.circular(radius),
                        border: Border.all(color: border),
                        boxShadow: active && !widget.invalid
                            ? [BoxShadow(color: c.accent.withValues(alpha: 0.3), spreadRadius: 2)]
                            : null,
                      ),
                      child: i < value.length
                          ? Text(
                              value[i],
                              style: TextStyle(
                                fontSize: MamType.xl,
                                fontWeight: FontWeight.w600,
                                color: c.fg,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            )
                          : active
                          ? Container(width: 1, height: 20, color: c.fg)
                          : null,
                    );
                  },
                ),
              ],
            ],
          ),
          // Over the boxes, invisible: clicks and taps land in the field.
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: Semantics(
                label: widget.label,
                textField: true,
                child: EditableText(
                  controller: widget.controller,
                  focusNode: _focus,
                  autofocus: widget.autofocus,
                  readOnly: widget.disabled,
                  showCursor: false,
                  style: const TextStyle(fontSize: 1, color: Colors.transparent),
                  cursorColor: Colors.transparent,
                  backgroundCursorColor: Colors.transparent,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d ]'))],
                  enableSuggestions: false,
                  autocorrect: false,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Adding Easy MAM to an authenticator app (the web's `AuthenticatorSetup`): scan the QR code,
/// or type the setup key (in groups of four, copied without spaces). On a phone the code
/// cannot be scanned from its own screen, so a button hands the setup to the app directly.
class AuthenticatorSetup extends StatefulWidget {
  const AuthenticatorSetup({super.key, required this.setup});

  final MfaSetup setup;

  @override
  State<AuthenticatorSetup> createState() => _AuthenticatorSetupState();
}

class _AuthenticatorSetupState extends State<AuthenticatorSetup> {
  var _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.setup.key.replaceAll(RegExp(r'\s+'), '')));
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final touch = !isDesktopPlatform;
    final key = widget.setup.key.replaceAll(RegExp(r'\s+'), '');
    final groups = [for (var i = 0; i < key.length; i += 4) key.substring(i, (i + 4).clamp(0, key.length))];
    final text = TextStyle(fontSize: MamType.sm, color: c.fgMuted, height: 1.45);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Step(n: 1, child: Text(l10n.secSetupStep1, style: text)),
        const SizedBox(height: 12),
        _Step(
          n: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(touch ? l10n.secSetupStep2Touch : l10n.secSetupStep2, style: text),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
                  border: Border.all(color: c.line),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (touch)
                      MamButton.primary(
                        label: l10n.secOpenInApp,
                        icon: LucideIcons.externalLink,
                        onPressed: () => unawaited(launchUrl(Uri.parse(widget.setup.uri))),
                      )
                    else
                      ClipRRect(
                        borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
                        child: QrCodeView(value: widget.setup.uri, label: l10n.pgMfaQrLabel, size: 176),
                      ),
                    const SizedBox(height: 8),
                    Text(l10n.secSetupKey, style: MamType.label(context)),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: c.surface3,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Semantics(
                              label: l10n.secSetupKey,
                              child: SelectableText(
                                groups.join('  '),
                                textAlign: TextAlign.center,
                                style: MamType.mono(size: MamType.sm, color: c.fg).copyWith(letterSpacing: 0.05 * MamType.sm),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        MamButton.icon(
                          icon: _copied ? LucideIcons.check : LucideIcons.copy,
                          tooltip: _copied ? l10n.secKeyCopied : l10n.pgMfaCopyKey,
                          variant: MamButtonVariant.ghost,
                          onPressed: () => unawaited(_copy()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Ticker(
                      builder: (context) {
                        final at = widget.setup.expiresAt;
                        final left = at == null ? 600 : (at.difference(DateTime.now()).inMilliseconds / 1000).ceil();
                        return Text(
                          left > 0 ? l10n.secSetupValid(formatWait(left)) : l10n.secSetupRenewing,
                          style: TextStyle(fontSize: MamType.xs, color: left <= 60 ? c.warn : c.fgFaint),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Step(n: 3, child: Text(l10n.secSetupStep3, style: text)),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.child});

  final int n;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
          child: Text(
            '$n',
            style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.accent),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: child),
      ],
    );
  }
}

/// The rate-limit countdown or the error under a code field (the web's `CodeFeedback`).
class CodeFeedback extends StatelessWidget {
  const CodeFeedback({super.key, this.error, this.retryAt});

  final String? error;
  final DateTime? retryAt;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Ticker(
      active: retryAt != null,
      builder: (context) {
        final at = retryAt;
        final left = at == null ? 0 : (at.difference(DateTime.now()).inMilliseconds / 1000).ceil();
        if (left > 0) {
          return Semantics(
            liveRegion: true,
            child: Text(
              l10n.secTooMany(formatWait(left)),
              style: TextStyle(fontSize: MamType.sm, color: c.warn),
            ),
          );
        }
        if (error == null || error!.isEmpty) return const SizedBox.shrink();
        return Semantics(
          liveRegion: true,
          child: Text(
            error!,
            style: TextStyle(fontSize: MamType.sm, color: c.danger),
          ),
        );
      },
    );
  }
}
