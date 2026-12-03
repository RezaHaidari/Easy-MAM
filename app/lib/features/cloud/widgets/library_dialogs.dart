import 'dart:async';

import '../../../shared/ui/strings.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/json.dart';
import '../../../data/cloud/cloud_api_library.dart';
import '../../../data/cloud/cloud_api_manage.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/data_grid.dart';
import '../../../shared/ui/results/preview_panel.dart' show PreviewTab, PreviewTabStrip, TonePill;
import '../../../shared/ui/ui.dart';
import '../cloud_account.dart';
import '../cloud_clipboard.dart';

/// Folder colours (empty: the default folder colour), as the web offers them.
List<(String, String)> get webFolderColors => [
  ('', tr.libDefault),
  ('#e5484d', tr.libRed),
  ('#f2a516', tr.libAmber),
  ('#2fb35a', tr.libGreen),
  ('#14b8a6', tr.libTeal),
  ('#4c8dff', tr.libBlue),
  ('#8e6cf0', tr.libPurple),
  ('#e058a8', tr.libPink),
  ('#8b95a3', tr.libGrey),
];

/// `#rrggbb` as a colour (null when empty or unreadable).
Color? parseHexColor(String? hex) {
  if (hex == null || !hex.startsWith('#') || hex.length != 7) return null;
  final v = int.tryParse(hex.substring(1), radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

/// Asks where to send [count] files (a target location or a file server); null when cancelled.
Future<TransferTarget?> pickTransferTarget(BuildContext context, int count) =>
    showMamDialog<TransferTarget>(context, builder: (_) => _TransferPicker(count: count));

class _TransferPicker extends ConsumerStatefulWidget {
  const _TransferPicker({required this.count});
  final int count;

  @override
  ConsumerState<_TransferPicker> createState() => _TransferPickerState();
}

class _TransferPickerState extends ConsumerState<_TransferPicker> {
  late final _targets = ref.read(cloudApiProvider).transferTargets();
  TransferTarget? _chosen;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return MamDialog(
      title: widget.count == 1 ? tr.libSendFileTo : tr.libSendNFilesTo(widget.count),
      icon: LucideIcons.send,
      actions: [
        MamButton(label: tr.libCancel, onPressed: () => Navigator.pop(context)),
        MamButton.primary(
          label: tr.libStartTransfer,
          icon: LucideIcons.send,
          onPressed: _chosen == null ? null : () => Navigator.pop(context, _chosen),
        ),
      ],
      body: FutureBuilder(
        future: _targets,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
              child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 1.5)),
            );
          }
          final list = snap.data ?? const <TransferTarget>[];
          if (list.isEmpty) {
            return Column(
              children: [
                Text(
                  tr.libNoDestinationsConfigured,
                  style: TextStyle(fontSize: MamType.base, fontWeight: FontWeight.w600, color: c.fg),
                ),
                const SizedBox(height: 4),
                Text(
                  tr.libAnAdministratorCanAddTargetLocations,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                ),
              ],
            );
          }
          final groups = [
            (tr.libTargetLocations, list.where((t) => t.kind == 'location').toList()),
            (tr.libFileServers, list.where((t) => t.kind == 'server').toList()),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (label, items) in groups)
                if (items.isNotEmpty) ...[
                  Text(label, style: MamType.label(context)),
                  const SizedBox(height: 4),
                  for (final t in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: GestureDetector(
                        onTap: () => setState(() => _chosen = t),
                        onDoubleTap: () => Navigator.pop(context, t),
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: _chosen == t ? c.surfaceSel : null,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: _chosen == t ? c.accent : c.line),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                t.kind == 'location' ? LucideIcons.server : LucideIcons.hardDrive,
                                size: 16,
                                color: t.kind == 'location' ? c.accent : c.fgFaint,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  t.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: MamType.sm),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              Text(
                tr.libFollowProgressUnderActivityTransfers,
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The folder settings dialog (`library/folder-settings.tsx`), at the page [tab] (`general`,
/// `processing`, `permissions`).
Future<void> showFolderSettings(
  BuildContext context, {
  required int id,
  required String name,
  String tab = 'general',
}) => showMamDialog<void>(
  context,
  builder: (_) => _FolderSettings(id: id, name: name, tab: tab),
);

class _FolderSettings extends StatefulWidget {
  const _FolderSettings({required this.id, required this.name, required this.tab});
  final int id;
  final String name;
  final String tab;

  @override
  State<_FolderSettings> createState() => _FolderSettingsState();
}

class _FolderSettingsState extends State<_FolderSettings> {
  late String _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      PreviewTab(
        id: 'general',
        label: 'General',
        content: _GeneralTab(id: widget.id),
      ),
      PreviewTab(
        id: 'processing',
        label: tr.libProcessing,
        content: _ProcessingTab(id: widget.id),
      ),
      PreviewTab(
        id: 'permissions',
        label: tr.libPermissions,
        content: _PermissionsTab(id: widget.id),
      ),
    ];
    final tab = tabs.firstWhere((t) => t.id == _tab, orElse: () => tabs.first);
    return MamDialog(
      title: tr.libFolderSettingsN(widget.name),
      icon: LucideIcons.settings2,
      size: MamDialogSize.lg,
      padBody: false,
      body: SizedBox(
        height: (MediaQuery.sizeOf(context).height * 0.7).clamp(0, 560).toDouble(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PreviewTabStrip(tabs: tabs, selected: tab.id, onSelected: (id) => setState(() => _tab = id)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: KeyedSubtree(key: ValueKey(tab.id), child: tab.content),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A titled group of fields (`FieldGroup`): a hairline frame with the caption in its edge.
class FieldGroup extends StatelessWidget {
  const FieldGroup({super.key, required this.title, required this.children, this.actions});
  final String title;
  final List<Widget> children;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(border: Border.all(color: c.line)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, w) in children.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                    child: w,
                  ),
              ],
            ),
          ),
          Positioned(
            left: 8,
            top: -7,
            child: Container(
              color: c.surface1,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Text(title, style: MamType.label(context)),
                  if (actions != null) ...[const SizedBox(width: 8), actions!],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Loads one page of settings and saves it on its own, with Revert / Save at the bottom.
class _Section extends ConsumerStatefulWidget {
  const _Section({required this.id, required this.name, required this.builder, this.prepare});

  final int id;

  /// `General` or `FileProcessing`.
  final String name;
  final List<Widget> Function(JsonMap value, void Function(JsonMap patch) patch) builder;
  final JsonMap Function(JsonMap value)? prepare;

  @override
  ConsumerState<_Section> createState() => _SectionState();
}

class _SectionState extends ConsumerState<_Section> {
  JsonMap? _loaded;
  JsonMap? _draft;
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final v = await ref.read(cloudApiProvider).folderSection(widget.name, widget.id);
      if (mounted) {
        setState(() {
          _loaded = v;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    final v = _draft;
    if (v == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(cloudApiProvider).saveFolderSection(widget.name, widget.id, widget.prepare?.call(v) ?? v);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.libFolderSettingsSaved)));
      setState(() {
        _loaded = v;
        _draft = null;
      });
      refreshCloudFrom(ref);
    } on CloudException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr.libCouldNotSaveTheFolderSettings(e.message))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              style: TextStyle(color: c.danger, fontSize: MamType.sm),
            ),
            const SizedBox(height: 8),
            MamButton(label: tr.libRetry, size: MamButtonSize.sm, onPressed: () => unawaited(_load())),
          ],
        ),
      );
    }
    final value = _draft ?? _loaded;
    if (value == null) {
      return const Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 1.5)));
    }
    final dirty = _draft != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: ListView(children: widget.builder(value, (p) => setState(() => _draft = {...value, ...p})))),
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              if (dirty)
                Text(
                  tr.libUnsavedChanges,
                  style: TextStyle(fontSize: MamType.xs, color: c.warn),
                ),
              const Spacer(),
              MamButton(label: tr.libRevert, onPressed: dirty ? () => setState(() => _draft = null) : null),
              const SizedBox(width: 8),
              MamButton.primary(
                label: tr.libSave,
                icon: LucideIcons.save,
                onPressed: dirty && !_busy ? () => unawaited(_save()) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GeneralTab extends StatelessWidget {
  const _GeneralTab({required this.id});
  final int id;

  @override
  Widget build(BuildContext context) => _Section(
    id: id,
    name: 'General',
    builder: (v, patch) => [
      FieldGroup(
        title: tr.libPlayout,
        children: [
          MamField(
            label: tr.libPlaylistFolder,
            hint: "Show this folder's media in the playout scheduler.",
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: MamSwitch(
                value: v['is_playlist_folder'] == true,
                onChanged: (x) => patch({'is_playlist_folder': x}),
              ),
            ),
          ),
          MamField(
            label: tr.libUseAsPlaylistCategory,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: MamSwitch(
                value: v['use_as_playlist_category'] == true,
                onChanged: (x) => patch({'use_as_playlist_category': x}),
              ),
            ),
          ),
          MamField(
            label: tr.libBlockFileTransfers,
            hint: tr.libMediaInThisFolderCannotBe,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: MamSwitch(
                value: v['disable_file_transfer'] == true,
                onChanged: (x) => patch({'disable_file_transfer': x}),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      FieldGroup(
        title: tr.libAppearance,
        children: [
          MamField(
            label: tr.libFolderColour,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (hex, name) in webFolderColors.skip(1))
                  Tooltip(
                    message: name,
                    child: GestureDetector(
                      onTap: () => patch({'color': hex}),
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: parseHexColor(hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: (v['color'] ?? '') == hex ? context.mam.fg : context.mam.lineStrong,
                            width: (v['color'] ?? '') == hex ? 2 : 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                if ('${v['color'] ?? ''}'.isNotEmpty)
                  MamButton(
                    label: tr.libDefault,
                    size: MamButtonSize.xs,
                    variant: MamButtonVariant.ghost,
                    onPressed: () => patch({'color': ''}),
                  ),
              ],
            ),
          ),
        ],
      ),
    ],
  );
}

class _ProcessingTab extends ConsumerWidget {
  const _ProcessingTab({required this.id});
  final int id;

  static String _time(Object? v) {
    final s = '${v ?? ''}';
    return RegExp(r'^\d{2}:\d{2}').hasMatch(s) ? s.padRight(8, ':00').substring(0, 8) : '00:00:00';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FutureBuilder(
    future: ref.read(cloudApiProvider).transcodePresets().catchError((_) => <TranscodePreset>[]),
    builder: (context, presets) => _Section(
      id: id,
      name: 'FileProcessing',
      prepare: (v) => {
        ...v,
        'schedule_start': v['options'] == 1 ? _time(v['schedule_start']) : '00:00:00',
        'schedule_end': v['options'] == 1 ? _time(v['schedule_end']) : '00:00:00',
      },
      builder: (v, patch) {
        int n(String k, int d) => v[k] is num ? (v[k] as num).toInt() : d;
        return [
          FieldGroup(
            title: tr.libWhenNewFilesArrive,
            children: [
              MamField(
                label: tr.libProcessing,
                child: MamSelect<int>(
                  value: n('options', 0),
                  options: [(0, tr.libProcessImmediately), (1, tr.libProcessInATimeWindow), (2, tr.libProcessManually)],
                  onChanged: (x) => patch({'options': x}),
                ),
              ),
              if (n('options', 0) == 1)
                MamField(
                  label: tr.libTimeWindow,
                  hint: tr.libProxiesThumbnailsAndFingerprintsRunBetween,
                  child: Text(
                    '${_time(v['schedule_start'])} – ${_time(v['schedule_end'])}',
                    style: MamType.mono(size: MamType.sm),
                  ),
                ),
              MamField(
                label: tr.libPriority,
                child: MamSelect<int>(
                  value: n('priority', 2),
                  options: [(1, tr.libHigh), (2, tr.libNormal), (3, tr.libLow), (4, tr.libManual)],
                  onChanged: (x) => patch({'priority': x}),
                ),
              ),
              MamField(
                label: tr.libSameFileAgain,
                hint: tr.libWhatHappensWhenAFileWith,
                child: MamSelect<int>(
                  value: n('overwrite_action', 0),
                  options: [
                    (0, tr.libSkipTheNewFile),
                    (1, tr.libOverwriteTheExistingAsset),
                    (2, tr.libCreateANewVersion),
                  ],
                  onChanged: (x) => patch({'overwrite_action': x}),
                ),
              ),
              MamField(
                label: tr.libQualityCheck,
                child: Row(
                  children: [
                    MamSwitch(value: v['qc'] == true, onChanged: (x) => patch({'qc': x})),
                    const SizedBox(width: 8),
                    Text(tr.libRunAutomaticQc, style: TextStyle(fontSize: MamType.sm)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FieldGroup(
            title: tr.libTranscoding,
            children: [
              MamField(
                label: tr.libTranscodePreset,
                child: MamSelect<int>(
                  value: n('id_transcode_preset', 0),
                  options: [
                    (0, tr.libDoNotTranscode),
                    for (final p in presets.data ?? const <TranscodePreset>[]) (p.id, p.title),
                  ],
                  onChanged: (x) => patch({'id_transcode_preset': x}),
                ),
              ),
              MamField(
                label: tr.libWhileUploading,
                child: Row(
                  children: [
                    MamSwitch(
                      value: v['transcode_while_uploading'] == true,
                      onChanged: n('id_transcode_preset', 0) == 0
                          ? null
                          : (x) => patch({'transcode_while_uploading': x}),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        tr.libStartTranscodingBeforeTheUploadFinishes,
                        style: TextStyle(fontSize: MamType.sm),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ];
      },
    ),
  );
}

Map<String, String> get _permissionLabels => {
  'canRead': tr.libView,
  'canWrite': tr.libAdd,
  'canEdit': tr.libEdit,
  'canDelete': tr.libDelete,
  'canDownload': tr.libDownload,
  'canDownloadProxy': tr.libDownloadProxy,
  'canArchive': tr.libArchive,
  'canBroadcast': tr.libBroadcast,
};

class _PermissionsTab extends ConsumerStatefulWidget {
  const _PermissionsTab({required this.id});
  final int id;

  @override
  ConsumerState<_PermissionsTab> createState() => _PermissionsTabState();
}

class _PermissionsTabState extends ConsumerState<_PermissionsTab> {
  List<FolderGrant>? _grants;
  List<ProjectUser> _users = const [];
  List<UserGroup> _groups = const [];
  final _pending = <FolderGrant>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = ref.read(cloudApiProvider);
    try {
      final grants = await api.folderGrants(widget.id);
      final users = await api.projectUsers().catchError((_) => <ProjectUser>[]);
      final groups = await api.groups().catchError((_) => <UserGroup>[]);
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

  String _who(FolderGrant g) {
    if (g.group != null && g.group != 0) {
      return _groups.where((x) => x.id == g.group).firstOrNull?.name ?? '#${g.group}';
    }
    final u = _users.where((x) => x.id == g.user).firstOrNull;
    return u?.displayName ?? '#${g.user}';
  }

  Future<void> _save(FolderGrant g) async {
    try {
      await ref.read(cloudApiProvider).saveFolderGrant(g);
      _pending.removeWhere((p) => p.key == g.key);
      await _load();
    } on CloudException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr.libCouldNotSaveThePermissionN(e.message))));
      }
    }
  }

  void _setAll(FolderGrant g, bool Function(String p) on) =>
      unawaited(_save(g.copyWith({for (final p in folderPermissions) p: on(p)})));

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    if (_error != null) {
      return Center(
        child: Text(_error!, style: TextStyle(color: c.danger)),
      );
    }
    final grants = _grants;
    final rows = [...?grants, ..._pending.where((p) => !(grants ?? const []).any((g) => g.key == p.key))];
    final free = [
      for (final g in _groups)
        if (!rows.any((r) => r.group == g.id)) ('g${g.id}', tr.libGroupN(g.name)),
      for (final u in _users)
        if (!rows.any((r) => r.user == u.id && (r.group ?? 0) == 0)) ('u${u.id}', tr.libUserN(u.displayName)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr.libFolderPermissionsReplaceTheProjectPermissions,
          style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            SizedBox(
              width: 224,
              child: Builder(
                builder: (b) => MamButton(
                  label: tr.libGrantAccessTo,
                  trailingIcon: LucideIcons.chevronDown,
                  size: MamButtonSize.sm,
                  onPressed: free.isEmpty
                      ? null
                      : () => unawaited(
                          showMamMenuAt(
                            b,
                            entries: [
                              for (final (key, label) in free)
                                MamMenuItem(
                                  label: label,
                                  onSelect: () {
                                    final n = int.parse(key.substring(1));
                                    setState(
                                      () => _pending.add(
                                        FolderGrant(
                                          bin: widget.id,
                                          user: key.startsWith('u') ? n : null,
                                          group: key.startsWith('g') ? n : null,
                                          rights: {for (final p in folderPermissions) p: p == 'canRead'},
                                        ),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: c.line),
              borderRadius: BorderRadius.circular(6),
            ),
            clipBehavior: Clip.antiAlias,
            child: grants == null
                ? const Center(
                    child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 1.5)),
                  )
                : MamDataGrid<FolderGrant>(
                    rows: rows,
                    rowId: (g) => g.key,
                    storageKey: 'folder.permissions',
                    rowHeight: 30,
                    empty: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              tr.libThisFolderUsesTheProjectPermissions,
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: MamType.base, color: c.fg),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr.libGrantAccessToAUserOr,
                              style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                    columns: [
                      GridColumn(
                        id: 'who',
                        header: tr.libUserOrGroup,
                        width: 200,
                        text: _who,
                        cell: (context, g) => Row(
                          children: [
                            TonePill(label: (g.group ?? 0) != 0 ? tr.libGroup : tr.libUser, info: (g.group ?? 0) != 0),
                            const SizedBox(width: 6),
                            Flexible(child: Text(_who(g), overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                      for (final p in folderPermissions)
                        GridColumn(
                          id: p,
                          header: _permissionLabels[p]!,
                          width: 84,
                          sortable: false,
                          align: TextAlign.center,
                          cell: (context, g) => Checkbox(
                            value: g.rights[p] ?? false,
                            visualDensity: VisualDensity.compact,
                            onChanged: (x) => unawaited(_save(g.copyWith({p: x ?? false}))),
                          ),
                        ),
                    ],
                    rowMenu: (g, _) => [
                      MamMenuLabel(_who(g)),
                      MamMenuItem(label: tr.libGrantEverything, onSelect: () => _setAll(g, (_) => true)),
                      MamMenuItem(label: tr.libViewOnly, onSelect: () => _setAll(g, (p) => p == 'canRead')),
                      MamMenuItem(
                        label: tr.libViewAndDownload,
                        onSelect: () =>
                            _setAll(g, (p) => p == 'canRead' || p == 'canDownload' || p == 'canDownloadProxy'),
                      ),
                      const MamMenuSeparator(),
                      MamMenuItem(
                        label: tr.libRevokeEverything,
                        danger: true,
                        onSelect: () => _setAll(g, (_) => false),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

/// What an empty library (or folder) shows (`library/empty-state.tsx`): four media tiles
/// around an upload arrow, what goes here and the one or two actions that fill it.
class LibraryEmptyState extends StatelessWidget {
  const LibraryEmptyState({super.key, required this.library, required this.onNewFolder, required this.onUpload});

  /// The whole library (no folders yet) rather than one folder.
  final bool library;
  final VoidCallback onNewFolder;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    Widget tile(IconData icon, Color color, double turns) => Transform.rotate(
      angle: turns * 3.14159 / 180,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: c.surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.line),
          boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
        ),
        child: Icon(icon, size: 20, color: color),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight < 360 ? 360 : box.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 144,
                      height: 144,
                      child: Stack(
                        children: [
                          Positioned(top: 0, left: 8, child: tile(LucideIcons.film, c.typeVideo, -6)),
                          Positioned(top: 4, right: 4, child: tile(LucideIcons.image, c.typeImage, 6)),
                          Positioned(bottom: 4, left: 0, child: tile(LucideIcons.music, c.typeAudio, 3)),
                          Positioned(bottom: 0, right: 12, child: tile(LucideIcons.fileText, c.typeDoc, -3)),
                          Center(
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: c.accent,
                                shape: BoxShape.circle,
                                boxShadow: c.shadowPop,
                              ),
                              child: const Icon(LucideIcons.uploadCloud, size: 28, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      library ? tr.libYourLibraryIsEmpty : tr.libThisFolderIsEmpty,
                      style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: c.fg),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 384),
                      child: Text(
                        library ? tr.libStartWithAFolderForA : tr.libUploadVideoPhotosAudioAndDocuments,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: library
                          ? [
                              MamButton.primary(
                                label: tr.libCreateYourFirstFolder,
                                icon: LucideIcons.folderPlus,
                                onPressed: onNewFolder,
                              ),
                              MamButton(label: tr.libUploadFiles, icon: LucideIcons.uploadCloud, onPressed: onUpload),
                            ]
                          : [
                              MamButton.primary(
                                label: tr.libUploadFiles,
                                icon: LucideIcons.uploadCloud,
                                onPressed: onUpload,
                              ),
                              MamButton(label: tr.libNewFolder, icon: LucideIcons.folderPlus, onPressed: onNewFolder),
                            ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      library ? tr.libTipYouCanAlsoDragFiles : tr.libTipDropFilesOrWholeFolders,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Transcode folder (`library/transcode-folder-dialog.tsx`): checks the folder's preset first,
/// so a missing one is explained (with a way to set it) before anything is queued, then queues
/// one job per file.
Future<void> showTranscodeFolder(BuildContext context, {required int id, required String name}) =>
    showMamDialog<void>(context, builder: (_) => _TranscodeFolder(id: id, name: name));

class _TranscodeFolder extends ConsumerStatefulWidget {
  const _TranscodeFolder({required this.id, required this.name});
  final int id;
  final String name;

  @override
  ConsumerState<_TranscodeFolder> createState() => _TranscodeFolderState();
}

class _TranscodeFolderState extends ConsumerState<_TranscodeFolder> {
  static final _noPresetText = RegExp(r"no transcode preset|preset.*(not|isn't) set", caseSensitive: false);

  late Future<JsonMap> _options = _load();
  late final Future<List<TranscodePreset>> _presets =
      ref.read(cloudApiProvider).transcodePresets().catchError((_) => <TranscodePreset>[]);
  var _busy = false;
  var _noPreset = false;
  String _error = '';

  Future<JsonMap> _load() => ref.read(cloudApiProvider).folderSection('FileProcessing', widget.id);

  void _choosePreset() {
    Navigator.pop(context);
    unawaited(showFolderSettings(context, id: widget.id, name: widget.name, tab: 'processing'));
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final data = await ref.read(cloudApiProvider).client.put('Bin/createTranscodeJobs', query: {'id_bin': widget.id});
      final n = data is List ? data.length : 0;
      if (!mounted) return;
      Navigator.pop(context);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            n > 0
                ? '${n == 1 ? tr.browseOneTranscodeJobQueued : tr.browseNTranscodeJobsQueued(n)} ${tr.browseFilesInNAreTranscoded(widget.name)}'
                : '${tr.browseNothingToTranscode} ${tr.browseNoFileInNNeedsTranscoding(widget.name)}',
          ),
        ),
      );
    } on CloudException catch (e) {
      if (!mounted) return;
      setState(() => _noPresetText.hasMatch(e.message) ? _noPreset = true : _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return FutureBuilder<JsonMap>(
      future: _options,
      builder: (context, options) {
        final presetId = (options.data?['id_transcode_preset'] as num?)?.toInt() ?? 0;
        final missing = _noPreset || (options.hasData && presetId == 0);
        final Widget body;
        if (options.connectionState != ConnectionState.done) {
          body = MamLoading(label: tr.browseCheckingTheFoldersTranscodeSettings);
        } else if (options.hasError) {
          body = MamErrorState(
            message: '${options.error}',
            what: tr.browseTheFoldersProcessingOptions,
            onRetry: () => setState(() => _options = _load()),
          );
        } else if (missing) {
          body = Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: c.warn.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: c.warn.withValues(alpha: 0.4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.alertTriangle, size: 16, color: c.warn),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${tr.browseThisFolderHasNoTranscodePreset}\n',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: tr.browseChooseOneInTheFoldersFileProcessing),
                      ],
                    ),
                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                  ),
                ),
              ],
            ),
          );
        } else {
          final priority = (options.data?['priority'] as num?)?.toInt() ?? 0;
          Widget row(String term, Widget value) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Text(term, style: TextStyle(fontSize: MamType.sm, color: c.fgFaint)),
                const SizedBox(width: 12),
                const Spacer(),
                value,
              ],
            ),
          );
          body = Semantics(
            label: tr.browseTranscodeSettings,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: c.line),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  row(
                    tr.browsePreset,
                    FutureBuilder<List<TranscodePreset>>(
                      future: _presets,
                      builder: (context, presets) {
                        final preset = presets.data?.where((p) => p.id == presetId).firstOrNull;
                        return Text(
                          preset?.title ??
                              (presets.connectionState != ConnectionState.done
                                  ? tr.browseLoading
                                  : tr.browsePresetN(presetId)),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                        );
                      },
                    ),
                  ),
                  if (priority > 0) ...[
                    Divider(height: 1, color: c.line),
                    row(
                      tr.browsePriority,
                      Text(
                        switch (priority) {
                          1 => tr.browsePriorityHigh,
                          2 => tr.browsePriorityNormal,
                          3 => tr.browsePriorityLow,
                          4 => tr.browsePriorityManual,
                          _ => '$priority',
                        },
                        style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        return MamDialog(
          icon: LucideIcons.repeat2,
          title: tr.browseTranscodeFolder,
          description: tr.browseQueueATranscodeJobForEvery(widget.name),
          onClose: _busy ? () {} : null,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              body,
              if (_error.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(_error, style: TextStyle(fontSize: MamType.sm, color: c.danger)),
              ],
            ],
          ),
          actions: [
            MamButton(
              label: context.l10n.cancel,
              onPressed: _busy ? null : () => Navigator.pop(context),
            ),
            if (missing)
              MamButton.primary(icon: LucideIcons.slidersHorizontal, label: tr.browseChooseAPreset, onPressed: _choosePreset)
            else
              MamButton.primary(
                icon: LucideIcons.repeat2,
                label: _busy ? tr.browseQueuing : tr.browseTranscode,
                onPressed: _busy || !options.hasData ? null : () => unawaited(_start()),
              ),
          ],
        );
      },
    );
  }
}
