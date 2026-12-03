import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_api_people.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import 'face_data.dart';
import 'tool_icons.dart';

/// One colour per person, the same in lanes, strips and avatars (the web's `personColor`).
Color personColor(int id) => HSLColor.fromAHSL(1, ((id * 47) % 360).toDouble(), 0.72, 0.62).toColor();

/// How a person is called in the UI.
String personLabel(String? name, AppLocalizations l) => name ?? l.pplUnknownPerson;

/// SMPTE timecode of a face time (25 fps when unknown), as the web's `toTimecode`.
String faceTimecode(double seconds, [double fps = 25]) => timecode(seconds, fps);

/// Where a face plays: the asset page at its time.
String? faceAssetHref(int? assetId, double start) =>
    assetId == null || assetId == 0 ? null : '/asset?id=$assetId&t=${start.toStringAsFixed(2)}';

/// Grid columns of a CSS `repeat(auto-fill, minmax(min, 1fr))` in [width].
({int cols, double cell}) autoFill(double width, double min, double gap) {
  final cols = math.max(1, ((width + gap) / (min + gap)).floor());
  return (cols: cols, cell: (width - gap * (cols - 1)) / cols);
}

/// [children] in a CSS auto-fill grid: as many [min]-wide columns as fit, stretched.
class AutoFillGrid extends StatelessWidget {
  const AutoFillGrid({super.key, required this.min, required this.gap, required this.children, this.rowGap});

  final double min;
  final double gap;
  final double? rowGap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final g = autoFill(box.maxWidth, min, gap);
      return Wrap(
        spacing: gap,
        runSpacing: rowGap ?? gap,
        children: [for (final c in children) SizedBox(width: g.cell, child: c)],
      );
    },
  );
}

/// A face crop from the archive (fetched with the session), or a letter / person outline
/// while there is none.
class FaceImage extends ConsumerWidget {
  const FaceImage({super.key, required this.src, this.round = false, this.fallback, this.bytes, this.size});

  /// An API path (`Face/faces/901/thumbnail`), or null.
  final String? src;

  /// A crop already at hand (a photo's own faces).
  final Uint8List? bytes;
  final bool round;
  final String? fallback;

  /// Width and height; the parent's otherwise.
  final double? size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    Widget placeholder(double side) => Center(
      child: fallback != null && fallback!.isNotEmpty
          ? Text(
              fallback!.substring(0, 1).toUpperCase(),
              style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.fgMuted),
            )
          : Opacity(
              opacity: 0.6,
              child: ToolIcon(ToolGlyph.userRound, size: side / 2, color: c.fgMuted),
            ),
    );
    Widget picture(double side) {
      if (bytes != null) return Image.memory(bytes!, fit: BoxFit.cover, gaplessPlayback: true);
      final path = src;
      if (path == null || path.isEmpty) return placeholder(side);
      final api = ref.watch(cloudApiProvider);
      final url = api.faceThumbnailUrl(path);
      final dpr = MediaQuery.devicePixelRatioOf(context);
      return Image.network(
        url,
        headers: api.client.mediaHeaders(url),
        fit: BoxFit.cover,
        cacheWidth: side.isFinite && side > 0 ? (side * dpr).round() : null,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder(side),
        frameBuilder: (context, child, frame, sync) => frame == null && !sync ? placeholder(side) : child,
      );
    }

    final body = LayoutBuilder(
      builder: (context, box) {
        final side = size ?? (box.maxWidth.isFinite ? box.maxWidth : 64);
        return ClipRRect(
          borderRadius: BorderRadius.circular(round ? side : 6),
          child: ColoredBox(
            color: c.surface4,
            child: SizedBox.expand(child: picture(side)),
          ),
        );
      },
    );
    return ExcludeSemantics(
      child: size == null ? AspectRatio(aspectRatio: 1, child: body) : SizedBox.square(dimension: size, child: body),
    );
  }
}

/// A person's picture, ringed in their colour; unknown people get a dashed ring.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.id,
    required this.name,
    required this.thumbnailFaceId,
    required this.labelled,
    this.size = 32,
  });

  PersonAvatar.of(FacePerson p, {Key? key, double size = 32})
    : this(key: key, id: p.id, name: p.name, thumbnailFaceId: p.thumbnailFaceId, labelled: p.labelled, size: size);

  final int id;
  final String? name;
  final int? thumbnailFaceId;
  final bool labelled;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _RingPainter(personColor(id), dashed: !labelled),
    child: SizedBox.square(
      dimension: size,
      child: FaceImage(
        src: thumbnailFaceId != null ? faceThumbPath(thumbnailFaceId!) : null,
        round: true,
        fallback: name,
        size: size,
      ),
    ),
  );
}

