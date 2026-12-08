import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';
import 'ops_common.dart';

/// Actions the history can be filtered by (the web's `HISTORY_ACTIONS`).
const historyActions = [
  'Create_Asset', 'Edit_Asset', 'Rename_Asset', 'Delete_Asset', 'Delete_Asset_Permanently', 'Restore_Asset', //
  'Restore_Asset_From_Archive', 'Create_Bin', 'Rename_Bin', 'Edit_Bin', 'Delete_Bin', 'Delete_Bin_Permanently',
  'Restore_Bin', 'Change_Bin_Property', 'Change_Thumbnail', 'Create_Trimpoint', 'Delete_Trimpoint', 'Add_Tag',
  'Edit_Tag', 'Delete_Tag', 'Save_Metadata_Changes', 'File_Download', 'File_Transfer', 'Send_to_Archive',
  'Create_Archive_job', 'Delete_Archive_job', 'Create_User', 'Edit_User', 'Delete_User', 'Create_Group',
  'Edit_Group', 'Delete_Group', 'Create_Usergroup', 'Delete_Usergroup', 'Authorization_Settings',
  'Add_Authorization', 'Remove_Authorization', 'Delete_Group_Authorization', 'Delete_User_Authorization',
  'Create_Metadata', 'Delete_Metadata', 'Create_Metadata_Group', 'Update_Metadata_Group', 'Delete_Metadata_Group',
  'Create_Format', 'Delete_Format', 'Create_Process_Server', 'Edit_Process_Server', 'Delete_Process_Server',
  'Create_FileServer', 'Edit_FileServer', 'Delete_FileServer', 'Create_Target_Location', 'Edit_Target_Location',
  'Delete_Target_Location', 'Save_Project_Settings', 'Create_Playlist', 'Edit_Playlist', 'Delete_Playlist',
  'Watch_Folder_Operations', 'Watch_Folder_Settings',
];

/// The tone of an action: deletions red, creations green, edits blue (the web's `actionTone`).
Tone actionTone(String action) {
  final a = action.toLowerCase();
  if (a.contains('delete') || a.contains('remove')) return Tone.danger;
  if (a.contains('create') || a.contains('add')) return Tone.ready;
  if (['edit', 'update', 'rename', 'save', 'change'].any(a.contains)) return Tone.info;
  return Tone.neutral;
}

/// Who did what, when (the web's `HistoryLog`): the project's audit trail, paged on the server.
class HistoryLogView extends ConsumerStatefulWidget {
  const HistoryLogView({super.key});

  @override
  ConsumerState<HistoryLogView> createState() => _HistoryLogViewState();
}

class _HistoryLogViewState extends ConsumerState<HistoryLogView> {
  static const page = 50;

