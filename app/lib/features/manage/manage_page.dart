import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../core/metadata_scope.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_api_manage.dart';
import '../../data/cloud/cloud_client.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/widgets/cloud_share.dart' show SharedLinksManager;
import '../cloud/widgets/cloud_publish.dart' show SocialAccountsSection, socialPublishingProvider;
import '../account/connect_ai.dart';
import '../cloud/cloud_capabilities.dart';
import '../cloud/widgets/metadata_scope_ui.dart';
import '../settings/widgets/settings_frame.dart';
import 'manage_overview.dart';
import 'manage_phone.dart';
import 'resource_section.dart';

enum ManageSection {
  overview,
  users,
  groups,
  permissions,
  metadata,
  formats,
  presets,
  social,
  shares,
  ai;

  /// The web's `?section=` name.
  String get id => this == presets ? 'transcode' : name;

  static ManageSection? tryParse(String? id) => values.where((s) => s.id == id).firstOrNull;
}

/// Project administration (the web's `ManagePage`), laid out like a settings app: a grouped
/// sidebar, one section at a time filling the window, sub-tabs where a section has several
/// lists. The Overview is the landing page.
class ManagePage extends ConsumerStatefulWidget {
  const ManagePage({super.key, this.initial = ManageSection.overview});

  final ManageSection initial;

  @override
  ConsumerState<ManagePage> createState() => _ManagePageState();
}

class _ManagePageState extends ConsumerState<ManagePage> {
  late var _section = widget.initial;
  var _fromUrl = false;

