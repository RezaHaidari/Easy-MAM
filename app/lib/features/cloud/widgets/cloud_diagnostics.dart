import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_client.dart';
import '../cloud_account.dart';

/// One service of the cloud, checked with one request.
class CloudCheck {
  const CloudCheck(this.label, this.request, {this.auth = true, this.method = 'GET', this.query = const {}});

  final String label;
  final String request;
  final bool auth;
  final String method;
  final Map<String, Object?> query;
}

/// What a check found.
class CloudCheckResult {
  const CloudCheckResult({required this.ok, required this.status, required this.elapsed, this.message});
  final bool ok;
  final int status;
  final Duration elapsed;
  final String? message;
}

/// The services the app uses, in the order they depend on each other: the server, the
/// account, then folders, files, search, sharing and the team.
List<CloudCheck> cloudChecks(BuildContext context, {required bool admin}) {
  final l10n = context.l10n;
  return [
    CloudCheck(l10n.cloudCheckServer, 'Login/Capabilities', auth: false),
    CloudCheck(l10n.cloudCheckAccount, 'Login/ProjectQuota'),
    CloudCheck(l10n.cloudCheckFolders, 'Bin/getSubBinList'),
    CloudCheck(
      l10n.cloudCheckFiles,
      'Asset/getAssetList',
      method: 'POST',
      query: const {'id_parent_bin': 0, 'limit': 10, 'index': 0},
    ),
    CloudCheck(l10n.cloudCheckSharing, 'Shared/list'),
    if (admin) CloudCheck(l10n.cloudCheckMembers, 'AdminPanel/getCloudProjectMembers'),
  ];
}

/// Checks each service once (without the client's own retries hiding a failure) and
/// lists what answered, how, and how fast; the report can be copied for support.
Future<void> showCloudDiagnostics(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _Diagnostics());

class _Diagnostics extends ConsumerStatefulWidget {
  const _Diagnostics();

  @override
  ConsumerState<_Diagnostics> createState() => _DiagnosticsState();
}

class _DiagnosticsState extends ConsumerState<_Diagnostics> {
  late final List<CloudCheck> _checks;
  final _results = <int, CloudCheckResult>{};
  var _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_running || _results.isNotEmpty) return;
    final role = ref.read(cloudAccountProvider).project?.role;
    _checks = cloudChecks(context, admin: role == 'Owner' || role == 'Admin');
    unawaited(_run());
  }

  Future<void> _run() async {
    setState(() {
      _running = true;
      _results.clear();
    });
    final client = ref.read(cloudClientProvider);
    final signedIn = ref.read(cloudAccountProvider).signedIn;
    for (final (i, check) in _checks.indexed) {
      if (!mounted) return;
      if (check.auth && !signedIn) {
        setState(
          () => _results[i] = CloudCheckResult(
            ok: false,
            status: 401,
            elapsed: Duration.zero,
            message: context.l10n.cloudSignIn,
          ),
        );
        continue;
      }
      final watch = Stopwatch()..start();
      CloudCheckResult result;
      try {
        await client.send(
          check.method,
          check.request,
          query: check.query,
          auth: check.auth,
          body: check.method == 'POST' ? const <String, Object?>{} : null,
          attempts: 1,
        );
        result = CloudCheckResult(ok: true, status: 200, elapsed: watch.elapsed);
      } on CloudException catch (e) {
        result = CloudCheckResult(ok: false, status: e.status, elapsed: watch.elapsed, message: e.message);
      }
      if (mounted) setState(() => _results[i] = result);
    }
    if (mounted) setState(() => _running = false);
  }

  String _report() {
    final server = ref.read(cloudClientProvider).server;
    final project = ref.read(cloudAccountProvider).project;
    return [
      'Easy MAM Cloud check · ${DateTime.now().toIso8601String()}',
      'Server: $server',
      if (project != null) 'Project: ${project.id} (${project.role})',
      for (final (i, c) in _checks.indexed)
        if (_results[i] case final r?)
          '${r.ok ? 'OK  ' : 'FAIL'} ${c.method} /api/${c.request} · '
              '${r.status == 0 ? 'no answer' : 'HTTP ${r.status}'} · ${r.elapsed.inMilliseconds} ms'
              '${r.message == null ? '' : ' · ${r.message}'}',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final failed = _results.values.where((r) => !r.ok).length;
    return AlertDialog(
      title: Text(l10n.cloudCheckTitle),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(ref.read(cloudClientProvider).server, style: muted),
            const SizedBox(height: Gap.md),
            for (final (i, c) in _checks.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 22,
                      child: switch (_results[i]) {
                        null when _running => const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        null => Icon(Icons.remove_rounded, size: 18, color: scheme.onSurfaceVariant),
                        final r => Icon(
                          r.ok ? Icons.check_circle_rounded : Icons.error_rounded,
                          size: 18,
                          color: r.ok ? const Color(0xFF16A34A) : scheme.error,
                        ),
                      },
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.label, style: theme.textTheme.bodyMedium),
                          Text(
                            [
                              '${c.method} ${c.request}',
                              if (_results[i] case final r?) ...[
                                if (r.status != 0 && !r.ok) 'HTTP ${r.status}',
                                if (r.status == 0) l10n.cloudCheckNoAnswer,
                                '${r.elapsed.inMilliseconds} ms',
                              ],
                            ].join(' · '),
                            style: muted?.copyWith(fontFamily: 'Menlo', fontSize: 11),
                          ),
                          if (_results[i]?.message case final m?)
                            Text(m, style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (!_running && _results.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              Text(
                failed == 0
                    ? l10n.cloudCheckAllGood
                    : !(_results[0]?.ok ?? true)
                    ? l10n.cloudCheckServerDown
                    : !(_results[1]?.ok ?? true)
                    ? l10n.cloudCheckAccountProblem
                    : l10n.cloudCheckSomeDown,
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _results.isEmpty
              ? null
              : () {
                  unawaited(Clipboard.setData(ClipboardData(text: _report())));
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.cloudCheckCopied)));
                },
          icon: const Icon(Icons.content_copy_rounded, size: 16),
          label: Text(l10n.cloudCheckCopy),
        ),
        TextButton(onPressed: _running ? null : () => unawaited(_run()), child: Text(l10n.cloudCheckAgain)),
        FilledButton(onPressed: () => Navigator.pop(context), child: Text(l10n.done)),
      ],
    );
  }
}
