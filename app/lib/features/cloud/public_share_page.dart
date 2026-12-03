import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_share.dart';
import '../../domain/services/media_player.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/ui.dart';
import 'cloud_account.dart';

/// The web's rem in the Modern skin (its `rem`-based spacing is drawn at 12.5 px).
const _rem = 12.5;

/// `/share?p=<idProject>&t=<token>`: the project and token of a link, or null when they are not
/// a link's.
({int project, String token})? readShareLocation(Uri uri) {
  final p = uri.queryParameters['p'], t = uri.queryParameters['t'];
  return validShareParams(p, t) ? (project: int.parse(p!), token: t!) : null;
}

/// Shared-link durations are milliseconds: "1:02:03" or "2:03"; '' for none.
String shareDuration(int? ms) {
  if (ms == null || ms <= 0) return '';
  final s = (ms / 1000).round();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}

/// What the page shows instead of the content.
enum _PageFailure { signIn, notRecipient, expired, unavailable, origin, error }

_PageFailure _pageFailure(ShareFailure f) => switch (f) {
  ShareFailure.signIn => _PageFailure.signIn,
  ShareFailure.notRecipient => _PageFailure.notRecipient,
  ShareFailure.expired => _PageFailure.expired,
  ShareFailure.origin => _PageFailure.origin,
  ShareFailure.error => _PageFailure.error,
  _ => _PageFailure.unavailable,
};

/// Why an action on an item did not work, shown under it.
String? _actionNote(AppLocalizations l10n, ShareFailure f) => switch (f) {
  ShareFailure.playLimit => l10n.pgPsPlayLimit,
  ShareFailure.downloadLimit => l10n.pgPsDownloadLimit,
  ShareFailure.downloadNotAllowed => l10n.pgPsDownloadNotAllowed,
  ShareFailure.processing => l10n.pgPsProcessing,
  ShareFailure.mediaMissing => l10n.pgPsMediaMissing,
  ShareFailure.origin => l10n.pgPsOriginBody,
  _ => null,
};

/// The page a shared link opens (the web's `public-share-page.tsx`), outside the app frame. A
/// link for anyone needs no session and sends no credentials. A link for chosen people uses the
/// signed-in account (from any project): its token on every share call and on its media.
class PublicSharePage extends ConsumerStatefulWidget {
  const PublicSharePage({super.key});

  @override
  ConsumerState<PublicSharePage> createState() => _PublicSharePageState();
}