/// A 2-pt outline 1 pt outside the circle (CSS `outline` with `outline-offset: 1px`).
class _RingPainter extends CustomPainter {
  _RingPainter(this.color, {required this.dashed});
  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final r = size.width / 2 + 2;
    final center = size.center(Offset.zero);
    if (!dashed) {
      canvas.drawCircle(center, r, paint);
      return;
    }
    // Dashes of 6 and gaps of 2 (2 × the line width, as browsers draw a dashed outline).
    final circumference = 2 * math.pi * r;
    final n = math.max(4, (circumference / 8).round());
    final step = 2 * math.pi / n;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: r), i * step, step * 0.7, false, paint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color || old.dashed != dashed;
}

/// How close a match must be. Words, not percentages: a similarity is not a probability.
class StrictnessControl extends StatelessWidget {
  const StrictnessControl({super.key, required this.value, required this.onChanged});

  final FaceThreshold value;
  final ValueChanged<FaceThreshold> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l.pplMatching,
          style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
        ),
        const SizedBox(width: 6),
        MamSegmented<FaceThreshold>(
          dense: true,
          selected: value,
          onChanged: onChanged,
          segments: [
            MamSegment(value: FaceThreshold.strict, label: l.pplStrict, tooltip: l.pplStrictHint),
            MamSegment(value: FaceThreshold.balanced, label: l.pplBalanced, tooltip: l.pplBalancedHint),
            MamSegment(value: FaceThreshold.loose, label: l.pplLoose, tooltip: l.pplLooseHint),
          ],
        ),
      ],
    );
  }
}

/// "Close match" / "Possible match" for a similarity; null when the server gave none.
String? similarityLabel(double? similarity, AppLocalizations l) => switch (isCloseMatch(similarity)) {
  true => l.pplCloseMatch,
  false => l.pplPossibleMatch,
  null => null,
};

/// Face crops to pick from: a click toggles one, Shift+click a range; double-click opens the
/// clip at that face. At most [max] can be chosen together (the API assigns up to 200 at once).
/// With [menu], a right-click opens actions for the face; on a face that is not picked it picks
/// that face alone first (as in a file browser).
class FaceGrid extends StatefulWidget {
  const FaceGrid({
    super.key,
    required this.faces,
    required this.selected,
    required this.onSelect,
    this.onOpen,
    this.max = 200,
    this.size = 88,
    this.fps = 25,
    this.showMedia = true,
    required this.label,
    this.menu,
  });

  final List<FaceCard> faces;
  final List<int> selected;
  final ValueChanged<List<int>> onSelect;
  final ValueChanged<FaceCard>? onOpen;
  final int max;
  final double size;
  final double fps;
  final bool showMedia;
  final String label;
  final List<MamMenuEntry> Function(FaceCard face, List<int> selected)? menu;

  @override
  State<FaceGrid> createState() => _FaceGridState();
}

class _FaceGridState extends State<FaceGrid> {
  int? _anchor;

  void _toggle(int i, bool shift) {
    final id = widget.faces[i].id;
    final selected = widget.selected;
    List<int> next;
    if (shift && _anchor != null && _anchor! < widget.faces.length) {
      final a = math.min(_anchor!, i), b = math.max(_anchor!, i);
      next = {...selected, for (final f in widget.faces.sublist(a, b + 1)) f.id}.toList();
    } else {
      next = selected.contains(id) ? selected.where((x) => x != id).toList() : [...selected, id];
    }
    if (next.length > widget.max) {
      showToast(context, context.l10n.pplAtMostFaces(widget.max));
      next = next.sublist(0, widget.max);
    }
    _anchor = i;
    widget.onSelect(next);
  }

