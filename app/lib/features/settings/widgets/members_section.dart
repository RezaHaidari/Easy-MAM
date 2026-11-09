import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_api_manage.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';

/// Settings → Members (the web's `MembersPage`): invite the team, change roles, remove
/// members, manage pending invitations, and (folded away) the invitation mail server.
class MembersSection extends ConsumerStatefulWidget {
  const MembersSection({super.key});

  @override
  ConsumerState<MembersSection> createState() => _MembersSectionState();
}

class _MembersSectionState extends ConsumerState<MembersSection> {
  List<CloudMember>? _members;
  List<CloudInvitation>? _invitations;
  String? _error;
  var _invitationsView = false;
  var _text = '';
  ({String text, String? url})? _notice;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Future<void> _reload() async {
    final api = ref.read(cloudApiProvider);
    try {
      final members = await api.members();
      final invitations = await api.invitations();
      if (mounted) {
        setState(() {
          _members = members;
          _invitations = invitations;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _run(Future<void> Function() fn, [String? success]) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await fn();
      if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
      await _reload();
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.pgMemChangeFailed}: ${e.message}')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite(String email, String role) async {
    final l10n = context.l10n;
    final sent = await ref.read(cloudApiProvider).invite(email.trim(), role);
    if (!mounted) return;
    setState(() {
      _notice = (text: sent.mailSent == false ? l10n.pgMemMailFailed : l10n.pgMemSent, url: sent.url);
      _invitationsView = true;
    });
    await _reload();
  }

  Future<void> _copyLink(String url) =>
      _run(() => Clipboard.setData(ClipboardData(text: url)), context.l10n.pgMemLinkCopied);

  String _role(String role) {
    final l10n = context.l10n;
    return switch (role) {
      'Owner' => l10n.pgMemRoleOwner,
      'Admin' => l10n.pgMemRoleAdmin,
      _ => l10n.pgMemRoleUser,
    };
  }

  List<MamMenuEntry> _memberMenu(CloudMember m) {
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    if (m.role == 'Owner') return [MamMenuLabel(l10n.pgMemOwnerFixed)];
    return [
      MamMenuItem(
        label: m.role == 'Admin' ? l10n.pgMemMakeUser : l10n.pgMemMakeAdmin,
        onSelect: () async {
          final next = m.role == 'Admin' ? 'User' : 'Admin';
          if (await confirmAction(
            context,
            title: l10n.pgMemChangeRoleTitle,
            message: l10n.pgMemChangeRoleBody(m.email, next),
            confirmLabel: l10n.pgMemChangeRole,
          )) {
            await _run(() => api.setMemberRole(m.id, next), l10n.pgMemRoleChanged);
          }
        },
      ),
      const MamMenuSeparator(),
      MamMenuItem(
        label: l10n.pgMemRemove,
        icon: LucideIcons.userMinus,
        danger: true,
        onSelect: () async {
          if (await confirmAction(
            context,
            title: l10n.pgMemRemoveTitle,
            message: l10n.pgMemRemoveBody(m.email),
            confirmLabel: l10n.pgMemRemoveConfirm,
            destructive: true,
          )) {
            await _run(() => api.removeMember(m.id), l10n.pgMemRemoved);
          }
        },
      ),
    ];
  }

  List<MamMenuEntry> _invitationMenu(CloudInvitation i) {
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    return [
      MamMenuItem(
        label: l10n.pgMemResend,
        icon: LucideIcons.send,
        onSelect: () => unawaited(_run(() => _invite(i.email, i.role))),
      ),
      if (i.url != null)
        MamMenuItem(label: l10n.pgMemCopyLink, icon: LucideIcons.copy, onSelect: () => unawaited(_copyLink(i.url!))),
      const MamMenuSeparator(),
      MamMenuItem(
        label: l10n.pgMemCancelInvite,
        icon: LucideIcons.x,
        danger: true,
        onSelect: () async {
          if (await confirmAction(
            context,
            title: l10n.pgMemCancelTitle,
            message: l10n.pgMemCancelBody(i.email),
            confirmLabel: l10n.pgMemCancelInvite,
            destructive: true,
          )) {
            await _run(() => api.cancelInvitation(i.id), l10n.pgMemCancelled);
          }
        },
      ),
    ];
  }

  Widget _actions(String label, List<MamMenuEntry> Function() entries) => Builder(
    builder: (anchor) => MamButton.icon(
      icon: LucideIcons.moreHorizontal,
      tooltip: label,
      variant: MamButtonVariant.ghost,
      size: MamButtonSize.sm,
      onPressed: _busy ? null : () => unawaited(showMamMenuAt(anchor, entries: entries(), alignEnd: true)),
    ),
  );

  Widget _twoLines(BuildContext context, String top, String bottom) {
    final c = context.mam;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          top,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w500, height: 1.2),
        ),
        Text(
          bottom,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1.2),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final role = ref.watch(cloudAccountProvider.select((a) => a.project?.role));
    if (!const ['Owner', 'Admin'].contains(role)) {
      return PaneMessage(icon: LucideIcons.users, title: l10n.pgMemOnlyAdmins);
    }
    final q = _text.trim().toLowerCase();
    final members = [
      for (final m in _members ?? const <CloudMember>[])
        if (q.isEmpty || '${m.email} ${m.username ?? ''} ${m.name ?? ''}'.toLowerCase().contains(q)) m,
    ];
    final invitations = [
      for (final i in _invitations ?? const <CloudInvitation>[])
        if (q.isEmpty || i.email.toLowerCase().contains(q)) i,
    ];
    String invitationState(CloudInvitation i) =>
        i.status ??
        (i.expiresAt != null && i.expiresAt!.isBefore(DateTime.now()) ? l10n.pgMemExpired : l10n.pgMemPending);

    final memberGrid = MamPageGrid<CloudMember>(
      storageKey: 'members',
      exportName: 'members',
      toolbar: false,
      data: members,
      loading: _members == null,
      rowHeight: 44,
      multiSelect: false,
      rowId: (m) => '${m.id}',
      rowMenu: (m, _) => _memberMenu(m),
      columns: [
        MamGridColumn(
          id: 'member',
          header: l10n.pgMemColMember,
          width: 320,
          value: (m) => m.displayName,
          cell: (context, m) => _twoLines(context, m.displayName, m.email),
        ),
        MamGridColumn(
          id: 'role',
          header: l10n.pgMemColRole,
          width: 110,
          value: (m) => m.role,
          cell: (context, m) => ToneBadge(
            _role(m.role),
            tone: m.role == 'Owner' ? Tone.info : (m.role == 'Admin' ? Tone.cued : Tone.neutral),
          ),
        ),
        MamGridColumn(id: 'account', header: l10n.pgMemColAccount, width: 180, value: (m) => m.username ?? '—'),
        MamGridColumn(
          id: 'actions',
          header: '',
          label: l10n.pgMemManage(''),
          width: 44,
          sortable: false,
          cell: (context, m) => _actions(l10n.pgMemManage(m.email), () => _memberMenu(m)),
        ),
      ],
      empty: MamEmpty(
        title: q.isNotEmpty ? l10n.pgMemNoMatch : l10n.pgMemNone,
        body: q.isNotEmpty ? l10n.pgMemNoMatchBody : l10n.pgMemStart,
      ),
    );
    final inviteGrid = MamPageGrid<CloudInvitation>(
      storageKey: 'invitations',
      exportName: 'invitations',
      toolbar: false,
      data: invitations,
      loading: _invitations == null,
      rowHeight: 44,
      multiSelect: false,
      rowId: (i) => '${i.id}',
      rowMenu: (i, _) => _invitationMenu(i),
      columns: [
        MamGridColumn(
          id: 'email',
          header: l10n.pgMemColEmail,
          width: 320,
          value: (i) => i.email,
          cell: (context, i) => _twoLines(context, i.email, invitationState(i)),
        ),
        MamGridColumn(
          id: 'role',
          header: l10n.pgMemColRole,
          width: 110,
          value: (i) => i.role,
          cell: (context, i) => ToneBadge(_role(i.role)),
        ),
        MamGridColumn(
          id: 'expires',
          header: l10n.pgMemColExpires,
          width: 180,
          value: (i) => i.expiresAt,
          cell: (context, i) => Text(formatShortDate(i.expiresAt)),
        ),
        MamGridColumn(
          id: 'actions',
          header: '',
          label: l10n.pgMemManageInvite(''),
          width: 44,
          sortable: false,
          cell: (context, i) => _actions(l10n.pgMemManageInvite(i.email), () => _invitationMenu(i)),
        ),
      ],
      empty: MamEmpty(
        title: q.isNotEmpty ? l10n.pgMemNoMatch : l10n.pgMemNoInvites,
        body: q.isNotEmpty ? l10n.pgMemNoMatchEmail : l10n.pgMemStart,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: MamButton.primary(
            label: l10n.pgMemInvite,
            icon: LucideIcons.userPlus,
            onPressed: () => unawaited(showMamDialog<void>(context, builder: (_) => _InviteDialog(onInvite: _invite))),
          ),
        ),
        if (_notice != null) ...[
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(MamRadius.card),
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _notice!.text,
                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                  ),
                ),
                if (_notice!.url != null) ...[
                  const SizedBox(width: 8),
                  MamButton(
                    label: l10n.pgMemCopyLink,
                    icon: LucideIcons.copy,
                    size: MamButtonSize.sm,
                    onPressed: () => unawaited(_copyLink(_notice!.url!)),
                  ),
                ],
                const SizedBox(width: 8),
                MamButton.icon(
                  icon: LucideIcons.x,
                  tooltip: l10n.pgMemDismiss,
                  variant: MamButtonVariant.ghost,
                  size: MamButtonSize.sm,
                  onPressed: () => setState(() => _notice = null),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        Container(
          height: 460,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.surface1,
            borderRadius: BorderRadius.circular(MamRadius.card),
            border: Border.all(color: c.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 6,
                  children: [
                    MamSegmented<bool>(
                      segments: [
                        MamSegment(value: false, label: l10n.pgMemMembers, count: _members?.length ?? 0),
                        MamSegment(value: true, label: l10n.pgMemInvitations, count: _invitations?.length ?? 0),
                      ],
                      selected: _invitationsView,
                      onChanged: (v) => setState(() => _invitationsView = v),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MamFilterInput(placeholder: l10n.pgMemSearch, onChanged: (v) => setState(() => _text = v)),
                        const SizedBox(width: 8),
                        MamButton.icon(
                          icon: LucideIcons.refreshCw,
                          tooltip: l10n.pgMemRefresh,
                          size: MamButtonSize.sm,
                          onPressed: _busy ? null : () => unawaited(_reload()),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _error != null
                    ? MamErrorState(message: _error!, what: l10n.pgMemWhat, onRetry: () => unawaited(_reload()))
                    : (_invitationsView ? inviteGrid : memberGrid),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _MailSettings(),
      ],
    );
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog({required this.onInvite});
  final Future<void> Function(String email, String role) onInvite;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _email = TextEditingController();
  var _role = 'User';
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_email.text.trim().isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onInvite(_email.text, _role);
      if (mounted) Navigator.pop(context);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return MamDialog(
      title: l10n.pgMemInviteTitle,
      icon: LucideIcons.userPlus,
      description: l10n.pgMemInviteDesc,
      actions: [
        MamButton(label: l10n.cancel, onPressed: () => Navigator.pop(context)),
        ValueListenableBuilder(
          valueListenable: _email,
          builder: (context, value, _) => MamButton.primary(
            label: _busy ? l10n.pgMemSending : l10n.pgMemSend,
            icon: LucideIcons.mail,
            onPressed: _busy || value.text.trim().isEmpty ? null : () => unawaited(_submit()),
          ),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MamField(
            label: l10n.pgMemEmailAddress,
            stacked: true,
            required: true,
            child: MamInput(
              controller: _email,
              autofocus: true,
              placeholder: 'name@company.com',
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => unawaited(_submit()),
            ),
          ),
          const SizedBox(height: 12),
          MamField(
            label: l10n.pgMemProjectRole,
            stacked: true,
            hint: _role == 'Admin' ? l10n.pgMemAdminHint : l10n.pgMemUserHint,
            child: MamFormSelect<String>(
              value: _role,
              semanticLabel: l10n.pgMemProjectRole,
              options: [MamOption('User', l10n.pgMemRoleUser), MamOption('Admin', l10n.pgMemRoleAdmin)],
              onChanged: (v) => setState(() => _role = v),
            ),
          ),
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

/// The project's own SMTP server for invitations (folded away; the stored password is never
/// shown).
class _MailSettings extends ConsumerStatefulWidget {
  const _MailSettings();

  @override
  ConsumerState<_MailSettings> createState() => _MailSettingsState();
}

class _MailSettingsState extends ConsumerState<_MailSettings> {
  var _open = false;
  final _host = TextEditingController();
  final _port = TextEditingController(text: '587');
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool? _configured;
  var _busy = false;

  @override
  void dispose() {
    for (final c in [_host, _port, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    if ([_host, _port, _email, _password].any((c) => c.text.trim().isEmpty)) return;
    setState(() => _busy = true);
    try {
      final stored = await ref
          .read(cloudApiProvider)
          .setInvitationMailSettings(
            host: _host.text,
            port: int.tryParse(_port.text.trim()) ?? 587,
            email: _email.text,
            password: _password.text,
          );
      if (mounted) setState(() => _configured = stored);
      messenger.showSnackBar(SnackBar(content: Text(l10n.pgMailSaved)));
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.pgMailFailed}: ${e.message}')));
    } finally {
      _password.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    Widget field(
      String label,
      TextEditingController controller, {
      bool obscure = false,
      String? hint,
      TextInputType? type,
    }) => MamField(
      label: label,
      stacked: true,
      required: true,
      hint: hint,
      child: MamInput(controller: controller, obscure: obscure, keyboardType: type),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(MamRadius.card),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            hoverColor: c.surface2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(LucideIcons.mail, size: 14, color: c.fgFaint),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.pgMailTitle,
                          style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                        ),
                        Text(
                          l10n.pgMailBody,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: MamMotion.of(context, MamMotion.fast),
                    child: Icon(LucideIcons.chevronDown, size: 16, color: c.fgFaint),
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final two = box.maxWidth >= 640;
                  final fields = [
                    field(l10n.pgMailHost, _host),
                    field(l10n.pgMailPort, _port, type: TextInputType.number),
                    field(l10n.pgMailSender, _email, type: TextInputType.emailAddress),
                    field(l10n.pgMailPassword, _password, obscure: true, hint: l10n.pgMailPasswordHint),
                  ];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (two)
                        for (var i = 0; i < fields.length; i += 2) ...[
                          if (i > 0) const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: fields[i]),
                              const SizedBox(width: 12),
                              Expanded(child: fields[i + 1]),
                            ],
                          ),
                        ]
                      else
                        for (final (i, f) in fields.indexed) ...[if (i > 0) const SizedBox(height: 12), f],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          MamButton(
                            label: _busy ? l10n.pgMailSaving : l10n.pgMailSave,
                            onPressed: _busy ? null : () => unawaited(_save()),
                          ),
                          const SizedBox(width: 12),
                          if (_configured != null)
                            Text(
                              _configured! ? l10n.pgMailStored : l10n.pgMailNotStored,
                              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
