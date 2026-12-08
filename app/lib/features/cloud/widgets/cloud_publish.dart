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
import 'cloud_widgets.dart' show CloudThumbnail;

/// Whether social publishing and the network buttons on shared links are offered (the web's
/// `socialPublishingEnabled` in config.json). Off unless the build sets
/// `--dart-define=SOCIAL_PUBLISHING=true`; ordinary share links work either way.
final socialPublishingProvider = Provider<bool>((_) => const bool.fromEnvironment('SOCIAL_PUBLISHING'));

/// Publishes a cloud video to a connected social account (the web's publish dialog): the
/// account, how to post it, its visibility, the whole video or a trim, title and
/// description, now or later. Progress is followed in toasts after the dialog closes.
Future<void> showPublishDialog(BuildContext context, {required CloudAsset asset, List<CloudMark> trims = const []}) async {
  if (!ProviderScope.containerOf(context, listen: false).read(socialPublishingProvider)) return;
  await showMamDialog<void>(
    context,
    builder: (_) => _PublishDialog(asset: asset, trims: trims),
  );
}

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
  var _trimMode = false;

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

  /// What still keeps the post from going out (the first is shown in the footer).
  List<String> _blockers() {
    final l10n = context.l10n;
    final account = _account;
    final info = account == null ? null : socialPlatforms[account.platform];
    final title = _title.text, description = _description.text;
    final text = description.trim().isEmpty ? title : description;
    return [
      if (account == null) l10n.pgPubChooseWhere,
      if (title.trim().isEmpty) l10n.pgPubAddTitle,
      if (title.length > 256) l10n.pgPubTitleLong,
      if (description.length > 5000) l10n.pgPubDescLong,
      if (info != null && text.length > info.textLimit) l10n.pgPubTextLong(info.label),
      if (_when != null && !_when!.isAfter(DateTime.now().add(const Duration(minutes: 2)))) l10n.pgPubTwoMinutes,
      if (account?.platform == 'tiktok' && !_music) l10n.pgPubConfirmMusic,
    ];
  }

  Widget _step(int n, String title, Widget child, {Widget? aside}) {
    final c = context.mam;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
              child: Text('$n', style: TextStyle(fontSize: 10, color: c.accent)),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
            ),
            const Spacer(),
            ?aside,
          ],
        ),
        const SizedBox(height: 10),
        Padding(padding: const EdgeInsets.only(left: 28), child: child),
      ],
    );
  }

  Widget _counter(int value, int max, {String? label}) {
    final c = context.mam;
    return Text(
      '${label == null ? '' : '$label '}$value / $max',
      style: MamType.mono(
        size: 10,
        color: value > max ? c.danger : (value > max * 0.9 ? c.warn : c.fgFaint),
        weight: value > max ? FontWeight.w600 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final accounts = _accounts;
    final account = _account;
    final info = account == null ? null : socialPlatforms[account.platform];
    final admin = const ['Owner', 'Admin'].contains(ref.watch(cloudAccountProvider.select((a) => a.project?.role)));

    Widget connectMenu(String label) => Builder(
      builder: (anchor) => MamButton(
        label: label,
        icon: LucideIcons.plus,
        size: MamButtonSize.sm,
        onPressed: () => unawaited(
          showMamMenuAt(
            anchor,
            entries: [
              for (final MapEntry(key: platform, value: p) in socialPlatforms.entries)
                MamMenuItem(label: p.label, onSelect: () => unawaited(_connect(platform))),
            ],
          ),
        ),
      ),
    );

    final Widget where;
    if (accounts == null && _error == null) {
      where = Row(
        children: [
          const MamSpinner(size: 16),
          const SizedBox(width: 8),
          Text(
            l10n.pgPubLoadingAccounts,
            style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
          ),
        ],
      );
    } else if (accounts == null) {
      where = MamBanner(
        text: _error!,
        tone: Tone.danger,
        rounded: true,
        action: MamButton(label: l10n.pgPubTryAgain, size: MamButtonSize.xs, onPressed: () => unawaited(_load())),
      );
    } else if (accounts.isEmpty) {
      where = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MamRadius.card),
          border: Border.all(color: c.lineStrong),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.pgPubNoAccounts,
              style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
            ),
            const SizedBox(height: 8),
            Text(
              admin ? l10n.pgPubNoAccountsAdmin : l10n.pgPubNoAccountsUser,
              style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
            ),
            if (admin) ...[const SizedBox(height: 8), connectMenu(l10n.pgPubConnectAccount)],
          ],
        ),
      );
    } else {
      where = LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth >= 400 ? (box.maxWidth - 8) / 2 : box.maxWidth;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in accounts)
                SizedBox(
                  width: w,
                  child: GestureDetector(
                    onTap: () => setState(() => _pick(a)),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: a.id == account?.id ? c.accent.withValues(alpha: 0.1) : c.surface2,
                        borderRadius: BorderRadius.circular(MamRadius.card),
                        border: Border.all(color: a.id == account?.id ? c.accent : c.line),
                      ),
                      child: Row(
                        children: [
                          PlatformBadge(platform: a.platform, size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.name.isEmpty ? socialPlatforms[a.platform]?.label ?? a.platform : a.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                                ),
                                Text(
                                  socialPlatforms[a.platform]?.label ?? a.platform,
                                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                                ),
                              ],
                            ),
                          ),
                          if (a.id == account?.id) Icon(LucideIcons.check, size: 16, color: c.accent),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    final hint = TextStyle(fontSize: MamType.xs, color: c.fgFaint);
    final steps = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _step(
          1,
          l10n.pgPubWhere,
          where,
          aside: admin && (accounts?.isNotEmpty ?? false)
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MamButton.icon(
                      icon: LucideIcons.refreshCw,
                      tooltip: l10n.pgPubRefreshAccounts,
                      variant: MamButtonVariant.ghost,
                      size: MamButtonSize.xs,
                      onPressed: () => unawaited(_load(sync: true)),
                    ),
                    connectMenu(l10n.pgPubConnect),
                  ],
                )
              : null,
        ),
        if (info != null) ...[
          const SizedBox(height: 20),
          _step(
            2,
            l10n.pgPubFormat,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MamField(
                  label: l10n.pgPubPostAs,
                  stacked: true,
                  child: MamSegmented<String>(
                    segments: [for (final t in info.types) MamSegment(value: t, label: _typeLabel(t))],
                    selected: _type,
                    onChanged: (t) => setState(() => _type = t),
                  ),
                ),
                const SizedBox(height: 12),
                MamField(
                  label: l10n.pgPubWhoCanSee,
                  stacked: true,
                  child: MamSegmented<String>(
                    segments: [for (final p in info.privacy) MamSegment(value: p, label: _privacyLabel(p))],
                    selected: _privacy,
                    onChanged: info.privacy.length == 1 ? null : (p) => setState(() => _privacy = p),
                  ),
                ),
                if (info.privacy.length == 1) ...[
                  const SizedBox(height: 12),
                  Text(l10n.pgPubAlwaysPublic(info.label), style: hint),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          _step(
            3,
            l10n.pgPubVideo,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MamSegmented<bool>(
                  segments: [
                    MamSegment(value: false, label: l10n.pgPubWhole),
                    MamSegment(
                      value: true,
                      label: l10n.pgPubATrim,
                      enabled: widget.trims.isNotEmpty,
                      tooltip: widget.trims.isEmpty ? l10n.pgPubNoTrims : null,
                    ),
                  ],
                  selected: _trim != null || _trimMode,
                  onChanged: (v) => setState(() {
                    _trimMode = v;
                    if (!v) _trim = null;
                  }),
                ),
                if (_trimMode || _trim != null) ...[
                  const SizedBox(height: 12),
                  MamFormSelect<int>(
                    value: _trim?.id,
                    placeholder: l10n.pgPubChooseTrim,
                    semanticLabel: l10n.pgPubChooseTrim,
                    options: [
                      for (final t in widget.trims)
                        MamOption(
                          t.id,
                          '${t.name.isEmpty ? l10n.pgPubUntitled : t.name} · ${formatClock(t.start)} – ${formatClock(t.end)}',
                        ),
                    ],
                    onChanged: (id) => setState(() => _trim = widget.trims.firstWhere((t) => t.id == id)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          _step(
            4,
            l10n.pgPubText,
            ListenableBuilder(
              listenable: Listenable.merge([_title, _description]),
              builder: (context, _) {
                final text = _description.text.trim().isEmpty ? _title.text : _description.text;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    MamField(
                      label: l10n.pgPubTitleLabel,
                      stacked: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MamInput(
                            controller: _title,
                            invalid: _title.text.trim().isEmpty || _title.text.length > 256,
                            semanticLabel: l10n.pgPubTitleLabel,
                          ),
                          const SizedBox(height: 2),
                          _counter(_title.text.length, 256),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    MamField(
                      label: l10n.pgPubDescription,
                      stacked: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MamInput(
                            controller: _description,
                            maxLines: 6,
                            minLines: 4,
                            invalid: _description.text.length > 5000 || text.length > info.textLimit,
                            semanticLabel: l10n.pgPubDescription,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text(_description.text.trim().isEmpty ? l10n.pgPubEmptyDesc : '', style: hint),
                              ),
                              if (info.textLimit < 5000) ...[
                                _counter(text.length, info.textLimit, label: l10n.pgPubPlatformText(info.label)),
                                const SizedBox(width: 12),
                              ],
                              _counter(_description.text.length, 5000),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          _step(
            5,
            l10n.pgPubWhen,
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MamSegmented<bool>(
                  segments: [
                    MamSegment(value: false, label: l10n.pgPubNow),
                    MamSegment(value: true, label: l10n.pgPubSchedule),
                  ],
                  selected: _when != null,
                  onChanged: (later) => later ? unawaited(_schedule()) : setState(() => _when = null),
                ),
                if (_when != null) ...[
                  GestureDetector(
                    onTap: () => unawaited(_schedule()),
                    child: Container(
                      width: 224,
                      height: MamSize.control,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: mamControlDecoration(c),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              formatDateTime(_when, seconds: false),
                              style: MamType.mono(size: MamType.sm, color: c.fg),
                            ),
                          ),
                          Icon(LucideIcons.calendar, size: 12, color: c.fgFaint),
                        ],
                      ),
                    ),
                  ),
                  Text('${l10n.pgPubLocalTime} (${_when!.timeZoneName})', style: hint),
                ],
              ],
            ),
          ),
          if (account?.platform == 'tiktok') ...[
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.only(left: 28),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(MamRadius.card),
                  border: Border.all(color: c.line),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MamCheckbox(value: _music, onChanged: (v) => setState(() => _music = v)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(LucideIcons.music, size: 14, color: c.fg),
                              const SizedBox(width: 6),
                              Text(
                                l10n.pgPubMusic,
                                style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                              ),
                            ],
                          ),
                          Text(
                            l10n.pgPubMusicBody,
                            style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ],
    );

    final vertical = _type == 'reel' || _type == 'short';
    final preview = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(MamRadius.card),
        border: Border.all(color: c.line),
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([_title, _description]),
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: Colors.black,
              child: Center(
                child: SizedBox(
                  height: vertical ? 256 : null,
                  child: AspectRatio(
                    aspectRatio: vertical ? 9 / 16 : 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CloudThumbnail(asset: widget.asset, width: 480),
                        if (account != null)
                          Positioned(left: 8, top: 8, child: PlatformBadge(platform: account.platform, size: 24)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account == null
                        ? l10n.pgPubNoDestination
                        : (account.name.isEmpty ? info?.label ?? '' : account.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _title.text.isEmpty ? l10n.pgPubUntitledPost : _title.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                  ),
                  if (_description.text.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      _description.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                    ),
                  ],
                  if (info != null) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final t in [
                          _typeLabel(_type),
                          _privacyLabel(_privacy),
                          if (_when != null) formatDateTime(_when, seconds: false),
                        ])
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.surface3,
                              borderRadius: BorderRadius.circular(MamRadius.button),
                            ),
                            child: Text(t, style: TextStyle(fontSize: 10, color: c.fg)),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return MamDialog(
      title: l10n.pgPubTitle(widget.asset.name),
      icon: LucideIcons.megaphone,
      iconColor: c.accent,
      size: MamDialogSize.lg,
      footerLeading: ListenableBuilder(
        listenable: Listenable.merge([_title, _description]),
        builder: (context, _) {
          final blockers = _blockers();
          return Text(
            blockers.isNotEmpty ? blockers.first : (_when != null ? l10n.pgPubReadySchedule : l10n.pgPubReady),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
          );
        },
      ),
      actions: [
        MamButton(label: l10n.cancel, onPressed: _busy ? null : () => Navigator.pop(context)),
        ListenableBuilder(
          listenable: Listenable.merge([_title, _description]),
          builder: (context, _) => MamButton.primary(
            label: _when != null
                ? l10n.pgPubSchedulePost
                : (info != null ? l10n.pgPubPublishTo(info.label) : l10n.pgPubPublish),
            icon: _when != null ? LucideIcons.calendarClock : LucideIcons.send,
            onPressed: _busy || _blockers().isNotEmpty ? null : () => unawaited(_publish()),
          ),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 640
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: steps),
                      const SizedBox(width: 24),
                      SizedBox(width: 300, child: preview),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [steps, const SizedBox(height: 20), preview],
                  ),
          ),
          if (_error != null && accounts != null) ...[
            const SizedBox(height: 16),
            MamBanner(text: _error!, tone: Tone.danger, rounded: true),
          ],
        ],
      ),
    );
  }
}

/// A platform's mark: its first letter on its brand colour, rounded (the web's
/// `PlatformIcon` draws the logos).
class PlatformBadge extends StatelessWidget {
  const PlatformBadge({super.key, required this.platform, this.size = 28});

  final String platform;
  final double size;

  static Color colorOf(String platform) => switch (platform) {
    'youtube' => const Color(0xFFFF0000),
    'instagram' => const Color(0xFFE1306C),
    'facebook' => const Color(0xFF1877F2),
    'linkedin' => const Color(0xFF0A66C2),
    'tiktok' => const Color(0xFF111111),
    _ => const Color(0xFF8E8E93),
  };

  @override
  Widget build(BuildContext context) {
    final icon = switch (platform) {
      'youtube' => LucideIcons.youtube,
      'instagram' => LucideIcons.instagram,
      'facebook' => LucideIcons.facebook,
      'linkedin' => LucideIcons.linkedin,
      _ => null,
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colorOf(platform), borderRadius: BorderRadius.circular(size * 0.25)),
      child: icon != null
          ? Icon(icon, size: size * 0.6, color: Colors.white)
          : Text(
              (socialPlatforms[platform]?.label ?? platform).characters.first,
              style: TextStyle(fontSize: size * 0.5, fontWeight: FontWeight.w700, color: Colors.white),
            ),
    );
  }
}

