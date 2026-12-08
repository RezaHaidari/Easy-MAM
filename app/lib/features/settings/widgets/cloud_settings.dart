import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../app/providers.dart';
import '../../account/account_menu.dart' show accountLines;
import '../../cloud/cloud_account.dart';
import '../../cloud/cloud_drive.dart';
import '../../cloud/widgets/cloud_diagnostics.dart';
import '../../cloud/widgets/cloud_sign_in_view.dart';
import '../../cloud/widgets/cloud_widgets.dart';
import '../settings_controller.dart';
import '../../../shared/ui/ui.dart';

/// Settings → Easy MAM Cloud: the account, its project and plan, storage, and signing out
/// (or in).
class CloudSettings extends ConsumerWidget {
  const CloudSettings({super.key});

  static final _store = Uri.parse('https://store.easymediasuite.com/products/easy-mam-cloud');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final state = ref.watch(cloudAccountProvider);
    final account = ref.read(cloudAccountProvider.notifier);
    final server = ref.watch(settingsProvider.select((s) => s.cloudServer));
    final serverRow = SettingRow(
      title: l10n.cloudServerTitle,
      description: Uri.tryParse(server)?.host ?? server,
      keywords: const ['server', 'address', 'url', 'cloud'],
      // Wraps under itself in narrow windows (phones) rather than overflowing.
      control: Wrap(
        alignment: WrapAlignment.end,
        children: [
          TextButton(onPressed: () => unawaited(showCloudDiagnostics(context)), child: Text(l10n.cloudCheckConnection)),
          TextButton(onPressed: () => unawaited(editCloudServer(context, ref)), child: Text(l10n.change)),
        ],
      ),
    );
    if (!state.signedIn) {
      return SectionCard(
        title: l10n.sectionCloud,
        description: l10n.sectionCloudSignedOut,
        children: [
          SettingRow(
            title: l10n.cloudSignIn,
            description: l10n.cloudWelcomeText,
            keywords: const ['account', 'login', 'sign in', 'register', 'cloud'],
            control: FilledButton(
              onPressed: state.busy ? null : () => context.go('/library'),
              child: Text(l10n.cloudSignIn),
            ),
          ),
          serverRow,
        ],
      );
    }
    final plan = state.plan;
    final quota = state.quota;
    final drive = ref.watch(cloudDriveProvider);
    final mobile = ref.watch(platformServicesProvider).isMobile;
    final project = state.project!;
    // Each of name, email and project once: an email is often all three.
    final who = accountLines(
      displayName: state.displayName,
      username: state.user?.username ?? '',
      email: state.email,
      projectName: project.name,
    );
    return SectionCard(
      title: l10n.sectionCloud,
      children: [
        Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Row(
            children: [
              CloudAvatar(name: who.name, radius: 24),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(who.name, style: theme.textTheme.titleMedium),
                    if (who.email case final email?)
                      Text(
                        email,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      who.project == null ? project.role : l10n.cloudProjectRole(who.project!, project.role),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SettingRow(
          title: l10n.cloudPlan,
          description: plan == null
              ? (quota?.licenseStatus.isNotEmpty ?? false)
                    ? l10n.cloudLicenseStatus(quota!.licenseStatus)
                    : l10n.cloudPlanUnknown
              : [
                  plan.trial ? l10n.cloudPlanTrial(plan.name) : plan.name,
                  if (!plan.active) l10n.cloudPlanExpired,
                  if (plan.active && plan.expiresAt != null)
                    l10n.cloudPlanRenews(MaterialLocalizations.of(context).formatMediumDate(plan.expiresAt!.toLocal())),
                ].join(' · '),
          keywords: const ['plan', 'subscription', 'license', 'billing'],
          control: OutlinedButton(
            onPressed: () => unawaited(launchUrl(_store, mode: LaunchMode.externalApplication)),
            child: Text(l10n.cloudManagePlan),
          ),
        ),
        if (quota != null)
          SettingRow(
            title: l10n.cloudStorage,
            keywords: const ['storage', 'space', 'quota'],
            control: SizedBox(width: 220, child: StorageMeter(quota: quota)),
          ),
        if (drive.available)
          SettingRow(
            title: mobile ? l10n.cloudDriveTitleFiles : l10n.cloudDriveTitleFinder,
            description:
                drive.error ??
                (drive.shown && !drive.enabled
                    ? (mobile ? l10n.cloudDriveOffFiles : l10n.cloudDriveOffFinder)
                    : drive.shown && drive.path != null
                    ? drive.path
                    : l10n.cloudDriveDescription),
            keywords: const ['finder', 'files', 'folder', 'sync', 'dropbox', 'drive', 'locations'],
            control: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (drive.shown && !drive.enabled)
                  FilledButton.tonal(
                    onPressed: () => unawaited(ref.read(cloudDriveProvider.notifier).openSettings()),
                    child: Text(l10n.cloudDriveTurnOn),
                  )
                else if (drive.shown)
                  TextButton(
                    onPressed: () => unawaited(ref.read(cloudDriveProvider.notifier).open()),
                    child: Text(l10n.cloudDriveOpen),
                  ),
                MamSwitch(
                  value: ref.watch(settingsProvider.select((s) => s.cloudFolder)),
                  onChanged: (v) =>
                      unawaited(ref.read(settingsProvider.notifier).update((s) => s.copyWith(cloudFolder: v))),
                ),
              ],
            ),
          ),
        serverRow,
        SettingRow(
          title: l10n.cloudSignOut,
          description: l10n.cloudSignOutText,
          keywords: const ['logout', 'sign out', 'account'],
          control: OutlinedButton(
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: l10n.cloudSignOutConfirm,
                message: l10n.cloudSignOutText,
                confirmLabel: l10n.cloudSignOut,
              );
              if (ok == true) await account.signOut();
            },
            child: Text(l10n.cloudSignOut),
          ),
        ),
      ],
    );
  }
}
