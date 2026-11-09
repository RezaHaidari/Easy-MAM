import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_more.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../cloud_account.dart';

/// Publishes a cloud video to a connected social account (the web's publish dialog): the
/// account, how to post it, its visibility, the whole video or a trim, title and
/// description, now or later. Progress is followed in toasts after the dialog closes.
Future<void> showPublishDialog(BuildContext context, {required CloudAsset asset, List<CloudMark> trims = const []}) =>
    showMamDialog<void>(
      context,
      builder: (_) => _PublishDialog(asset: asset, trims: trims),
    );

class _PublishDialog extends ConsumerStatefulWidget {
  const _PublishDialog({required this.asset, required this.trims});
  final CloudAsset asset;
  final List<CloudMark> trims;

  @override
  ConsumerState<_PublishDialog> createState() => _PublishDialogState();
}

class _PublishDialogState extends ConsumerState<_PublishDialog> {
  List<SocialAccount>? _accounts;
  String? _error;
  SocialAccount? _account;
  String _type = 'video';
  String _privacy = 'public';
  CloudMark? _trim;
  late final _title = TextEditingController(text: widget.asset.name.replaceAll(RegExp(r'\.[^.]+$'), ''));
  late final _description = TextEditingController(text: widget.asset.description);
  DateTime? _when;
  bool _music = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load({bool sync = false}) async {
    final api = ref.read(cloudApiProvider);
    try {
      if (sync) await api.syncSocial();
      final accounts = await api.socialAccounts();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _error = null;
        if (_account == null && accounts.isNotEmpty) _pick(accounts.first);
      });
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _pick(SocialAccount a) {
    _account = a;
    final info = socialPlatforms[a.platform];
    if (info != null) {
      if (!info.types.contains(_type)) _type = info.types.first;
      if (!info.privacy.contains(_privacy)) _privacy = info.privacy.first;
    }
  }