  CloudApi get _api => ref.read(cloudApiProvider);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The section lives in the address (`/manage?section=users`), as on the web.
    if (_fromUrl) return;
    _fromUrl = true;
    final id = GoRouter.maybeOf(context) == null ? null : GoRouterState.of(context).uri.queryParameters['section'];
    final s = ManageSection.tryParse(id);
    if (s != null) _section = s;
  }

  void _open(ManageSection s) {
    setState(() => _section = s);
    final router = GoRouter.maybeOf(context);
    if (router != null && GoRouterState.of(context).uri.path == '/manage') {
      router.go(s == ManageSection.overview ? '/manage' : '/manage?section=${s.id}');
    }
  }

  List<FrameSection<ManageSection>> _sections(BuildContext context) {
    final l10n = context.l10n;
    return [
      FrameSection(
        id: ManageSection.overview,
        label: l10n.pgMgOverview,
        icon: LucideIcons.layoutDashboard,
        description: l10n.pgMgOverviewDesc,
      ),
      FrameSection(
        id: ManageSection.users,
        group: l10n.pgMgPeople,
        label: l10n.pgMgUsers,
        icon: LucideIcons.users,
        description: l10n.pgMgUsersDesc,
      ),
      FrameSection(
        id: ManageSection.groups,
        group: l10n.pgMgPeople,
        label: l10n.pgMgGroups,
        icon: LucideIcons.users2,
        description: l10n.pgMgGroupsDesc,
      ),
      FrameSection(
        id: ManageSection.permissions,
        group: l10n.pgMgPeople,
        label: l10n.pgMgPermissions,
        icon: LucideIcons.keyRound,
        description: l10n.pgMgPermissionsDesc,
      ),
      FrameSection(
        id: ManageSection.metadata,
        group: l10n.pgMgContent,
        label: l10n.pgMgMetadata,
        icon: LucideIcons.tags,
        description: l10n.pgMgMetadataDesc,
      ),
      FrameSection(
        id: ManageSection.formats,
        group: l10n.pgMgContent,
        label: l10n.pgMgFormats,
        icon: LucideIcons.fileType2,
        description: l10n.pgMgFormatsDesc,
      ),
      FrameSection(
        id: ManageSection.presets,
        group: l10n.pgMgContent,
        label: l10n.pgMgTranscode,
        icon: LucideIcons.slidersHorizontal,
        description: l10n.pgMgTranscodeDesc,
      ),
      // Only where social publishing is offered.
      if (ref.watch(socialPublishingProvider))
        FrameSection(
          id: ManageSection.social,
          group: l10n.pgMgContent,
          label: l10n.pgMgSocial,
          icon: LucideIcons.megaphone,
          description: l10n.pgMgSocialDesc,
        ),
      FrameSection(
        id: ManageSection.shares,
        group: l10n.pgMgContent,
        label: l10n.pgMgShares,
        icon: LucideIcons.link2,
        description: l10n.pgMgSharesDesc,
      ),
      // Only where the server issues personal tokens for AI tools.
      if (ref.watch(apiTokensAvailableProvider))
        FrameSection(
          id: ManageSection.ai,
          group: l10n.mgIntegrations,
          label: l10n.mgAi,
          icon: LucideIcons.bot,
          description: l10n.mgAiDesc,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final account = ref.watch(cloudAccountProvider);
    if (!const ['Owner', 'Admin'].contains(account.project?.role)) {
      return PaneMessage(
        icon: LucideIcons.lock,
        title: l10n.pgMgOnlyAdmins,
        action: GestureDetector(
          onTap: () => context.go('/search'),
          child: Text(
            l10n.pgMgBack,
            style: TextStyle(fontSize: MamType.sm, color: context.mam.accent),
          ),
        ),
      );
    }
    final sections = _sections(context);
    if (!sections.any((s) => s.id == _section)) _section = ManageSection.overview;
    final scroll = const {
      ManageSection.overview,
      ManageSection.social,
      ManageSection.shares,
      ManageSection.ai,
    }.contains(_section);
    final phone = MediaQuery.sizeOf(context).width < 768;
    // A phone: the strip of short section names over full-width lists, no section header.
    if (isManagePhone(context)) {
      return ManagePhoneFrame<ManageSection>(
        tabs: [
          for (final s in sections)
            PhoneTab(s.id, switch (s.id) {
              ManageSection.presets => l10n.mpTabPresets,
              ManageSection.shares => l10n.mpTabLinks,
              ManageSection.social => l10n.mpTabSocial,
              _ => s.label,
            }),
        ],
        selected: _section,
        onSelect: _open,
        child: KeyedSubtree(
          key: ValueKey(_section),
          child: switch (_section) {
            ManageSection.users => ResourceSection(config: _users(context)),
            ManageSection.groups => ResourceSection(config: _groups(context)),
            ManageSection.permissions => const _PermissionsSection(),
            ManageSection.metadata => _SubTabs(
              labels: [l10n.pgMetaTabFields, l10n.pgMetaTabGroups],
              // The segmented control names the list: its header has the filter and New.
              children: [
                ResourceSection(config: _fields(context), phoneTitle: false),
                ResourceSection(config: _metaGroups(context), phoneTitle: false),
              ],
            ),
            ManageSection.formats => ResourceSection(config: _formats(context)),
            ManageSection.presets => ResourceSection(config: _presets(context)),
            // The pages that scroll as a whole.
            ManageSection.overview => _phoneScroll(ManageOverview(onOpen: _open)),
            ManageSection.social => _phoneScroll(const SocialAccountsSection()),
            ManageSection.shares => _phoneScroll(const SharedLinksManager()),
            ManageSection.ai => _phoneScroll(const ConnectAi()),
          },
        ),
      );
    }
    final body = KeyedSubtree(
      key: ValueKey(_section),
      child: switch (_section) {
        ManageSection.overview => ManageOverview(onOpen: _open),
        ManageSection.users => ResourceSection(config: _users(context)),
        ManageSection.groups => ResourceSection(config: _groups(context)),
        ManageSection.permissions => const _PermissionsSection(),
        ManageSection.metadata => _SubTabs(
          labels: [l10n.pgMetaTabFields, l10n.pgMetaTabGroups],
          children: [
            ResourceSection(config: _fields(context)),
            ResourceSection(config: _metaGroups(context)),
          ],
        ),
        ManageSection.formats => ResourceSection(config: _formats(context)),
        ManageSection.presets => ResourceSection(config: _presets(context)),
        ManageSection.social => const SocialAccountsSection(),
        ManageSection.shares => Padding(padding: EdgeInsets.all(rem(context, 16)), child: const SharedLinksManager()),
        ManageSection.ai => Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: rem(context, 768)),
            child: Padding(padding: EdgeInsets.all(rem(context, 16)), child: const ConnectAi()),
          ),
        ),
      },
    );
    return SectionFrame<ManageSection>(
      title: l10n.pgManageProject,
      titleIcon: LucideIcons.shieldCheck,
      subtitle: account.project?.name,
      sections: sections,
      selected: _section,
      onSelect: _open,
      child: Padding(
        padding: EdgeInsets.all(rem(context, phone ? 12 : 16)),
        child: scroll
            ? SingleChildScrollView(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1500), child: body),
                ),
              )
            : body,
      ),
    );
  }

  static Widget _phoneScroll(Widget child) =>
      SingleChildScrollView(padding: const EdgeInsets.all(Gap.md), child: child);

  // ---------------------------------------------------------------- users and groups

  ResourceConfig<ProjectUser> _users(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    return ResourceConfig(
      storageKey: 'manage.users',
      title: l10n.pgMgUsers,
      description: l10n.pgUsersCloudDesc,
      singular: l10n.pgSingUser,
      load: _api.projectUsers,
      idOf: (u) => u.id,
      nameOf: (u) => u.displayName,
      searchText: (u) => '${u.username} ${u.name} ${u.lastName} ${u.email}',
      // Wraps where the line is too long for the window (a phone).
      note: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('${l10n.pgUsersInviteNote} '),
          GestureDetector(
            // Settings → Members (a bare /settings opens Preferences).
            onTap: () => unawaited(context.push('/settings/members')),
            child: Text(l10n.pgUsersInviteLink, style: TextStyle(color: c.accent)),
          ),
        ],
      ),
      subtitle: (u) => u.email.isEmpty ? u.username : u.email,
      badge: (context, u) => u.admin
          ? ToneBadge(l10n.pgAdmin, tone: Tone.info)
          : (u.active ? null : ToneBadge(l10n.pgDisabled, tone: Tone.neutral)),
      facts: (u) => [
        (l10n.pgColUserName, u.username),
        (l10n.pgColName, u.displayName),
        (l10n.pgColEmailShort, u.email),
        (l10n.pgColAdministrator, u.admin ? l10n.pgRsYes : l10n.pgRsNo),
        (l10n.pgColStatus, u.active ? l10n.pgActive : l10n.pgDisabled),
      ],
      columns: [
        MamGridColumn(id: 'username', header: l10n.pgColUserName, width: 150, value: (u) => u.username),
        MamGridColumn(id: 'name', header: l10n.pgColName, width: 200, value: (u) => u.displayName),
        MamGridColumn(
          id: 'email',
          header: l10n.pgColEmailShort,
          width: 220,
          value: (u) => u.email.isEmpty ? '—' : u.email,
        ),
        MamGridColumn(
          id: 'admin',
          header: l10n.pgColAdministrator,
          width: 110,
          value: (u) => u.admin,
          cell: (context, u) =>
              u.admin ? ToneBadge(l10n.pgAdmin, tone: Tone.info) : Text('—', style: TextStyle(color: c.fgFaint)),
        ),
        MamGridColumn(
          id: 'active',
          header: l10n.pgColStatus,
          width: 90,
          value: (u) => u.active,
          cell: (context, u) =>
              ToneBadge(u.active ? l10n.pgActive : l10n.pgDisabled, tone: u.active ? Tone.ready : Tone.neutral),
        ),
      ],
    );
  }

  ResourceConfig<UserGroup> _groups(BuildContext context) {
    final l10n = context.l10n;
    return ResourceConfig(
      storageKey: 'manage.groups',
      title: l10n.pgMgGroups,
      description: l10n.pgGroupsDescLong,
      singular: l10n.pgSingGroup,
      load: _api.groups,
      idOf: (g) => g.id,
      nameOf: (g) => g.name,
      subtitle: (g) => g.directory ? l10n.pgColDirectoryGroup : '',
      badge: (context, g) => g.active ? null : ToneBadge(l10n.pgDisabled, tone: Tone.neutral),
      columns: [
        MamGridColumn(id: 'name', header: l10n.pgColGroup, width: 260, value: (g) => g.name),
        MamGridColumn(
          id: 'ad',
          header: l10n.pgColDirectoryGroup,
          width: 120,
          value: (g) => g.directory ? l10n.pgRsYes : l10n.pgRsNo,
        ),
        MamGridColumn(
          id: 'active',
          header: l10n.pgColStatus,
          width: 90,
          value: (g) => g.active,
          cell: (context, g) =>
              ToneBadge(g.active ? l10n.pgActive : l10n.pgDisabled, tone: g.active ? Tone.ready : Tone.neutral),
        ),
      ],
      fields: [
        FieldDef('name', l10n.pgFieldName, required: true),
        FieldDef('active', l10n.pgFieldActive, kind: FieldKind.bool),
      ],
      toRecord: (g) => {'name': g?.name ?? '', 'active': g?.active ?? true},
      create: (r) => _api.saveGroup(UserGroup(id: 0, name: '${r['name']}'.trim(), active: r['active'] == true)),
      update: (g, r) => _api.saveGroup(
        UserGroup(id: g.id, name: '${r['name']}'.trim(), active: r['active'] == true, directory: g.directory),
      ),
      remove: (g) => _api.deleteGroup(g.id),
      detail: (g, _) => _GroupMembers(key: ValueKey(g.id), group: g),
    );
  }

  // ---------------------------------------------------------------- metadata

  static const _metaTypes = [4, 7, 1, 2, 3, 8, 9, 5, 6];

  static String metaTypeLabel(BuildContext context, int code) {
    final l10n = context.l10n;
    return switch (code) {
      1 => l10n.pgMetaInteger,
      2 => l10n.pgMetaDecimal,
      3 => l10n.pgMetaCheck,
      5 => l10n.pgMetaDateTime,
      6 => l10n.pgMetaList,
      7 => l10n.pgMetaMultiline,
      8 => l10n.pgMetaDate,
      9 => l10n.pgMetaTime,
      _ => l10n.pgMetaText,
    };
  }

  ResourceConfig<MetadataFieldDef> _fields(BuildContext context) {
    final l10n = context.l10n;
    return ResourceConfig(
      storageKey: 'manage.fields',
      title: l10n.pgMetaFields,
      description: l10n.pgMetaFieldsDesc,
      singular: l10n.pgSingField,
      load: _api.metadataFields,
      idOf: (f) => f.id,
      nameOf: (f) => f.name,
      shortTitle: l10n.pgMetaTabFields,
      subtitle: (f) => metaTypeLabel(context, f.type),
      columns: [
        MamGridColumn(id: 'name', header: l10n.pgColField, width: 240, value: (f) => f.name),
        MamGridColumn(id: 'type', header: l10n.pgFieldType, width: 140, value: (f) => metaTypeLabel(context, f.type)),
      ],
      fields: [
        FieldDef('name', l10n.pgFieldName, required: true),
        FieldDef(
          'metatype',
          l10n.pgFieldType,
          kind: FieldKind.select,
          required: true,
          options: [for (final t in _metaTypes) MamOption('$t', metaTypeLabel(context, t))],
        ),
      ],
      toRecord: (f) => {'name': f?.name ?? '', 'metatype': '${f?.type ?? 4}'},
      create: (r) => _api.saveMetadataField(0, '${r['name']}'.trim(), int.parse('${r['metatype']}')),
      update: (f, r) => _api.saveMetadataField(f.id, '${r['name']}'.trim(), int.parse('${r['metatype']}')),
      remove: (f) => _api.deleteMetadataField(f.id),
      detail: (f, _) => f.type == 6
          ? _ListItems(key: ValueKey(f.id), field: f)
          // A phone's field page has nothing more to show.
          : isManagePhone(context)
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                l10n.pgMetaOnlyList,
                style: TextStyle(fontSize: MamType.sm, color: context.mam.fgFaint),
              ),
            ),
    );
  }

  ResourceConfig<MetadataGroupDef> _metaGroups(BuildContext context) {
    final l10n = context.l10n;
    return ResourceConfig(
      storageKey: 'manage.metaGroups',
      title: l10n.pgMetaGroups,
      description: l10n.msGroupsDesc,
      singular: l10n.pgSingGroup,
      load: _api.metadataGroups,
      idOf: (g) => g.id,
      nameOf: (g) => g.name,
      shortTitle: l10n.pgMetaTabGroups,
      subtitle: (g) => scopeText(l10n, g.types),
      // The name without its "[Video, Audio]" tag, and the types apart.
      columns: [
        MamGridColumn(id: 'name', header: l10n.pgColGroup, width: 220, value: (g) => g.name),
        MamGridColumn(
          id: 'types',
          header: l10n.msUsedFor,
          width: 240,
          value: (g) => scopeText(l10n, g.types),
          cell: (_, g) => Align(alignment: AlignmentDirectional.centerStart, child: ScopePills(types: g.types)),
        ),
      ],
      fields: [FieldDef('name', l10n.pgFieldName, required: true)],
      toRecord: (g) => {'name': g?.name ?? ''},
      create: (r) => _api.saveMetadataGroup(0, '${r['name']}'.trim()),
      // A rename keeps the media types: they are saved as the name's "[Video, Audio]" tag.
      update: (g, r) => _api.saveMetadataGroup(g.id, '${r['name']}'.trim(), g.types),
      remove: (g) => _api.deleteMetadataGroup(g.id),
      detail: (g, changed) => _GroupFields(key: ValueKey(g.id), group: g, changed: changed),
      detailWidth: (w) => (w * 0.44).clamp(360.0, 620.0),
    );
  }

  // ---------------------------------------------------------------- formats and presets

  ResourceConfig<SupportedFormat> _formats(BuildContext context) {
    final l10n = context.l10n;
    return ResourceConfig(
      storageKey: 'manage.formats',
      title: l10n.pgFmtTitle,
      description: l10n.pgFmtDesc,
      singular: l10n.pgSingFormat,
      load: _api.supportedFormats,
      idOf: (f) => f.id,
      nameOf: (f) => f.extension,
      shortTitle: l10n.pgMgFormats,
      monoName: true,
      subtitle: (f) => [
        f.type.replaceAll('_', ' '),
        if (f.description.trim().isNotEmpty) f.description.trim(),
      ].join(' · '),
      facts: (f) => [
        (l10n.pgColExtension, f.extension),
        (l10n.pgColMediaType, f.type.replaceAll('_', ' ')),
        (l10n.pgColDescription, f.description),
      ],
      searchText: (f) => '${f.extension} ${f.type} ${f.description}',
      columns: [
        MamGridColumn(id: 'format', header: l10n.pgColExtension, width: 120, mono: true, value: (f) => f.extension),
        MamGridColumn(id: 'type', header: l10n.pgColMediaType, width: 120, value: (f) => f.type),
        MamGridColumn(id: 'description', header: l10n.pgColDescription, width: 320, value: (f) => f.description),
      ],
      fields: [
        FieldDef('format', l10n.pgColExtension, required: true, placeholder: '.mxf'),
        FieldDef(
          'type',
          l10n.pgColMediaType,
          kind: FieldKind.select,
          required: true,
          options: [for (final t in SupportedFormat.types) MamOption(t, t.replaceAll('_', ' '))],
        ),
        FieldDef('description', l10n.pgColDescription),
      ],
      toRecord: (f) => {'format': '', 'type': 'Video', 'description': ''},
      create: (r) =>
          _api.addSupportedFormat('${r['format']}'.trim(), '${r['type']}', description: '${r['description'] ?? ''}'),
      remove: (f) => _api.deleteSupportedFormat(f.id),
    );
  }

  ResourceConfig<TranscodePreset> _presets(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    String attr(TranscodePreset p, String name) =>
        RegExp('<$name>([^<]*)</$name>', caseSensitive: false).firstMatch(p.xml)?.group(1)?.trim() ?? '';
    return ResourceConfig(
      storageKey: 'manage.presets',
      title: l10n.pgPresetTitle,
      description: l10n.pgPresetDesc,
      singular: l10n.pgSingPreset,
      load: _api.transcodePresets,
      idOf: (p) => p.id,
      nameOf: (p) => p.title,
      shortTitle: l10n.mpTabPresets,
      // "MP4 · H264 · 1920x1080 · 5M": what the preset makes, in one line.
      subtitle: (p) => [
        attr(p, 'container').toUpperCase(),
        attr(p, 'preset').toUpperCase(),
        attr(p, 'resolution'),
        attr(p, 'bitrate'),
      ].where((v) => v.isNotEmpty).join(' · '),
      facts: (p) => [(l10n.pgColUpdated, formatDateTime(p.updated, seconds: false))],
      columns: [
        MamGridColumn(id: 'title', header: l10n.pgColPreset, width: 220, value: (p) => p.title),
        MamGridColumn(
          id: 'container',
          header: 'Container',
          width: 90,
          mono: true,
          value: (p) => attr(p, 'container').toUpperCase(),
        ),
        MamGridColumn(
          id: 'encoder',
          header: 'Encoder',
          width: 120,
          mono: true,
          value: (p) => attr(p, 'preset').toUpperCase(),
        ),
        MamGridColumn(
          id: 'resolution',
          header: 'Resolution',
          width: 110,
          mono: true,
          value: (p) => attr(p, 'resolution'),
        ),
        MamGridColumn(id: 'bitrate', header: 'Bitrate', width: 100, mono: true, value: (p) => attr(p, 'bitrate')),
        MamGridColumn(
          id: 'updated',
          header: l10n.pgColUpdated,
          width: 150,
          mono: true,
          value: (p) => p.updated,
          cell: (context, p) => Text(
            formatDateTime(p.updated, seconds: false),
            style: MamType.mono(size: MamType.sm, color: c.fg),
          ),
        ),
      ],
      fields: [
        FieldDef('name', l10n.pgFieldName, required: true),
        FieldDef('xml', l10n.pgPresetXml, kind: FieldKind.textarea),
      ],
      toRecord: (p) => {'name': p?.title ?? '', 'xml': p?.xml ?? ''},
      create: (r) =>
          _api.saveTranscodePreset(TranscodePreset(id: 0, title: '${r['name']}'.trim(), xml: '${r['xml'] ?? ''}')),
      update: (p, r) =>
          _api.saveTranscodePreset(TranscodePreset(id: p.id, title: '${r['name']}'.trim(), xml: '${r['xml'] ?? ''}')),
      remove: (p) => _api.deleteTranscodePreset(p.id),
    );
  }
}

