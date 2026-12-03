import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../shared/layout/command_palette.dart';
import '../../shared/layout/navigation.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import 'plan.dart';

/// Up to two letters of [name] ("Reza Haidari" → "RH").
String initialsOf(String name) {
  final words = name.replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), '').trim().split(RegExp(r'\s+'));
  final s = words.where((w) => w.isNotEmpty).map((w) => w.characters.first).join();
  return s.isEmpty ? '?' : s.characters.take(2).toString().toUpperCase();
}

/// Who is signed in, with each thing said once (the web's `lib/auth/account-lines.ts`). An
/// account without a name shows its email as the name, and a personal cloud project is often
/// named after its owner's email: the same address would otherwise appear two or three times.
({String name, String? email, String? project}) accountLines({
  required String displayName,
  required String username,
  String? email,
  required String projectName,
}) {
  bool same(String x, String y) => x.trim().toLowerCase() == y.trim().toLowerCase();
  final name = displayName.trim().isNotEmpty ? displayName.trim() : username.trim();
  final mail = email != null && email.trim().isNotEmpty && !same(email, name) ? email.trim() : null;
  final project =
      projectName.trim().isNotEmpty && !same(projectName, name) && !(email != null && same(projectName, email))
      ? projectName.trim()
      : null;
  return (name: name, email: mail, project: project);
}

/// The account button of the toolbar and its panel (the web's `AccountMenu`): who, which
/// project, the plan, storage, and the account's actions.
class AccountButton extends ConsumerStatefulWidget {
  const AccountButton({super.key, this.onUpload});

  /// Phones: "Upload files" is in the panel (there is no Upload button in the bar).
  final VoidCallback? onUpload;

  @override
  ConsumerState<AccountButton> createState() => _AccountButtonState();
}

class _AccountButtonState extends ConsumerState<AccountButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final account = ref.watch(cloudAccountProvider);
    final user = account.user;
    if (!account.signedIn || user == null) return const SizedBox.shrink();
    final who = accountLines(
      displayName: user.displayName,
      username: user.username,
      email: account.session?.profile?.email ?? (user.username.contains('@') ? user.username : null),
      projectName: account.project?.name ?? '',
    );
    final name = who.name;
    final under = who.project ?? who.email;
    final wide = MediaQuery.sizeOf(context).width >= 1280;
    return Builder(
      builder: (anchor) => Semantics(
        button: true,
        label: l10n.account,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(
              showMamPopover<void>(anchor, width: 320, builder: (_) => AccountPanel(onUpload: widget.onUpload)),
            ),
            child: Container(
              height: isDesktopPlatform ? 32 : 40,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: _hover ? c.surface4 : null,
                borderRadius: BorderRadius.circular(MamRadius.control + 4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.surfaceSel, shape: BoxShape.circle),
                    child: Text(
                      initialsOf(name),
                      style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.accent),
                    ),
                  ),
                  if (wide) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 144),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: MamType.sm, height: 1.25, color: c.fg),
                          ),
                          if (under != null)
                            Text(
                              under,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: MamType.xs2, height: 1.25, color: c.fgFaint),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The account panel: the person, the plan (with storage), then Settings, Members,
/// Keyboard shortcuts and Sign out.
class AccountPanel extends ConsumerWidget {
  const AccountPanel({super.key, this.onUpload});

  final VoidCallback? onUpload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final account = ref.watch(cloudAccountProvider);
    final plan = ref.watch(planProvider);
    final user = account.user;
    final project = account.project;
    // Each of name, email and project is shown once: an email is often all three.
    final who = accountLines(
      displayName: user?.displayName ?? '',
      username: user?.username ?? '',
      email: account.session?.profile?.email ?? (user?.username.contains('@') ?? false ? user!.username : null),
      projectName: project?.name ?? '',
    );
    final name = who.name;
    final email = who.email;
    final router = GoRouter.of(context);
    void close() => Navigator.of(context).maybePop();
    void go(String route) {
      close();
      router.go(route);
    }