  @override
  Widget build(BuildContext context) {
    final chosen = widget.selected.toSet();
    return Semantics(
      label: widget.label,
      container: true,
      child: AutoFillGrid(
        min: widget.size,
        gap: 8,
        children: [
          for (final (i, f) in widget.faces.indexed)
            _FaceTile(
              face: f,
              on: chosen.contains(f.id),
              fps: widget.fps,
              showMedia: widget.showMedia,
              onTap: () => _toggle(i, HardwareKeyboard.instance.isShiftPressed),
              onDoubleTap: widget.onOpen == null ? null : () => widget.onOpen!(f),
              menu: widget.menu == null
                  ? null
                  : () => widget.menu!(f, chosen.contains(f.id) ? widget.selected : [f.id]),
              onMenuOpen: () {
                if (chosen.contains(f.id)) return;
                _anchor = i;
                widget.onSelect([f.id]);
              },
            ),
        ],
      ),
    );
  }
}

class _FaceTile extends StatefulWidget {
  const _FaceTile({
    required this.face,
    required this.on,
    required this.fps,
    required this.showMedia,
    required this.onTap,
    this.onDoubleTap,
    this.menu,
    required this.onMenuOpen,
  });

  final FaceCard face;
  final bool on;
  final double fps;
  final bool showMedia;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;
  final List<MamMenuEntry> Function()? menu;
  final VoidCallback onMenuOpen;

  @override
  State<_FaceTile> createState() => _FaceTileState();
}

class _FaceTileState extends State<_FaceTile> {
  bool _hover = false;
  DateTime? _lastTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l = context.l10n;
    final f = widget.face;
    final on = widget.on;
    final tc = faceTimecode(f.start, widget.fps);
    final title = [f.media, tc, ?f.personName].where((s) => s.isNotEmpty).join(' · ');
    Widget tile = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          // A second click soon after the first opens the clip (and does not toggle back).
          final now = DateTime.now();
          final last = _lastTap;
          _lastTap = now;
          if (widget.onDoubleTap != null && last != null && now.difference(last) < kDoubleTapTimeout) {
            _lastTap = null;
            widget.onDoubleTap!();
            return;
          }
          widget.onTap();
        },
        child: Tooltip(
          message: title,
          waitDuration: MamMotion.tooltip,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: on ? c.accent : (_hover ? c.surface4 : null),
              borderRadius: BorderRadius.circular(usesDesktopSizes ? 10 : 12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  children: [
                    FaceImage(src: f.thumbnailUrl),
                    PositionedDirectional(
                      end: 4,
                      top: 4,
                      child: Opacity(
                        opacity: on || _hover ? 1 : 0,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: on ? c.accent : Colors.black.withValues(alpha: 0.3),
                            border: Border.all(color: on ? Colors.white : Colors.white.withValues(alpha: 0.7)),
                          ),
                          child: on ? const Icon(LucideIcons.check, size: 12, color: Colors.white) : null,
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.showMedia)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 2, 2, 0),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '${f.media.isEmpty ? '—' : f.media} '),
                          TextSpan(
                            text: tc,
                            style: MamType.mono(
                              size: MamType.xs2,
                              color: on ? Colors.white.withValues(alpha: 0.8) : c.fgFaint,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.xs2, height: 1.5, color: on ? Colors.white : c.fgMuted),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    tile = Semantics(
      checked: on,
      button: true,
      label: l.pplFaceIn(f.media.isEmpty ? l.pplAClip : f.media, tc),
      child: tile,
    );
    if (widget.menu != null) {
      tile = MamContextMenu(items: widget.menu!, onOpen: widget.onMenuOpen, child: tile);
    }
    return tile;
  }
}

/// Who gets a name: faces nobody named yet ([faces]), or a whole (unknown) person card ([person]).
class NameTarget {
  const NameTarget.faces(this.faces) : person = null;
  const NameTarget.person(int this.person) : faces = const [];
  final List<int> faces;
  final int? person;
}

/// "Who is this?": type a name, or pick an existing person (cards with the same name stay apart
/// and show their picture and media count, so the right one can be chosen).
///  - Faces: a new name makes a new person; a pick adds the faces to that person.
///  - A card: a new name renames it; a pick merges it into that person (who keeps name and
///    picture).
class WhoIsThis extends ConsumerStatefulWidget {
  const WhoIsThis({
    super.key,
    required this.target,
    this.onDone,
    this.compact = false,
    this.autofocus = false,
    this.placeholder,
    this.above = false,
  });

  final NameTarget target;
  final void Function(int personId, String name)? onDone;
  final bool compact;
  final bool autofocus;
  final String? placeholder;

  /// The suggestions open above the field (a bar at the bottom of the page).
  final bool above;

  @override
  ConsumerState<WhoIsThis> createState() => _WhoIsThisState();
}

