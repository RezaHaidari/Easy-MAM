import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/l10n.dart';
import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../cloud_account.dart';

/// What is shared: an asset or a folder.
class ShareTarget {
  const ShareTarget({required this.id, required this.folder, required this.name, this.canDownload = true});

  final int id;
  final bool folder;
  final String name;
  final bool canDownload;
}

enum LinkState { active, expired, revoked }

LinkState linkState(SharedLink l) => l.revoked ? LinkState.revoked : (l.expired ? LinkState.expired : LinkState.active);

/// Opens the share dialog for a cloud file or folder (the web's `ShareLinkHost`): a new
/// public link on the left, the item's existing links on the right.
Future<void> shareCloudItem(
  BuildContext context, {
  required int id,
  required bool folder,
  required String name,
  bool canDownload = true,
}) => showMamDialog<void>(
  context,
  builder: (_) => _ShareDialog(
    target: ShareTarget(id: id, folder: folder, name: name, canDownload: canDownload),
  ),
);

/// Every link of the project, in a dialog (Manage has them as a page).
Future<void> showSharedLinks(BuildContext context) => showMamDialog<void>(
  context,
  builder: (dialog) => MamDialog(
    title: dialog.l10n.pgMgShares,
    icon: LucideIcons.link2,
    iconColor: dialog.mam.accent,
    size: MamDialogSize.lg,
    body: const SharedLinksManager(),
  ),
);

void _toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

Future<void> _copy(BuildContext context, String url) async {
  final copied = context.l10n.pgShCopied;
  await Clipboard.setData(ClipboardData(text: url));
  if (context.mounted) _toast(context, copied);
}

// ---------------------------------------------------------------- the policy form

class _PolicyForm extends StatefulWidget {
  const _PolicyForm({required this.target, this.link, required this.busy, required this.onSubmit, this.onCancel});

  final ShareTarget target;
  final SharedLink? link;
  final bool busy;
  final Future<void> Function(SharePolicy policy) onSubmit;
  final VoidCallback? onCancel;

  @override
  State<_PolicyForm> createState() => _PolicyFormState();
}

class _PolicyFormState extends State<_PolicyForm> {
  static const _choices = ['1', '7', '14', '30', 'custom'];

  late var _allowDownload = widget.link?.allowDownload ?? false;
  late var _expiry = widget.link != null ? 'custom' : '7';
  late var _custom = widget.link?.expiresAt.toLocal() ?? DateTime.now().add(const Duration(days: 7));
  late final _plays = TextEditingController(text: widget.link?.maxPlays?.toString() ?? '');
  late final _downloads = TextEditingController(text: widget.link?.maxDownloads?.toString() ?? '');
  late final _note = TextEditingController(text: widget.link?.label ?? '');
  String? _error;