class _PublicSharePageState extends ConsumerState<PublicSharePage> {
  ({int project, String token})? _location;
  PublicShareApi? _api;
  PublicLink? _link;
  _PageFailure? _failure;
  var _attempt = 0;
  var _leaving = false;
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _location = readShareLocation(GoRouterState.of(context).uri);
    unawaited(_open());
  }

  /// Opens the link (again): as the account signed in now.
  Future<void> _open() async {
    final location = _location;
    if (location == null) {
      setState(() => _failure = _PageFailure.unavailable);
      return;
    }
    final attempt = ++_attempt;
    final api = PublicShareApi(
      ref.read(cloudClientProvider),
      location.project,
      location.token,
      signedIn: ref.read(cloudAccountProvider).signedIn,
    );
    setState(() {
      _api = api;
      _link = null;
      _failure = null;
    });
    try {
      final link = await api.resolve();
      if (mounted && attempt == _attempt) setState(() => _link = link);
    } on Object catch (e) {
      if (mounted && attempt == _attempt) setState(() => _failure = _pageFailure(shareFailure(e)));
    }
  }

  void _fail(ShareFailure f) => setState(() => _failure = _pageFailure(f));

  Future<void> _signIn() async {
    await ref.read(cloudAccountProvider.notifier).signIn();
    if (mounted) await _open();
  }

  /// Signs out, then in with another account.
  Future<void> _leave() async {
    setState(() => _leaving = true);
    await ref.read(cloudAccountProvider.notifier).signOut();
    if (!mounted) return;
    setState(() => _leaving = false);
    await _signIn();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final account = ref.watch(cloudAccountProvider);
    final name = account.signedIn ? account.session?.token.user.displayName ?? '' : '';
    final link = _link;
    final selected = link?.access == ShareAccess.selectedUsers;
    final width = MediaQuery.sizeOf(context).width;
    final faint = TextStyle(fontSize: MamType.xs, color: c.fgFaint);

    final header = Container(
      height: 3 * _rem,
      padding: const EdgeInsets.symmetric(horizontal: _rem),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Image.asset('assets/brand/logo.png', width: 1.5 * _rem, height: 1.5 * _rem, filterQuality: FilterQuality.medium),
          const SizedBox(width: 0.5 * _rem),
          Text(
            'Easy MAM',
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
          ),
          if (selected) ...[
            const SizedBox(width: 0.5 * _rem),
            _Pill(icon: LucideIcons.users, label: l10n.pgPsSharedWithYou),
          ],
          const Spacer(),
          if (link != null) ...[
            Icon(LucideIcons.clock, size: 12, color: c.fgFaint),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                l10n.pgPsAvailableUntil(formatDateTime(link.expiresAt.toLocal(), seconds: false)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: faint,
              ),
            ),
          ],
          if (name.isNotEmpty && (selected || _failure == _PageFailure.notRecipient)) ...[
            if (width >= 640) ...[
              const SizedBox(width: 0.75 * _rem),
              Icon(LucideIcons.user, size: 12, color: c.fgMuted),
              const SizedBox(width: 4),
              Text(name, style: TextStyle(fontSize: MamType.xs, color: c.fgMuted)),
            ],
            const SizedBox(width: 0.75 * _rem),
            MamButton(
              label: l10n.pgPsSignOut,
              icon: LucideIcons.logOut,
              size: MamButtonSize.sm,
              variant: MamButtonVariant.ghost,
              onPressed: _leaving ? null : () => unawaited(_leave()),
            ),
          ],
        ],
      ),
    );

    final Widget body = switch (_failure) {
      _PageFailure.signIn => _Message(
        icon: LucideIcons.logIn,
        title: l10n.pgPsSignInTitle,
        body: l10n.pgPsSignInBody,
        action: MamButton.primary(label: l10n.pgPsSignIn, icon: LucideIcons.logIn, onPressed: () => unawaited(_signIn())),
      ),
      _PageFailure.notRecipient => _Message(
        icon: LucideIcons.shieldAlert,
        title: l10n.pgPsNoAccessTitle,
        body: name.isNotEmpty ? l10n.pgPsNoAccessNamed(name) : l10n.pgPsNoAccessBody,
        action: MamButton.primary(
          label: l10n.pgPsAnotherAccount,
          icon: LucideIcons.user,
          onPressed: _leaving ? null : () => unawaited(_leave()),
        ),
      ),
      _PageFailure.expired => _Message(icon: LucideIcons.clock, title: l10n.pgPsExpiredTitle, body: l10n.pgPsExpiredBody),
      _PageFailure.origin => _Message(
        icon: LucideIcons.shieldAlert,
        title: l10n.pgPsOriginTitle,
        body: l10n.pgPsOriginBody,
      ),
      _PageFailure.unavailable => _Message(
        icon: LucideIcons.link2Off,
        title: l10n.pgPsUnavailableTitle,
        body: l10n.pgPsUnavailableBody,
      ),
      _PageFailure.error => _Message(
        icon: LucideIcons.link2Off,
        title: l10n.pgPsErrorTitle,
        body: l10n.pgPsErrorBody,
        action: MamButton(label: l10n.pgPsTryAgain, onPressed: () => unawaited(_open())),
      ),
      null when link == null || _api == null => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6 * _rem),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            MamSpinner(size: 16, color: c.fgMuted),
            const SizedBox(width: 8),
            Text(l10n.pgPsOpening, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
          ],
        ),
      ),
      null =>
        link!.folder
            ? _FolderView(key: ValueKey(_attempt), api: _api!, link: link, onFailure: _fail)
            : _ItemView(
                key: ValueKey(_attempt),
                api: _api!,
                item: _Preview.ofLink(link),
                onFailure: _fail,
              ),
    };

    return Scaffold(
      backgroundColor: c.surface0,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 64 * _rem + (width >= 768 ? 4 : 2) * _rem),
                    child: Padding(padding: EdgeInsets.all(width >= 768 ? 2 * _rem : _rem), child: body),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = Tone.info.pill(context.mam);
    return Container(
      height: usesDesktopSizes ? 18 : 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(MamRadius.capsule)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg, height: 1.2),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6 * _rem),
        child: Column(
          children: [
            Icon(icon, size: 2.5 * _rem, color: c.fgFaint),
            const SizedBox(height: 0.75 * _rem),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: c.fg),
            ),
            if (body != null) ...[
              const SizedBox(height: 0.75 * _rem),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 24 * _rem),
                child: Text(
                  body!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 0.75 * _rem), action!],
          ],
        ),
      ),
    );
  }
}

