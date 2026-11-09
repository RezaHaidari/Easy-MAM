import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_api_manage.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../domain/entities/app_settings.dart';
import '../../../shared/widgets/section_card.dart';
import '../../cloud/cloud_account.dart';
import '../../cloud/widgets/cloud_widgets.dart';
import '../../library/sources_controller.dart';
import '../settings_controller.dart';
import '../../../shared/ui/ui.dart';

void _say(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Settings → Cloud → Uploads: where uploads go when no folder is chosen, and which watched
/// folders follow into the cloud by themselves.
class CloudUploadSettings extends ConsumerWidget {
  const CloudUploadSettings({super.key});

  Future<void> _change(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final settings = ref.read(settingsProvider.notifier);
    final choice = await showMenu<int>(
      context: context,
      position: _menuPosition(context),
      items: [
        NativeMenuItem(value: 0, icon: Icons.folder_open_outlined, label: l10n.cloudUploadFolderChoose),
        NativeMenuItem(value: 1, icon: Icons.drive_file_rename_outline, label: l10n.cloudUploadFolderName),
        NativeMenu.divider,
        NativeMenuItem(value: 2, icon: Icons.restart_alt_rounded, label: l10n.cloudUploadFolderReset),
      ],
    );
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 0:
        final picked = await pickCloudFolder(context, ref, title: l10n.cloudUploadFolderTitle);
        if (picked == null) return;
        await settings.update((s) => s.copyWith(cloudUploadFolder: picked.$2, cloudUploadFolderId: () => picked.$1));
      case 1:
        final name = await _askName(context, ref.read(settingsProvider).cloudUploadFolder);
        if (name == null || name.isEmpty) return;
        // Made (or found) at the top of the project when the first file goes up.
        await settings.update((s) => s.copyWith(cloudUploadFolder: name, cloudUploadFolderId: () => null));
      default:
        await settings.update(
          (s) => s.copyWith(cloudUploadFolder: AppSettings.defaultUploadFolder, cloudUploadFolderId: () => null),
        );
    }
  }

  static Future<String?> _askName(BuildContext context, String current) {
    final l10n = context.l10n;
    final text = TextEditingController(text: current);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.cloudUploadFolderName),
        content: TextField(
          controller: text,
          autofocus: true,
          decoration: InputDecoration(helperText: l10n.cloudUploadFolderNameHelp),
          onSubmitted: (v) => Navigator.pop(context, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, text.text.trim()), child: Text(l10n.save)),
        ],
      ),
    ).whenComplete(text.dispose);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final folder = ref.watch(settingsProvider.select((s) => s.cloudUploadFolder));
    final folders = ref.watch(sourcesProvider.select((s) => s.folders));
    final sources = ref.read(sourcesProvider.notifier);
    return SectionCard(
      title: l10n.cloudUploadsSection,
      description: l10n.cloudUploadsSectionDescription,
      children: [
        SettingRow(
          title: l10n.cloudUploadFolderTitle,
          description: folder,
          keywords: const ['upload', 'default', 'folder', 'destination', 'cloud'],
          control: Builder(
            builder: (context) =>
                TextButton(onPressed: () => unawaited(_change(context, ref)), child: Text(l10n.change)),
          ),
        ),
        if (folders.isEmpty)
          SettingRow(
            title: l10n.cloudAutoUpload,
            description: l10n.cloudAutoUploadNone,
            keywords: const ['auto', 'upload', 'watch', 'sync'],
            control: const SizedBox.shrink(),
          ),
        for (final f in folders)
          SettingRow(
            title: l10n.cloudAutoUploadFolder(f.name),
            description: f.autoUpload ? l10n.cloudAutoUploadInto('$folder / ${f.name}') : f.path,
            keywords: const ['auto', 'upload', 'watch', 'sync'],
            control: MamSwitch(value: f.autoUpload, onChanged: (v) => unawaited(sources.setAutoUpload(f.id, v))),
          ),
      ],
    );
  }
}

