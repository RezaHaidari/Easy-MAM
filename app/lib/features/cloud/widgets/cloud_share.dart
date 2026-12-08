import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/l10n.dart';
import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../core/json.dart';
import '../../../data/cloud/cloud_api.dart';
import '../../../data/cloud/cloud_api_share.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/ui/ui.dart';
import '../../library/library_controller.dart';
import '../cloud_account.dart';
import 'cloud_publish.dart' show socialPublishingProvider;

export '../../../data/cloud/cloud_api_share.dart' show ShareTarget, ShareLink, LinkState, ShareAccess;

// ---------------------------------------------------------------- links and their addresses

/// Shared links of the project, with the addresses made on this device (the list endpoint does
/// not return them, only creation and rotation do). Addresses are kept per server, project and
/// user until their link expires or changes, as the web keeps them per browser.
class ShareLinks {
  ShareLinks(this.ref);
  final Ref ref;

  CloudApi get _api => ref.read(cloudApiProvider);

  String? get _key {
    final account = ref.read(cloudAccountProvider);
    final project = account.project;
    if (project == null) return null;
    return 'share-urls@${ref.read(cloudClientProvider).server}#${project.id}#${account.session?.token.user.username ?? ''}';
  }

  JsonMap _read() {
    final key = _key;
    if (key == null) return {};
    final raw = ref.read(libraryProvider).store.readPref(key);
    final now = DateTime.now();
    return {
      if (raw is Map)
        for (final MapEntry(:key, :value) in raw.entries)
          if (value is Map && (DateTime.tryParse('${value['expiresAtUtc']}')?.isAfter(now) ?? false))
            '$key': value.cast<String, Object?>(),
    };
  }

  void _write(JsonMap entries) {
    final key = _key;
    if (key == null) return;
    ref.read(libraryProvider).store.writePref(key, entries.isEmpty ? null : entries);
  }

  void _remember(ShareLink link, String url) => _write({
    ..._read(),
    '${link.id}': {
      'url': url,
      'version': link.policyVersion,
      'createdAtUtc': link.createdAtRaw,
      'expiresAtUtc': link.expiresAt.toUtc().toIso8601String(),
    },
  });

  void _forget(int id) => _write(_read()..remove('$id'));

  String? _cached(ShareLink link) {
    final e = _read()['${link.id}'];
    if (e is! Map || e['version'] != link.policyVersion || e['createdAtUtc'] != link.createdAtRaw) return null;
    return e['url'] as String?;
  }

  ShareLink _listed(ShareLink link) {
    if (link.state != LinkState.active) {
      _forget(link.id);
      return link.withUrl(null);
    }
    final url = link.url ?? _cached(link);
    if (url != null) _remember(link, url);
    return link.withUrl(url);
  }

  ShareLink _created(ShareLink link) {
    if (link.url != null) _remember(link, link.url!);
    return link;
  }

  Future<List<ShareLink>> list() async => [for (final l in await _api.shareLinks()) _listed(l)];

  Future<ShareLink> create(ShareTarget target, ShareLinkPolicy policy) async =>
      _created(await _api.createShareLink(target, policy));

  Future<void> update(ShareLink link, ShareLinkPolicy policy) async {
    await _api.updateShareLink(link.id, policy);
    // The address stays the same; only its validity window moves.
    final url = _cached(link);
    if (url != null) {
      _write({
        ..._read(),
        '${link.id}': {
          'url': url,
          'version': link.policyVersion + 1,
          'createdAtUtc': link.createdAtRaw,
          'expiresAtUtc': policy.expiresAt.toUtc().toIso8601String(),
        },
      });
    }
  }

  Future<void> revoke(int id) async {
    await _api.revokeShareLink(id);
    _forget(id);
  }

  Future<ShareLink> rotate(int id) async => _created(await _api.rotateShareLink(id));