  var _range = OpsRange.last(const Duration(days: 7));
  String? _action;
  bool? _result;
  var _text = '';
  var _offset = 0;
  List<CloudHistoryEntry>? _items;
  var _total = 0;
  String? _error;
  var _forbidden = false;
  var _fetching = false;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _fetching = true);
    final (from, to) = _range.query;
    try {
      final (items, total, _) = await ref
          .read(cloudApiProvider)
          .historyPage(page: _offset ~/ page, size: page, action: _action, from: from, to: to);
      if (mounted) {
        setState(() {
          _items = items;
          _total = total;
          _error = null;
          _updatedAt = DateTime.now();
        });
      }
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _forbidden = e.status == 403;
        });
      }
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  void _reset(VoidCallback change) {
    setState(() {
      change();
      _offset = 0;
    });
    unawaited(_load());
  }

  void _open(CloudHistoryEntry e) {
    final id = e.assetId;
    if (id != null) unawaited(context.push('/asset?id=$id'));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    ref.listen(cloudAccountProvider.select((a) => a.project?.id), (_, _) => unawaited(_load()));
    final q = _text.trim().toLowerCase();
    final rows = [
      for (final e in _items ?? const <CloudHistoryEntry>[])
        if ((_result == null || e.ok == _result) &&
            (q.isEmpty || [e.action, e.description, e.objectId ?? '', e.user].any((v) => v.toLowerCase().contains(q))))
          e,
    ];
    final actions = {...historyActions, ...?_items?.map((e) => e.action).where((a) => a.isNotEmpty)}.toList()
      ..sort((a, b) => formatToken(a).compareTo(formatToken(b)));

    final columns = <MamGridColumn<CloudHistoryEntry>>[
      MamGridColumn(
        id: 'action',
        header: l10n.pgColActivity,
        width: 200,
        value: (e) => formatToken(e.action),
        cell: (context, e) => ToneBadge(formatToken(e.action), tone: actionTone(e.action)),
      ),
      MamGridColumn(id: 'user', header: l10n.pgColUser, width: 150, value: (e) => e.user),
      MamGridColumn(
        id: 'result',
        header: l10n.pgColResult,
        width: 90,
        value: (e) => e.ok,
        cell: (context, e) =>
            Text(e.ok ? l10n.pgHistSucceeded : l10n.pgHistFailed, style: TextStyle(color: e.ok ? c.ready : c.danger)),
      ),
      MamGridColumn(
        id: 'details',
        header: l10n.pgColDetails,
        width: 420,
        value: (e) => e.parsed.subject,
        cell: (context, e) {
          final d = e.parsed;
          return Row(
            children: [
              if (d.kind != null) ...[
                Text(
                  d.kind!,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(child: Text(d.subject, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (d.detail != null) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '· ${d.detail}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                  ),
                ),
              ],
            ],
          );
        },
      ),
      MamGridColumn(
        id: 'ref',
        header: l10n.pgColReference,
        width: 150,
        mono: true,
        value: (e) => e.objectId ?? '',
        cell: (context, e) {
          final r = e.reference;
          return Text(
            r == null ? '—' : '${r.label} ${r.value}',
            style: MamType.mono(size: MamType.sm, color: c.fg),
          );
        },
      ),
      MamGridColumn(
        id: 'date',
        header: l10n.pgColTime,
        width: 160,
        mono: true,
        value: (e) => e.date,
        cell: (context, e) => Text(
          formatDateTime(e.date),
          style: MamType.mono(size: MamType.sm, color: c.fg),
        ),
      ),
    ];

    final compact = opsCompact(context);
    final pager = MamPager(
      offset: _offset,
      limit: page,
      total: _total,
      busy: _fetching,
      compact: compact,
      onOffset: (o) {
        setState(() => _offset = o);
        unawaited(_load());
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (compact) ...[
          // Phones: two rows; the action and the result as menus.
          OpsToolbar(
            row: true,
            filters: [
              OpsRangeBar(value: _range, onChanged: (r) => _reset(() => _range = r)),
              Flexible(
                child: ToolbarMenuButton(
                  icon: LucideIcons.listFilter,
                  tooltip: l10n.pgColActivity,
                  label: _action == null ? l10n.pgHistAllActions : formatToken(_action!),
                  entries: () => [
                    MamMenuItem(label: l10n.pgHistAllActions, checked: _action == null, onSelect: () => _reset(() => _action = null)),
                    for (final a in actions)
                      MamMenuItem(label: formatToken(a), checked: _action == a, onSelect: () => _reset(() => _action = a)),
                  ],
                ),
              ),
            ],
            trailing: [
              ToolbarMenuButton(
                icon: _result == false ? LucideIcons.xCircle : LucideIcons.checkCircle,
                tooltip: l10n.pgColResult,
                active: _result != null,
                entries: () => [
                  MamMenuItem(label: l10n.pgHistAllResults, checked: _result == null, onSelect: () => setState(() => _result = null)),
                  MamMenuItem(label: l10n.pgHistSucceeded, checked: _result == true, onSelect: () => setState(() => _result = true)),
                  MamMenuItem(label: l10n.pgHistFailed, checked: _result == false, onSelect: () => setState(() => _result = false)),
                ],
              ),
              OpsFreshness(updatedAt: _updatedAt, fetching: _fetching, onRefresh: () => unawaited(_load())),
            ],
          ),
          OpsToolbar(
            row: true,
            filters: [
              Expanded(
                child: MamFilterInput(
                  width: double.infinity,
                  placeholder: l10n.pgHistFilter,
                  onChanged: (v) => setState(() => _text = v),
                ),
              ),
            ],
            trailing: [pager],
          ),
        ] else ...[
        OpsToolbar(
          filters: [
            OpsRangeBar(value: _range, onChanged: (r) => _reset(() => _range = r)),
            MamFormSelect<String?>(
              width: 208,
              value: _action,
              semanticLabel: l10n.pgColActivity,
              options: [MamOption(null, l10n.pgHistAllActions), for (final a in actions) MamOption(a, formatToken(a))],
              onChanged: (v) => _reset(() => _action = v),
            ),
          ],
          trailing: [OpsFreshness(updatedAt: _updatedAt, fetching: _fetching, onRefresh: () => unawaited(_load()))],
        ),
        OpsToolbar(
          filters: [
            MamSegmented<bool?>(
              segments: [
                MamSegment(value: null, label: l10n.pgHistAllResults),
                MamSegment(value: true, label: l10n.pgHistSucceeded),
                MamSegment(value: false, label: l10n.pgHistFailed),
              ],
              selected: _result,
              onChanged: (v) => setState(() => _result = v),
            ),
            MamFilterInput(placeholder: l10n.pgHistFilter, onChanged: (v) => setState(() => _text = v)),
          ],
          trailing: [pager],
        ),
        ],
        Expanded(
          child: _error != null && _items == null
              ? MamErrorState(
                  message: _error!,
                  what: l10n.pgHistWhat,
                  forbidden: _forbidden,
                  onRetry: () => unawaited(_load()),
                )
              : MamPageGrid<CloudHistoryEntry>(
                  storageKey: 'history',
                  exportName: 'activity-log',
                  data: rows,
                  loading: _items == null,
                  columns: columns,
                  rowHeight: 28,
                  // Phones: the search above filters the rows; no second filter row.
                  toolbar: !compact,
                  rowId: (e) => '${e.id}',
                  multiSelect: false,
                  onActivate: _open,
                  rowMenu: (row, _) => [
                    if (row.assetId != null) ...[
                      MamMenuItem(
                        label: l10n.pgHistOpenAsset,
                        icon: LucideIcons.externalLink,
                        onSelect: () => _open(row),
                      ),
                      const MamMenuSeparator(),
                    ],
                    MamMenuItem(
                      label: l10n.pgHistCopyDetails,
                      icon: LucideIcons.copy,
                      onSelect: () => unawaited(
                        Clipboard.setData(
                          ClipboardData(
                            text:
                                '${formatDateTime(row.date)}\t${row.user}\t${formatToken(row.action)}\t${row.parsed.subject}',
                          ),
                        ),
                      ),
                    ),
                  ],
                  empty: MamEmpty(title: l10n.pgHistEmpty, body: l10n.pgHistEmptyBody),
                ),
        ),
      ],
    );
  }
}