  Future<void> _connect(String platform) async {
    try {
      final url = await ref.read(cloudApiProvider).connectSocial(platform);
      if (url.isNotEmpty) await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _schedule() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _when ?? now,
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when ?? now.add(const Duration(hours: 1))),
    );
    if (time == null) return;
    setState(() => _when = DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  Future<void> _publish() async {
    final account = _account;
    if (account == null) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(cloudApiProvider);
    final network = socialPlatforms[account.platform]?.label ?? account.platform;
    setState(() => _busy = true);
    try {
      final id = await api.publish(
        asset: widget.asset.id,
        account: account.id,
        platform: account.platform,
        type: _type,
        title: _title.text,
        description: _description.text,
        privacy: _privacy,
        start: _trim?.start,
        end: _trim?.end,
        scheduledAt: _when,
        musicConfirmed: _music,
      );
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(l10n.publishStarted(network))));
      // Follow it while the user does other things.
      unawaited(
        () async {
          for (var i = 0; i < 360; i++) {
            await Future<void>.delayed(const Duration(seconds: 5));
            final p = await api.publication(id);
            if (!p.finished) continue;
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  p.failed
                      ? l10n.publishFailed(p.error ?? p.stage)
                      : p.stage == 'scheduled'
                      ? l10n.publishScheduled(network)
                      : l10n.publishDone(network),
                ),
                action: p.url == null
                    ? null
                    : SnackBarAction(label: l10n.publishOpen, onPressed: () => unawaited(launchUrl(Uri.parse(p.url!)))),
              ),
            );
            return;
          }
        }().catchError((Object _) {}),
      );
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  String _privacyLabel(String p) {
    final l10n = context.l10n;
    return switch (p) {
      'unlisted' => l10n.privacyUnlisted,
      'private' => l10n.privacyPrivate,
      'friends' => l10n.privacyFriends,
      'followers' => l10n.privacyFollowers,
      _ => l10n.privacyPublic,
    };
  }

  String _typeLabel(String t) {
    final l10n = context.l10n;
    return switch (t) {
      'short' => l10n.typeShort,
      'reel' => l10n.typeReel,
      _ => l10n.typeVideo,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final theme = Theme.of(context);
    final accounts = _accounts;
    final account = _account;
    final info = account == null ? null : socialPlatforms[account.platform];
    final limit = info?.textLimit ?? 5000;
    Widget body;
    if (accounts == null && _error == null) {
      body = const Padding(
        padding: EdgeInsets.all(Gap.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (accounts == null || accounts.isEmpty) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_error != null) Text(_error!, style: TextStyle(color: c.danger)),
          if (accounts != null) Text(l10n.publishNoAccounts),
          const SizedBox(height: Gap.md),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final MapEntry(key: platform, value: p) in socialPlatforms.entries)
                MamButton(label: l10n.publishConnect(p.label), onPressed: () => unawaited(_connect(platform))),
            ],
          ),
          const SizedBox(height: Gap.sm),
          Text(l10n.publishConnectHint, style: theme.textTheme.bodySmall?.copyWith(color: c.fgFaint)),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_error != null) ...[Text(_error!, style: TextStyle(color: c.danger)), const SizedBox(height: Gap.sm)],
          MamField(
            label: l10n.publishAccount,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final a in accounts)
                  ChoiceChip(
                    label: Text('${socialPlatforms[a.platform]?.label ?? a.platform} · ${a.name}'),
                    selected: a.id == account?.id,
                    onSelected: (_) => setState(() => _pick(a)),
                  ),
              ],
            ),
          ),
          if (info != null && info.types.length > 1) ...[
            const SizedBox(height: Gap.md),
            MamField(
              label: l10n.publishType,
              child: Align(
                alignment: Alignment.centerLeft,
                child: MamSegmented<String>(
                  segments: [for (final t in info.types) MamSegment(value: t, label: _typeLabel(t))],
                  selected: _type,
                  onChanged: (t) => setState(() => _type = t),
                ),
              ),
            ),
          ],
          if (info != null && info.privacy.length > 1) ...[
            const SizedBox(height: Gap.md),
            MamField(
              label: l10n.publishVisibility,
              child: Align(
                alignment: Alignment.centerLeft,
                child: MamSegmented<String>(
                  segments: [for (final p in info.privacy) MamSegment(value: p, label: _privacyLabel(p))],
                  selected: _privacy,
                  onChanged: (p) => setState(() => _privacy = p),
                ),
              ),
            ),
          ],
          if (widget.trims.isNotEmpty) ...[
            const SizedBox(height: Gap.md),
            MamField(
              label: l10n.publishPart,
              child: DropdownButton<CloudMark?>(
                value: _trim,
                isExpanded: true,
                items: [
                  DropdownMenuItem(value: null, child: Text(l10n.publishWhole)),
                  for (final t in widget.trims)
                    DropdownMenuItem(
                      value: t,
                      child: Text('${l10n.publishTrim(t.name)} (${formatClock(t.start)}–${formatClock(t.end)})'),
                    ),
                ],
                onChanged: (t) => setState(() => _trim = t),
              ),
            ),
          ],
          const SizedBox(height: Gap.md),
          MamField(
            label: l10n.publishCaptionTitle,
            child: TextField(controller: _title, maxLength: 256),
          ),
          const SizedBox(height: Gap.sm),
          MamField(
            label: l10n.publishDescription,
            child: TextField(controller: _description, maxLength: limit, minLines: 3, maxLines: 8),
          ),
          const SizedBox(height: Gap.sm),
          MamField(
            label: l10n.publishWhen,
            child: Row(
              children: [
                MamSegmented<bool>(
                  segments: [
                    MamSegment(value: false, label: l10n.publishNow),
                    MamSegment(value: true, label: l10n.publishLater),
                  ],
                  selected: _when != null,
                  onChanged: (later) => later ? unawaited(_schedule()) : setState(() => _when = null),
                ),
                if (_when != null) ...[
                  const SizedBox(width: Gap.sm),
                  TextButton(
                    onPressed: () => unawaited(_schedule()),
                    child: Text(
                      '${MaterialLocalizations.of(context).formatMediumDate(_when!)} '
                      '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(_when!))}',
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (account?.platform == 'tiktok')
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _music,
              onChanged: (v) => setState(() => _music = v ?? false),
              title: Text(l10n.publishMusic, style: theme.textTheme.bodySmall),
            ),
        ],
      );
    }
    final ready =
        !_busy &&
        account != null &&
        _title.text.trim().isNotEmpty &&
        (account.platform != 'tiktok' || _music) &&
        (_when == null || _when!.isAfter(DateTime.now().add(const Duration(minutes: 2))));
    return MamDialog(
      title: l10n.publishTitle,
      icon: LucideIcons.send,
      size: MamDialogSize.md,
      body: body,
      actions: [
        if (accounts != null)
          MamButton(label: l10n.refresh, icon: LucideIcons.refreshCw, onPressed: () => unawaited(_load(sync: true))),
        MamButton(label: MaterialLocalizations.of(context).cancelButtonLabel, onPressed: () => Navigator.pop(context)),
        ListenableBuilder(
          listenable: _title,
          builder: (context, _) =>
              MamButton.primary(label: l10n.publishButton, onPressed: ready ? () => unawaited(_publish()) : null),
        ),
      ],
    );
  }
}

/// Where a cloud file has been posted (its Info tab); nothing when the server does not
/// publish to social networks.
class PublishedOn extends ConsumerStatefulWidget {
  const PublishedOn({super.key, required this.assetId});
  final int assetId;

  @override
  ConsumerState<PublishedOn> createState() => _PublishedOnState();
}

class _PublishedOnState extends ConsumerState<PublishedOn> {
  List<SocialPublication> _posts = const [];

  @override
  void initState() {
    super.initState();
    unawaited(
      ref
          .read(cloudApiProvider)
          .publicationsOf(widget.assetId)
          .then((p) {
            if (mounted) setState(() => _posts = p);
          })
          .catchError((Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_posts.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final c = context.mam;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Gap.md),
        Text(l10n.publishedSection, style: MamType.label(context)),
        for (final p in _posts)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.send, size: 16, color: p.failed ? c.danger : c.accent),
            title: Text(
              '${socialPlatforms[p.platform]?.label ?? p.platform} · ${p.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(p.failed ? (p.error ?? p.stage) : p.stage),
            trailing: p.url == null
                ? null
                : MamButton.icon(
                    icon: LucideIcons.externalLink,
                    tooltip: l10n.publishOpen,
                    onPressed: () => unawaited(launchUrl(Uri.parse(p.url!))),
                  ),
          ),
      ],
    );
  }
}