/// Tabs inside a section, one list per tab filling the space (the web's `SubTabs`).
class _SubTabs extends StatefulWidget {
  const _SubTabs({required this.labels, required this.children});
  final List<String> labels;
  final List<Widget> children;

  @override
  State<_SubTabs> createState() => _SubTabsState();
}

class _SubTabsState extends State<_SubTabs> {
  var _i = 0;

  @override
  Widget build(BuildContext context) {
    final list = Expanded(
      child: KeyedSubtree(key: ValueKey(_i), child: widget.children[_i]),
    );
    if (isManagePhone(context)) {
      // A phone: a compact segmented control over the full-width list.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.sm),
            color: context.mam.surface1,
            child: MamSegmented<int>(
              dense: true,
              expand: true,
              segments: [for (final (i, l) in widget.labels.indexed) MamSegment(value: i, label: l)],
              selected: _i,
              onChanged: (i) => setState(() => _i = i),
            ),
          ),
          list,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MamTabStrip(labels: widget.labels, selected: _i, onSelected: (i) => setState(() => _i = i), height: 36),
        const SizedBox(height: 12),
        list,
      ],
    );
  }
}

void _fail(BuildContext context, String title, CloudException e) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$title: ${e.message}')));

// ---------------------------------------------------------------- group members

class _GroupMembers extends ConsumerStatefulWidget {
  const _GroupMembers({super.key, required this.group});
  final UserGroup group;

