import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../data/cloud/store_links.dart';
import '../../../shared/layout/breakpoints.dart';
import '../../../shared/widgets/notice_banner.dart';
import '../../legal/legal_page.dart';
import '../../settings/settings_controller.dart';
import '../cloud_account.dart';

/// Signing in to Easy MAM Cloud: one step at a time (sign in or create an account, then
/// choose a project, create a workspace or continue here).
/// Every button on the sign-in screens stands this tall (a stretched row, as the welcome's).
const _buttonSize = Size.fromHeight(40);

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
      CloudPhase.licenseInactive => const _UpgradePlan(),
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
          style: FilledButton.styleFrom(minimumSize: _buttonSize),
          onPressed: busy ? null : () => unawaited(account.signIn()),
          child: Text(l10n.cloudSignIn),
        ),
        const SizedBox(height: Gap.sm),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: _buttonSize),
          onPressed: busy ? null : () => unawaited(account.signIn(register: true)),
          child: Text(l10n.cloudCreateAccount),
        ),
        const SizedBox(height: Gap.xl),
        Container(
          padding: const EdgeInsets.only(top: 16),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: PolicyLinks(center: true, fontSize: MamType.xs),
        ),
      ],
    );
  }
}

/// The project's license is not active (the web's `InactiveLicensePage`): a plan is chosen in
/// the Store, then signing in again opens the project; or the person signs out of Easy MAM and
/// the Store to sign in with another account.
class _UpgradePlan extends ConsumerStatefulWidget {
  const _UpgradePlan();

  @override
  ConsumerState<_UpgradePlan> createState() => _UpgradePlanState();
}

class _UpgradePlanState extends ConsumerState<_UpgradePlan> {
  var _signingOut = false;
  String? _error;

  Future<void> _signOut() async {
    setState(() {
      _signingOut = true;
      _error = null;
    });
    try {
      await ref.read(cloudAccountProvider.notifier).signOut(store: true);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _signingOut = false;
          _error = e is CloudException ? e.message : '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final account = ref.read(cloudAccountProvider.notifier);
    final busy = _signingOut || ref.watch(cloudAccountProvider.select((s) => s.busy));
    return _Step(
      icon: Icons.workspace_premium_outlined,
      title: l10n.cloudUpgradeTitle,
      text: l10n.cloudUpgradeText,
      error: _error,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: _buttonSize),
          onPressed: () =>
              unawaited(launchUrl(storeUpgradePlanUrl(account.storeProductId), mode: LaunchMode.externalApplication)),
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(l10n.cloudUpgradePlan),
        ),
        const SizedBox(height: Gap.lg),
        Container(
          padding: const EdgeInsets.only(top: 16),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.cloudUpgradeActivated,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
              ),
              const SizedBox(height: Gap.sm),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: _buttonSize),
                onPressed: busy ? null : () => unawaited(account.signIn()),
                icon: const Icon(Icons.login_rounded, size: 16),
                label: Text(l10n.cloudSignInAgain),
              ),
              const SizedBox(height: Gap.sm),
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: _buttonSize),
                onPressed: busy ? null : () => unawaited(_signOut()),
                icon: const Icon(Icons.logout_rounded, size: 16),
                label: Text(_signingOut ? l10n.cloudSigningOut : l10n.cloudSignOutStore),
              ),
            ],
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
        Theme(
          data: theme.copyWith(
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(minimumSize: _buttonSize).merge(theme.filledButtonTheme.style),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(minimumSize: _buttonSize).merge(theme.outlinedButtonTheme.style),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(minimumSize: _buttonSize).merge(theme.textButtonTheme.style),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ],
    );
  }
}
