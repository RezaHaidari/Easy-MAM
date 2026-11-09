import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_manage.dart';
import '../../data/cloud/cloud_client.dart';
import '../../shared/layout/breakpoints.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/section_card.dart';
import '../cloud/cloud_account.dart';

/// The parts of Manage, in the web's order.
enum ManageSection { users, groups, permissions, metadata, formats, presets }

/// Whether the signed-in person may manage the project (its owner and administrators).
bool canManageProject(WidgetRef ref) =>
    const ['Owner', 'Admin'].contains(ref.watch(cloudAccountProvider.select((s) => s.project?.role)));

/// The web's Manage for a cloud project's owners and administrators: users, groups,
/// permissions, the metadata schema, accepted formats and transcode presets. Laid out like
/// Settings: the sections listed on the left (a list that pushes each one on iPhones).
class ManagePage extends ConsumerStatefulWidget {
  const ManagePage({super.key});

  @override
  ConsumerState<ManagePage> createState() => _ManagePageState();
}

class _ManagePageState extends ConsumerState<ManagePage> {
  var _section = ManageSection.users;

  /// iPhone: the section open (null: the list).
  ManageSection? _phoneSection;

  static IconData iconOf(ManageSection s) => switch (s) {
    ManageSection.users => LucideIcons.user,
    ManageSection.groups => LucideIcons.users,
    ManageSection.permissions => LucideIcons.shieldCheck,
    ManageSection.metadata => LucideIcons.tags,
    ManageSection.formats => LucideIcons.fileType,
    ManageSection.presets => LucideIcons.slidersHorizontal,
  };

  static String labelOf(BuildContext context, ManageSection s) {
    final l10n = context.l10n;
    return switch (s) {
      ManageSection.users => l10n.manageUsers,
      ManageSection.groups => l10n.manageGroups,
      ManageSection.permissions => l10n.managePermissions,
      ManageSection.metadata => l10n.manageMetadata,
      ManageSection.formats => l10n.manageFormats,
      ManageSection.presets => l10n.managePresets,
    };
  }