  @override
  ConsumerState<_GroupMembers> createState() => _GroupMembersState();
}

class _GroupMembersState extends ConsumerState<_GroupMembers> {
  List<ProjectUser>? _users;
  List<(int, int)>? _memberships;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = ref.read(cloudApiProvider);
    try {
      final users = await api.projectUsers();
      final memberships = await api.groupMemberships();
      if (mounted) {
        setState(() {
          _users = users;
          _memberships = memberships;
        });
      }
    } on CloudException {
      if (mounted) setState(() => _users = const []);
    }
  }

  Future<void> _change(Future<void> Function() fn, String failure) async {
    try {
      await fn();
    } on CloudException catch (e) {
      if (mounted) _fail(context, failure, e);
    }
    // The page may have closed meanwhile (Back on a phone).
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    final g = widget.group;
    final ids = {
      for (final (group, user) in _memberships ?? const <(int, int)>[])
        if (group == g.id) user,
    };
    final members = [
      for (final u in _users ?? const <ProjectUser>[])
        if (ids.contains(u.id)) u,
    ];
    final others = [
      for (final u in _users ?? const <ProjectUser>[])
        if (!ids.contains(u.id)) u,
    ];
    void remove(ProjectUser u) =>
        unawaited(_change(() => api.removeFromGroup(g.id, u.id), l10n.pgCouldNotRemoveMember));
    void add(int id) => unawaited(_change(() => api.addToGroup(g.id, id), l10n.pgCouldNotAddMember));
    if (isManagePhone(context)) {
      // A phone: Add a member over the members, each with × to remove.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhoneSectionLabel(l10n.mpMembers, trailing: _users == null ? null : PhoneCount(members.length)),
          PhoneGroup(
            children: [
              PhoneBand(
                divider: _users == null || members.isNotEmpty,
                child: PhoneSelect<int>(
                  value: null,
                  icon: LucideIcons.plus,
                  placeholder: l10n.pgAddMember,
                  enabled: others.isNotEmpty,
                  options: [for (final u in others) MamOption(u.id, u.displayName)],
                  onChanged: add,
                ),
              ),
              if (_users == null)
                PhoneNote(l10n.pgLoading)
              else if (members.isEmpty)
                PhoneNote(l10n.pgNoMembersYet)
              else
                for (final (i, u) in members.indexed)
                  PhoneListRow(
                    title: u.displayName,
                    subtitle: u.username,
                    divider: i < members.length - 1,
                    trailing: PhoneIconButton(
                      icon: LucideIcons.x,
                      tooltip: l10n.pgRemoveWho(u.displayName),
                      onPressed: () => remove(u),
                    ),
                  ),
            ],
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.pgMembersOf(g.name), style: MamType.label(context)),
          const SizedBox(height: 8),
          MamFormSelect<int>(
            value: null,
            placeholder: l10n.pgAddMember,
            semanticLabel: l10n.pgAddMember,
            enabled: others.isNotEmpty,
            options: [for (final u in others) MamOption(u.id, u.displayName)],
            onChanged: add,
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 288,
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border.all(color: context.mam.line)),
              child: MamPageGrid<ProjectUser>(
                storageKey: 'manage.groupMembers',
                toolbar: false,
                data: members,
                loading: _users == null,
                rowHeight: 30,
                rowId: (u) => '${u.id}',
                onDeleteKey: (list) => list.forEach(remove),
                rowMenu: (u, sel) => [
                  MamMenuItem(
                    label: sel.length > 1 ? l10n.pgRemoveNMembers(sel.length) : l10n.pgRemoveFromGroup,
                    icon: LucideIcons.x,
                    danger: true,
                    onSelect: () => (sel.isEmpty ? [u] : sel).forEach(remove),
                  ),
                ],
                columns: [
                  MamGridColumn(id: 'name', header: l10n.pgColName, width: 200, value: (u) => u.displayName),
                  MamGridColumn(
                    id: 'username',
                    header: l10n.pgColUserName,
                    width: 140,
                    mono: true,
                    value: (u) => u.username,
                  ),
                  MamGridColumn(
                    id: 'remove',
                    header: '',
                    label: l10n.pgRsDelete,
                    width: 40,
                    sortable: false,
                    resizable: false,
                    cell: (context, u) => MamButton.icon(
                      icon: LucideIcons.x,
                      tooltip: l10n.pgRemoveWho(u.displayName),
                      variant: MamButtonVariant.ghost,
                      size: MamButtonSize.sm,
                      onPressed: () => remove(u),
                    ),
                  ),
                ],
                empty: MamEmpty(title: l10n.pgNoMembersYet),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- permissions

class _PermissionsSection extends ConsumerStatefulWidget {
  const _PermissionsSection();

  @override
  ConsumerState<_PermissionsSection> createState() => _PermissionsSectionState();
}

class _PermissionsSectionState extends ConsumerState<_PermissionsSection> {
  List<PermissionGrant>? _grants;
  List<ProjectUser> _users = const [];
  List<UserGroup> _groups = const [];
  final _pending = <PermissionGrant>[];
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = ref.read(cloudApiProvider);
    try {
      final grants = await api.permissionGrants();
      final users = await api.projectUsers();
      final groups = await api.groups();
      if (mounted) {
        setState(() {
          _grants = grants;
          _users = users;
          _groups = groups;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  static String _key(PermissionGrant g) => g.isGroup ? 'g${g.groupId}' : 'u${g.userId}';

  String _who(PermissionGrant g) => g.isGroup
      ? (_groups.where((x) => x.id == g.groupId).firstOrNull?.name ?? '#${g.groupId}')
      : (_users.where((u) => u.id == g.userId).firstOrNull?.displayName ?? '#${g.userId}');

  Future<void> _save(PermissionGrant g) async {
    setState(() => _busy = true);
    try {
      await ref.read(cloudApiProvider).savePermissionGrant(g);
      _pending.removeWhere((x) => _key(x) == _key(g));
    } on CloudException catch (e) {
      if (mounted) _fail(context, context.l10n.pgPermCouldNotSave, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  /// What [g] allows, in a few words ("View, Add, Edit +2").
  String _summary(PermissionGrant g) {
    final l10n = context.l10n;
    final on = [
      for (final p in PermissionGrant.permissions)
        if (g.allowed.contains(p)) _label(p),
    ];
    if (on.isEmpty) return l10n.mpPermNone;
    if (on.length == PermissionGrant.permissions.length) return l10n.mpPermAll;
    return on.length <= 3 ? on.join(', ') : '${on.take(3).join(', ')} +${on.length - 3}';
  }

  /// On a phone: [g]'s page, a switch per permission.
  Future<void> _openPhone(PermissionGrant g, PermissionGrant Function(PermissionGrant, bool Function(String)) all) =>
      pushPhonePage<void>(
        context,
        (_) => _PermissionPage(
          grant: g,
          who: _who(g),
          label: _label,
          all: all,
          save: (next) async {
            await _save(next);
            return [...?_grants, ..._pending].where((x) => _key(x) == _key(next)).firstOrNull;
          },
        ),
      );

  /// The phone layout: a short title (the long explanation behind ⓘ), Grant access to the full
  /// width, then who has access; a row opens its switches.
  Widget _phone(
    BuildContext context,
    List<PermissionGrant> rows,
    List<MamOption<String>> free,
    PermissionGrant Function(PermissionGrant, bool Function(String)) all,
    ValueChanged<String> grant,
  ) {
    final l10n = context.l10n;
    final c = context.mam;
    return ColoredBox(
      color: c.surface0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(Gap.md, 6, Gap.sm, Gap.sm),
            decoration: BoxDecoration(
              color: c.surface1,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 34,
                  child: Row(
                    children: [
                      Text(
                        l10n.pgMgPermissions,
                        style: TextStyle(fontSize: MamType.base, fontWeight: FontWeight.w600, color: c.fg),
                      ),
                      if (_grants != null) ...[const SizedBox(width: 6), PhoneCount(rows.length)],
                      const Spacer(),
                      Tooltip(
                        message: l10n.pgPermProjectDesc,
                        triggerMode: TooltipTriggerMode.tap,
                        showDuration: const Duration(seconds: 4),
                        child: Semantics(
                          button: true,
                          label: l10n.mpPermAbout,
                          child: SizedBox(
                            width: kPhoneControl,
                            height: kPhoneControl,
                            child: Icon(LucideIcons.info, size: 16, color: c.fgFaint),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: PhoneSelect<String>(
                    value: null,
                    icon: LucideIcons.plus,
                    placeholder: l10n.pgPermGrantTo,
                    enabled: free.isNotEmpty,
                    options: free,
                    onChanged: grant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _error != null
                ? MamErrorState(message: _error!, what: l10n.pgPermWhat, onRetry: () => unawaited(_load()))
                : _grants == null
                ? const MamLoading()
                : rows.isEmpty
                ? MamEmpty(title: l10n.pgPermNone, body: l10n.pgPermNoneBody)
                : ListView(
                    padding: const EdgeInsets.only(bottom: Gap.xl),
                    children: [
                      for (final g in rows)
                        PhoneListRow(
                          title: _who(g),
                          subtitle: _summary(g),
                          badge: ToneBadge(
                            g.isGroup ? l10n.pgPermGroup : l10n.pgPermUser,
                            tone: g.isGroup ? Tone.info : Tone.neutral,
                          ),
                          onTap: () => unawaited(_openPhone(g, all)),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  String _label(String p) {
    final l10n = context.l10n;
    return switch (p) {
      'canRead' => l10n.pgPermView,
      'canWrite' => l10n.pgPermAdd,
      'canEdit' => l10n.pgPermEdit,
      'canDelete' => l10n.pgPermDelete,
      'canDownload' => l10n.pgPermDownload,
      'canDownloadProxy' => l10n.pgPermDownloadProxy,
      'canDownload_W_P' => l10n.pgPermDownloadWm,
      'canRequest' => l10n.pgPermRequest,
      'canArchive' => l10n.pgPermArchive,
      'canBroadcast' => l10n.pgPermBroadcast,
      _ => l10n.pgPermManageAccess,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final saved = _grants ?? const <PermissionGrant>[];
    final rows = [...saved, ..._pending.where((p) => !saved.any((s) => _key(s) == _key(p)))];
    final free = [
      for (final g in _groups)
        if (!rows.any((r) => r.isGroup && r.groupId == g.id)) MamOption('g${g.id}', '${l10n.pgPermGroup}: ${g.name}'),
      for (final u in _users)
        if (!rows.any((r) => !r.isGroup && r.userId == u.id))
          MamOption('u${u.id}', '${l10n.pgPermUser}: ${u.displayName}'),
    ];
    PermissionGrant all(PermissionGrant g, bool Function(String p) on) => PermissionGrant(
      id: g.id,
      userId: g.userId,
      groupId: g.groupId,
      allowed: {
        for (final p in PermissionGrant.permissions)
          if (on(p)) p,
      },
    );
    void grant(String v) {
      final id = int.parse(v.substring(1));
      final g = PermissionGrant(
        userId: v[0] == 'u' ? id : null,
        groupId: v[0] == 'g' ? id : null,
        allowed: const {'canRead'},
      );
      setState(() => _pending.add(g));
      // A phone opens the new one to choose what it may do.
      if (isManagePhone(context)) unawaited(_openPhone(g, all));
    }

    if (isManagePhone(context)) return _phone(context, rows, free, all, grant);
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.pgPermProject,
                        style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                      ),
                      Text(
                        l10n.pgPermProjectDesc,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ],
                  ),
                ),
                MamFormSelect<String>(
                  width: 256,
                  value: null,
                  placeholder: l10n.pgPermGrantTo,
                  semanticLabel: l10n.pgPermGrantTo,
                  enabled: free.isNotEmpty,
                  options: free,
                  onChanged: grant,
                ),
              ],
            ),
          ),
          Expanded(
            child: _error != null
                ? MamErrorState(message: _error!, what: l10n.pgPermWhat, onRetry: () => unawaited(_load()))
                : MamPageGrid<PermissionGrant>(
                    storageKey: 'manage.permissions',
                    exportName: 'permissions',
                    toolbar: false,
                    data: rows,
                    loading: _grants == null,
                    rowHeight: 30,
                    multiSelect: false,
                    rowId: _key,
                    rowMenu: (g, _) => [
                      MamMenuLabel(_who(g)),
                      MamMenuItem(label: l10n.pgPermEverything, onSelect: () => unawaited(_save(all(g, (_) => true)))),
                      MamMenuItem(
                        label: l10n.pgPermViewOnly,
                        onSelect: () => unawaited(_save(all(g, (p) => p == 'canRead'))),
                      ),
                      MamMenuItem(
                        label: l10n.pgPermViewDownload,
                        onSelect: () => unawaited(
                          _save(all(g, (p) => p == 'canRead' || p == 'canDownload' || p == 'canDownloadProxy')),
                        ),
                      ),
                      const MamMenuSeparator(),
                      MamMenuItem(
                        label: l10n.pgPermRevoke,
                        danger: true,
                        onSelect: () => unawaited(_save(all(g, (_) => false))),
                      ),
                    ],
                    columns: [
                      MamGridColumn(
                        id: 'who',
                        header: l10n.pgPermWho,
                        width: 220,
                        value: _who,
                        cell: (context, g) => Row(
                          children: [
                            ToneBadge(
                              g.isGroup ? l10n.pgPermGroup : l10n.pgPermUser,
                              tone: g.isGroup ? Tone.info : Tone.neutral,
                            ),
                            const SizedBox(width: 6),
                            Flexible(child: Text(_who(g), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                      for (final p in PermissionGrant.permissions)
                        MamGridColumn(
                          id: p,
                          header: _label(p),
                          width: 92,
                          sortable: false,
                          align: TextAlign.center,
                          cell: (context, g) => Semantics(
                            label: '${_label(p)}: ${_who(g)}',
                            child: MamCheckbox(
                              value: g.allowed.contains(p),
                              onChanged: _busy ? null : (v) => unawaited(_save(g.withPermission(p, v))),
                            ),
                          ),
                        ),
                    ],
                    empty: MamEmpty(title: l10n.pgPermNone, body: l10n.pgPermNoneBody),
                  ),
          ),
        ],
      ),
    );
  }
}

/// A user's or group's project permissions on a phone: a switch per permission, saved at
/// once; the … menu sets them all (Everything, View only …).
class _PermissionPage extends StatefulWidget {
  const _PermissionPage({
    required this.grant,
    required this.who,
    required this.label,
    required this.all,
    required this.save,
  });

  final PermissionGrant grant;
  final String who;
  final String Function(String permission) label;
  final PermissionGrant Function(PermissionGrant g, bool Function(String p) on) all;

  /// Saves; gives the grant as the server has it now.
  final Future<PermissionGrant?> Function(PermissionGrant next) save;

  @override
  State<_PermissionPage> createState() => _PermissionPageState();
}

class _PermissionPageState extends State<_PermissionPage> {
  late var _grant = widget.grant;
  var _busy = false;

  Future<void> _set(PermissionGrant next) async {
    setState(() {
      _grant = next;
      _busy = true;
    });
    final saved = await widget.save(next);
    if (!mounted) return;
    setState(() {
      if (saved != null) _grant = saved;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final g = _grant;
    void set(bool Function(String p) on) => unawaited(_set(widget.all(g, on)));
    return PhonePage(
      title: widget.who,
      menu: () => [
        MamMenuItem(label: l10n.pgPermEverything, onSelect: () => set((_) => true)),
        MamMenuItem(label: l10n.pgPermViewOnly, onSelect: () => set((p) => p == 'canRead')),
        MamMenuItem(
          label: l10n.pgPermViewDownload,
          onSelect: () => set((p) => p == 'canRead' || p == 'canDownload' || p == 'canDownloadProxy'),
        ),
        const MamMenuSeparator(),
        MamMenuItem(label: l10n.pgPermRevoke, danger: true, onSelect: () => set((_) => false)),
      ],
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + Gap.xl),
        children: [
          PhoneSectionLabel(
            l10n.mpPermAccess,
            trailing: ToneBadge(
              g.isGroup ? l10n.pgPermGroup : l10n.pgPermUser,
              tone: g.isGroup ? Tone.info : Tone.neutral,
            ),
          ),
          PhoneGroup(
            children: [
              for (final (i, p) in PermissionGrant.permissions.indexed)
                Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                  decoration: BoxDecoration(
                    border: i < PermissionGrant.permissions.length - 1
                        ? Border(bottom: BorderSide(color: c.line))
                        : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.label(p),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.base, color: c.fg),
                        ),
                      ),
                      Semantics(
                        label: '${widget.label(p)}: ${widget.who}',
                        child: MamSwitch(
                          value: g.allowed.contains(p),
                          onChanged: _busy ? null : (v) => unawaited(_set(g.withPermission(p, v))),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- list choices

class _ListItems extends ConsumerStatefulWidget {
  const _ListItems({super.key, required this.field});
  final MetadataFieldDef field;

  @override
  ConsumerState<_ListItems> createState() => _ListItemsState();
}

class _ListItemsState extends ConsumerState<_ListItems> {
  List<String>? _items;
  final _value = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await ref.read(cloudApiProvider).metadataOptions('${widget.field.id}');
      if (mounted) setState(() => _items = items);
    } on CloudException {
      if (mounted) setState(() => _items = const []);
    }
  }

  Future<void> _change(Future<void> Function() fn) async {
    try {
      await fn();
    } on CloudException catch (e) {
      if (mounted) _fail(context, context.l10n.pgMetaCouldNotChange, e);
    }
    if (mounted) await _load();
  }

  Future<void> _add() async {
    final v = _value.text.trim();
    if (v.isEmpty) return;
    await _change(() => ref.read(cloudApiProvider).addListItem(widget.field.id, v));
    if (mounted) _value.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    final f = widget.field;
    void remove(String item) => unawaited(_change(() => api.removeListItem(f.id, item)));
    if (isManagePhone(context)) {
      // A phone: a new choice and +, over the choices, each with × to remove.
      final items = _items ?? const <String>[];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhoneSectionLabel(l10n.mpChoices, trailing: _items == null ? null : PhoneCount(items.length)),
          PhoneGroup(
            children: [
              PhoneBand(
                divider: _items == null || items.isNotEmpty,
                child: Row(
                  children: [
                    Expanded(
                      child: MamInput(
                        controller: _value,
                        height: kPhoneControl,
                        fontSize: MamType.sm,
                        placeholder: l10n.pgMetaNewChoice,
                        semanticLabel: l10n.pgMetaNewChoice,
                        onSubmitted: (_) => unawaited(_add()),
                      ),
                    ),
                    const SizedBox(width: 6),
                    PhoneIconButton(
                      icon: LucideIcons.plus,
                      tooltip: l10n.pgMetaAddChoice,
                      primary: true,
                      onPressed: () => unawaited(_add()),
                    ),
                  ],
                ),
              ),
              if (_items == null)
                PhoneNote(l10n.pgLoading)
              else if (items.isEmpty)
                PhoneNote(l10n.pgMetaNoChoices)
              else
                for (final (i, x) in items.indexed)
                  PhoneListRow(
                    title: x,
                    divider: i < items.length - 1,
                    trailing: PhoneIconButton(
                      icon: LucideIcons.x,
                      tooltip: l10n.pgMetaRemoveItem(x),
                      onPressed: () => remove(x),
                    ),
                  ),
            ],
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.pgMetaChoicesOf(f.name), style: MamType.label(context)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: MamInput(
                  controller: _value,
                  placeholder: l10n.pgMetaNewChoice,
                  semanticLabel: l10n.pgMetaNewChoice,
                  onSubmitted: (_) => unawaited(_add()),
                ),
              ),
              const SizedBox(width: 4),
              MamButton.icon(
                icon: LucideIcons.plus,
                tooltip: l10n.pgMetaAddChoice,
                variant: MamButtonVariant.standard,
                size: MamButtonSize.sm,
                onPressed: () => unawaited(_add()),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 288,
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border.all(color: context.mam.line)),
              child: MamPageGrid<String>(
                storageKey: 'manage.listChoices',
                toolbar: false,
                data: _items ?? const [],
                loading: _items == null,
                rowHeight: 28,
                rowId: (x) => x,
                rowMenu: (x, sel) => [
                  MamMenuItem(
                    label: sel.length > 1 ? l10n.pgMetaRemoveNChoices(sel.length) : l10n.pgMetaRemoveChoice,
                    icon: LucideIcons.x,
                    danger: true,
                    onSelect: () => (sel.isEmpty ? [x] : sel).forEach(remove),
                  ),
                ],
                columns: [
                  MamGridColumn(id: 'value', header: l10n.pgMetaChoice, width: 240, value: (x) => x),
                  MamGridColumn(
                    id: 'remove',
                    header: '',
                    label: l10n.pgRsDelete,
                    width: 40,
                    sortable: false,
                    resizable: false,
                    cell: (context, x) => MamButton.icon(
                      icon: LucideIcons.x,
                      tooltip: l10n.pgMetaRemoveItem(x),
                      variant: MamButtonVariant.ghost,
                      size: MamButtonSize.sm,
                      onPressed: () => remove(x),
                    ),
                  ),
                ],
                empty: MamEmpty(title: l10n.pgMetaNoChoices),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- the fields of a metadata group

class _GroupFields extends ConsumerStatefulWidget {
  const _GroupFields({super.key, required this.group, required this.changed});
  final MetadataGroupDef group;
  final VoidCallback changed;

  @override
  ConsumerState<_GroupFields> createState() => _GroupFieldsState();
}

class _GroupFieldsState extends ConsumerState<_GroupFields> {
  List<MetadataFieldDef>? _fields;
  late final _inGroup = {...widget.group.fields};
  var _q = '';
  final _picked = <int>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final fields = await ref.read(cloudApiProvider).metadataFields();
      if (mounted) setState(() => _fields = fields);
    } on CloudException {
      if (mounted) setState(() => _fields = const []);
    }
  }

  Future<void> _run(bool add, List<int> ids) async {
    final l10n = context.l10n;
    final api = ref.read(cloudApiProvider);
    try {
      for (final id in ids) {
        add ? await api.addFieldToGroup(widget.group.id, id) : await api.removeFieldFromGroup(widget.group.id, id);
      }
      setState(() {
        add ? _inGroup.addAll(ids) : _inGroup.removeAll(ids);
        _picked.removeAll(ids);
      });
      if (ids.length > 1 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              add ? l10n.pgMetaFieldsAdded(ids.length, widget.group.name) : l10n.pgMetaFieldsRemoved(ids.length),
            ),
          ),
        );
      }
      widget.changed();
    } on CloudException catch (e) {
      if (mounted) _fail(context, l10n.pgMetaCouldNotChangeGroup, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final fields = _fields ?? const <MetadataFieldDef>[];
    final members = [
      for (final f in fields)
        if (_inGroup.contains(f.id)) f,
    ];
    final available = [
      for (final f in fields)
        if (!_inGroup.contains(f.id) && f.name.toLowerCase().contains(_q.trim().toLowerCase())) f,
    ];
    Widget row(MetadataFieldDef f, {required bool inGroup}) => MamContextMenu(
      items: () => [
        inGroup
            ? MamMenuItem(
                label: l10n.pgRemoveFromGroup,
                icon: LucideIcons.x,
                danger: true,
                onSelect: () => unawaited(_run(false, [f.id])),
              )
            : MamMenuItem(
                label: l10n.pgMetaAddTo(widget.group.name),
                icon: LucideIcons.plus,
                onSelect: () => unawaited(_run(true, [f.id])),
              ),
      ],
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: !inGroup && _picked.contains(f.id) ? c.surfaceSel : null,
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: inGroup
                  ? Text(
                      f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, color: c.fg),
                    )
                  : MamCheckbox(
                      value: _picked.contains(f.id),
                      label: f.name,
                      onChanged: (v) => setState(() => v ? _picked.add(f.id) : _picked.remove(f.id)),
                    ),
            ),
            ToneBadge(_ManagePageState.metaTypeLabel(context, f.type), tone: Tone.muted),
            const SizedBox(width: 6),
            if (inGroup)
              MamButton.icon(
                icon: LucideIcons.x,
                tooltip: l10n.pgMetaRemoveField(f.name),
                variant: MamButtonVariant.ghost,
                size: MamButtonSize.sm,
                onPressed: () => unawaited(_run(false, [f.id])),
              )
            else
              MamButton(
                label: l10n.pgMetaAdd,
                icon: LucideIcons.plus,
                size: MamButtonSize.xs,
                variant: MamButtonVariant.ghost,
                tooltip: l10n.pgMetaAddField(f.name),
                onPressed: () => unawaited(_run(true, [f.id])),
              ),
          ],
        ),
      ),
    );
    if (isManagePhone(context)) return _phone(context, members, available);
    final label = MamType.label(context);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _GroupScope(group: widget.group, changed: widget.changed),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text(l10n.pgMetaFieldsIn(widget.group.name), style: label)),
              Text(
                '${members.length}',
                style: MamType.mono(size: MamType.xs, color: c.fgFaint),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (_fields == null)
            Text(
              l10n.pgLoading,
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            )
          else if (members.isEmpty)
            CustomPaint(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                decoration: BoxDecoration(
                  border: Border.all(color: c.line),
                  borderRadius: BorderRadius.circular(MamRadius.button),
                ),
                child: Text(
                  l10n.pgMetaNoFieldsYet,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: c.line),
                  borderRadius: BorderRadius.circular(MamRadius.button),
                ),
                child: ListView(shrinkWrap: true, children: [for (final f in members) row(f, inGroup: true)]),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text(l10n.pgMetaAddFields, style: label)),
              if (available.length > 1)
                GestureDetector(
                  onTap: () => unawaited(_run(true, [for (final f in available) f.id])),
                  child: Text(
                    l10n.pgMetaAddAll(available.length),
                    style: TextStyle(fontSize: MamType.xs, color: c.accent),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          MamFilterInput(
            placeholder: l10n.pgMetaFindField,
            width: double.infinity,
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: c.line),
                borderRadius: BorderRadius.circular(MamRadius.button),
              ),
              child: available.isEmpty
                  ? Center(
                      child: Text(
                        _q.isNotEmpty ? l10n.pgMetaNoMatch(_q) : l10n.pgMetaEveryField,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    )
                  : ListView(children: [for (final f in available) row(f, inGroup: false)]),
            ),
          ),
          if (_picked.isNotEmpty) ...[
            const SizedBox(height: 6),
            MamButton.primary(
              label: l10n.pgMetaAddSelected(_picked.length),
              icon: LucideIcons.plus,
              size: MamButtonSize.sm,
              onPressed: () => unawaited(_run(true, [..._picked])),
            ),
          ],
        ],
      ),
    );
  }

  /// A phone: Used for, the group's fields (× removes), then the others to add (tick several,
  /// or + adds one). The page scrolls as a whole.
  Widget _phone(BuildContext context, List<MetadataFieldDef> members, List<MetadataFieldDef> available) {
    final l10n = context.l10n;
    final c = context.mam;
    String type(MetadataFieldDef f) => _ManagePageState.metaTypeLabel(context, f.type);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Gap.lg),
        PhoneGroup(
          padding: const EdgeInsets.all(Gap.md),
          children: [_GroupScope(group: widget.group, changed: widget.changed)],
        ),
        PhoneSectionLabel(l10n.pgMetaTabFields, trailing: _fields == null ? null : PhoneCount(members.length)),
        PhoneGroup(
          children: [
            if (_fields == null)
              PhoneNote(l10n.pgLoading)
            else if (members.isEmpty)
              PhoneNote(l10n.pgMetaNoFieldsYet)
            else
              for (final (i, f) in members.indexed)
                PhoneListRow(
                  title: f.name,
                  subtitle: type(f),
                  divider: i < members.length - 1,
                  trailing: PhoneIconButton(
                    icon: LucideIcons.x,
                    tooltip: l10n.pgMetaRemoveField(f.name),
                    onPressed: () => unawaited(_run(false, [f.id])),
                  ),
                ),
          ],
        ),
        PhoneSectionLabel(
          l10n.pgMetaAddFields,
          trailing: available.length > 1
              ? GestureDetector(
                  onTap: () => unawaited(_run(true, [for (final f in available) f.id])),
                  child: Text(
                    l10n.pgMetaAddAll(available.length),
                    style: TextStyle(fontSize: MamType.xs, color: c.accent),
                  ),
                )
              : null,
        ),
        PhoneGroup(
          children: [
            PhoneBand(
              divider: available.isNotEmpty,
              child: PhoneFilter(hint: l10n.pgMetaFindField, onChanged: (v) => setState(() => _q = v)),
            ),
            if (available.isEmpty)
              PhoneNote(_q.isNotEmpty ? l10n.pgMetaNoMatch(_q) : l10n.pgMetaEveryField)
            else
              for (final (i, f) in available.indexed)
                PhoneListRow(
                  title: f.name,
                  subtitle: type(f),
                  divider: i < available.length - 1,
                  leading: MamCheckbox(
                    value: _picked.contains(f.id),
                    onChanged: (v) => setState(() => v ? _picked.add(f.id) : _picked.remove(f.id)),
                  ),
                  onTap: () => setState(() => _picked.contains(f.id) ? _picked.remove(f.id) : _picked.add(f.id)),
                  chevron: false,
                  trailing: PhoneIconButton(
                    icon: LucideIcons.plus,
                    tooltip: l10n.pgMetaAddField(f.name),
                    onPressed: () => unawaited(_run(true, [f.id])),
                  ),
                ),
          ],
        ),
        if (_picked.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, 0),
            child: MamButton.primary(
              label: l10n.pgMetaAddSelected(_picked.length),
              icon: LucideIcons.plus,
              size: MamButtonSize.sm,
              expand: true,
              onPressed: () => unawaited(_run(true, [..._picked])),
            ),
          ),
      ],
    );
  }
}

/// "Used for": the media types that show this group. A document then has no "Director" field
/// and a photo no "Audio channels". Saved at once, as the tag at the end of the group name.
class _GroupScope extends ConsumerStatefulWidget {
  const _GroupScope({required this.group, required this.changed});
  final MetadataGroupDef group;
  final VoidCallback changed;

  @override
  ConsumerState<_GroupScope> createState() => _GroupScopeState();
}

class _GroupScopeState extends ConsumerState<_GroupScope> {
  late List<MediaScope>? _types = widget.group.types;
  var _busy = false;

  @override
  void didUpdateWidget(_GroupScope old) {
    super.didUpdateWidget(old);
    // The list refreshed: show what the server has.
    if (old.group != widget.group) _types = widget.group.types;
  }

  Future<void> _change(List<MediaScope>? next) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final before = _types;
    setState(() {
      _types = next;
      _busy = true;
    });
    try {
      await ref.read(cloudApiProvider).saveMetadataGroup(widget.group.id, widget.group.name, next);
      final name = widget.group.name;
      final said = next == null ? l10n.msGroupUsedForAll(name) : l10n.msGroupUsedFor(name, scopeText(l10n, next));
      messenger.showSnackBar(SnackBar(content: Text(said)));
      widget.changed();
    } on CloudException catch (e) {
      if (mounted) {
        setState(() => _types = before);
        _fail(context, l10n.pgMetaCouldNotChangeGroup, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final types = _types;
    return Semantics(
      container: true,
      label: l10n.msUsedFor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.msUsedFor, style: MamType.label(context)),
          const SizedBox(height: 6),
          ScopePicker(value: types, disabled: _busy, onChanged: (t) => unawaited(_change(t))),
          const SizedBox(height: 6),
          Text(
            types == null ? l10n.msEveryAssetShows : l10n.msOnlyTypesShow(scopeNouns(l10n, types)),
            style: TextStyle(fontSize: MamType.xs, color: context.mam.fgFaint),
          ),
        ],
      ),
    );
  }
}