/// Under the widget that opened it.
RelativeRect _menuPosition(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  return RelativeRect.fromRect(Rect.fromLTWH(rect.left, rect.bottom, rect.width, 0), Offset.zero & overlay.size);
}

/// Settings → Cloud → Plan & license: what the server knows of the project's license, with
/// the owner's "check for a renewed license" and "synchronize", as on the web.
class CloudLicenseSettings extends ConsumerStatefulWidget {
  const CloudLicenseSettings({super.key});

  @override
  ConsumerState<CloudLicenseSettings> createState() => _CloudLicenseSettingsState();
}

class _CloudLicenseSettingsState extends ConsumerState<CloudLicenseSettings> {
  CloudLicense? _license;
  String? _error;
  var _busy = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load([Future<void> Function()? change]) async {
    setState(() => _busy = true);
    try {
      if (change != null) await change();
      final license = await ref.read(cloudApiProvider).license();
      if (mounted) {
        setState(() {
          _license = license;
          _error = null;
        });
      }
      if (change != null) await ref.read(cloudAccountProvider.notifier).refreshDetails();
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final owner = ref.watch(cloudAccountProvider.select((s) => s.project?.role == 'Owner'));
    final license = _license;
    final date = MaterialLocalizations.of(context);
    final status = license == null
        ? (_busy ? l10n.cloudLicenseLoading : _error ?? '')
        : [
            license.status.isEmpty ? l10n.cloudPlanUnknown : license.status,
            if (license.expiresAt != null) l10n.cloudLicenseUntil(date.formatMediumDate(license.expiresAt!.toLocal())),
          ].join(' · ');
    return SectionCard(
      title: l10n.cloudLicenseSection,
      children: [
        SettingRow(
          title: l10n.cloudLicenseStatusTitle,
          description: status,
          keywords: const ['license', 'plan', 'renew', 'sync', 'subscription'],
          control: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(Gap.sm),
                  child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else
                IconButton(
                  tooltip: l10n.refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () => unawaited(_load()),
                ),
              if (owner)
                PopupMenuButton<int>(
                  tooltip: l10n.cloudLicenseActions,
                  enabled: !_busy,
                  icon: const Icon(Icons.more_horiz_rounded),
                  itemBuilder: (context) => [
                    NativeMenuItem(value: 0, icon: Icons.verified_outlined, label: l10n.cloudLicenseRenew),
                    NativeMenuItem(value: 1, icon: Icons.sync_rounded, label: l10n.cloudLicenseSync),
                  ],
                  onSelected: (v) {
                    final api = ref.read(cloudApiProvider);
                    unawaited(_load(v == 0 ? api.renewLicense : api.syncLicense));
                  },
                ),
            ],
          ),
        ),
        if (license?.message?.isNotEmpty ?? false)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md),
            child: Text(
              license!.message!,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        if (license?.lastError?.isNotEmpty ?? false)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md),
            child: Text(
              license!.lastError!,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}

/// Settings → Cloud → Members: the project's people and open invitations, for owners and
/// admins (as on the web): invite by email as Admin or User, make someone Admin or User,
/// remove them, copy or cancel an invitation. The owner can't be changed here.
class CloudTeamSettings extends ConsumerStatefulWidget {
  const CloudTeamSettings({super.key});

  @override
  ConsumerState<CloudTeamSettings> createState() => _CloudTeamSettingsState();
}

class _CloudTeamSettingsState extends ConsumerState<CloudTeamSettings> {
  List<CloudMember> _members = const [];
  List<CloudInvitation> _invitations = const [];
  var _invites = false;
  var _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    try {
      final api = ref.read(cloudApiProvider);
      final (members, invitations) = await (api.members(), api.invitations()).wait;
      if (mounted) {
        setState(() {
          _members = members;
          _invitations = invitations;
          _error = null;
        });
      }
    } on ParallelWaitError<
      (List<CloudMember>?, List<CloudInvitation>?),
      (AsyncError<Object>?, AsyncError<Object>?)
    > catch (e) {
      final error = e.errors.$1?.error ?? e.errors.$2?.error;
      if (mounted) setState(() => _error = error is CloudException ? error.message : '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks first, runs [change], reads the lists again.
  Future<void> _run(String title, String body, String action, Future<void> Function() change) async {
    final ok = await confirmAction(context, title: title, message: body, confirmLabel: action);
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await change();
    } on CloudException catch (e) {
      if (mounted) _say(context, e.message);
    }
    await _load();
  }

  Future<void> _invite() async {
    final invitation = await showDialog<CloudInvitation>(context: context, builder: (_) => const _InviteDialog());
    if (invitation == null || !mounted) return;
    final l10n = context.l10n;
    _say(
      context,
      invitation.mailSent == false && invitation.url != null
          ? l10n.cloudInviteNoMail(invitation.email)
          : l10n.cloudInviteSent(invitation.email),
    );
    if (invitation.mailSent == false && invitation.url != null) {
      await Clipboard.setData(ClipboardData(text: invitation.url!));
    }
    setState(() => _invites = true);
    await _load();
  }

  /// Invites again (the server sends a fresh email for the same address and role).
  Future<void> _resend(CloudInvitation i) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final again = await ref.read(cloudApiProvider).invite(i.email, i.role);
      if (mounted) {
        _say(
          context,
          again.mailSent == false && again.url != null
              ? l10n.cloudInviteNoMail(i.email)
              : l10n.cloudInvitationResent(i.email),
        );
      }
      if (again.mailSent == false && again.url != null) await Clipboard.setData(ClipboardData(text: again.url!));
    } on CloudException catch (e) {
      if (mounted) _say(context, e.message);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final me = ref.watch(cloudAccountProvider.select((s) => s.email));
    final pending = [
      for (final i in _invitations)
        if (i.status == null || i.status == 'Pending') i,
    ];
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final date = MaterialLocalizations.of(context);
    return SectionCard(
      title: l10n.cloudMembersSection,
      description: l10n.cloudMembersSectionDescription,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.md, Gap.xs),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: MamSegmented<bool>(
                    segments: [
                      MamSegment(value: false, label: l10n.cloudMembersCount(_members.length)),
                      MamSegment(value: true, label: l10n.cloudInvitationsCount(pending.length)),
                    ],
                    selected: _invites,
                    onChanged: (s) => setState(() => _invites = s),
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.refresh,
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _busy ? null : () => unawaited(_load()),
              ),
              const SizedBox(width: Gap.xs),
              FilledButton.tonalIcon(
                onPressed: () => unawaited(_invite()),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: Text(l10n.cloudInvite),
              ),
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
          )
        else if (!_invites)
          for (final m in _members)
            ListTile(
              dense: true,
              leading: CloudAvatar(name: m.displayName, radius: 16),
              title: Text(m.email == me ? l10n.cloudMemberYou(m.displayName) : m.displayName),
              subtitle: Text(m.email, style: muted),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RoleBadge(role: m.role),
                  if (m.role != 'Owner' && m.email != me)
                    PopupMenuButton<int>(
                      tooltip: l10n.cloudMemberManage,
                      icon: const Icon(Icons.more_horiz_rounded),
                      itemBuilder: (context) => [
                        NativeMenuItem(
                          value: 0,
                          icon: Icons.admin_panel_settings_outlined,
                          label: m.role == 'Admin' ? l10n.cloudMakeUser : l10n.cloudMakeAdmin,
                        ),
                        NativeMenu.divider,
                        NativeMenuItem(
                          value: 1,
                          icon: Icons.person_remove_outlined,
                          label: l10n.cloudRemoveMember,
                          destructive: true,
                        ),
                      ],
                      onSelected: (v) {
                        final api = ref.read(cloudApiProvider);
                        final role = m.role == 'Admin' ? 'User' : 'Admin';
                        unawaited(
                          v == 0
                              ? _run(
                                  l10n.cloudChangeRoleTitle,
                                  l10n.cloudChangeRoleBody(m.email, role),
                                  l10n.change,
                                  () => api.setMemberRole(m.id, role),
                                )
                              : _run(
                                  l10n.cloudRemoveMemberTitle,
                                  l10n.cloudRemoveMemberBody(m.email),
                                  l10n.cloudRemoveMember,
                                  () => api.removeMember(m.id),
                                ),
                        );
                      },
                    )
                  else
                    const SizedBox(width: 40),
                ],
              ),
            )
        else if (pending.isEmpty)
          Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Text(l10n.cloudNoInvitations, style: muted),
          )
        else
          for (final i in pending)
            ListTile(
              dense: true,
              leading: const CircleAvatar(radius: 16, child: Icon(Icons.mail_outline_rounded, size: 16)),
              title: Text(i.email),
              subtitle: Text(
                [
                  if (i.expiresAt != null && i.expiresAt!.isBefore(DateTime.now()))
                    l10n.cloudInvitationExpired
                  else if (i.expiresAt != null)
                    l10n.cloudInvitationExpires(date.formatMediumDate(i.expiresAt!.toLocal())),
                  if (i.mailSent == false) l10n.cloudInvitationNoMail,
                ].join(' · '),
                style: muted,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RoleBadge(role: i.role),
                  PopupMenuButton<int>(
                    tooltip: l10n.cloudMemberManage,
                    icon: const Icon(Icons.more_horiz_rounded),
                    itemBuilder: (context) => [
                      NativeMenuItem(value: 2, icon: LucideIcons.send, label: l10n.cloudResendInvitation),
                      if (i.url != null) NativeMenuItem(value: 0, icon: Icons.link_rounded, label: l10n.shareCopy),
                      NativeMenuItem(
                        value: 1,
                        icon: Icons.cancel_outlined,
                        label: l10n.cloudCancelInvitation,
                        destructive: true,
                      ),
                    ],
                    onSelected: (v) {
                      if (v == 2) {
                        unawaited(_resend(i));
                        return;
                      }
                      if (v == 0) {
                        unawaited(Clipboard.setData(ClipboardData(text: i.url!)));
                        _say(context, l10n.shareCopied);
                        return;
                      }
                      unawaited(
                        _run(
                          l10n.cloudCancelInvitationTitle,
                          l10n.cloudCancelInvitationBody(i.email),
                          l10n.cloudCancelInvitation,
                          () => ref.read(cloudApiProvider).cancelInvitation(i.id),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
        const SizedBox(height: Gap.sm),
      ],
    );
  }
}

/// Optional: the project's own SMTP server for invitation emails (the service sends them
/// otherwise). Folded away, as most teams never need it; the stored password is never shown.
class CloudMailSettings extends ConsumerStatefulWidget {
  const CloudMailSettings({super.key});

  @override
  ConsumerState<CloudMailSettings> createState() => _CloudMailSettingsState();
}

class _CloudMailSettingsState extends ConsumerState<CloudMailSettings> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '587');
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _open = false;
  var _busy = false;
  bool? _stored;

  @override
  void dispose() {
    for (final c in [_host, _port, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final port = int.tryParse(_port.text.trim());
    if (_host.text.trim().isEmpty || port == null || _email.text.trim().isEmpty || _password.text.isEmpty) return;
    setState(() => _busy = true);
    try {
      final stored = await ref
          .read(cloudApiProvider)
          .setInvitationMailSettings(host: _host.text, port: port, email: _email.text, password: _password.text);
      if (mounted) {
        setState(() => _stored = stored);
        _say(context, l10n.cloudMailSaved);
      }
    } on CloudException catch (e) {
      if (mounted) _say(context, e.message);
    } finally {
      _password.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    Widget field(TextEditingController controller, String label, {bool secret = false, TextInputType? type}) =>
        TextField(
          controller: controller,
          obscureText: secret,
          keyboardType: type,
          autofillHints: secret ? const [AutofillHints.newPassword] : null,
          decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
        );
    return SectionCard(
      title: l10n.cloudMailTitle,
      description: l10n.cloudMailText,
      children: [
        if (!_open)
          Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: Align(
              alignment: Alignment.centerLeft,
              child: MamButton(
                icon: LucideIcons.mail,
                label: l10n.cloudMailSetUp,
                onPressed: () => setState(() => _open = true),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(flex: 3, child: field(_host, l10n.cloudMailHost)),
                    const SizedBox(width: Gap.md),
                    Expanded(child: field(_port, l10n.cloudMailPort, type: TextInputType.number)),
                  ],
                ),
                const SizedBox(height: Gap.md),
                field(_email, l10n.cloudMailEmail, type: TextInputType.emailAddress),
                const SizedBox(height: Gap.md),
                field(_password, l10n.cloudMailPassword, secret: true),
                const SizedBox(height: 4),
                Text(
                  l10n.cloudMailPasswordHint,
                  style: TextStyle(color: c.fgFaint, fontSize: MamType.xs),
                ),
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    MamButton.primary(label: l10n.cloudMailSave, onPressed: _busy ? null : () => unawaited(_save())),
                    if (_stored != null) ...[
                      const SizedBox(width: Gap.md),
                      Text(
                        _stored! ? l10n.cloudMailStored : l10n.cloudMailNotStored,
                        style: TextStyle(color: c.fgFaint, fontSize: MamType.xs),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.role});
  final String role;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final owner = role == 'Owner';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: owner ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        role,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: owner ? scheme.onPrimaryContainer : scheme.onSurfaceVariant),
      ),
    );
  }
}

class _InviteDialog extends ConsumerStatefulWidget {
  const _InviteDialog();

  @override
  ConsumerState<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends ConsumerState<_InviteDialog> {
  final _email = TextEditingController();
  var _role = 'User';
  var _days = 7;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  bool get _valid => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());

  Future<void> _send() async {
    if (!_valid) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final invitation = await ref.read(cloudApiProvider).invite(_email.text.trim(), _role, expiresInDays: _days);
      if (mounted) Navigator.pop(context, invitation);
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.cloudInviteTitle),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: l10n.cloudInviteEmail, border: const OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => unawaited(_send()),
            ),
            const SizedBox(height: Gap.lg),
            Text(l10n.cloudInviteRole, style: theme.textTheme.labelLarge),
            const SizedBox(height: Gap.xs),
            MamSegmented<String>(
              segments: [
                MamSegment(value: 'User', label: l10n.cloudRoleUser),
                MamSegment(value: 'Admin', label: l10n.cloudRoleAdmin),
              ],
              selected: _role,
              onChanged: (s) => setState(() => _role = s),
            ),
            const SizedBox(height: Gap.xs),
            Text(_role == 'Admin' ? l10n.cloudRoleAdminText : l10n.cloudRoleUserText, style: theme.textTheme.bodySmall),
            const SizedBox(height: Gap.lg),
            Text(l10n.cloudInviteExpires, style: theme.textTheme.labelLarge),
            const SizedBox(height: Gap.xs),
            MamSegmented<int>(
              segments: [
                for (final d in const [1, 3, 7, 30]) MamSegment(value: d, label: l10n.cloudInviteDays(d)),
              ],
              selected: _days,
              onChanged: (s) => setState(() => _days = s),
            ),
            if (_error != null) ...[
              const SizedBox(height: Gap.md),
              Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(
          onPressed: _busy || !_valid ? null : () => unawaited(_send()),
          child: _busy
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(l10n.cloudInviteSend),
        ),
      ],
    );
  }
}