/// Manage → Social accounts (the web's `SocialAccountsSection`): the accounts videos can be
/// published to, and connecting more.
class SocialAccountsSection extends ConsumerStatefulWidget {
  const SocialAccountsSection({super.key});

  @override
  ConsumerState<SocialAccountsSection> createState() => _SocialAccountsSectionState();
}

class _SocialAccountsSectionState extends ConsumerState<SocialAccountsSection> {
  List<SocialAccount>? _accounts;
  String? _error;
  var _unavailable = false;
  var _syncing = false;
  String? _leaving;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final accounts = await ref.read(cloudApiProvider).socialAccounts();
      if (mounted) {
        setState(() {
          _accounts = accounts;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _unavailable = e.status == 403 || e.status == 404 || e.status == 503;
        });
      }
    }
  }

  Future<void> _sync() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _syncing = true);
    try {
      await ref.read(cloudApiProvider).syncSocial();
      await _load();
      messenger.showSnackBar(SnackBar(content: Text(l10n.pgSocRefreshed)));
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.pgSocRefreshFailed}: ${e.message}')));
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _connect(String platform) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _leaving = platform);
    try {
      final url = await ref.read(cloudApiProvider).connectSocial(platform);
      if (url.isNotEmpty) await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.pgSocConnectFailed}: ${e.message}')));
    } finally {
      if (mounted) setState(() => _leaving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    if (_unavailable && _accounts == null) {
      return PaneMessage(icon: LucideIcons.megaphone, title: l10n.pgSocUnavailable, body: l10n.pgSocUnavailableBody);
    }
    final list = _accounts ?? const <SocialAccount>[];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.pgSocIntro,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                ),
              ),
              const SizedBox(width: 8),
              MamButton(
                label: l10n.pgPubRefreshAccounts,
                icon: LucideIcons.refreshCw,
                onPressed: _syncing ? null : () => unawaited(_sync()),
              ),
            ],
          ),
          if (_error != null && _accounts != null) ...[
            const SizedBox(height: 16),
            MamBanner(text: _error!, tone: Tone.danger, rounded: true),
          ],
          const SizedBox(height: 16),
          if (_accounts == null && _error == null)
            SizedBox(height: 160, child: MamLoading(label: l10n.pgPubLoadingAccounts))
          else
            LayoutBuilder(
              builder: (context, box) {
                final cols = (box.maxWidth / 292).floor().clamp(1, 6);
                final w = (box.maxWidth - (cols - 1) * 12) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final MapEntry(key: p, value: info) in socialPlatforms.entries)
                      SizedBox(
                        width: w,
                        child: MamContextMenu(
                          items: () => [
                            MamMenuItem(
                              label: l10n.pgSocConnectA(info.label),
                              icon: LucideIcons.plus,
                              onSelect: _leaving != null ? null : () => unawaited(_connect(p)),
                            ),
                            MamMenuItem(
                              label: l10n.pgSocRefreshThe,
                              icon: LucideIcons.refreshCw,
                              onSelect: _syncing ? null : () => unawaited(_sync()),
                            ),
                          ],
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: c.surface1,
                              borderRadius: BorderRadius.circular(MamRadius.card),
                              border: Border.all(color: c.line),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    PlatformBadge(platform: p, size: 32),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            info.label,
                                            style: TextStyle(
                                              fontSize: MamType.sm,
                                              fontWeight: FontWeight.w600,
                                              color: c.fg,
                                            ),
                                          ),
                                          Text(
                                            info.types.map(_typeName).join(' · '),
                                            style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                                          ),
                                        ],
                                      ),
                                    ),
                                    MamButton(
                                      label: l10n.pgPubConnect,
                                      icon: LucideIcons.plus,
                                      size: MamButtonSize.sm,
                                      tooltip: l10n.pgSocConnectA(info.label),
                                      onPressed: _leaving != null ? null : () => unawaited(_connect(p)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (list.any((a) => a.platform == p))
                                  for (final a in list.where((a) => a.platform == p))
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: c.surface2,
                                        borderRadius: BorderRadius.circular(MamRadius.button),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(color: c.ready, shape: BoxShape.circle),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              a.name.isEmpty ? info.label : a.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: MamType.sm, color: c.fg),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                else
                                  Text(
                                    l10n.pgSocNone,
                                    style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.info, size: 14, color: c.fgFaint),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.pgSocDisconnect,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _typeName(String t) {
    final l10n = context.l10n;
    return switch (t) {
      'short' => l10n.typeShort,
      'reel' => l10n.typeReel,
      _ => l10n.typeVideo,
    };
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