class _WhoIsThisState extends ConsumerState<WhoIsThis> {
  final _controller = TextEditingController();
  final _focus = FocusNode(debugLabel: 'who-is-this');
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  late final _persons = Fetch<List<FacePerson>>(() async => const []);
  bool _open = false;
  int _active = 0;
  bool _busy = false;
  Timer? _closing;

  String get _typed => _controller.text.trim();
  int? get _card => widget.target.person;
  bool get _empty => _card == null && widget.target.faces.isEmpty;

  List<FacePerson> get _options => [
    for (final p in _persons.data ?? const <FacePerson>[])
      if (p.labelled && p.id != _card) p,
  ].take(6).toList();

  int get _count => _options.length + (_typed.isNotEmpty ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _persons.addListener(_changed);
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _closing?.cancel();
        _setOpen(_typed.isNotEmpty);
      } else {
        _closing?.cancel();
        _closing = Timer(const Duration(milliseconds: 120), () => _setOpen(false));
      }
    });
  }

  void _changed() {
    if (mounted) setState(() {});
    _sync();
  }

  void _setOpen(bool open) {
    if (!mounted) return;
    setState(() => _open = open);
    _sync();
  }

  void _sync() {
    final show = _open && _count > 0;
    if (show && !_portal.isShowing) _portal.show();
    if (!show && _portal.isShowing) _portal.hide();
  }

  @override
  void dispose() {
    _closing?.cancel();
    _persons.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _search() {
    final q = _typed;
    if (q.isEmpty) return;
    final api = ref.read(cloudApiProvider);
    unawaited(_persons.run(fetch: () async => (await api.listPersons(q: q)).items));
  }

  Future<void> _save({int? personId, required String name}) async {
    if (_empty) return;
    final l = context.l10n;
    final actions = FaceActions(ref);
    setState(() => _busy = true);
    try {
      final card = _card;
      int id;
      if (card != null) {
        if (personId != null) {
          await actions.merge(card, personId);
          id = personId;
        } else {
          await actions.rename(card, name);
          id = card;
        }
      } else {
        id = await actions.assign(widget.target.faces, personId: personId, name: personId == null ? name : null);
      }
      if (!mounted) return;
      showToast(context, l.pplNamed(name), description: l.pplShownEverywhere, variant: ToastVariant.success);
      _controller.clear();
      _setOpen(false);
      widget.onDone?.call(id, name);
    } on Object catch (e) {
      if (mounted) {
        showToast(context, l.pplCouldNotSaveName, description: faceError(e, l), variant: ToastVariant.destructive);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _pick(int i) {
    final options = _options;
    if (i < options.length) {
      unawaited(_save(personId: options[i].id, name: options[i].name ?? _typed));
    } else if (_typed.isNotEmpty) {
      unawaited(_save(name: _typed));
    }
  }

  void _submit() {
    if (_typed.isEmpty) return;
    if (_open && _count > 0) return _pick(_active);
    unawaited(_save(name: _typed));
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _active = math.min(_count - 1, _active + 1));
      _setOpen(true);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() => _active = math.max(0, _active - 1));
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.escape && _open) {
      _setOpen(false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.mam;
    final desktop = usesDesktopSizes;
    final disabled = _busy || _empty;
    final field = Focus(
      onKeyEvent: _key,
      skipTraversal: true,
      child: MamInput(
        controller: _controller,
        focusNode: _focus,
        autofocus: widget.autofocus,
        enabled: !disabled,
        placeholder: widget.placeholder ?? l.pplWhoIsThis,
        semanticLabel: l.pplWhoIsThis,
        height: desktop ? (widget.compact ? 28 : 32) : null,
        onChanged: (_) {
          _closing?.cancel();
          setState(() {
            _active = 0;
            _open = true;
          });
          _search();
          _sync();
        },
        onSubmitted: (_) => _submit(),
      ),
    );
    final list = Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 256),
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: c.surface2,
          borderRadius: BorderRadius.circular(desktop ? 10 : 12),
          border: Border.all(color: c.lineStrong),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            if (_options.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
                child: Text(l.pplSamePersonAs, style: MamType.label(context)),
              ),
            for (final (i, p) in _options.indexed)
              _OptionRow(
                active: i == _active,
                onHover: () => setState(() => _active = i),
                onPick: () => _pick(i),
                height: 36,
                leading: PersonAvatar.of(p, size: 24),
                label: p.name ?? '',
                trailing: l.pplMediaCount(p.media),
              ),
            if (_typed.isNotEmpty)
              _OptionRow(
                active: _active == _options.length,
                onHover: () => setState(() => _active = _options.length),
                onPick: () => _pick(_options.length),
                height: 32,
                leading: const Icon(LucideIcons.userPlus, size: 16),
                label: _card != null ? l.pplNameThem(_typed) : l.pplNewPerson(_typed),
              ),
          ],
        ),
      ),
    );
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: widget.above ? Alignment.topLeft : Alignment.bottomLeft,
          followerAnchor: widget.above ? Alignment.bottomLeft : Alignment.topLeft,
          offset: Offset(0, widget.above ? -2 : 2),
          child: Align(
            alignment: widget.above ? Alignment.bottomLeft : Alignment.topLeft,
            child: SizedBox(width: _link.leaderSize?.width ?? 240, child: list),
          ),
        ),
        child: Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: 6),
            MamButton(
              icon: _busy ? null : LucideIcons.check,
              label: _busy ? '…' : null,
              size: MamButtonSize.sm,
              tooltip: l.pplSaveName,
              onPressed: disabled || _typed.isEmpty ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.active,
    required this.onHover,
    required this.onPick,
    required this.height,
    required this.leading,
    required this.label,
    this.trailing,
  });

  final bool active;
  final VoidCallback onHover;
  final VoidCallback onPick;
  final double height;
  final Widget leading;
  final String label;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final fg = active ? Colors.white : c.fg;
    return MouseRegion(
      onEnter: (_) => onHover(),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPick,
        child: Container(
          height: usesDesktopSizes ? height : 44,
          color: active ? c.accent : null,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: IconTheme.merge(
            data: IconThemeData(color: fg),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, color: fg),
                  ),
                ),
                if (trailing != null) ...[
                  const Spacer(),
                  Text(
                    trailing!,
                    style: TextStyle(
                      fontSize: MamType.xs,
                      color: active ? Colors.white.withValues(alpha: 0.8) : c.fgFaint,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The latest face analysis of a clip while it waits or runs, or why it failed (with Retry):
/// for the asset page's People panel.
class FaceJobBanner extends StatelessWidget {
  const FaceJobBanner({super.key, required this.job, required this.pending, this.onRetry});

  final FaceAssetJob? job;

  /// A start was just asked for (nothing listed yet).
  final bool pending;
  final ValueChanged<int>? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l = context.l10n;
    final j = job;
    if (pending || (j != null && j.waitingOrRunning)) {
      final progress = j?.state == 'active' ? j!.progress : 0;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                MamSpinner(size: 14, color: c.accent),
                const SizedBox(width: 8),
                Text(
                  j?.state == 'active' ? l.pplFindingFaces(progress) : l.pplWaitingToFindFaces,
                  style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Semantics(
              label: l.pplFaceProgress,
              child: MamMeter(value: progress.toDouble(), max: 100),
            ),
          ],
        ),
      );
    }
    if (j?.state != 'failed') return const SizedBox.shrink();
    final detail = jobResultDetail(j!.result);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.05),
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.alertTriangle, size: 14, color: c.danger),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.pplFindingFacesFailed,
                  style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.fg),
                ),
                if (detail.isNotEmpty)
                  Tooltip(
                    message: detail,
                    child: Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                    ),
                  ),
              ],
            ),
          ),
          if (onRetry != null)
            MamButton(
              label: l.retry,
              icon: LucideIcons.rotateCcw,
              size: MamButtonSize.xs,
              onPressed: () => onRetry!(j.id),
            ),
        ],
      ),
    );
  }
}

/// The detail of a job's result ("L*FailedL* The media could not be decoded." → the sentence).
String jobResultDetail(String raw) {
  final text = raw.trim();
  final m =
      RegExp(r'^L[*\d]?\s*([A-Za-z_ ]+?)\s*L[*\d]?\s*[:\-–]?\s*([\s\S]*)$').firstMatch(text) ??
      RegExp(
        r'^(success(?:ed|ful)?|succeeded|completed?|finished|fail(?:ed|ure)?|error|cancell?ed)\b\s*[:\-–.]?\s*([\s\S]*)$',
        caseSensitive: false,
      ).firstMatch(text);
  if (m == null) return '';
  return m[2]!.replaceAllMapped(RegExp(r'L[*\d]([^*]+?)L[*\d]'), (x) => x[1]!).replaceAll(RegExp(r'\s+'), ' ').trim();
}