  @override
  void dispose() {
    for (final c in [_plays, _downloads, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _custom.isBefore(now) ? now : _custom,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_custom));
    if (time == null) return;
    setState(() => _custom = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final now = DateTime.now();
    final expires = _expiry == 'custom' ? _custom : now.add(Duration(days: int.parse(_expiry)));
    int? limit(TextEditingController c) => c.text.trim().isEmpty ? null : int.tryParse(c.text.trim()) ?? -1;
    final plays = limit(_plays), downloads = _allowDownload ? limit(_downloads) : null;
    String? invalid;
    if (!expires.isAfter(now)) {
      invalid = l10n.pgShInFuture;
    } else if (expires.isAfter(now.add(const Duration(days: 30, minutes: 1)))) {
      invalid = l10n.pgShUpTo30;
    } else if ((plays != null && plays < 1) || (downloads != null && downloads < 1)) {
      invalid = l10n.pgShWholeNumbers;
    }
    setState(() => _error = invalid);
    if (invalid != null) return;
    await widget.onSubmit(
      SharePolicy(
        expiresAt: expires,
        allowDownload: _allowDownload,
        maxPlays: plays,
        maxDownloads: downloads,
        label: _note.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.surface2,
            borderRadius: BorderRadius.circular(MamRadius.card),
            border: Border.all(color: c.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.eye, size: 14, color: c.fgMuted),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.pgShAnyone,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        MamField(
          label: l10n.pgShExpires,
          stacked: true,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              MamFormSelect<String>(
                width: 160,
                value: _expiry,
                semanticLabel: l10n.pgShExpires,
                options: [
                  for (final v in _choices)
                    MamOption(
                      v,
                      v == 'custom' ? l10n.pgShOnDate : (v == '1' ? l10n.pgShInOneDay : l10n.pgShInDays(int.parse(v))),
                    ),
                ],
                onChanged: (v) => setState(() => _expiry = v),
              ),
              if (_expiry == 'custom')
                GestureDetector(
                  onTap: () => unawaited(_pickDate()),
                  child: Container(
                    width: 224,
                    height: isDesktopPlatform ? MamSize.control : 36,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: mamControlDecoration(c),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            formatDateTime(_custom, seconds: false),
                            semanticsLabel: l10n.pgShExpiryDate,
                            style: MamType.mono(size: MamType.sm, color: c.fg),
                          ),
                        ),
                        Icon(LucideIcons.calendar, size: 12, color: c.fgFaint),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            MamSwitch(
              value: _allowDownload,
              onChanged: !widget.target.canDownload && !_allowDownload
                  ? null
                  : (v) => setState(() => _allowDownload = v),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.target.canDownload ? l10n.pgShAllowDownload : l10n.pgShNoDownload,
                style: TextStyle(fontSize: MamType.sm, color: c.fg),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: MamField(
                label: l10n.pgShPlayLimit,
                stacked: true,
                hint: l10n.pgShBlankNoLimit,
                child: MamInput(
                  controller: _plays,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  semanticLabel: l10n.pgShPlayLimit,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: MamField(
                label: l10n.pgShDownloadLimit,
                stacked: true,
                hint: l10n.pgShBlankNoLimit,
                child: MamInput(
                  controller: _downloads,
                  enabled: _allowDownload,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  semanticLabel: l10n.pgShDownloadLimit,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        MamField(
          label: l10n.pgShNote,
          stacked: true,
          child: MamInput(controller: _note, maxLines: 2, minLines: 2, maxLength: 500),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: TextStyle(fontSize: MamType.sm, color: c.danger),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (widget.onCancel != null) ...[
              MamButton(label: l10n.cancel, onPressed: widget.busy ? null : widget.onCancel),
              const SizedBox(width: 8),
            ],
            MamButton.primary(
              label: widget.link != null ? l10n.pgShSave : l10n.pgShCreate,
              icon: widget.link != null ? null : LucideIcons.link2,
              onPressed: widget.busy ? null : () => unawaited(_submit()),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- one link

/// One link: its state, validity, use counts and actions (the web's `LinkRow`).
class LinkRow extends ConsumerStatefulWidget {
  const LinkRow({super.key, required this.link, this.target, required this.onChanged});

  final SharedLink link;

  /// The item it shares (null in the project-wide list, which then names it).
  final ShareTarget? target;
  final VoidCallback onChanged;

  @override
  ConsumerState<LinkRow> createState() => _LinkRowState();
}

class _LinkRowState extends ConsumerState<LinkRow> {
  var _qr = false;
  var _editing = false;
  var _busy = false;

  Future<void> _run(Future<void> Function() job, String done) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await job();
      if (mounted) _toast(context, done);
      widget.onChanged();
    } on CloudException catch (e) {
      if (mounted) _toast(context, '${l10n.pgShCouldNotUpdate}: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotate() async {
    final l10n = context.l10n;
    if (await confirmAction(
      context,
      title: l10n.pgShRotateTitle,
      message: l10n.pgShRotateBody,
      confirmLabel: l10n.pgShNewAddress,
    )) {
      await _run(() => ref.read(cloudApiProvider).rotateShare(widget.link.id), l10n.pgShRotated);
    }
  }

  Future<void> _revoke() async {
    final l10n = context.l10n;
    if (await confirmAction(
      context,
      title: l10n.pgShRevokeTitle,
      message: l10n.pgShRevokeBody,
      confirmLabel: l10n.pgShRevoke,
      destructive: true,
    )) {
      await _run(() => ref.read(cloudApiProvider).revokeShare(widget.link.id), l10n.pgShRevoked2);
    }
  }

  List<MamMenuEntry> _menu() {
    final l10n = context.l10n;
    final link = widget.link;
    if (linkState(link) != LinkState.active) return [MamMenuItem(label: l10n.pgShNoLonger)];
    return [
      if (link.url != null) ...[
        MamMenuItem(
          label: l10n.pgShCopyLink,
          icon: LucideIcons.copy,
          onSelect: () => unawaited(_copy(context, link.url!)),
        ),
        MamMenuItem(
          label: l10n.pgShOpenLink,
          icon: LucideIcons.externalLink,
          onSelect: () => unawaited(launchUrl(Uri.parse(link.url!))),
        ),
        MamMenuItem(
          label: _qr ? l10n.pgShHideQr : l10n.pgShShowQr,
          icon: LucideIcons.qrCode,
          onSelect: () => setState(() => _qr = !_qr),
        ),
        const MamMenuSeparator(),
      ],
      MamMenuItem(label: l10n.pgShEdit, icon: LucideIcons.pencil, onSelect: () => setState(() => _editing = true)),
      MamMenuItem(label: l10n.pgShNewAddress, icon: LucideIcons.refreshCw, onSelect: () => unawaited(_rotate())),
      const MamMenuSeparator(),
      MamMenuItem(label: l10n.pgShRevoke, icon: LucideIcons.ban, danger: true, onSelect: () => unawaited(_revoke())),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final link = widget.link;
    final state = linkState(link);
    final target =
        widget.target ??
        ShareTarget(id: link.targetId, folder: link.folder, name: link.targetName, canDownload: link.allowDownload);
    final faint = TextStyle(fontSize: MamType.xs, color: c.fgFaint);
    return MamContextMenu(
      items: _menu,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ToneBadge(
                  switch (state) {
                    LinkState.active => l10n.pgShActive,
                    LinkState.expired => l10n.pgShExpired,
                    LinkState.revoked => l10n.pgShRevoked,
                  },
                  tone: switch (state) {
                    LinkState.active => Tone.ready,
                    LinkState.expired => Tone.muted,
                    LinkState.revoked => Tone.danger,
                  },
                ),
                const SizedBox(width: 8),
                if (widget.target == null) ...[
                  Flexible(
                    child: Text(
                      link.targetName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  state == LinkState.active
                      ? l10n.pgShExpiresOn(formatDateTime(link.expiresAt, seconds: false))
                      : formatDateTime(link.expiresAt, seconds: false),
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
                const Spacer(),
                Tooltip(
                  message: l10n.pgShPlays,
                  child: Row(
                    children: [
                      Icon(LucideIcons.eye, size: 12, color: c.fgFaint),
                      const SizedBox(width: 3),
                      Text('${link.plays}${link.maxPlays != null ? ' / ${link.maxPlays}' : ''}', style: faint),
                    ],
                  ),
                ),
                if (link.allowDownload) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message: l10n.pgShDownloads,
                    child: Row(
                      children: [
                        Icon(LucideIcons.download, size: 12, color: c.fgFaint),
                        const SizedBox(width: 3),
                        Text(
                          '${link.downloads}${link.maxDownloads != null ? ' / ${link.maxDownloads}' : ''}',
                          style: faint,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            if (link.label != null) ...[
              const SizedBox(height: 8),
              Text(
                link.label!,
                style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
              ),
            ],
            if (state == LinkState.active) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (link.url != null) ...[
                    SizedBox(
                      width: 260,
                      child: MamInput(
                        controller: TextEditingController(text: link.url),
                        readOnly: true,
                        mono: true,
                        fontSize: MamType.xs,
                        semanticLabel: link.url,
                      ),
                    ),
                    MamButton(
                      label: l10n.pgShCopy,
                      icon: LucideIcons.copy,
                      size: MamButtonSize.sm,
                      onPressed: () => unawaited(_copy(context, link.url!)),
                    ),
                    MamButton.icon(
                      icon: LucideIcons.qrCode,
                      tooltip: l10n.pgShQr,
                      variant: MamButtonVariant.ghost,
                      size: MamButtonSize.sm,
                      active: _qr,
                      onPressed: () => setState(() => _qr = !_qr),
                    ),
                  ] else
                    Text(l10n.pgShNoAddress, style: faint),
                  MamButton(
                    label: l10n.pgShEdit,
                    icon: LucideIcons.pencil,
                    size: MamButtonSize.sm,
                    variant: MamButtonVariant.ghost,
                    onPressed: _busy ? null : () => setState(() => _editing = !_editing),
                  ),
                  MamButton(
                    label: l10n.pgShNewAddress,
                    icon: LucideIcons.refreshCw,
                    size: MamButtonSize.sm,
                    variant: MamButtonVariant.ghost,
                    tooltip: l10n.pgShNewAddressTip,
                    onPressed: _busy ? null : () => unawaited(_rotate()),
                  ),
                  MamButton(
                    label: l10n.pgShRevoke,
                    icon: LucideIcons.ban,
                    size: MamButtonSize.sm,
                    variant: MamButtonVariant.danger,
                    onPressed: _busy ? null : () => unawaited(_revoke()),
                  ),
                ],
              ),
              if (link.url != null) ...[const SizedBox(height: 8), SocialRow(target: target, url: link.url!)],
              if (_qr && link.url != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: QrCodeView(value: link.url!, label: l10n.pgShQrLabel, size: 148),
                ),
              ],
            ],
            if (_editing) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MamRadius.card),
                  border: Border.all(color: c.line),
                ),
                child: _PolicyForm(
                  target: target,
                  link: link,
                  busy: _busy,
                  onCancel: () => setState(() => _editing = false),
                  onSubmit: (policy) async {
                    await _run(() => ref.read(cloudApiProvider).updateShare(link.id, policy), l10n.pgShUpdated);
                    if (mounted) setState(() => _editing = false);
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- posting a link

enum SocialNetwork {
  x('X'),
  facebook('Facebook'),
  linkedin('LinkedIn'),
  whatsapp('WhatsApp'),
  telegram('Telegram'),
  reddit('Reddit'),
  email('Email');

  const SocialNetwork(this.label);
  final String label;

  /// The network's own share page for [url] ([text]: the post text where it takes one).
  Uri intent(String url, String text) {
    final u = Uri.encodeComponent(url), t = Uri.encodeComponent(text);
    return Uri.parse(switch (this) {
      x => 'https://x.com/intent/post?text=$t&url=$u',
      facebook => 'https://www.facebook.com/sharer/sharer.php?u=$u',
      linkedin => 'https://www.linkedin.com/sharing/share-offsite/?url=$u',
      whatsapp => 'https://wa.me/?text=${Uri.encodeComponent('$text $url')}',
      telegram => 'https://t.me/share/url?url=$u&text=$t',
      reddit => 'https://www.reddit.com/submit?url=$u&title=$t',
      email => 'mailto:?subject=$t&body=${Uri.encodeComponent('$text\n\n$url')}',
    });
  }

  IconData get icon => switch (this) {
    x => LucideIcons.twitter,
    facebook => LucideIcons.facebook,
    linkedin => LucideIcons.linkedin,
    whatsapp => LucideIcons.messageCircle,
    telegram => LucideIcons.send,
    reddit => LucideIcons.messagesSquare,
    email => LucideIcons.mail,
  };
}

/// A readable title from a file name ("rally_stage_03_proxy.mp4" → "rally stage 03").
String shareTitle(String name) {
  final cleaned = name
      .replaceFirst(RegExp(r'\.[a-z\d]{2,5}$', caseSensitive: false), '')
      .replaceFirst(RegExp(r'[_\s-]*proxy$', caseSensitive: false), '')
      .replaceFirst(RegExp(r'[_\s-]*[0-9a-f]{24,}$', caseSensitive: false), '')
      .replaceAll(RegExp('_+'), ' ')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
  return cleaned.isEmpty ? name : cleaned;
}

/// One-click posting of a link (the web's `SocialRow`): a row of network buttons and the
/// system's share sheet.
class SocialRow extends ConsumerWidget {
  const SocialRow({super.key, required this.target, required this.url, this.label = true});

  final ShareTarget target;
  final String url;
  final bool label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    Widget button(String tip, Widget icon, VoidCallback onTap) => Tooltip(
      message: tip,
      child: Semantics(
        button: true,
        label: tip,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 28,
            height: 28,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(MamRadius.card),
              border: Border.all(color: c.line),
            ),
            child: Center(child: icon),
          ),
        ),
      ),
    );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 4,
      children: [
        if (label)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(
              l10n.pgShPostTo,
              style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
            ),
          ),
        for (final n in SocialNetwork.values)
          button(
            l10n.pgShShareTo(n.label),
            Icon(n.icon, size: 14, color: c.fg),
            () => unawaited(launchUrl(n.intent(url, shareTitle(target.name)), mode: LaunchMode.externalApplication)),
          ),
        Builder(
          builder: (anchor) => button(l10n.pgShMoreApps, Icon(LucideIcons.share, size: 14, color: c.fgMuted), () {
            final box = anchor.findRenderObject() as RenderBox?;
            final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
            unawaited(ref.read(platformServicesProvider).shareText(url, origin: origin));
          }),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- the dialog

class _ShareDialog extends ConsumerStatefulWidget {
  const _ShareDialog({required this.target});
  final ShareTarget target;

  @override
  ConsumerState<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends ConsumerState<_ShareDialog> {
  List<SharedLink>? _links;
  String? _error;
  SharedLink? _created;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final links = await ref.read(cloudApiProvider).sharedLinks();
      if (mounted) {
        setState(() {
          _links = links;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _create(SharePolicy policy) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final t = widget.target;
      final link = await ref.read(cloudApiProvider).share(id: t.id, folder: t.folder, policy: policy);
      if (!mounted) return;
      setState(() => _created = link);
      if (link.url != null) unawaited(Clipboard.setData(ClipboardData(text: link.url!)));
      unawaited(_load());
    } on CloudException catch (e) {
      if (mounted) _toast(context, '${l10n.pgShCouldNotCreate}: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final t = widget.target;
    final created = _created;
    final left = created != null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.check, size: 16, color: c.ready),
                  const SizedBox(width: 8),
                  Text(
                    l10n.pgShCreated,
                    style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.ready),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              MamInput(
                controller: TextEditingController(text: created.url ?? ''),
                readOnly: true,
                mono: true,
                fontSize: MamType.xs,
                semanticLabel: l10n.pgShNewLink,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  MamButton.primary(
                    label: l10n.pgShCopyLink,
                    icon: LucideIcons.copy,
                    onPressed: () => unawaited(_copy(context, created.url ?? '')),
                  ),
                  const SizedBox(width: 8),
                  MamButton(label: l10n.pgShMakeAnother, onPressed: () => setState(() => _created = null)),
                ],
              ),
              if (created.url != null) ...[
                const SizedBox(height: 12),
                SocialRow(target: t, url: created.url!),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: QrCodeView(value: created.url!, label: l10n.pgShQrLabel, size: 148),
                ),
              ],
            ],
          )
        : _PolicyForm(target: t, busy: _busy, onSubmit: _create);
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.pgShExisting, style: MamType.label(context)),
        const SizedBox(height: 8),
        if (_links == null && _error == null)
          const SizedBox(height: 120, child: MamLoading())
        else if (_links == null)
          MamErrorState(message: _error!, what: l10n.pgShLinksWhat, onRetry: () => unawaited(_load()))
        else
          _TargetLinks(target: t, links: _links!, onChanged: () => unawaited(_load())),
      ],
    );
    return MamDialog(
      title: l10n.pgShTitle(t.name),
      icon: LucideIcons.link2,
      iconColor: c.accent,
      size: MamDialogSize.lg,
      description: t.folder ? l10n.pgShFolderDesc : l10n.pgShItemDesc,
      body: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 600
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: 20),
                    Container(
                      padding: const EdgeInsets.only(left: 20),
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: c.line)),
                      ),
                      width: (box.maxWidth - 20) / 2,
                      child: right,
                    ),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [left, const SizedBox(height: 20), right],
              ),
      ),
    );
  }
}

/// A row of state filters: "Active (2) · Expired (0) · Revoked (1)" (and All).
class _StateTabs extends StatelessWidget {
  const _StateTabs({required this.counts, required this.selected, required this.onSelected, this.all});

  final Map<LinkState, int> counts;
  final LinkState? selected;
  final ValueChanged<LinkState?> onSelected;

  /// The All count (no All tab when null).
  final int? all;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    Widget tab(String label, LinkState? s) {
      final on = s == selected;
      return GestureDetector(
        onTap: () => onSelected(s),
        child: Container(
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: on ? c.surfaceSel : Colors.transparent,
            borderRadius: BorderRadius.circular(MamRadius.button),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: MamType.xs, color: on ? c.fg : c.fgMuted),
          ),
        ),
      );
    }

    String name(LinkState s) => switch (s) {
      LinkState.active => l10n.pgShActive,
      LinkState.expired => l10n.pgShExpired,
      LinkState.revoked => l10n.pgShRevoked,
    };
    return Row(
      children: [
        for (final s in LinkState.values) tab('${name(s)} (${counts[s] ?? 0})', s),
        if (all != null) tab('${l10n.pgAll} ($all)', null),
      ],
    );
  }
}

class _TargetLinks extends StatefulWidget {
  const _TargetLinks({required this.target, required this.links, required this.onChanged});

  final ShareTarget target;
  final List<SharedLink> links;
  final VoidCallback onChanged;

  @override
  State<_TargetLinks> createState() => _TargetLinksState();
}

class _TargetLinksState extends State<_TargetLinks> {
  LinkState? _show = LinkState.active;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = widget.target;
    final mine = [
      for (final l in widget.links)
        if (l.folder == t.folder && l.targetId == t.id) l,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final counts = <LinkState, int>{};
    for (final l in mine) {
      counts[linkState(l)] = (counts[linkState(l)] ?? 0) + 1;
    }
    final shown = [
      for (final l in mine)
        if (linkState(l) == _show) l,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StateTabs(counts: counts, selected: _show, onSelected: (s) => setState(() => _show = s ?? LinkState.active)),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              _show == LinkState.active ? l10n.pgShNoActive : l10n.pgShNothing,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.xs, color: context.mam.fgFaint),
            ),
          )
        else
          for (final l in shown) LinkRow(key: ValueKey(l.id), link: l, target: t, onChanged: widget.onChanged),
      ],
    );
  }
}

/// Manage → Shared links: every link of the project (the web's `SharedLinksManager`).
class SharedLinksManager extends ConsumerStatefulWidget {
  const SharedLinksManager({super.key});