  /// An active link for anyone (posts are public) whose address is known here, else a new
  /// view-only one (7 days).
  Future<ShareLink> publicLinkFor(ShareTarget target) async {
    final now = DateTime.now();
    final existing =
        (await list())
            .where(
              (l) =>
                  l.access == ShareAccess.public &&
                  l.folder == target.folder &&
                  l.targetId == target.id &&
                  l.stateAt(now) == LinkState.active &&
                  l.url != null &&
                  l.expiresAt.difference(now) > const Duration(hours: 12),
            )
            .toList()
          ..sort((a, b) => b.expiresAt.compareTo(a.expiresAt));
    if (existing.isNotEmpty) return existing.first;
    return create(
      target,
      ShareLinkPolicy(expiresAt: now.add(const Duration(days: 7)), description: 'Shared to social media'),
    );
  }
}

final shareLinksProvider = Provider<ShareLinks>(ShareLinks.new);

/// The project's links, newest first (read again after every change here).
final sharedLinksProvider = FutureProvider.autoDispose<List<ShareLink>>((ref) async {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  final links = await ref.read(shareLinksProvider).list();
  return links..sort((a, b) => b.createdAt.compareTo(a.createdAt));
});

/// Whether this server can share with chosen people (asked once per session).
final shareRecipientsSupportedProvider = FutureProvider<bool>((ref) {
  ref.watch(cloudAccountProvider.select((s) => s.project?.id));
  return ref.read(cloudApiProvider).shareRecipientsSupported();
});

/// Raw server messages can contain paths or internals; share actions use one plain message.
String shareErrorText(AppLocalizations l10n, Object error) {
  if (error is CloudException) {
    final people = _recipientError(l10n, error.code);
    if (people != null) return people;
  }
  if (error is FormatException || error is TypeError) return l10n.pgShUnexpected;
  return l10n.pgShActionFailed;
}

String? _recipientError(AppLocalizations l10n, String code) => switch (code) {
  'shared_recipient_required' => l10n.pgShPickSomeone,
  'shared_recipients_invalid' => l10n.pgShRecipientsInvalid,
  _ => null,
};

String _policyError(AppLocalizations l10n, String message) => switch (message) {
  'Choose an expiry in the future.' => l10n.pgShInFuture,
  'Pick at least one person.' => l10n.pgShPickSomeone,
  _ when message.startsWith('Links can expire') => l10n.pgShUpTo30,
  _ when message.startsWith('A link can be shared') => l10n.pgShUpToPeople(maxShareRecipients),
  _ => l10n.pgShWholeNumbers,
};

// ---------------------------------------------------------------- opening

