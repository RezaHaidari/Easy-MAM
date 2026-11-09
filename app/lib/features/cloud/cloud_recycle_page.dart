import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api.dart';
import '../../data/cloud/cloud_api_more.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/results/selection.dart';
import '../../shared/ui/results/selection_bar.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/page_header.dart';
import 'cloud_account.dart';
import 'widgets/cloud_widgets.dart';

/// The project's recycle bin: deleted files, to restore or delete for good (which the
/// server may ask to approve with an authenticator code).
class CloudRecyclePage extends ConsumerStatefulWidget {
  const CloudRecyclePage({super.key});

  @override
  ConsumerState<CloudRecyclePage> createState() => _CloudRecyclePageState();
}

class _CloudRecyclePageState extends ConsumerState<CloudRecyclePage> {
  List<CloudAsset>? _items;
  String? _error;
  final _selection = SelectionController();

  @override
  void initState() {
    super.initState();
    _selection.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await ref.read(cloudApiProvider).recycleBin();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
      _selection.retain((id) => items.any((a) => '${a.id}' == id));
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  List<int> get _chosen => [for (final id in _selection.ids) int.parse(id)];

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _restore(List<int> ids) async {
    final l10n = context.l10n;
    try {
      await ref.read(cloudApiProvider).restore(ids);
      _selection.clear();
      if (mounted) _say(l10n.recycleRestored(ids.length));
    } on CloudException catch (e) {
      if (mounted) _say(e.message);
    }
    await _load();
  }

  Future<void> _purge(List<int> ids) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.recycleDeleteTitle(ids.length),
      message: l10n.recycleDeleteBody,
      confirmLabel: l10n.recycleDeleteForever,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final api = ref.read(cloudApiProvider);
    try {
      await api.purge(ids);
    } on CloudException catch (e) {
      if (!e.mfaRequired || e.scope == null || !mounted) {
        if (mounted) _say(e.message);
        return;
      }
      // The server wants approval: set up or ask for a code, then send once more with the proof.
      final setUp = e.code == 'mfa_setup_required' || !await api.mfaEnabled().catchError((_) => true);
      if (!mounted) return;
      final proof = await approveWithAuthenticator(context, api, scope: e.scope!, setUp: setUp);
      if (proof == null) return;
      try {
        await api.purge(ids, proof: proof);
      } on CloudException catch (e) {
        if (mounted) _say(e.message);
        return;
      }
    }
    _selection.clear();
    if (mounted) _say(l10n.recycleDeleted(ids.length));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final items = _items;
    final header = _selection.isNotEmpty
        ? SelectionBar(
            count: _selection.count,
            onClear: _selection.clear,
            onSelectAll: items == null ? null : () => _selection.select([for (final a in items) '${a.id}']),
            actions: [
              SelectionAction(
                icon: LucideIcons.rotateCcw,
                label: l10n.recycleRestore,
                onPressed: (_) => unawaited(_restore(_chosen)),
              ),
              SelectionAction(
                icon: LucideIcons.trash2,
                label: l10n.recycleDeleteForever,
                danger: true,
                onPressed: (_) => unawaited(_purge(_chosen)),
              ),
            ],
          )
        : PageHeader(
            title: l10n.recycleTitle,
            subtitle: l10n.recycleSubtitle,
            actions: [
              MamButton.icon(icon: LucideIcons.refreshCw, tooltip: l10n.refresh, onPressed: () => unawaited(_load())),
            ],
          );
    Widget body;
    if (_error != null) {
      body = Center(
        child: Text(_error!, style: TextStyle(color: c.danger)),
      );
    } else if (items == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (items.isEmpty) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.trash2, size: 32, color: c.fgFaint),
            const SizedBox(height: Gap.md),
            Text(l10n.recycleEmpty, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: c.fgFaint)),
          ],
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(context.gutterOf, 0, context.gutterOf, Gap.xl),
          itemCount: items.length,
          separatorBuilder: (_, _) => Divider(height: 1, color: c.line),
          itemBuilder: (context, i) {
            final a = items[i];
            final id = '${a.id}';
            final selected = _selection.contains(id);
            return ContextMenuRegion<int>(
              title: a.name,
              items: (_) => [
                NativeMenuItem(value: 0, icon: Icons.restore_rounded, label: l10n.recycleRestore),
                NativeMenuItem(
                  value: 1,
                  icon: Icons.delete_forever_outlined,
                  label: l10n.recycleDeleteForever,
                  destructive: true,
                ),
              ],
              onSelected: (v) => unawaited(v == 0 ? _restore([a.id]) : _purge([a.id])),
              child: Material(
                color: selected ? c.surfaceSel : Colors.transparent,
                borderRadius: BorderRadius.circular(MamRadius.button),
                child: ListTile(
                  onTap: () => isDesktopPlatform
                      ? _selection.click(id, i, idAt: (j) => j < items.length ? '${items[j].id}' : null)
                      : _selection.toggle(id, i),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(width: 64, height: 36, child: CloudThumbnail(asset: a, width: 160)),
                  ),
                  title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    [
                      if (a.format.isNotEmpty) a.format,
                      if (a.durationSec > 0) formatClock(a.durationSec),
                      if (a.size > 0) formatBytes(a.size),
                    ].join(' · '),
                    style: MamType.mono(size: MamType.xs, color: c.fgFaint),
                  ),
                  trailing: isDesktopPlatform
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MamButton(
                              label: l10n.recycleRestore,
                              size: MamButtonSize.sm,
                              onPressed: () => unawaited(_restore([a.id])),
                            ),
                            const SizedBox(width: 6),
                            MamButton.icon(
                              icon: LucideIcons.trash2,
                              tooltip: l10n.recycleDeleteForever,
                              variant: MamButtonVariant.danger,
                              size: MamButtonSize.sm,
                              onPressed: () => unawaited(_purge([a.id])),
                            ),
                          ],
                        )
                      : Icon(
                          selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                          color: selected ? c.accent : c.fgFaint,
                        ),
                ),
              ),
            );
          },
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(child: body),
      ],
    );
  }
}

