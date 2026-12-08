import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api.dart';
import '../../../data/cloud/cloud_api_manage.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/ui.dart';
import '../../account/mfa.dart';

/// Asks for an authenticator code to approve [scope] (the web's `mfa-dialog.tsx`): sets the
/// authenticator up first (QR code and key) when [setUp], then takes a code from the next
/// period. The single-use proof, or null when cancelled.
Future<String?> approveWithAuthenticator(
  BuildContext context,
  CloudApi api, {
  required String scope,
  required bool setUp,
  int itemCount = 1,
}) => showMamDialog<String>(
  context,
  builder: (_) => MfaDialog(api: api, scope: scope, setUp: setUp, itemCount: itemCount),
);

enum _Phase { checking, setup, verify }

class MfaDialog extends StatefulWidget {
  const MfaDialog({super.key, required this.api, required this.scope, required this.setUp, this.itemCount = 1});

  final CloudApi api;
  final String scope;
  final bool setUp;
  final int itemCount;

  @override
  State<MfaDialog> createState() => _MfaDialogState();
}

class _MfaDialogState extends State<MfaDialog> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  late var _phase = widget.setUp ? _Phase.checking : _Phase.verify;
  MfaSetup? _setup;
  String? _error;
  var _busy = false;

  /// Set up in this dialog: the code that confirmed it cannot approve too.
  var _enrolled = false;

  /// After a code was used, the next one is due at this time (codes last 30 s).
  DateTime? _nextCodeAt;

  /// Rate-limited until then.
  DateTime? _retryAt;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    if (widget.setUp) unawaited(_startSetup());
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && (_nextCodeAt != null || _retryAt != null)) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _startSetup() async {
    setState(() {
      _phase = _Phase.checking;
      _error = null;
      _busy = true;
    });
    try {
      final setup = await widget.api.mfaSetupMaterial();
      if (mounted) {
        setState(() {
          _setup = setup;
          _phase = _Phase.setup;
        });
      }
    } on CloudException catch (e) {
      if (!mounted) return;
      if (e.code == 'mfa_already_enabled') {
        setState(() => _phase = _Phase.verify);
      } else {
        setState(() {
          _error = mfaErrorMessage(context.l10n, e, load: true);
          _retryAt = mfaRetryAt(e);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int _secondsUntil(DateTime? at) =>
      at == null ? 0 : (at.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, 3600);

  int get _limited => _secondsUntil(_retryAt);
  int get _nextCode => _phase == _Phase.verify ? _secondsUntil(_nextCodeAt) : 0;

  Future<void> _submit([String? value]) async {
    final code = value ?? _code.text;
    if (code.length != 6 || _busy || _phase == _Phase.checking) return;
    if (_limited > 0 || _nextCode > 0) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_phase == _Phase.setup) {
        await widget.api.mfaConfirm(code);
        final now = DateTime.now();
        setState(() {
          _phase = _Phase.verify;
          _enrolled = true;
          _setup = null;
          _nextCodeAt = now.add(Duration(milliseconds: 30000 - now.millisecondsSinceEpoch % 30000));
          _code.clear();
        });
        _focus.requestFocus();
        return;
      }
      final proof = await widget.api.mfaVerify(code, widget.scope);
      if (mounted) Navigator.pop(context, proof);
    } on CloudException catch (e) {
      if (!mounted) return;
      if (e.code == 'mfa_setup_expired' || e.code == 'mfa_setup_required') {
        unawaited(_startSetup());
        setState(() => _error = mfaErrorMessage(l10n, e));
        return;
      }
      setState(() {
        _retryAt = mfaRetryAt(e);
        _error = e.status == 429 ? null : mfaErrorMessage(l10n, e);
        _code.clear();
      });
      _focus.requestFocus();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final limited = _limited;
    final nextCode = _nextCode;
    final wait = limited > nextCode ? limited : nextCode;
    final failedToLoad = _phase == _Phase.checking && !_busy && _error != null;
    final showError = _error != null && limited == 0;
    final help = nextCode > 0 && limited == 0
        ? l10n.secMfaNextCode(formatWait(nextCode))
        : _phase == _Phase.verify && limited == 0
        ? l10n.secMfaOpenApp
        : '';
    return MamDialog(
      title: _phase == _Phase.verify ? l10n.pgMfaApproveTitle : l10n.pgMfaSetupTitle,
      // Setting up: wide enough for the setup key on one line.
      size: _phase == _Phase.verify ? MamDialogSize.sm : MamDialogSize.md,
      icon: LucideIcons.shieldCheck,
      iconColor: c.accent,
      description: _phase == _Phase.verify
          ? (widget.itemCount == 1 ? l10n.secMfaDeleteOne : l10n.pgMfaDescription(widget.itemCount))
          : l10n.secMfaSetupBody,
      onClose: _busy ? () {} : null,
      actions: [
        MamButton(label: l10n.cancel, onPressed: _busy ? null : () => Navigator.pop(context)),
        if (failedToLoad)
          MamButton.primary(
            label: l10n.pgMfaTryAgain,
            onPressed: limited > 0 ? null : () => unawaited(_startSetup()),
          )
        else
          ValueListenableBuilder(
            valueListenable: _code,
            builder: (context, value, _) => MamButton(
              label: _phase == _Phase.verify ? l10n.pgMfaDeletePermanently : l10n.pgMfaConfirmSetup,
              variant: _phase == _Phase.verify ? MamButtonVariant.solidDanger : MamButtonVariant.primary,
              onPressed: _busy || _phase == _Phase.checking || value.text.length != 6 || wait > 0
                  ? null
                  : () => unawaited(_submit()),
            ),
          ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_phase == _Phase.checking && _error == null)
            Row(
              children: [
                const MamSpinner(size: 16),
                const SizedBox(width: 8),
                Text(
                  l10n.pgMfaChecking,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                ),
              ],
            ),
          if (_phase == _Phase.setup && _setup != null) ...[
            AuthenticatorSetup(setup: _setup!),
            const SizedBox(height: 12),
          ],
          if (_phase == _Phase.verify && _enrolled) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: c.readyBg,
                borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
                border: Border.all(color: c.ready.withValues(alpha: 0.5)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(LucideIcons.checkCircle, size: 16, color: c.ready),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.secMfaEnrolled,
                      style: TextStyle(fontSize: MamType.sm, color: c.ready),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_phase != _Phase.checking) ...[
            Center(
              child: OtpInput(
                controller: _code,
                focusNode: _focus,
                autofocus: true,
                label: l10n.pgMfaCode,
                // Setup is not destructive: confirm as soon as the code is complete.
                onComplete: _phase == _Phase.setup ? (v) => unawaited(_submit(v)) : null,
                invalid: showError && _code.text.isEmpty,
                disabled: _busy,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              help,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            ),
          ],
          if (limited > 0) ...[
            const SizedBox(height: 12),
            Text(
              l10n.secTooMany(formatWait(limited)),
              style: TextStyle(fontSize: MamType.sm, color: c.warn),
            ),
          ],
          if (showError) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(fontSize: MamType.sm, color: c.danger),
            ),
          ],
          if (_phase == _Phase.verify) ...[
            const SizedBox(height: 12),
            Text(
              l10n.secMfaLost,
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            ),
          ],
        ],
      ),
    );
  }
}