/// Opens the share dialog for a cloud file or folder (the web's `ShareLinkHost`): a new link on
/// the left, the item's existing links on the right. [created]: a link made elsewhere (a clip
/// shared in the background), shown ready to post.
Future<void> shareCloudItem(
  BuildContext context, {
  required int id,
  required bool folder,
  required String name,
  bool canDownload = true,
  ShareLink? created,
}) => showMamDialog<void>(
  context,
  builder: (_) => _ShareDialog(
    target: ShareTarget(id: id, folder: folder, name: name, canDownload: canDownload),
    created: created,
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

/// The Share menu of an item (the web's `shareMenuEntries`): a link, and for videos publishing
/// to social media ([publish]).
List<MamMenuEntry> shareMenuEntries(BuildContext context, ShareTarget target, {MamMenuItem? publish}) => [
  MamMenuItem(
    label: context.l10n.pgShShareLink,
    icon: LucideIcons.link2,
    onSelect: () => unawaited(
      shareCloudItem(
        context,
        id: target.id,
        folder: target.folder,
        name: target.name,
        canDownload: target.canDownload,
      ),
    ),
  ),
  ?publish,
];

void _toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

Future<void> _copy(BuildContext context, String url) async {
  final copied = context.l10n.pgShCopied;
  await Clipboard.setData(ClipboardData(text: url));
  if (context.mounted) _toast(context, copied);
}

// ---------------------------------------------------------------- the policy form

class _PolicyForm extends ConsumerStatefulWidget {
  const _PolicyForm({required this.target, this.link, required this.onSubmit, required this.failTitle, this.onCancel});

  final ShareTarget target;
  final ShareLink? link;
  final Future<void> Function(ShareLinkPolicy policy) onSubmit;
  final String failTitle;
  final VoidCallback? onCancel;

  @override
  ConsumerState<_PolicyForm> createState() => _PolicyFormState();
}

class _PolicyFormState extends ConsumerState<_PolicyForm> {
  static const _choices = ['1', '7', '14', '30', 'custom'];

  late var _audience = widget.link?.access ?? ShareAccess.public;
  late var _people = widget.link?.people ?? const <ShareRecipient>[];
  String? _peopleError;
  late var _allowDownload = widget.link?.allowDownload ?? false;
  late var _expiry = widget.link != null ? 'custom' : '7';
  late var _custom = widget.link?.expiresAt.toLocal() ?? DateTime.now().add(const Duration(days: 7));
  late final _plays = TextEditingController(text: widget.link?.maxPlays?.toString() ?? '');
  late final _downloads = TextEditingController(text: widget.link?.maxDownloads?.toString() ?? '');
  late final _note = TextEditingController(text: widget.link?.description ?? '');
  String? _error;
  var _busy = false;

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
      lastDate: now.add(const Duration(days: maxShareDays)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_custom));
    if (time == null) return;
    setState(() => _custom = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final now = DateTime.now();
    int? limit(TextEditingController c) => c.text.trim().isEmpty ? null : int.tryParse(c.text.trim()) ?? -1;
    final policy = ShareLinkPolicy(
      expiresAt: _expiry == 'custom' ? _custom : now.add(Duration(days: int.parse(_expiry))),
      allowDownload: _allowDownload,
      maxPlays: limit(_plays),
      maxDownloads: _allowDownload ? limit(_downloads) : null,
      description: _note.text.trim(),
      access: _audience,
      recipientIds: _audience == ShareAccess.selectedUsers ? [for (final r in _people) r.id] : const [],
    );
    final invalid = policy.validate(now);
    final aboutPeople = invalid != null && _audience == ShareAccess.selectedUsers && _people.isEmpty;
    setState(() {
      _error = invalid != null && !aboutPeople ? _policyError(l10n, invalid) : null;
      _peopleError = aboutPeople ? _policyError(l10n, invalid) : null;
    });
    if (invalid != null) return;
    if (widget.link?.access == ShareAccess.selectedUsers && _audience == ShareAccess.public) {
      final ok = await confirmAction(
        context,
        title: l10n.pgShOpenToAnyoneTitle,
        message: l10n.pgShOpenToAnyoneBody,
        confirmLabel: l10n.pgShOpenToAnyone,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await widget.onSubmit(policy);
    } on Object catch (e) {
      if (!mounted) return;
      final people = e is CloudException ? _recipientError(l10n, e.code) : null;
      if (people != null) {
        setState(() => _peopleError = people);
      } else {
        _toast(context, '${widget.failTitle}: ${shareErrorText(l10n, e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    // A link already for chosen people keeps the choice even if the probe fails.
    final canChoose =
        ref.watch(shareRecipientsSupportedProvider).value == true ||
        widget.link?.access == ShareAccess.selectedUsers;
    final selected = _audience == ShareAccess.selectedUsers;
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canChoose) ...[
          MamField(
            label: l10n.pgShWhoCanOpen,
            stacked: true,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: MamSegmented<ShareAccess>(
                segments: [
                  MamSegment(value: ShareAccess.public, icon: LucideIcons.globe, label: l10n.pgShAnyoneWithLink),
                  MamSegment(value: ShareAccess.selectedUsers, icon: LucideIcons.lock, label: l10n.pgShSelectedPeople),
                ],
                selected: _audience,
                onChanged: (v) => setState(() {
                  _audience = v;
                  _peopleError = null;
                }),
              ),
            ),
          ),
          gap,
        ],
        if (selected) ...[
          RecipientPicker(
            value: _people,
            invalid: _peopleError != null,
            enabled: !_busy,
            onChanged: (next) => setState(() {
              _people = next;
              _peopleError = null;
            }),
          ),
          if (_peopleError != null) ...[
            const SizedBox(height: 4),
            Text(
              _peopleError!,
              style: TextStyle(fontSize: MamType.xs, color: c.danger),
            ),
          ],
          gap,
        ],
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
                  selected ? l10n.pgShOnlyChosen : l10n.pgShAnyone,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
              ),
            ],
          ),
        ),
        gap,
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
        gap,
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
        gap,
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
        gap,
        MamField(
          label: l10n.pgShNote,
          stacked: true,
          child: MamInput(
            controller: _note,
            maxLines: 2,
            minLines: 2,
            maxLength: 500,
            semanticLabel: l10n.pgShNoteLabel,
          ),
        ),
        if (_error != null) ...[
          gap,
          Text(
            _error!,
            style: TextStyle(fontSize: MamType.sm, color: c.danger),
          ),
        ],
        gap,
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (widget.onCancel != null) ...[
              MamButton(label: l10n.cancel, onPressed: _busy ? null : widget.onCancel),
              const SizedBox(width: 8),
            ],
            MamButton.primary(
              label: widget.link != null ? l10n.pgShSave : l10n.pgShCreate,
              icon: widget.link != null ? null : LucideIcons.link2,
              onPressed: _busy ? null : () => unawaited(_submit()),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- the people of a link

/// Chooses the people a link is for (the web's `RecipientPicker`). Search covers active Easy MAM
/// accounts in any project (by name, user name or email); the chosen ones show as chips. Nobody
/// is listed until something is typed: the directory is not shown to browse.
class RecipientPicker extends ConsumerStatefulWidget {
  const RecipientPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.invalid = false,
    this.enabled = true,
  });

  final List<ShareRecipient> value;
  final ValueChanged<List<ShareRecipient>> onChanged;
  final bool invalid;
  final bool enabled;

  @override
  ConsumerState<RecipientPicker> createState() => _RecipientPickerState();
}

