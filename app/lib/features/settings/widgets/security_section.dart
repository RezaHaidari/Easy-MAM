import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_manage.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/ui.dart';
import '../../account/mfa.dart';
import '../../cloud/cloud_account.dart';

/// The signed-in user's authenticator in this project (Settings → Security): on since when,
/// or off. A 404 means the server has no MFA service (Security is then not offered).
final mfaStatusProvider = FutureProvider<({bool enabled, DateTime? since})>((ref) {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  return ref.read(cloudApiProvider).mfaStatus();
});

/// Servers without the MFA service answer 404.
bool mfaUnavailable(Object? error) => error is CloudException && error.status == 404;

/// Settings → Security (the web's `security-page.tsx`): the authenticator that approves
/// sensitive actions, and which actions those are.
class SecuritySection extends ConsumerStatefulWidget {
  const SecuritySection({super.key});

  @override
  ConsumerState<SecuritySection> createState() => _SecuritySectionState();
}

class _SecuritySectionState extends ConsumerState<SecuritySection> {
  Future<void> _setUp() => showMamDialog<void>(context, builder: (_) => const MfaSetupDialog());

  Future<void> _turnOff() => showMamDialog<void>(context, builder: (_) => const MfaTurnOffDialog());

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final status = ref.watch(mfaStatusProvider);
    if (mfaUnavailable(status.error)) {
      return PaneMessage(icon: LucideIcons.shieldOff, title: l10n.secUnavailable, body: l10n.secUnavailableBody);
    }
    final muted = TextStyle(fontSize: MamType.sm, color: c.fgMuted, height: 1.45);
    final Widget state;
    if (status.isLoading && !status.hasValue) {
      state = Row(
        children: [
          const MamSpinner(size: 16),
          const SizedBox(width: 8),
          Text(l10n.pgMfaChecking, style: muted),
        ],
      );
    } else if (status.hasError && !status.hasValue) {
      state = Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            status.error is CloudException
                ? mfaErrorMessage(l10n, status.error! as CloudException, load: true)
                : '${status.error}',
            style: TextStyle(fontSize: MamType.sm, color: c.danger),
          ),
          MamButton(
            label: l10n.pgMfaTryAgain,
            icon: LucideIcons.refreshCw,
            size: MamButtonSize.sm,
            onPressed: status.isLoading ? null : () => ref.invalidate(mfaStatusProvider),
          ),
        ],
      );
    } else {
      final s = status.requireValue;
      final since = s.since == null ? null : formatShortDate(s.since);
      final info = Row(
        children: [
          Icon(s.enabled ? LucideIcons.shieldCheck : LucideIcons.shieldOff, size: 20, color: s.enabled ? c.ready : c.fgFaint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      l10n.secAuthenticator,
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                    ),
                    const SizedBox(width: 8),
                    ToneBadge(
                      s.enabled ? l10n.pgSecurityOn : l10n.pgSecurityOff,
                      tone: s.enabled ? Tone.ready : Tone.muted,
                    ),
                  ],
                ),
                Text(
                  s.enabled ? (since != null ? l10n.secSetUpOn(since) : l10n.secSetUpDone) : l10n.secNotSetUp,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
              ],
            ),
          ),
        ],
      );
      final action = s.enabled
          ? MamButton(label: l10n.pgSecurityTurnOff, icon: LucideIcons.shieldOff, onPressed: () => unawaited(_turnOff()))
          : MamButton.primary(label: l10n.secSetUpButton, icon: LucideIcons.keyRound, onPressed: () => unawaited(_setUp()));
      state = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
              border: Border.all(color: c.line),
            ),
            // The button wraps under the text where the row is too narrow for both.
            child: LayoutBuilder(
              builder: (context, box) => box.maxWidth < 380
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [info, const SizedBox(height: 8), action],
                    )
                  : Row(children: [Expanded(child: info), const SizedBox(width: 12), action]),
            ),
          ),
          if (s.enabled) ...[
            const SizedBox(height: 12),
            Text(l10n.secNewPhone, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MamCard(
          title: l10n.secAuthenticatorApp,
          icon: LucideIcons.smartphone,
          children: [
            Text(l10n.secIntro, style: muted),
            state,
          ],
        ),
        const SizedBox(height: 20),
        MamCard(
          title: l10n.secNeedApproval,
          icon: LucideIcons.shieldCheck,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.trash2, size: 16, color: c.fgFaint),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.secPurge, style: TextStyle(fontSize: MamType.sm, color: c.fg)),
                      Text(l10n.secPurgeHint, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// The shared state of a code form: the code, the error, the rate-limit lock.
mixin _CodeForm<T extends StatefulWidget> on State<T> {
  final code = TextEditingController();
  final focus = FocusNode();
  String? error;
  var busy = false;
  DateTime? retryAt;

  bool get limited => retryAt != null && retryAt!.isAfter(DateTime.now());

  @override
  void dispose() {
    code.dispose();
    focus.dispose();
    super.dispose();
  }

  /// Explains a failure; a rejected code is cleared for the next try.
  void fail(CloudException e) {
    final l10n = context.l10n;
    setState(() {
      retryAt = mfaRetryAt(e);
      error = e.status == 429 ? null : mfaErrorMessage(l10n, e);
    });
    if (e.code == 'mfa_invalid_code') {
      code.clear();
      focus.requestFocus();
    }
  }
}

/// Setting the authenticator up (QR code, key, first code), then "Authenticator is on".
class MfaSetupDialog extends ConsumerStatefulWidget {
  const MfaSetupDialog({super.key});

  @override
  ConsumerState<MfaSetupDialog> createState() => _MfaSetupDialogState();
}

class _MfaSetupDialogState extends ConsumerState<MfaSetupDialog> with _CodeForm {
  MfaSetup? _setup;
  String? _loadError;
  var _done = false;
  var _loading = false;
  Timer? _expiry;
  Timer? _unlock;

  @override
  void initState() {
    super.initState();
    // After the first frame: the fetch reads the dialog's context.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_fetch());
    });
  }

  @override
  void dispose() {
    _expiry?.cancel();
    _unlock?.cancel();
    super.dispose();
  }

  /// Fetches setup material; the state changes only once the server has answered.
  Future<void> _fetch() async {
    if (_loading) return;
    _loading = true;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final setup = await ref.read(cloudApiProvider).mfaSetupMaterial();
      if (!mounted) return;
      setState(() => _setup = setup);
      _watchExpiry();
    } on CloudException catch (e) {
      if (!mounted) return;
      if (e.code == 'mfa_already_enabled') {
        // Set up meanwhile (another device): show it as it is.
        ref.invalidate(mfaStatusProvider);
        messenger.showSnackBar(SnackBar(content: Text(l10n.secAlreadyOn)));
        navigator.pop();
      } else {
        setState(() => _loadError = mfaErrorMessage(l10n, e, load: true));
      }
    } finally {
      _loading = false;
    }
  }

  /// Starts over with new setup material, saying why when there is a reason.
  void _reload([String? note]) {
    _expiry?.cancel();
    setState(() {
      _setup = null;
      _loadError = null;
      code.clear();
      error = note;
    });
    unawaited(_fetch());
  }

  /// The setup material expires: fetch a fresh QR code when it does.
  void _watchExpiry() {
    _expiry?.cancel();
    final at = _setup?.expiresAt;
    if (at == null || _done) return;
    _expiry = Timer(at.difference(DateTime.now()).isNegative ? Duration.zero : at.difference(DateTime.now()), () {
      if (mounted && !_done && !busy) _reload(context.l10n.secErrSetupExpired);
    });
  }

  Future<void> _confirm([String? value]) async {
    final v = value ?? code.text;
    if (v.length != 6 || busy || limited || _setup == null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(cloudApiProvider).mfaConfirm(v);
      _expiry?.cancel();
      if (mounted) setState(() => _done = true);
      ref.invalidate(mfaStatusProvider);
    } on CloudException catch (e) {
      if (!mounted) return;
      if (e.code == 'mfa_setup_expired') {
        _reload(mfaErrorMessage(l10n, e));
      } else if (e.code == 'mfa_already_enabled') {
        ref.invalidate(mfaStatusProvider);
        messenger.showSnackBar(SnackBar(content: Text(l10n.secAlreadyOn)));
        navigator.pop();
      } else {
        fail(e);
        _scheduleUnlock();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _scheduleUnlock() {
    final at = retryAt;
    _unlock?.cancel();
    if (at != null) _unlock = Timer(at.difference(DateTime.now()), () => mounted ? setState(() => retryAt = null) : null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final setup = _setup;
    return MamDialog(
      title: _done ? l10n.secOnTitle : l10n.pgMfaSetupTitle,
      // Wide enough for the setup key on one line.
      size: MamDialogSize.md,
      icon: _done ? LucideIcons.checkCircle : LucideIcons.shieldCheck,
      iconColor: _done ? c.ready : c.accent,
      onClose: busy ? () {} : null,
      actions: _done
          ? [MamButton.primary(label: l10n.done, onPressed: () => Navigator.pop(context))]
          : [
              MamButton(label: l10n.cancel, onPressed: busy ? null : () => Navigator.pop(context)),
              if (_loadError != null)
                MamButton.primary(label: l10n.pgMfaTryAgain, icon: LucideIcons.refreshCw, onPressed: _reload)
              else
                ValueListenableBuilder(
                  valueListenable: code,
                  builder: (context, value, _) => MamButton.primary(
                    label: l10n.pgMfaConfirmSetup,
                    onPressed: setup == null || busy || value.text.length != 6 || limited
                        ? null
                        : () => unawaited(_confirm()),
                  ),
                ),
            ],
      body: _done
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.secOnBody, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
                const SizedBox(height: 8),
                Text(l10n.secKeepApp, style: TextStyle(fontSize: MamType.xs, color: c.fgFaint)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_loadError != null)
                  Text(_loadError!, style: TextStyle(fontSize: MamType.sm, color: c.danger))
                else if (setup == null)
                  Row(
                    children: [
                      const MamSpinner(size: 16),
                      const SizedBox(width: 8),
                      Text(l10n.secPreparing, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
                    ],
                  )
                else ...[
                  AuthenticatorSetup(setup: setup),
                  const SizedBox(height: 12),
                  Center(
                    child: OtpInput(
                      controller: code,
                      focusNode: focus,
                      autofocus: true,
                      label: l10n.pgMfaCode,
                      onComplete: (v) => unawaited(_confirm(v)),
                      invalid: error != null && code.text.isEmpty,
                      disabled: busy,
                    ),
                  ),
                  if (error != null || limited) ...[
                    const SizedBox(height: 12),
                    CodeFeedback(error: error, retryAt: retryAt),
                  ],
                ],
              ],
            ),
    );
  }
}

/// Turning the authenticator off with a current code.
class MfaTurnOffDialog extends ConsumerStatefulWidget {
  const MfaTurnOffDialog({super.key});

  @override
  ConsumerState<MfaTurnOffDialog> createState() => _MfaTurnOffDialogState();
}

class _MfaTurnOffDialogState extends ConsumerState<MfaTurnOffDialog> with _CodeForm {
  Timer? _unlock;

  @override
  void dispose() {
    _unlock?.cancel();
    super.dispose();
  }

  Future<void> _turnOff() async {
    if (code.text.length != 6 || busy || limited) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(cloudApiProvider).mfaDisable(code.text);
      ref.invalidate(mfaStatusProvider);
      messenger.showSnackBar(SnackBar(content: Text(l10n.pgSecurityTurnedOff)));
      navigator.pop();
    } on CloudException catch (e) {
      if (!mounted) return;
      // Already off (another device): show it as it is.
      if (e.code == 'mfa_setup_required') {
        ref.invalidate(mfaStatusProvider);
        messenger.showSnackBar(SnackBar(content: Text(l10n.secAlreadyOff)));
        navigator.pop();
      } else {
        fail(e);
        final at = retryAt;
        _unlock?.cancel();
        if (at != null) {
          _unlock = Timer(at.difference(DateTime.now()), () => mounted ? setState(() => retryAt = null) : null);
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return MamDialog(
      title: l10n.secTurnOffTitle,
      icon: LucideIcons.shieldOff,
      iconColor: c.danger,
      description: l10n.secTurnOffBody,
      onClose: busy ? () {} : null,
      actions: [
        MamButton(label: l10n.cancel, onPressed: busy ? null : () => Navigator.pop(context)),
        ValueListenableBuilder(
          valueListenable: code,
          builder: (context, value, _) => MamButton(
            label: l10n.pgSecurityTurnOff,
            variant: MamButtonVariant.solidDanger,
            onPressed: busy || value.text.length != 6 || limited ? null : () => unawaited(_turnOff()),
          ),
        ),
      ],
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          OtpInput(
            controller: code,
            focusNode: focus,
            autofocus: true,
            label: l10n.pgSecurityCurrentCode,
            onComplete: (_) {},
            invalid: error != null && code.text.isEmpty,
            disabled: busy,
          ),
          if (error != null || limited) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: CodeFeedback(error: error, retryAt: retryAt),
            ),
          ],
        ],
      ),
    );
  }
}