/// What an item view shows: the link's own item, or one of a shared folder.
class _Preview {
  const _Preview({
    required this.name,
    this.assetId,
    this.assetType,
    this.durationMs,
    this.canPlay = false,
    this.canDownload = false,
    this.thumbnailUrl,
  });

  factory _Preview.ofLink(PublicLink l) => _Preview(
    name: l.name,
    assetType: l.assetType,
    durationMs: l.durationMs,
    canPlay: l.canPlay,
    canDownload: l.canDownload,
    thumbnailUrl: l.thumbnailUrl,
  );

  factory _Preview.ofItem(SharedFolderItem i) => _Preview(
    name: i.name,
    assetId: i.assetId,
    assetType: i.assetType,
    durationMs: i.durationMs,
    canPlay: i.canPlay,
    canDownload: i.canDownload,
    thumbnailUrl: i.thumbnailUrl,
  );

  final String name;
  final int? assetId;
  final String? assetType;
  final int? durationMs;
  final bool canPlay;
  final bool canDownload;
  final String? thumbnailUrl;
}

/// A picture from the share, with the viewer's token for a link for chosen people.
class _ShareImage extends ConsumerWidget {
  const _ShareImage({required this.api, required this.src, this.fit = BoxFit.cover, this.opacity = 1});
  final PublicShareApi api;
  final String src;
  final BoxFit fit;
  final double opacity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.read(cloudClientProvider);
    final token = api.audience == ShareAccess.selectedUsers ? client.session?.token.accessToken : null;
    return Opacity(
      opacity: opacity,
      child: Image.network(
        client.absolute(src),
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
        errorBuilder: (context, _, _) => ColoredBox(color: context.mam.surface3),
      ),
    );
  }
}

/// One shared item: picture or player, its facts, and a download when allowed.
class _ItemView extends ConsumerStatefulWidget {
  const _ItemView({super.key, required this.api, required this.item, required this.onFailure});
  final PublicShareApi api;
  final _Preview item;
  final ValueChanged<ShareFailure> onFailure;

  @override
  ConsumerState<_ItemView> createState() => _ItemViewState();
}

class _ItemViewState extends ConsumerState<_ItemView> {
  ShareTicket? _ticket;
  String? _busy;
  final _blocked = <ShareAction, ShareFailure>{};