class _RecipientPickerState extends ConsumerState<RecipientPicker> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _link = LayerLink();
  final _overlay = OverlayPortalController();
  Timer? _debounce;
  var _search = '';
  var _active = 0;
  var _open = false;
  var _fetching = false;
  List<ShareRecipient>? _found;
  var _asked = 0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) {
        Future<void>.delayed(const Duration(milliseconds: 120), () {
          if (mounted) setState(() => _open = false);
        });
      } else if (_text.text.trim().isNotEmpty) {
        setState(() => _open = true);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Second line of a person: their email, else user name, when it says more than the label.
  static String _detail(ShareRecipient r) =>
      [r.email, r.username].firstWhere((v) => v != null && v.trim().isNotEmpty && v.trim() != r.label, orElse: () => '') ??
      '';

  bool get _full => widget.value.length >= maxShareRecipients;

  List<ShareRecipient> get _options {
    final chosen = {for (final r in widget.value) r.id};
    return (_found ?? const <ShareRecipient>[]).where((r) => !chosen.contains(r.id)).take(8).toList();
  }

  void _changed(String text) {
    setState(() {
      _open = true;
      _active = 0;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => unawaited(_query(text.trim())));
  }

  Future<void> _query(String search) async {
    if (!mounted) return;
    setState(() {
      _search = search;
      _fetching = search.isNotEmpty;
      if (search.isEmpty) _found = null;
    });
    if (search.isEmpty) return;
    final asked = ++_asked;
    try {
      final found = await ref.read(cloudApiProvider).shareRecipients(search);
      if (mounted && asked == _asked) setState(() => _found = found);
    } on CloudException {
      if (mounted && asked == _asked) setState(() => _found = const []);
    } finally {
      if (mounted && asked == _asked) setState(() => _fetching = false);
    }
  }

  void _pick(ShareRecipient r) {
    if (_full) return;
    widget.onChanged([...widget.value, r]);
    _text.clear();
    // Closed until the next keystroke, so the list does not cover the rest of the form.
    setState(() {
      _active = 0;
      _open = false;
    });
  }

  void _remove(int id) => widget.onChanged([
    for (final r in widget.value)
      if (r.id != id) r,
  ]);

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final options = _options;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _open = _text.text.trim().isNotEmpty;
        _active = (_active + 1).clamp(0, options.isEmpty ? 0 : options.length - 1);
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _active = (_active - 1).clamp(0, options.isEmpty ? 0 : options.length - 1));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      // Enter picks; it never submits the form from here.
      if (_showList && _active < options.length) _pick(options[_active]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _showList) {
      // Escape closes the suggestions, not the dialog around them.
      setState(() => _open = false);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace && _text.text.isEmpty && widget.value.isNotEmpty) {
      _remove(widget.value.last.id);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool get _typed => _text.text.trim().isNotEmpty;

  /// While the debounce catches up with the typing, the previous answer is not shown.
  bool get _current => _typed && _search == _text.text.trim();

  bool get _showList => _open && !_full && _typed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final show = _showList;
    if (show && !_overlay.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _overlay.show() : null);
    } else if (!show && _overlay.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _overlay.hide() : null);
    }
    final options = _options;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.value.isNotEmpty) ...[
          Semantics(
            label: l10n.pgShPeople,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final r in widget.value)
                  Tooltip(
                    message: _detail(r),
                    child: Container(
                      padding: const EdgeInsetsDirectional.only(start: 8, end: 2, top: 2, bottom: 2),
                      decoration: BoxDecoration(
                        color: c.surface3,
                        borderRadius: BorderRadius.circular(MamRadius.capsule),
                        border: Border.all(color: c.lineStrong),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.user, size: 12, color: c.fgMuted),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              r.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: MamType.xs, color: c.fg),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Semantics(
                            button: true,
                            label: l10n.pgShRemovePerson(r.label),
                            child: GestureDetector(
                              onTap: widget.enabled ? () => _remove(r.id) : null,
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: Icon(LucideIcons.x, size: 12, color: c.fgMuted),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        CompositedTransformTarget(
          link: _link,
          child: OverlayPortal(
            controller: _overlay,
            overlayChildBuilder: (_) => Positioned(
              width: (context.findRenderObject() as RenderBox?)?.size.width ?? 280,
              child: CompositedTransformFollower(
                link: _link,
                targetAnchor: Alignment.bottomLeft,
                offset: const Offset(0, 2),
                child: TextFieldTapRegion(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 256),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: c.surface2,
                      borderRadius: BorderRadius.circular(MamRadius.button),
                      border: Border.all(color: c.lineStrong),
                      boxShadow: c.shadowPop,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: ListView(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        children: [
                          if (_current)
                            for (final (i, r) in options.indexed)
                              MouseRegion(
                                onEnter: (_) => setState(() => _active = i),
                                child: GestureDetector(
                                  onTap: () => _pick(r),
                                  child: Container(
                                    color: i == _active ? c.accent : Colors.transparent,
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                    child: Row(
                                      children: [
                                        Icon(
                                          LucideIcons.user,
                                          size: 16,
                                          color: i == _active ? Colors.white : c.fg,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                r.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: MamType.sm,
                                                  color: i == _active ? Colors.white : c.fg,
                                                ),
                                              ),
                                              if (_detail(r).isNotEmpty)
                                                Text(
                                                  _detail(r),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: MamType.xs,
                                                    color: i == _active ? Colors.white70 : c.fgFaint,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          if (!_current || options.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              child: Row(
                                children: [
                                  if (_fetching || !_current) ...[
                                    MamSpinner(size: 16, color: c.fgFaint),
                                    const SizedBox(width: 8),
                                    Text(
                                      l10n.pgShSearching,
                                      style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                                    ),
                                  ] else
                                    Text(
                                      l10n.pgShNoOneFound,
                                      style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child: Focus(
              onKeyEvent: _key,
              skipTraversal: true,
              child: MamInput(
                controller: _text,
                focusNode: _focus,
                invalid: widget.invalid,
                enabled: widget.enabled && !_full,
                placeholder: _full ? l10n.pgShUpToPeople(maxShareRecipients) : l10n.pgShAddPeoplePlaceholder,
                semanticLabel: l10n.pgShAddPeople,
                onChanged: _changed,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- one link

/// A capsule with an icon (the web's `Pill` with an icon inside).
class _IconPill extends StatelessWidget {
  const _IconPill({required this.icon, required this.label, required this.tone});
  final IconData icon;
  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = tone.pill(context.mam);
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

/// Who can open a link: anyone with it, or the chosen people (named in a tooltip).
class _AudiencePill extends StatelessWidget {
  const _AudiencePill({required this.link});
  final ShareLink link;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (link.access != ShareAccess.selectedUsers) {
      return _IconPill(icon: LucideIcons.globe, label: l10n.pgShAnyoneWithLink, tone: Tone.muted);
    }
    final names = [for (final r in link.people) r.label];
    return Tooltip(
      message: names.isEmpty ? l10n.pgShNoOne : names.join(', '),
      child: _IconPill(
        icon: LucideIcons.users,
        label: names.length == 1 ? l10n.pgShOnePerson : l10n.pgShNPeople(names.length),
        tone: names.isEmpty ? Tone.warn : Tone.info,
      ),
    );
  }
}

/// One link: its state, audience, validity, use counts and actions (the web's `LinkRow`).
class LinkRow extends ConsumerStatefulWidget {
  const LinkRow({super.key, required this.link, this.target, required this.onChanged, this.last = false});

  final ShareLink link;

  /// The last of its list: no line under it.
  final bool last;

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
  late final _address = TextEditingController(text: widget.link.url ?? '');

  @override
  void didUpdateWidget(LinkRow old) {
    super.didUpdateWidget(old);
    if (old.link.url != widget.link.url) _address.text = widget.link.url ?? '';
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job, String done) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await job();
      if (mounted) _toast(context, done);
      widget.onChanged();
    } on Object catch (e) {
      if (mounted) _toast(context, '${l10n.pgShCouldNotUpdate}: ${shareErrorText(l10n, e)}');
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
      await _run(() => ref.read(shareLinksProvider).rotate(widget.link.id), l10n.pgShRotated);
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
      await _run(() => ref.read(shareLinksProvider).revoke(widget.link.id), l10n.pgShRevoked2);
    }
  }

  // Right-click on a link: the same actions as its buttons.
  List<MamMenuEntry> _menu() {
    final l10n = context.l10n;
    final link = widget.link;
    if (link.state != LinkState.active) return [MamMenuItem(label: l10n.pgShNoLonger)];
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
    final state = link.state;
    final target = widget.target ?? link.target;
    final faint = TextStyle(fontSize: MamType.xs, color: c.fgFaint);
    Widget count(IconData icon, String tip, int n, int? max) => Tooltip(
      message: tip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: c.fgFaint),
          const SizedBox(width: 3),
          Text('$n${max != null ? ' / $max' : ''}', style: faint),
        ],
      ),
    );
    return MamContextMenu(
      items: _menu,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: widget.last ? null : Border(bottom: BorderSide(color: c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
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
                _AudiencePill(link: link),
                if (widget.target == null)
                  Text(
                    link.targetName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w500, color: c.fg),
                  ),
                Text(
                  state == LinkState.active
                      ? l10n.pgShExpiresOn(formatDateTime(link.expiresAt, seconds: false))
                      : formatDateTime(link.expiresAt, seconds: false),
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    count(LucideIcons.eye, l10n.pgShPlays, link.plays, link.maxPlays),
                    if (link.allowDownload) ...[
                      const SizedBox(width: 8),
                      count(LucideIcons.download, l10n.pgShDownloads, link.downloads, link.maxDownloads),
                    ],
                  ],
                ),
              ],
            ),
            if (link.description != null) ...[
              const SizedBox(height: 8),
              Text(
                link.description!,
                style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
              ),
            ],
            if (state == LinkState.active) ...[
              const SizedBox(height: 8),
              // The address gets a row of its own, so it reads in full whatever the panel's width.
              if (link.url != null)
                Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: link.url!,
                        child: MamInput(
                          controller: _address,
                          readOnly: true,
                          mono: true,
                          fontSize: MamType.xs,
                          semanticLabel: l10n.pgShLinkLabel,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    MamButton(
                      label: l10n.pgShCopy,
                      icon: LucideIcons.copy,
                      size: MamButtonSize.sm,
                      onPressed: () => unawaited(_copy(context, link.url!)),
                    ),
                    const SizedBox(width: 6),
                    MamButton.icon(
                      icon: LucideIcons.qrCode,
                      tooltip: l10n.pgShQr,
                      variant: MamButtonVariant.ghost,
                      size: MamButtonSize.sm,
                      active: _qr,
                      onPressed: () => setState(() => _qr = !_qr),
                    ),
                  ],
                )
              else
                Text(l10n.pgShNoAddress, style: faint),
              const SizedBox(height: 8),
              Transform.translate(
                offset: const Offset(-8, 0),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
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
              ),
              if (link.url != null && link.access == ShareAccess.public && ref.watch(socialPublishingProvider)) ...[
                const SizedBox(height: 8),
                SocialRow(target: target, url: link.url!),
              ],
              if (_qr && link.url != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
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
                  target: widget.target ?? ShareTarget(id: link.targetId, folder: link.folder, name: link.targetName),
                  link: link,
                  failTitle: l10n.pgShCouldNotUpdate,
                  onCancel: () => setState(() => _editing = false),
                  onSubmit: (policy) async {
                    await ref.read(shareLinksProvider).update(link, policy);
                    if (!context.mounted) return;
                    _toast(context, l10n.pgShUpdated);
                    setState(() => _editing = false);
                    widget.onChanged();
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

/// Opens [network]'s share page for [target]: with [url], or the item's public link (an active
/// one is reused, otherwise a new view-only one is made).
Future<void> shareToNetwork(WidgetRef ref, SocialNetwork network, ShareTarget target, {String? url}) async {
  final address = url ?? (await ref.read(shareLinksProvider).publicLinkFor(target)).url;
  if (address == null) return;
  await launchUrl(network.intent(address, shareTitle(target.name)), mode: LaunchMode.externalApplication);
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
    if (!ref.watch(socialPublishingProvider)) return const SizedBox.shrink();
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
            margin: const EdgeInsetsDirectional.only(end: 4),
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
    return Semantics(
      label: l10n.pgShPostTo,
      container: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 4,
        children: [
          if (label)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: Text(
                l10n.pgShPostTo,
                style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
              ),
            ),
          for (final n in SocialNetwork.values)
            button(
              l10n.pgShShareTo(n.label),
              Icon(n.icon, size: 14, color: c.fg),
              () => unawaited(shareToNetwork(ref, n, target, url: url)),
            ),
          Builder(
            builder: (anchor) => button(l10n.pgShMoreApps, Icon(LucideIcons.share, size: 14, color: c.fgMuted), () {
              final box = anchor.findRenderObject() as RenderBox?;
              final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
              unawaited(ref.read(platformServicesProvider).shareText(url, origin: origin));
            }),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- the dialog

class _ShareDialog extends ConsumerStatefulWidget {
  const _ShareDialog({required this.target, this.created});
  final ShareTarget target;
  final ShareLink? created;

  @override
  ConsumerState<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends ConsumerState<_ShareDialog> {
  late ShareLink? _created = widget.created;
  late final _address = TextEditingController(text: widget.created?.url ?? '');

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _create(ShareLinkPolicy policy) async {
    final link = await ref.read(shareLinksProvider).create(widget.target, policy);
    if (!mounted) return;
    setState(() {
      _created = link;
      _address.text = link.url ?? '';
    });
    if (link.url != null) unawaited(Clipboard.setData(ClipboardData(text: link.url!)).catchError((Object _) {}));
    ref.invalidate(sharedLinksProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final t = widget.target;
    final created = _created;
    final links = ref.watch(sharedLinksProvider);
    final left = Semantics(
      label: l10n.pgShNewLink,
      container: true,
      child: created != null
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
                  controller: _address,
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
                if (created.access == ShareAccess.selectedUsers) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.pgShSendToChosen,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                  ),
                ] else if (created.url != null && ref.watch(socialPublishingProvider)) ...[
                  const SizedBox(height: 12),
                  SocialRow(target: t, url: created.url!),
                ],
                if (created.url != null) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: QrCodeView(value: created.url!, label: l10n.pgShQrLabel, size: 148),
                  ),
                ],
              ],
            )
          : _PolicyForm(target: t, failTitle: l10n.pgShCouldNotCreate, onSubmit: _create),
    );
    final right = Semantics(
      label: l10n.pgShExisting,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.pgShExisting, style: MamType.label(context)),
          const SizedBox(height: 8),
          links.when(
            loading: () => const SizedBox(height: 120, child: MamLoading()),
            error: (e, _) => MamErrorState(
              message: e is CloudException ? e.message : '$e',
              what: l10n.pgShLinksWhat,
              onRetry: () => ref.invalidate(sharedLinksProvider),
            ),
            data: (list) => _TargetLinks(target: t, links: list, onChanged: () => ref.invalidate(sharedLinksProvider)),
          ),
        ],
      ),
    );
    return MamDialog(
      title: l10n.pgShTitle(t.name),
      icon: LucideIcons.link2,
      iconColor: c.accent,
      size: MamDialogSize.lg,
      description: t.folder ? l10n.pgShFolderDesc : l10n.pgShItemDesc,
      body: LayoutBuilder(
        // The web's `md:grid-cols-2` (two columns from 768 px of window).
        builder: (context, box) => MediaQuery.sizeOf(context).width >= 768
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsetsDirectional.only(start: 20),
                      decoration: BoxDecoration(
                        border: BorderDirectional(start: BorderSide(color: c.line)),
                      ),
                      child: right,
                    ),
                  ),
                ],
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

  /// With "All (n)" at the end.
  final int? all;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    Widget tab(LinkState? s, String label) {
      final on = s == selected;
      return Semantics(
        selected: on,
        button: true,
        child: GestureDetector(
          onTap: () => onSelected(s),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            margin: const EdgeInsetsDirectional.only(end: 4),
            decoration: BoxDecoration(
              color: on ? c.surfaceSel : Colors.transparent,
              borderRadius: BorderRadius.circular(MamRadius.menuItem),
            ),
            child: Text(
              label,
              style: TextStyle(fontSize: MamType.xs, color: on ? c.fg : c.fgMuted),
            ),
          ),
        ),
      );
    }

    String name(LinkState s) => switch (s) {
      LinkState.active => l10n.pgShActive,
      LinkState.expired => l10n.pgShExpired,
      LinkState.revoked => l10n.pgShRevoked,
    };
    return Wrap(
      runSpacing: 4,
      children: [
        for (final s in LinkState.values) tab(s, '${name(s)} (${counts[s] ?? 0})'),
        if (all != null) tab(null, '${l10n.pgAll} ($all)'),
      ],
    );
  }
}

/// The links of one target, newest first; active ones before the rest.
class _TargetLinks extends StatefulWidget {
  const _TargetLinks({required this.target, required this.links, required this.onChanged});

  final ShareTarget target;
  final List<ShareLink> links;
  final VoidCallback onChanged;

  @override
  State<_TargetLinks> createState() => _TargetLinksState();
}

class _TargetLinksState extends State<_TargetLinks> {
  LinkState? _show = LinkState.active;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final t = widget.target;
    final mine = [
      for (final l in widget.links)
        if (l.folder == t.folder && l.targetId == t.id) l,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final counts = {for (final s in LinkState.values) s: mine.where((l) => l.state == s).length};
    final shown = mine.where((l) => l.state == _show).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StateTabs(counts: counts, selected: _show, onSelected: (s) => setState(() => _show = s)),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              _show == LinkState.active ? l10n.pgShNoActive : l10n.pgShNothing,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
            ),
          )
        else
          for (final (i, l) in shown.indexed)
            LinkRow(key: ValueKey(l.id), link: l, target: t, last: i == shown.length - 1, onChanged: widget.onChanged),
      ],
    );
  }
}

/// Manage → Shared links: every link of the project.
class SharedLinksManager extends ConsumerStatefulWidget {
  const SharedLinksManager({super.key});

  @override
  ConsumerState<SharedLinksManager> createState() => _SharedLinksManagerState();
}

class _SharedLinksManagerState extends ConsumerState<SharedLinksManager> {
  LinkState? _show = LinkState.active;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final links = ref.watch(sharedLinksProvider);
    return links.when(
      loading: () => const SizedBox(height: 160, child: MamLoading()),
      error: (e, _) => MamErrorState(
        message: e is CloudException ? e.message : '$e',
        what: l10n.pgShLinksWhat,
        onRetry: () => ref.invalidate(sharedLinksProvider),
      ),
      data: (all) {
        final counts = {for (final s in LinkState.values) s: all.where((l) => l.state == s).length};
        final rows = all.where((l) => _show == null || l.state == _show).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StateTabs(counts: counts, all: all.length, selected: _show, onSelected: (s) => setState(() => _show = s)),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              MamEmpty(title: l10n.pgShNoLinksHere, body: l10n.pgShNoLinksBody)
            else
              for (final (i, l) in rows.indexed)
                LinkRow(
                  key: ValueKey(l.id),
                  link: l,
                  last: i == rows.length - 1,
                  onChanged: () => ref.invalidate(sharedLinksProvider),
                ),
          ],
        );
      },
    );
  }
}
