import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/ui.dart';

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
  late var _phase = widget.setUp ? _Phase.checking : _Phase.verify;
  ({String key, String uri})? _secret;
  String? _error;
  var _busy = false;

  /// After a code was used, the next one is due at this time (codes last 30 s).
  DateTime? _nextCodeAt;
  String? _lastCode;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    if (widget.setUp) unawaited(_startSetup());
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && _nextCodeAt != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _startSetup() async {
    setState(() {
      _phase = _Phase.checking;
      _error = null;
      _busy = true;
    });
    try {
      final secret = await widget.api.mfaSetup();
      if (mounted) {
        setState(() {
          _secret = secret;
          _phase = _Phase.setup;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _wait {
    final at = _nextCodeAt;
    if (at == null || _phase != _Phase.verify) return 0;
    return (at.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, 60);
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = l10n.pgMfaSixDigits);
      return;
    }
    if (_phase == _Phase.checking) return;
    if (_phase == _Phase.verify && (_wait > 0 || code == _lastCode)) {
      setState(() => _error = l10n.pgMfaWaitNext);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_phase == _Phase.setup) {
        await widget.api.mfaConfirm(code);
        // The code that confirmed the setup cannot approve too: the next one does.
        final now = DateTime.now();
        setState(() {
          _phase = _Phase.verify;
          _secret = null;
          _lastCode = code;
          _nextCodeAt = now.add(Duration(milliseconds: 30000 - now.millisecondsSinceEpoch % 30000));
          _code.clear();
          _busy = false;
        });
        return;
      }
      final proof = await widget.api.mfaVerify(code, widget.scope);
      if (mounted) Navigator.pop(context, proof);
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final secret = _secret;
    final wait = _wait;
    final submitButton = _phase == _Phase.checking && !_busy && _error != null
        ? MamButton.primary(label: l10n.pgMfaTryAgain, onPressed: () => unawaited(_startSetup()))
        : ValueListenableBuilder(
            valueListenable: _code,
            builder: (context, value, _) => MamButton(
              label: _phase == _Phase.setup ? l10n.pgMfaConfirmSetup : l10n.pgMfaDeletePermanently,
              variant: _phase == _Phase.verify ? MamButtonVariant.danger : MamButtonVariant.primary,
              onPressed: _busy || _phase == _Phase.checking || value.text.trim().length != 6 || wait > 0
                  ? null
                  : () => unawaited(_submit()),
            ),
          );
    return MamDialog(
      title: _phase == _Phase.setup || (_phase == _Phase.checking && widget.setUp)
          ? l10n.pgMfaSetupTitle
          : l10n.pgMfaApproveTitle,
      icon: LucideIcons.shieldCheck,
      iconColor: c.accent,
      description: l10n.pgMfaDescription(widget.itemCount),
      onClose: _busy ? () {} : null,
      actions: [
        MamButton(label: l10n.cancel, onPressed: _busy ? null : () => Navigator.pop(context)),
        submitButton,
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
          if (_phase == _Phase.setup && secret != null) ...[
            Text(
              l10n.pgMfaScan,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
            ),
            const SizedBox(height: 8),
            Center(
              child: QrCodeView(value: secret.uri, label: l10n.pgMfaQrLabel, size: 168),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(MamRadius.button)),
                    child: SelectableText(
                      secret.key,
                      maxLines: 1,
                      style: MamType.mono(size: MamType.xs, color: c.fg),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                MamButton.icon(
                  icon: LucideIcons.copy,
                  tooltip: l10n.pgMfaCopyKey,
                  variant: MamButtonVariant.ghost,
                  size: MamButtonSize.xs,
                  onPressed: () => unawaited(Clipboard.setData(ClipboardData(text: secret.key))),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (_phase != _Phase.checking)
            MamField(
              label: l10n.pgMfaCode,
              child: MamInput(
                controller: _code,
                autofocus: true,
                mono: true,
                textAlign: TextAlign.center,
                fontSize: MamType.lg,
                letterSpacing: 0.4 * MamType.lg,
                height: isDesktopPlatform ? 30 : 40,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                semanticLabel: l10n.pgMfaCode,
                onSubmitted: (_) => unawaited(_submit()),
              ),
            ),
          if (wait > 0) ...[
            const SizedBox(height: 12),
            Text(
              l10n.pgMfaNextCode(wait),
              style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(fontSize: MamType.sm, color: c.danger),
            ),
          ],
        ],
      ),
    );
  }
}
