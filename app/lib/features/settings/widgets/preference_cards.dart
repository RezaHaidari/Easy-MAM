import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';

/// The user's authenticator for approving permanent deletion (the web's `SecurityCard`): on
/// or off, and turning it off with a current code. Hidden on servers without the service.
class SecurityCard extends ConsumerStatefulWidget {
  const SecurityCard({super.key});

  @override
  ConsumerState<SecurityCard> createState() => _SecurityCardState();
}

class _SecurityCardState extends ConsumerState<SecurityCard> {
  ({bool enabled, DateTime? since})? _status;
  String? _error;
  var _missing = false;
  var _off = false;
  final _code = TextEditingController();
  var _busy = false;
  String? _offError;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final status = await ref.read(cloudApiProvider).mfaStatus();
      if (mounted) setState(() => _status = status);
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _missing = e.status == 404;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _turnOff() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _offError = null;
    });
    try {
      await ref.read(cloudApiProvider).mfaDisable(_code.text);
      _code.clear();
      setState(() => _off = false);
      await _load();
      messenger.showSnackBar(SnackBar(content: Text(l10n.pgSecurityTurnedOff)));
    } on CloudException catch (e) {
      if (mounted) setState(() => _offError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_missing) return const SizedBox.shrink();
    final l10n = context.l10n;
    final c = context.mam;
    final status = _status;
    return MamCard(
      title: l10n.pgSecurityTitle,
      icon: LucideIcons.shieldCheck,
      children: [
        Text(
          l10n.pgSecurityBody,
          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
        ),
        if (status == null && _error == null)
          Text(
            l10n.pgSecurityChecking,
            style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
          )
        else if (status == null)
          Text(
            _error!,
            style: TextStyle(fontSize: MamType.sm, color: c.danger),
          )
        else ...[
          Row(
            children: [
              ToneBadge(
                status.enabled ? l10n.pgSecurityOn : l10n.pgSecurityOff,
                tone: status.enabled ? Tone.ready : Tone.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  status.enabled
                      ? (status.since != null
                            ? l10n.pgSecuritySetUpOn(formatShortDate(status.since))
                            : l10n.pgSecuritySetUp)
                      : l10n.pgSecurityFirstTime,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                ),
              ),
              if (status.enabled && !_off)
                MamButton(
                  label: l10n.pgSecurityTurnOff,
                  size: MamButtonSize.sm,
                  onPressed: () => setState(() => _off = true),
                ),
            ],
          ),
          if (_off)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.pgSecurityCurrentCode,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: 128,
                      child: MamInput(
                        controller: _code,
                        autofocus: true,
                        mono: true,
                        height: 32,
                        textAlign: TextAlign.center,
                        fontSize: MamType.base,
                        letterSpacing: 0.3 * MamType.base,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                        semanticLabel: l10n.pgSecurityCurrentCode,
                        onSubmitted: (_) => unawaited(_turnOff()),
                      ),
                    ),
                  ],
                ),
                ValueListenableBuilder(
                  valueListenable: _code,
                  builder: (context, value, _) => MamButton(
                    label: l10n.pgSecurityTurnOff,
                    variant: MamButtonVariant.danger,
                    onPressed: _busy || value.text.length != 6 ? null : () => unawaited(_turnOff()),
                  ),
                ),
                MamButton(
                  label: l10n.cancel,
                  variant: MamButtonVariant.ghost,
                  onPressed: () => setState(() {
                    _off = false;
                    _code.clear();
                    _offError = null;
                  }),
                ),
                if (_offError != null)
                  SizedBox(
                    width: double.infinity,
                    child: Text(
                      _offError!,
                      style: TextStyle(fontSize: MamType.xs, color: c.danger),
                    ),
                  ),
              ],
            ),
        ],
      ],
    );
  }
}

/// Where the app is connected (the web's Connection card).
class ConnectionCard extends ConsumerWidget {
  const ConnectionCard({super.key, required this.version});

  final String version;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final account = ref.watch(cloudAccountProvider);
    final server = ref.watch(cloudClientProvider).server;
    return MamCard(
      title: l10n.pgConnection,
      icon: LucideIcons.server,
      children: [
        PropertyList(
          labelWidth: 150,
          items: [
            (l10n.pgConnDeployment, const Text('Easy MAM Cloud')),
            (
              l10n.pgConnApi,
              Text(
                server,
                style: MamType.mono(size: MamType.sm, color: c.fg),
              ),
            ),
            (l10n.pgConnProject, Text(account.project?.name ?? '—')),
            (l10n.pgConnSignedInAs, Text(account.user?.displayName ?? '—')),
            if (account.project?.role != null) (l10n.pgConnRole, Text(account.project!.role)),
            (
              l10n.pgConnVersion,
              Text(
                version,
                style: MamType.mono(size: MamType.sm, color: c.fg),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