  @override
  ConsumerState<SharedLinksManager> createState() => _SharedLinksManagerState();
}

class _SharedLinksManagerState extends ConsumerState<SharedLinksManager> {
  List<SharedLink>? _links;
  String? _error;
  LinkState? _show = LinkState.active;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final links = await ref.read(cloudApiProvider).sharedLinks();
      if (mounted) {
        setState(() {
          _links = links;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(cloudAccountProvider.select((a) => a.project?.id), (_, _) => unawaited(_load()));
    final links = _links;
    if (links == null) {
      return _error != null
          ? MamErrorState(message: _error!, what: l10n.pgShLinksWhat, onRetry: () => unawaited(_load()))
          : const SizedBox(height: 160, child: MamLoading());
    }
    final counts = <LinkState, int>{};
    for (final l in links) {
      counts[linkState(l)] = (counts[linkState(l)] ?? 0) + 1;
    }
    final rows = [
      for (final l in links)
        if (_show == null || linkState(l) == _show) l,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StateTabs(counts: counts, selected: _show, all: links.length, onSelected: (s) => setState(() => _show = s)),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          SizedBox(
            height: 160,
            child: MamEmpty(title: l10n.pgShNoLinks, body: l10n.pgShNoLinksBody),
          )
        else
          for (final l in rows) LinkRow(key: ValueKey(l.id), link: l, onChanged: () => unawaited(_load())),
      ],
    );
  }
}