    final border = BoxDecoration(
      border: Border(bottom: BorderSide(color: c.line)),
    );
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: border,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                  child: Text(
                    initialsOf(name),
                    style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                      ),
                      if (email != null)
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                        ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (who.project != null) ...[
                            Flexible(
                              child: Text(
                                who.project!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: MamType.xs2, color: c.fgFaint),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              border: Border.all(color: c.line),
                              borderRadius: BorderRadius.circular(MamRadius.checkbox + 2),
                            ),
                            child: Text(
                              l10n.deploymentCloud,
                              style: MamType.mono(size: MamType.xs2, color: c.fgFaint),
                            ),
                          ),
                          if (project != null && project.role.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '· ${project.role}',
                              style: TextStyle(fontSize: MamType.xs2, color: c.fgFaint),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (plan != null && (plan.status != null || plan.loading || plan.used != null))
            Container(
              padding: const EdgeInsets.all(12),
              decoration: border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(planIcon(plan), size: 16, color: planToneColor(context, plan.tone)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          plan.loading ? l10n.planLoading : plan.displayName(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                        ),
                      ),
                      if (plan.status case final s?)
                        Pill(
                          label: s.trial && s.kind == PlanKind.active ? l10n.planTrial : s.label(l10n),
                          color: switch (plan.tone) {
                            PlanTone.danger => c.danger,
                            PlanTone.warn => c.warn,
                            PlanTone.ready => c.ready,
                            PlanTone.info => c.info,
                          },
                        ),
                    ],
                  ),
                  if (plan.status != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      plan.detail(l10n),
                      style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                    ),
                  ],
                  if (plan.used != null) ...[const SizedBox(height: 10), StorageMeter(plan: plan, compact: true)],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (plan.upgrade) ...[
                        Expanded(
                          child: _PanelButton(
                            primary: true,
                            label: l10n.planUpgrade,
                            trailing: LucideIcons.arrowUpRight,
                            onTap: () {
                              close();
                              unawaited(launchUrl(planStoreUrl, mode: LaunchMode.externalApplication));
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: _PanelButton(label: l10n.planAndBilling, onTap: () => go(planRoute)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onUpload != null)
                  _PanelRow(
                    icon: LucideIcons.upload,
                    label: l10n.uploadFiles,
                    onTap: () {
                      close();
                      onUpload!();
                    },
                  ),
                _PanelRow(icon: LucideIcons.settings, label: l10n.navSettings, onTap: () => go('/settings')),
                if (ref.watch(projectManagerProvider))
                  _PanelRow(icon: LucideIcons.users, label: l10n.accountMembers, onTap: () => go('/settings')),
                _PanelRow(
                  icon: LucideIcons.keyboard,
                  label: l10n.keyboardShortcuts,
                  shortcut: 'F1',
                  onTap: () {
                    close();
                    unawaited(showKeyboardShortcuts(context));
                  },
                ),
                Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 4), color: c.line),
                _PanelRow(
                  icon: LucideIcons.logOut,
                  label: l10n.cloudSignOut,
                  danger: true,
                  onTap: () {
                    close();
                    unawaited(ref.read(cloudAccountProvider.notifier).signOut());
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PanelButton extends StatefulWidget {
  const _PanelButton({required this.label, required this.onTap, this.primary = false, this.trailing});

  final String label;
  final VoidCallback onTap;
  final bool primary;
  final IconData? trailing;

  @override
  State<_PanelButton> createState() => _PanelButtonState();
}

class _PanelButtonState extends State<_PanelButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final fg = widget.primary ? Colors.white : c.fg;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: isDesktopPlatform ? 28 : 36,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: widget.primary ? Color.lerp(c.accent, Colors.white, _hover ? 0.1 : 0) : (_hover ? c.surface4 : null),
            border: widget.primary ? null : Border.all(color: c.lineStrong),
            borderRadius: BorderRadius.circular(MamRadius.control + 4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: MamType.xs,
                  fontWeight: widget.primary ? FontWeight.w600 : FontWeight.w500,
                  color: fg,
                ),
              ),
              if (widget.trailing != null) ...[const SizedBox(width: 4), Icon(widget.trailing, size: 12, color: fg)],
            ],
          ),
        ),
      ),
    );
  }
}

class _PanelRow extends StatefulWidget {
  const _PanelRow({required this.icon, required this.label, required this.onTap, this.shortcut, this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? shortcut;
  final bool danger;

  @override
  State<_PanelRow> createState() => _PanelRowState();
}

class _PanelRowState extends State<_PanelRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final fg = widget.danger ? c.danger : c.fg;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: isDesktopPlatform ? 32 : 44,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _hover ? c.surface4 : null,
              borderRadius: BorderRadius.circular(MamRadius.control + 4),
            ),
            child: Row(
              children: [
                Icon(widget.icon, size: 16, color: widget.danger ? c.danger : c.fgMuted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.label,
                    style: TextStyle(fontSize: MamType.sm, color: fg),
                  ),
                ),
                if (widget.shortcut != null)
                  Text(
                    widget.shortcut!,
                    style: MamType.mono(size: MamType.xs2, color: c.fgFaint),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
