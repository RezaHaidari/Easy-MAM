import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/notice_banner.dart';
import '../../settings/settings_controller.dart';
import '../cloud_account.dart';

/// Signing in to Easy MAM Cloud: one step at a time (sign in or create an account, then
/// choose a project, create a workspace or continue here).
class CloudSignInView extends ConsumerWidget {
  const CloudSignInView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cloudAccountProvider);
    final account = ref.read(cloudAccountProvider.notifier);
    final l10n = context.l10n;
    final Widget body = switch (state.phase) {
      CloudPhase.starting => const Center(child: CircularProgressIndicator()),
      CloudPhase.signingIn => _Step(
        icon: Icons.lock_open_rounded,
        title: l10n.cloudSigningInTitle,
        text: l10n.cloudSigningInText,
        children: [
          const LinearProgressIndicator(),
          const SizedBox(height: Gap.lg),
          OutlinedButton(onPressed: account.cancelStep, child: Text(l10n.cancel)),
        ],
      ),
      CloudPhase.chooseProject => _Step(
        icon: Icons.workspaces_outline,
        title: l10n.cloudChooseProject,
        text: l10n.cloudChooseProjectText,
        error: state.error,
        children: [
          for (final p in state.pending?.projects ?? const <CloudProject>[])
            Card(
              margin: const EdgeInsets.only(bottom: Gap.sm),
              child: ListTile(
                leading: const Icon(Icons.folder_shared_outlined),
                title: Text(p.name),
                subtitle: Text(p.role),
                trailing: const Icon(Icons.chevron_right_rounded),
                enabled: !state.busy,
                onTap: () => unawaited(account.chooseProject(p.id)),
              ),
            ),
          TextButton(onPressed: account.cancelStep, child: Text(l10n.cancel)),
        ],
      ),
      CloudPhase.createWorkspace => _Step(
        icon: Icons.rocket_launch_outlined,
        title: state.pending?.invitationToken != null ? l10n.cloudJoinTeam : l10n.cloudCreateWorkspace,
        text: l10n.cloudCreateWorkspaceText(state.pending?.email ?? ''),
        error: state.error,
        children: [
          FilledButton(
            onPressed: state.busy ? null : () => unawaited(account.createWorkspace()),
            child: state.busy
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(state.pending?.invitationToken != null ? l10n.cloudJoinTeam : l10n.cloudCreateWorkspace),
          ),
          const SizedBox(height: Gap.sm),
          TextButton(onPressed: account.cancelStep, child: Text(l10n.cancel)),
        ],
      ),
      CloudPhase.confirmTakeOver => _Step(
        icon: Icons.devices_other_rounded,
        title: l10n.cloudTakeOverTitle,
        text: l10n.cloudTakeOverText,
        error: state.error,
        children: [
          FilledButton(
            onPressed: state.busy ? null : () => unawaited(account.signIn(force: true)),
            child: Text(l10n.cloudTakeOverContinue),
          ),
          const SizedBox(height: Gap.sm),
          TextButton(onPressed: account.cancelStep, child: Text(l10n.cancel)),
        ],
      ),
      CloudPhase.signedOut || CloudPhase.signedIn => _Welcome(error: state.error, busy: state.busy),
    };
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(context.gutter),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: body),
      ),
    );
  }
}

class _Welcome extends ConsumerWidget {
  const _Welcome({this.error, required this.busy});
  final String? error;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final account = ref.read(cloudAccountProvider.notifier);
    final server = ref.watch(settingsProvider.select((s) => s.cloudServer));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              Image.asset('assets/brand/logo.png', width: 72, height: 72, filterQuality: FilterQuality.medium),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
                child: Icon(Icons.cloud_rounded, size: 18, color: theme.colorScheme.onPrimary),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.lg),
        Text(l10n.cloudWelcomeTitle, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        const SizedBox(height: Gap.sm),
        Text(
          l10n.cloudWelcomeText,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: Gap.xl),
        for (final (icon, text) in [
          (Icons.cloud_upload_outlined, l10n.cloudBenefitUpload),
          (Icons.devices_rounded, l10n.cloudBenefitAnywhere),
          (Icons.group_outlined, l10n.cloudBenefitTeam),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: Gap.md),
                Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: Gap.lg),
        if (error != null) ...[NoticeBanner(tone: NoticeTone.error, message: error!), const SizedBox(height: Gap.md)],
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          onPressed: busy ? null : () => unawaited(account.signIn()),
          icon: const Icon(Icons.login_rounded),
          label: Text(l10n.cloudSignIn),
        ),
        const SizedBox(height: Gap.md),
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.md),
              child: Text(l10n.cloudNewHere, style: theme.textTheme.bodySmall),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: Gap.md),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          onPressed: busy ? null : () => unawaited(account.signIn(register: true)),
          child: Text(l10n.cloudCreateAccount),
        ),
        const SizedBox(height: Gap.lg),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.verified_user_outlined, size: 14, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: Gap.xs),
            Flexible(
              child: Text(
                l10n.cloudSecureNote,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Center(
          child: TextButton.icon(
            icon: const Icon(Icons.dns_outlined, size: 16),
            label: Text(Uri.tryParse(server)?.host ?? server, overflow: TextOverflow.ellipsis),
            onPressed: () => unawaited(editCloudServer(context, ref)),
          ),
        ),
      ],
    );
  }
}

/// Changes the server signed in to.
Future<void> editCloudServer(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final controller = TextEditingController(text: ref.read(settingsProvider).cloudServer);
  String? error;
  final address = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(l10n.cloudServerTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.cloudServerText),
            const SizedBox(height: Gap.md),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(hintText: 'https://mam.example.com', errorText: error),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
          FilledButton(
            onPressed: () {
              try {
                Navigator.pop(context, CloudClient.normalizeServer(controller.text));
              } on CloudException catch (e) {
                setState(() => error = e.message);
              }
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  if (address != null) await ref.read(cloudAccountProvider.notifier).setServer(address);
}

class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.title, required this.text, this.error, required this.children});

  final IconData icon;
  final String title;
  final String text;
  final String? error;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(icon, size: 44, color: theme.colorScheme.primary),
        const SizedBox(height: Gap.lg),
        Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: Gap.sm),
        Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: Gap.xl),
        if (error != null) ...[NoticeBanner(tone: NoticeTone.error, message: error!), const SizedBox(height: Gap.md)],
        ...children,
      ],
    );
  }
}