  Future<void> _run(ShareAction action) async {
    setState(() => _busy = action.name);
    try {
      if (action == ShareAction.play) {
        final ticket = await widget.api.playback(widget.item.assetId);
        if (mounted) setState(() => _ticket = ticket);
      } else if (widget.api.audience != ShareAccess.selectedUsers) {
        await launchUrl(Uri.parse(widget.api.downloadUrl(widget.item.assetId)), mode: LaunchMode.externalApplication);
      } else {
        // A ticket first, for a clear error; then the system downloads it.
        final ticket = await widget.api.downloadTicket(widget.item.assetId);
        await launchUrl(Uri.parse(ticket.url), mode: LaunchMode.externalApplication);
      }
      if (mounted) setState(() => _blocked.remove(action));
    } on Object catch (e) {
      if (!mounted) return;
      final failure = shareFailure(e, action);
      if (_actionNote(context.l10n, failure) != null) {
        setState(() => _blocked[action] = failure);
      } else {
        widget.onFailure(failure);
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final item = widget.item;
    final picture = item.assetType == 'Image';
    final playable = item.canPlay && !picture;
    final notes = [
      for (final f in [_blocked[ShareAction.play], _blocked[ShareAction.download]])
        if (f != null) ?_actionNote(l10n, f),
    ];
    final facts = [?item.assetType, shareDuration(item.durationMs)].where((s) => s.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(MamRadius.card),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(
              color: Colors.black,
              child: _ticket != null
                  ? _SharedPlayer(
                      api: widget.api,
                      ticket: _ticket!,
                      name: item.name,
                      onUnavailable: () => setState(() => _ticket = null),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        if (item.thumbnailUrl != null)
                          _ShareImage(
                            api: widget.api,
                            src: item.thumbnailUrl!,
                            fit: picture ? BoxFit.contain : BoxFit.cover,
                            opacity: picture ? 1 : 0.8,
                          )
                        else
                          const Center(child: Icon(LucideIcons.fileText, size: 3 * _rem, color: Colors.white38)),
                        if (playable && _blocked[ShareAction.play] != ShareFailure.playLimit)
                          Center(
                            child: Semantics(
                              button: true,
                              label: l10n.pgPsPlay,
                              child: GestureDetector(
                                onTap: _busy == 'play' ? null : () => unawaited(_run(ShareAction.play)),
                                child: Container(
                                  width: 4 * _rem,
                                  height: 4 * _rem,
                                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                  child: _busy == 'play'
                                      ? const Center(child: MamSpinner(size: 22, color: Colors.white))
                                      : const Padding(
                                          padding: EdgeInsets.only(left: 2),
                                          child: Icon(LucideIcons.play, size: 22, color: Colors.white),
                                        ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ),
        for (final note in notes) ...[
          const SizedBox(height: 0.75 * _rem),
          Text(note, style: TextStyle(fontSize: MamType.sm, color: c.warn)),
        ],
        const SizedBox(height: 0.75 * _rem),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: c.fg),
                  ),
                  if (facts.isNotEmpty) Text(facts, style: TextStyle(fontSize: MamType.xs, color: c.fgMuted)),
                ],
              ),
            ),
            if (item.canDownload)
              MamButton.primary(
                label: l10n.pgPsDownload,
                icon: LucideIcons.download,
                onPressed:
                    _busy == 'download' ||
                        _blocked[ShareAction.download] == ShareFailure.downloadLimit ||
                        _blocked[ShareAction.download] == ShareFailure.downloadNotAllowed
                    ? null
                    : () => unawaited(_run(ShareAction.download)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Plays a ticket address as given (HLS or a file), with the viewer's token for a link for
/// chosen people.
class _SharedPlayer extends ConsumerStatefulWidget {
  const _SharedPlayer({required this.api, required this.ticket, required this.name, required this.onUnavailable});
  final PublicShareApi api;
  final ShareTicket ticket;
  final String name;
  final VoidCallback onUnavailable;

  @override
  ConsumerState<_SharedPlayer> createState() => _SharedPlayerState();
}

class _SharedPlayerState extends ConsumerState<_SharedPlayer> {
  late final MediaPlayer _player = ref.read(mediaPlayerFactoryProvider)();
  StreamSubscription<String>? _errors;
  var _playing = false;
  StreamSubscription<bool>? _state;

  @override
  void initState() {
    super.initState();
    final client = ref.read(cloudClientProvider);
    final token = widget.api.audience == ShareAccess.selectedUsers ? client.session?.token.accessToken : null;
    _errors = _player.errorStream.listen((_) => widget.onUnavailable());
    _state = _player.playingStream.listen((p) {
      if (mounted) setState(() => _playing = p);
    });
    unawaited(
      _player
          .openUrl(widget.ticket.url, headers: {if (token != null) 'Authorization': 'Bearer $token'})
          .then((_) => _player.play())
          .catchError((Object _) => widget.onUnavailable()),
    );
  }

  @override
  void dispose() {
    unawaited(_errors?.cancel());
    unawaited(_state?.cancel());
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.name,
    child: Stack(
      fit: StackFit.expand,
      children: [
        _player.buildView(context),
        Positioned(
          left: 8,
          bottom: 8,
          child: MamButton.icon(
            icon: _playing ? LucideIcons.pause : LucideIcons.play,
            tooltip: _playing ? context.l10n.pgPsPause : context.l10n.pgPsPlay,
            onPressed: () => unawaited(_player.playOrPause()),
          ),
        ),
      ],
    ),
  );
}

/// A shared folder: its items 50 at a time, sub-folders to open, an item to view.
class _FolderView extends ConsumerStatefulWidget {
  const _FolderView({super.key, required this.api, required this.link, required this.onFailure});
  final PublicShareApi api;
  final PublicLink link;
  final ValueChanged<ShareFailure> onFailure;

  @override
  ConsumerState<_FolderView> createState() => _FolderViewState();
}

class _FolderViewState extends ConsumerState<_FolderView> {
  int? _bin;
  var _page = 0;
  SharedFolderContents? _contents;
  var _error = false;
  SharedFolderItem? _open;
  var _asked = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final asked = ++_asked;
    try {
      final data = await widget.api.contents(_bin, _page);
      if (mounted && asked == _asked) {
        setState(() {
          _error = false;
          _contents = data;
        });
      }
    } on Object catch (e) {
      if (!mounted || asked != _asked) return;
      final f = shareFailure(e);
      if (f == ShareFailure.error) {
        setState(() => _error = true);
      } else {
        widget.onFailure(f);
      }
    }
  }

  void _go(int? bin, [int page = 0]) {
    setState(() {
      _bin = bin;
      _page = page;
    });
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final contents = _contents;
    final title = contents?.currentBinName ?? widget.link.name;
    if (_open != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MamButton(
            label: title,
            icon: LucideIcons.chevronLeft,
            variant: MamButtonVariant.ghost,
            onPressed: () => setState(() => _open = null),
          ),
          const SizedBox(height: 0.75 * _rem),
          _ItemView(api: widget.api, item: _Preview.ofItem(_open!), onFailure: widget.onFailure),
        ],
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1024 ? 4 : (width >= 640 ? 3 : 2);
    final pages = contents == null ? 1 : (contents.totalItems / contents.pageSize).ceil().clamp(1, 1 << 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (contents?.parentBinId != null && contents!.currentBinId != contents.rootBinId) ...[
              MamButton.icon(
                icon: LucideIcons.chevronLeft,
                tooltip: l10n.pgPsBack,
                variant: MamButtonVariant.ghost,
                size: MamButtonSize.sm,
                onPressed: () => _go(contents.parentBinId == contents.rootBinId ? null : contents.parentBinId),
              ),
              const SizedBox(width: 0.5 * _rem),
            ],
            Icon(LucideIcons.folder, size: 1.25 * _rem, color: c.accent),
            const SizedBox(width: 0.5 * _rem),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: MamType.lg, fontWeight: FontWeight.w600, color: c.fg),
              ),
            ),
            if (contents != null) ...[
              const SizedBox(width: 0.5 * _rem),
              Text(
                l10n.pgPsNItems(contents.totalItems),
                style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
              ),
            ],
          ],
        ),
        const SizedBox(height: 0.75 * _rem),
        if (_error)
          Text(l10n.pgPsErrorTitle, style: TextStyle(fontSize: MamType.sm, color: c.danger))
        else if (contents == null)
          Row(
            children: [
              MamSpinner(size: 16, color: c.fgMuted),
              const SizedBox(width: 8),
              Text(l10n.pgPsLoading, style: TextStyle(fontSize: MamType.sm, color: c.fgMuted)),
            ],
          )
        else if (contents.items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2.5 * _rem),
            child: Text(
              l10n.pgPsEmptyFolder,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final tile = (box.maxWidth - (columns - 1) * 0.75 * _rem) / columns;
              return Wrap(
                spacing: 0.75 * _rem,
                runSpacing: 0.75 * _rem,
                children: [
                  for (final item in contents.items)
                    SizedBox(
                      width: tile,
                      child: _Tile(
                        api: widget.api,
                        item: item,
                        onTap: () => item.folder ? _go(item.binId) : setState(() => _open = item),
                      ),
                    ),
                ],
              );
            },
          ),
        if (pages > 1) ...[
          const SizedBox(height: 0.75 * _rem),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              MamButton(
                label: l10n.pgPsPrevious,
                size: MamButtonSize.sm,
                onPressed: _page == 0 ? null : () => _go(_bin, _page - 1),
              ),
              const SizedBox(width: 0.5 * _rem),
              Text(
                l10n.pgPsPageOf(_page + 1, pages),
                style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
              ),
              const SizedBox(width: 0.5 * _rem),
              MamButton(
                label: l10n.pgPsNext,
                size: MamButtonSize.sm,
                onPressed: _page + 1 >= pages ? null : () => _go(_bin, _page + 1),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Tile extends StatefulWidget {
  const _Tile({required this.api, required this.item, required this.onTap});
  final PublicShareApi api;
  final SharedFolderItem item;
  final VoidCallback onTap;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final item = widget.item;
    final d = shareDuration(item.durationMs);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Semantics(
        button: true,
        label: item.name,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.all(0.375 * _rem),
            decoration: BoxDecoration(
              color: _hover ? c.surface3 : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(MamRadius.button),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ColoredBox(
                      color: c.surface3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (item.folder)
                            Center(child: Icon(LucideIcons.folder, size: 2.5 * _rem, color: c.accent))
                          else if (item.thumbnailUrl != null)
                            _ShareImage(api: widget.api, src: item.thumbnailUrl!)
                          else
                            Center(child: Icon(LucideIcons.fileText, size: 2 * _rem, color: c.fgFaint)),
                          if (d.isNotEmpty)
                            Positioned(
                              right: 4,
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(MamRadius.menuItem),
                                ),
                                child: Text(d, style: MamType.mono(size: MamType.xs2, color: Colors.white)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 0.375 * _rem),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: MamType.sm, color: c.fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
