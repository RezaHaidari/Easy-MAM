import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/notice_banner.dart';
import '../../legal/legal_page.dart';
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
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: body),
      ),
    );
  }
}

/// Signed out: the logo, one line, Sign in and Create account (the server is changed in
/// Settings).
class _Welcome extends ConsumerWidget {
  const _Welcome({this.error, required this.busy});
  final String? error;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    final account = ref.read(cloudAccountProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: Image.asset('assets/brand/logo.png', width: 64, height: 64, filterQuality: FilterQuality.medium)),
        const SizedBox(height: Gap.lg),
        Text(
          l10n.cloudWelcomeTitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: MamType.xl, fontWeight: FontWeight.w600, color: c.fg),
        ),
        const SizedBox(height: Gap.xs),
        Text(
          l10n.cloudSignInTagline,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: MamType.base, color: c.fgMuted),
        ),
        const SizedBox(height: Gap.xl),
        if (error != null) ...[NoticeBanner(tone: NoticeTone.error, message: error!), const SizedBox(height: Gap.md)],
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(40)),
          onPressed: busy ? null : () => unawaited(account.signIn()),
          child: Text(l10n.cloudSignIn),
        ),
        const SizedBox(height: Gap.sm),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(40)),
          onPressed: busy ? null : () => unawaited(account.signIn(register: true)),
          child: Text(l10n.cloudCreateAccount),
        ),
        const SizedBox(height: Gap.xl),
        Container(
          padding: const EdgeInsets.only(top: 16),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          child: PolicyLinks(center: true, fontSize: MamType.xs),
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