  Widget _body(ManageSection s) => switch (s) {
    ManageSection.users => const _UsersSection(),
    ManageSection.groups => const _GroupsSection(),
    ManageSection.permissions => const _PermissionsSection(),
    ManageSection.metadata => const _MetadataSection(),
    ManageSection.formats => const _FormatsSection(),
    ManageSection.presets => const _PresetsSection(),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final project = ref.watch(cloudAccountProvider.select((s) => s.project?.name)) ?? '';
    final header = PageHeader(title: l10n.manageTitle, subtitle: l10n.manageSubtitle(project));
    if (!canManageProject(ref)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: Center(
              child: Text(l10n.manageNotAllowed, style: TextStyle(color: c.fgMuted)),
            ),
          ),
        ],
      );
    }
    if (WindowSize.of(context) != WindowSize.expanded) {
      final open = _phoneSection;
      if (open != null) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) setState(() => _phoneSection = null);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.sm, Gap.lg, 0),
                child: Row(
                  children: [
                    MamButton(
                      icon: LucideIcons.chevronLeft,
                      label: l10n.manageTitle,
                      variant: MamButtonVariant.ghost,
                      onPressed: () => setState(() => _phoneSection = null),
                    ),
                  ],
                ),
              ),
              PageHeader(title: labelOf(context, open)),
              Expanded(child: _body(open)),
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: context.gutter),
              children: [
                SectionCard(
                  title: l10n.manageTitle,
                  children: [
                    for (final s in ManageSection.values)
                      ListTile(
                        leading: Icon(iconOf(s), color: c.accent),
                        title: Text(labelOf(context, s)),
                        trailing: Icon(LucideIcons.chevronRight, size: 16, color: c.fgFaint),
                        onTap: () => setState(() => _phoneSection = s),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 220,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                  children: [
                    for (final s in ManageSection.values)
                      _SectionRow(
                        icon: iconOf(s),
                        label: labelOf(context, s),
                        selected: s == _section,
                        onTap: () => setState(() => _section = s),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: KeyedSubtree(key: ValueKey(_section), child: _body(_section)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionRow extends StatelessWidget {
  const _SectionRow({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? c.surfaceSel : Colors.transparent,
        borderRadius: BorderRadius.circular(MamRadius.navIcon),
        child: InkWell(
          borderRadius: BorderRadius.circular(MamRadius.navIcon),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 6),
            child: Row(
              children: [
                Icon(icon, size: 16, color: c.accent),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: MamType.base, fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---- shared pieces -------------------------------------------------------------------------

/// Loads what a section shows, runs its changes (saying what failed) and loads again.
mixin _Loads<W extends ConsumerStatefulWidget, T> on ConsumerState<W> {
  T? data;
  String? error;
  var busy = true;

  CloudApi get api => ref.read(cloudApiProvider);

  Future<T> load();

  @override
  void initState() {
    super.initState();
    unawaited(reload());
  }

  Future<void> reload() async {
    setState(() => busy = true);
    try {
      final value = await load();
      if (mounted) {
        setState(() {
          data = value;
          error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> change(Future<void> Function() run) async {
    setState(() => busy = true);
    try {
      await run();
    } on CloudException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    await reload();
  }

  Future<void> delete(String name, Future<void> Function() run) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.manageDeleteTitle(name),
      message: l10n.manageDeleteText,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (ok && mounted) await change(run);
  }

  /// The section's page: its cards, or why there is nothing.
  Widget page(List<Widget> cards) => Stack(
    children: [
      if (data == null && error != null)
        Center(
          child: Text(error!, style: TextStyle(color: context.mam.danger)),
        )
      else if (data == null)
        const SizedBox.shrink()
      else
        ListView(padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.xl), children: cards),
      if (busy) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
    ],
  );
}

/// A row of a list: name, details, pills and a menu.
class _Row extends StatelessWidget {
  const _Row({required this.title, this.subtitle, this.leading, this.pills = const [], this.menu, this.onTap});
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> pills;
  final Widget? menu;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        dense: true,
        leading: leading,
        onTap: onTap,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: subtitle == null || subtitle!.isEmpty
            ? null
            : Text(
                subtitle!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.fgFaint),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final p in pills) ...[p, const SizedBox(width: 4)],
            ?menu,
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Gap.lg),
    child: Text(context.l10n.manageEmpty, style: TextStyle(color: context.mam.fgFaint)),
  );
}

/// The ⋯ menu of a row.
Widget _menu<T>(BuildContext context, List<PopupMenuEntry<T>> items, ValueChanged<T> onSelected) => MamMenuButton<T>(
  tooltip: context.l10n.moreActions,
  icon: const Icon(LucideIcons.moreHorizontal, size: 16),
  itemBuilder: (_) => items,
  onSelected: onSelected,
);

Widget _addButton(String label, VoidCallback onPressed) =>
    MamButton(icon: LucideIcons.plus, label: label, size: MamButtonSize.sm, onPressed: onPressed);

/// A small dialog of text fields (and a choice); the values, or null when cancelled.
Future<Map<String, String>?> _form(
  BuildContext context, {
  required String title,
  required List<(String key, String label, String initial)> fields,
  (String key, String label, List<(String, String)> options, String initial)? choice,
  String? multiline,
}) => showMamDialog<Map<String, String>>(
  context,
  builder: (_) => _FormDialog(title: title, fields: fields, choice: choice, multiline: multiline),
);

class _FormDialog extends StatefulWidget {
  const _FormDialog({required this.title, required this.fields, this.choice, this.multiline});
  final String title;
  final List<(String, String, String)> fields;
  final (String, String, List<(String, String)>, String)? choice;

  /// The key of a field that takes several lines (monospaced: XML).
  final String? multiline;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  late final _controllers = {for (final (k, _, v) in widget.fields) k: TextEditingController(text: v)};
  late String? _choice = widget.choice?.$4;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (_controllers.values.first.text.trim().isEmpty) return;
    Navigator.pop(context, {
      for (final MapEntry(:key, :value) in _controllers.entries) key: value.text.trim(),
      if (widget.choice != null) widget.choice!.$1: _choice ?? '',
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choice = widget.choice;
    return MamDialog(
      title: widget.title,
      size: widget.multiline == null ? MamDialogSize.sm : MamDialogSize.md,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (k, label, _)) in widget.fields.indexed) ...[
            if (i > 0) const SizedBox(height: Gap.md),
            TextField(
              controller: _controllers[k],
              autofocus: i == 0,
              minLines: k == widget.multiline ? 8 : 1,
              maxLines: k == widget.multiline ? 16 : 1,
              style: k == widget.multiline ? MamType.mono(size: MamType.sm) : null,
              decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
              onSubmitted: k == widget.multiline ? null : (_) => _save(),
            ),
          ],
          if (choice != null) ...[
            const SizedBox(height: Gap.md),
            DropdownButtonFormField<String>(
              initialValue: _choice,
              decoration: InputDecoration(labelText: choice.$2, isDense: true, border: const OutlineInputBorder()),
              items: [for (final (v, label) in choice.$3) DropdownMenuItem(value: v, child: Text(label))],
              onChanged: (v) => setState(() => _choice = v),
            ),
          ],
        ],
      ),
      actions: [
        MamButton(label: l10n.cancel, onPressed: () => Navigator.pop(context)),
        MamButton.primary(label: l10n.save, onPressed: _save),
      ],
    );
  }
}

// ---- users ---------------------------------------------------------------------------------

class _UsersSection extends ConsumerStatefulWidget {
  const _UsersSection();
  @override
  ConsumerState<_UsersSection> createState() => _UsersSectionState();
}

class _UsersSectionState extends ConsumerState<_UsersSection> with _Loads<_UsersSection, List<ProjectUser>> {
  @override
  Future<List<ProjectUser>> load() => api.projectUsers();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final users = data ?? const [];
    return page([
      SectionCard(
        title: l10n.manageUsers,
        description: l10n.manageUsersText,
        trailing: MamButton(
          icon: LucideIcons.userPlus,
          label: l10n.manageInviteMembers,
          size: MamButtonSize.sm,
          onPressed: () => context.go('/settings'),
        ),
        children: [
          if (users.isEmpty) const _Empty(),
          for (final u in users)
            _Row(
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: c.surface3,
                child: Text(u.displayName.characters.first.toUpperCase(), style: TextStyle(color: c.fg)),
              ),
              title: u.displayName,
              subtitle: [u.username, u.email].where((s) => s.isNotEmpty).join(' · '),
              pills: [
                if (u.admin) Pill(label: l10n.manageAdmin, color: c.info),
                if (!u.active) Pill(label: l10n.manageDisabled),
              ],
            ),
        ],
      ),
    ]);
  }
}

// ---- groups --------------------------------------------------------------------------------

typedef _GroupsData = ({List<UserGroup> groups, List<ProjectUser> users, List<(int, int)> members});

class _GroupsSection extends ConsumerStatefulWidget {
  const _GroupsSection();
  @override
  ConsumerState<_GroupsSection> createState() => _GroupsSectionState();
}

enum _GroupAction { rename, toggle, delete }

class _GroupsSectionState extends ConsumerState<_GroupsSection> with _Loads<_GroupsSection, _GroupsData> {
  int? _open;

  @override
  Future<_GroupsData> load() async {
    final (groups, users, members) = await (api.groups(), api.projectUsers(), api.groupMemberships()).wait;
    return (groups: groups, users: users, members: members);
  }

  Future<void> _edit([UserGroup? group]) async {
    final l10n = context.l10n;
    final values = await _form(
      context,
      title: group == null ? l10n.manageNewGroup : l10n.manageRename,
      fields: [('name', l10n.manageName, group?.name ?? '')],
    );
    final name = values?['name'];
    if (name == null || name.isEmpty || !mounted) return;
    await change(
      () => api.saveGroup(
        UserGroup(id: group?.id ?? 0, name: name, active: group?.active ?? true, directory: group?.directory ?? false),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final d = data;
    if (d == null) return page(const []);
    String nameOf(int user) => d.users.where((u) => u.id == user).firstOrNull?.displayName ?? '#$user';
    return page([
      SectionCard(
        title: l10n.manageGroups,
        description: l10n.manageGroupsText,
        trailing: _addButton(l10n.manageNewGroup, () => unawaited(_edit())),
        children: [
          if (d.groups.isEmpty) const _Empty(),
          for (final g in d.groups) ...[
            _Row(
              leading: Icon(_open == g.id ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 16),
              title: g.name,
              subtitle: l10n.cloudMembersCount(d.members.where((m) => m.$1 == g.id).length),
              onTap: () => setState(() => _open = _open == g.id ? null : g.id),
              pills: [
                Pill(label: g.active ? l10n.manageActive : l10n.manageDisabled, color: g.active ? c.ready : null),
              ],
              menu: _menu<_GroupAction>(
                context,
                [
                  NativeMenuItem(value: _GroupAction.rename, icon: LucideIcons.pencil, label: l10n.manageRename),
                  NativeMenuItem(
                    value: _GroupAction.toggle,
                    icon: g.active ? LucideIcons.pause : LucideIcons.play,
                    label: g.active ? l10n.manageDisable : l10n.manageEnable,
                  ),
                  NativeMenu.divider,
                  NativeMenuItem(
                    value: _GroupAction.delete,
                    icon: LucideIcons.trash2,
                    label: l10n.delete,
                    destructive: true,
                  ),
                ],
                (a) => unawaited(switch (a) {
                  _GroupAction.rename => _edit(g),
                  _GroupAction.toggle => change(
                    () => api.saveGroup(UserGroup(id: g.id, name: g.name, active: !g.active, directory: g.directory)),
                  ),
                  _GroupAction.delete => delete(g.name, () => api.deleteGroup(g.id)),
                }),
              ),
            ),
            if (_open == g.id) _members(g, d, nameOf),
          ],
        ],
      ),
    ]);
  }

  Widget _members(UserGroup g, _GroupsData d, String Function(int) nameOf) {
    final l10n = context.l10n;
    final ids = {
      for (final (group, user) in d.members)
        if (group == g.id) user,
    };
    final others = d.users.where((u) => !ids.contains(u.id)).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl + Gap.lg, 0, Gap.lg, Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.manageMembersOf(g.name), style: MamType.label(context)),
          const SizedBox(height: Gap.xs),
          if (ids.isEmpty) Text(l10n.manageNoMembers, style: TextStyle(color: context.mam.fgFaint)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final id in ids)
                InputChip(
                  label: Text(nameOf(id)),
                  deleteButtonTooltipMessage: l10n.manageRemoveFromGroup,
                  onDeleted: () => unawaited(change(() => api.removeFromGroup(g.id, id))),
                ),
              if (others.isNotEmpty)
                MamMenuButton<int>(
                  tooltip: l10n.manageAddMember,
                  title: l10n.manageAddMember,
                  itemBuilder: (_) => [for (final u in others) NativeMenuItem(value: u.id, label: u.displayName)],
                  onSelected: (id) => unawaited(change(() => api.addToGroup(g.id, id))),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.plus, size: 14, color: context.mam.accent),
                        const SizedBox(width: 4),
                        Text(l10n.manageAddMember, style: TextStyle(color: context.mam.accent)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---- permissions ---------------------------------------------------------------------------

typedef _GrantsData = ({List<PermissionGrant> grants, List<ProjectUser> users, List<UserGroup> groups});

class _PermissionsSection extends ConsumerStatefulWidget {
  const _PermissionsSection();
  @override
  ConsumerState<_PermissionsSection> createState() => _PermissionsSectionState();
}

class _PermissionsSectionState extends ConsumerState<_PermissionsSection>
    with _Loads<_PermissionsSection, _GrantsData> {
  @override
  Future<_GrantsData> load() async {
    final (grants, users, groups) = await (api.permissionGrants(), api.projectUsers(), api.groups()).wait;
    return (grants: grants, users: users, groups: groups);
  }

  static String label(BuildContext context, String p) {
    final l10n = context.l10n;
    return switch (p) {
      'canRead' => l10n.permRead,
      'canWrite' => l10n.permWrite,
      'canEdit' => l10n.permEdit,
      'canDelete' => l10n.permDelete,
      'canDownload' => l10n.permDownload,
      'canDownloadProxy' => l10n.permDownloadProxy,
      'canDownload_W_P' => l10n.permDownloadWatermark,
      'canRequest' => l10n.permRequest,
      'canArchive' => l10n.permArchive,
      'canBroadcast' => l10n.permBroadcast,
      'canAuthorize' => l10n.permAuthorize,
      _ => p,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final d = data;
    if (d == null) return page(const []);
    String who(PermissionGrant g) => g.isGroup
        ? d.groups.where((x) => x.id == g.groupId).firstOrNull?.name ?? '#${g.groupId}'
        : d.users.where((u) => u.id == g.userId).firstOrNull?.displayName ?? '#${g.userId}';
    final free = [
      for (final g in d.groups)
        if (!d.grants.any((x) => x.isGroup && x.groupId == g.id)) ('g${g.id}', '${l10n.manageGroup}: ${g.name}'),
      for (final u in d.users)
        if (!d.grants.any((x) => !x.isGroup && x.userId == u.id)) ('u${u.id}', '${l10n.manageUser}: ${u.displayName}'),
    ];
    const permissions = PermissionGrant.permissions;
    return page([
      SectionCard(
        title: l10n.managePermissions,
        description: l10n.managePermissionsText,
        trailing: free.isEmpty
            ? null
            : MamMenuButton<String>(
                tooltip: l10n.manageGrantAccess,
                title: l10n.manageGrantAccess,
                itemBuilder: (_) => [for (final (v, label) in free) NativeMenuItem(value: v, label: label)],
                onSelected: (v) {
                  final id = int.parse(v.substring(1));
                  final grant = v.startsWith('g')
                      ? PermissionGrant(groupId: id, allowed: const {'canRead'})
                      : PermissionGrant(userId: id, allowed: const {'canRead'});
                  unawaited(change(() => api.savePermissionGrant(grant)));
                },
                child: IgnorePointer(
                  child: MamButton(
                    icon: LucideIcons.plus,
                    label: l10n.manageGrantAccess,
                    size: MamButtonSize.sm,
                    onPressed: () {},
                  ),
                ),
              ),
        children: [
          if (d.grants.isEmpty)
            const _Empty()
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(Gap.sm),
              child: DataTable(
                headingRowHeight: 36,
                dataRowMinHeight: 32,
                dataRowMaxHeight: 36,
                columnSpacing: 12,
                headingTextStyle: MamType.label(context),
                columns: [
                  DataColumn(label: Text(l10n.manageUser)),
                  for (final p in permissions) DataColumn(label: Text(label(context, p))),
                ],
                rows: [
                  for (final g in d.grants)
                    DataRow(
                      cells: [
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Pill(
                                label: g.isGroup ? l10n.manageGroup : l10n.manageUser,
                                color: g.isGroup ? c.info : null,
                              ),
                              const SizedBox(width: 6),
                              Text(who(g)),
                            ],
                          ),
                        ),
                        for (final p in permissions)
                          DataCell(
                            Checkbox(
                              value: g.allowed.contains(p),
                              semanticLabel: '${label(context, p)}: ${who(g)}',
                              onChanged: busy
                                  ? null
                                  : (v) => unawaited(change(() => api.savePermissionGrant(g.withPermission(p, v!)))),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    ]);
  }
}

// ---- metadata ------------------------------------------------------------------------------

typedef _MetaData = ({List<MetadataFieldDef> fields, List<MetadataGroupDef> groups});

class _MetadataSection extends ConsumerStatefulWidget {
  const _MetadataSection();
  @override
  ConsumerState<_MetadataSection> createState() => _MetadataSectionState();
}

enum _FieldAction { edit, items, delete }

class _MetadataSectionState extends ConsumerState<_MetadataSection> with _Loads<_MetadataSection, _MetaData> {
  @override
  Future<_MetaData> load() async {
    final (fields, groups) = await (api.metadataFields(), api.metadataGroups()).wait;
    return (fields: fields, groups: groups);
  }

  static String typeLabel(BuildContext context, int code) {
    final l10n = context.l10n;
    return switch (MetaType.of(code)) {
      MetaType.integer => l10n.metaInteger,
      MetaType.decimal => l10n.metaDecimal,
      MetaType.check => l10n.metaCheck,
      MetaType.text => l10n.metaText,
      MetaType.dateTime => l10n.metaDateTime,
      MetaType.list => l10n.metaList,
      MetaType.multilineText => l10n.metaMultiline,
      MetaType.date => l10n.metaDate,
      MetaType.time => l10n.metaTime,
      null => '#$code',
    };
  }

  Future<void> _editField([MetadataFieldDef? f]) async {
    final l10n = context.l10n;
    final values = await _form(
      context,
      title: f == null ? l10n.manageNewField : l10n.manageRename,
      fields: [('name', l10n.manageName, f?.name ?? '')],
      choice: (
        'type',
        l10n.manageType,
        [for (final t in MetaType.values) ('${t.code}', typeLabel(context, t.code))],
        '${f?.type ?? MetaType.text.code}',
      ),
    );
    if (values == null || values['name']!.isEmpty || !mounted) return;
    await change(() => api.saveMetadataField(f?.id ?? 0, values['name']!, int.parse(values['type']!)));
  }

  Future<void> _editGroup([MetadataGroupDef? g]) async {
    final l10n = context.l10n;
    final values = await _form(
      context,
      title: g == null ? l10n.manageNewMetadataGroup : l10n.manageRename,
      fields: [('name', l10n.manageName, g?.name ?? '')],
    );
    final name = values?['name'];
    if (name == null || name.isEmpty || !mounted) return;
    await change(() => api.saveMetadataGroup(g?.id ?? 0, name));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final d = data;
    if (d == null) return page(const []);
    String fieldName(int id) => d.fields.where((f) => f.id == id).firstOrNull?.name ?? '#$id';
    return page([
      SectionCard(
        title: l10n.manageMetadata,
        description: l10n.manageMetadataFieldsText,
        trailing: _addButton(l10n.manageNewField, () => unawaited(_editField())),
        children: [
          if (d.fields.isEmpty) const _Empty(),
          for (final f in d.fields)
            _Row(
              title: f.name,
              subtitle: typeLabel(context, f.type),
              menu: _menu<_FieldAction>(
                context,
                [
                  NativeMenuItem(value: _FieldAction.edit, icon: LucideIcons.pencil, label: l10n.markEdit),
                  if (f.type == MetaType.list.code)
                    NativeMenuItem(value: _FieldAction.items, icon: LucideIcons.list, label: l10n.manageListItems),
                  NativeMenu.divider,
                  NativeMenuItem(
                    value: _FieldAction.delete,
                    icon: LucideIcons.trash2,
                    label: l10n.delete,
                    destructive: true,
                  ),
                ],
                (a) => unawaited(switch (a) {
                  _FieldAction.edit => _editField(f),
                  _FieldAction.items => showMamDialog<void>(context, builder: (_) => _ListItemsDialog(field: f)),
                  _FieldAction.delete => delete(f.name, () => api.deleteMetadataField(f.id)),
                }),
              ),
            ),
        ],
      ),
      const SizedBox(height: Gap.lg),
      SectionCard(
        title: l10n.manageGroups,
        description: l10n.manageMetadataGroupsText,
        trailing: _addButton(l10n.manageNewMetadataGroup, () => unawaited(_editGroup())),
        children: [
          if (d.groups.isEmpty) const _Empty(),
          for (final g in d.groups)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.sm, Gap.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (g.fields.isEmpty)
                              Text(l10n.manageNoFields, style: TextStyle(color: context.mam.fgFaint)),
                            for (final id in g.fields)
                              InputChip(
                                label: Text(fieldName(id)),
                                onDeleted: () => unawaited(change(() => api.removeFieldFromGroup(g.id, id))),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (d.fields.any((f) => !g.fields.contains(f.id)))
                    MamMenuButton<int>(
                      tooltip: l10n.manageAddField,
                      title: l10n.manageAddField,
                      icon: const Icon(LucideIcons.plus, size: 16),
                      itemBuilder: (_) => [
                        for (final f in d.fields)
                          if (!g.fields.contains(f.id)) NativeMenuItem(value: f.id, label: f.name),
                      ],
                      onSelected: (id) => unawaited(change(() => api.addFieldToGroup(g.id, id))),
                    ),
                  _menu<int>(context, [
                    NativeMenuItem(value: 0, icon: LucideIcons.pencil, label: l10n.manageRename),
                    NativeMenu.divider,
                    NativeMenuItem(value: 1, icon: LucideIcons.trash2, label: l10n.delete, destructive: true),
                  ], (a) => unawaited(a == 0 ? _editGroup(g) : delete(g.name, () => api.deleteMetadataGroup(g.id)))),
                ],
              ),
            ),
        ],
      ),
    ]);
  }
}

/// The choices of a list field: added and removed one at a time.
class _ListItemsDialog extends ConsumerStatefulWidget {
  const _ListItemsDialog({required this.field});
  final MetadataFieldDef field;
  @override
  ConsumerState<_ListItemsDialog> createState() => _ListItemsDialogState();
}

class _ListItemsDialogState extends ConsumerState<_ListItemsDialog> with _Loads<_ListItemsDialog, List<String>> {
  final _new = TextEditingController();

  @override
  Future<List<String>> load() => api.metadataOptions('${widget.field.id}');

  @override
  void dispose() {
    _new.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final item = _new.text.trim();
    if (item.isEmpty) return;
    _new.clear();
    await change(() => api.addListItem(widget.field.id, item));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MamDialog(
      title: '${widget.field.name} · ${l10n.manageListItems}',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item in data ?? const <String>[])
                InputChip(
                  label: Text(item),
                  onDeleted: () => unawaited(change(() => api.removeListItem(widget.field.id, item))),
                ),
            ],
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _new,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.manageAddItem,
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(icon: const Icon(LucideIcons.plus, size: 16), onPressed: () => unawaited(_add())),
            ),
            onSubmitted: (_) => unawaited(_add()),
          ),
        ],
      ),
      actions: [MamButton.primary(label: l10n.done, onPressed: () => Navigator.pop(context))],
    );
  }
}

// ---- formats -------------------------------------------------------------------------------

class _FormatsSection extends ConsumerStatefulWidget {
  const _FormatsSection();
  @override
  ConsumerState<_FormatsSection> createState() => _FormatsSectionState();
}

class _FormatsSectionState extends ConsumerState<_FormatsSection> with _Loads<_FormatsSection, List<SupportedFormat>> {
  @override
  Future<List<SupportedFormat>> load() => api.supportedFormats();

  Future<void> _add() async {
    final l10n = context.l10n;
    final values = await _form(
      context,
      title: l10n.manageNewFormat,
      fields: [('format', l10n.manageExtension, ''), ('description', l10n.manageDescription, '')],
      choice: (
        'type',
        l10n.manageType,
        [for (final t in SupportedFormat.types) (t, t.replaceAll('_', ' '))],
        SupportedFormat.types.first,
      ),
    );
    if (values == null || values['format']!.isEmpty || !mounted) return;
    await change(
      () => api.addSupportedFormat(values['format']!, values['type']!, description: values['description'] ?? ''),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final formats = data ?? const [];
    return page([
      SectionCard(
        title: l10n.manageFormats,
        description: l10n.manageFormatsText,
        trailing: _addButton(l10n.manageNewFormat, () => unawaited(_add())),
        children: [
          if (formats.isEmpty) const _Empty(),
          for (final f in formats)
            _Row(
              title: f.extension,
              subtitle: f.description,
              pills: [Pill(label: f.type.replaceAll('_', ' '))],
              menu: MamButton.icon(
                icon: LucideIcons.trash2,
                tooltip: l10n.delete,
                onPressed: () => unawaited(delete(f.extension, () => api.deleteSupportedFormat(f.id))),
              ),
            ),
        ],
      ),
    ]);
  }
}

// ---- transcode presets ---------------------------------------------------------------------

class _PresetsSection extends ConsumerStatefulWidget {
  const _PresetsSection();
  @override
  ConsumerState<_PresetsSection> createState() => _PresetsSectionState();
}

class _PresetsSectionState extends ConsumerState<_PresetsSection> with _Loads<_PresetsSection, List<TranscodePreset>> {
  @override
  Future<List<TranscodePreset>> load() => api.transcodePresets();

  Future<void> _edit([TranscodePreset? p]) async {
    final l10n = context.l10n;
    final values = await _form(
      context,
      title: p == null ? l10n.manageNewPreset : l10n.manageEditPreset,
      fields: [('title', l10n.manageTitleField, p?.title ?? ''), ('xml', l10n.managePresetXml, p?.xml ?? '')],
      multiline: 'xml',
    );
    if (values == null || values['title']!.isEmpty || !mounted) return;
    await change(
      () => api.saveTranscodePreset(TranscodePreset(id: p?.id ?? 0, title: values['title']!, xml: values['xml']!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final presets = data ?? const [];
    final date = MaterialLocalizations.of(context);
    return page([
      SectionCard(
        title: l10n.managePresets,
        description: l10n.managePresetsText,
        trailing: _addButton(l10n.manageNewPreset, () => unawaited(_edit())),
        children: [
          if (presets.isEmpty) const _Empty(),
          for (final p in presets)
            _Row(
              title: p.title,
              subtitle: p.updated == null ? null : date.formatMediumDate(p.updated!.toLocal()),
              onTap: () => unawaited(_edit(p)),
              menu: _menu<int>(context, [
                NativeMenuItem(value: 0, icon: LucideIcons.pencil, label: l10n.manageEditPreset),
                NativeMenu.divider,
                NativeMenuItem(value: 1, icon: LucideIcons.trash2, label: l10n.delete, destructive: true),
              ], (a) => unawaited(a == 0 ? _edit(p) : delete(p.title, () => api.deleteTranscodePreset(p.id)))),
            ),
        ],
      ),
    ]);
  }
}