extension on BuildContext {
  double get gutterOf => MediaQuery.sizeOf(this).width < 600 ? Gap.lg : Gap.xl;
}

/// Asks for an authenticator code to approve [scope] (setting the authenticator up first
/// when [setUp]); the single-use proof, or null when cancelled.
Future<String?> approveWithAuthenticator(
  BuildContext context,
  CloudApi api, {
  required String scope,
  required bool setUp,
}) => showMamDialog<String>(
  context,
  builder: (_) => _MfaDialog(api: api, scope: scope, setUp: setUp),
);

class _MfaDialog extends StatefulWidget {
  const _MfaDialog({required this.api, required this.scope, required this.setUp});

  final CloudApi api;
  final String scope;
  final bool setUp;

  @override
  State<_MfaDialog> createState() => _MfaDialogState();
}

class _MfaDialogState extends State<_MfaDialog> {
  final _code = TextEditingController();
  late bool _setUp = widget.setUp;
  ({String key, String uri})? _secret;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_setUp) unawaited(_startSetup());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _startSetup() async {
    setState(() => _busy = true);
    try {
      final secret = await widget.api.mfaSetup();
      if (mounted) setState(() => _secret = secret);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (code.length < 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_setUp) {
        await widget.api.mfaConfirm(code);
        _setUp = false;
      }
      final proof = await widget.api.mfaVerify(code, widget.scope);
      if (mounted) Navigator.pop(context, proof);
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final secret = _secret;
    return MamDialog(
      title: _setUp ? l10n.mfaSetupTitle : l10n.mfaTitle,
      icon: LucideIcons.shieldCheck,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_setUp ? l10n.mfaSetupBody : l10n.mfaVerifyBody),
          if (_setUp && secret != null) ...[
            const SizedBox(height: Gap.md),
            MamField(
              label: l10n.mfaKey,
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(secret.key, style: MamType.mono(size: 13, color: c.fg)),
                  ),
                  MamButton.icon(
                    icon: LucideIcons.copy,
                    tooltip: l10n.copied,
                    onPressed: () => unawaited(Clipboard.setData(ClipboardData(text: secret.key))),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: MamButton(
                icon: LucideIcons.externalLink,
                label: l10n.mfaOpenApp,
                onPressed: () => unawaited(launchUrl(Uri.parse(secret.uri))),
              ),
            ),
          ],
          const SizedBox(height: Gap.md),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 8,
            style: MamType.mono(size: 18, color: c.fg),
            decoration: InputDecoration(hintText: l10n.mfaCode, counterText: '', errorText: _error),
            onSubmitted: (_) => unawaited(_approve()),
          ),
        ],
      ),
      actions: [
        MamButton(label: MaterialLocalizations.of(context).cancelButtonLabel, onPressed: () => Navigator.pop(context)),
        MamButton.primary(label: l10n.mfaApprove, onPressed: _busy ? null : () => unawaited(_approve())),
      ],
    );
  }
}
