import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../data/cloud/cloud_models.dart' show CloudMark;
import '../ui/lucide_icons.dart';
import 'player_parts.dart';

/// The logging bar's mark: a marker at [inS], or a trim [inS] → [outS]. [seq] changes each
/// time the bar opens afresh (a new M press starts a new name).
@immutable
class QuickMark {
  const QuickMark({required this.trim, required this.inS, required this.outS, required this.seq});
  final bool trim;
  final double inS;
  final double outS;
  final int seq;

  QuickMark copyWith({double? inS, double? outS}) =>
      QuickMark(trim: trim, inS: inS ?? this.inS, outS: outS ?? this.outS, seq: seq);
}

/// Logging with a player, as the web's `useLogging` (asset page, preview panel). I and O set
/// the range; O (or T / the Trim button) opens the quick bar over the picture to name it and
/// Enter saves. M does the same for a marker at the playhead. The video keeps playing.
class AssetLogging extends ChangeNotifier {
  AssetLogging({required this.canEdit, required this.save, required this.marks, required this.say});

  final bool canEdit;

  /// Adds the mark; its error's message, or null when it worked.
  final Future<String?> Function(CloudMark mark) save;

  /// The asset's marks (for the next number and the recent names).
  final List<CloudMark> Function() marks;

  /// Tells the user something: (message, isError).
  final void Function(String message) say;

  double? inPoint;
  double? outPoint;
  QuickMark? quick;
  bool busy = false;

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }

  void setIn(double? s) => _set(() => inPoint = s);
  void setOut(double? s) => _set(() => outPoint = s);

  void markIn(double s) => _set(() {
    inPoint = s;
    if (outPoint != null && outPoint! <= s) outPoint = null;
    final q = quick;
    if (q != null && q.trim) quick = outPoint != null && outPoint! > s ? q.copyWith(inS: s) : null;
  });

  /// Moves the out point without opening the bar (dragging the timeline handle).
  void moveOut(double s) => _set(() {
    outPoint = s;
    final q = quick;
    if (q != null && q.trim) quick = q.copyWith(outS: s);
  });

  void _openTrim(BuildContext context, double from, double to) {
    if (!canEdit) return;
    if (to <= from) return say(context.l10n.loggingOutAfterIn);
    final q = quick;
    _set(() => quick = QuickMark(trim: true, inS: from, outS: to, seq: q != null && q.trim ? q.seq : _seq()));
  }

  static int _counter = 0;
  static int _seq() => ++_counter;

  void markOut(BuildContext context, double s) {
    final from = inPoint ?? 0;
    if (s <= from) return say(context.l10n.loggingOutAfterIn);
    _set(() {
      inPoint ??= 0;
      outPoint = s;
    });
    _openTrim(context, from, s);
  }

  void addTrim(BuildContext context, double now) {
    final from = inPoint;
    if (from == null) return markIn(now);
    final to = outPoint ?? now;
    if (outPoint == null) setOut(to);
    _openTrim(context, from, to);
  }

  void addMarker(double s) {
    if (canEdit) _set(() => quick = QuickMark(trim: false, inS: s, outS: s, seq: _seq()));
  }

  void clearMarks() => _set(() {
    inPoint = null;
    outPoint = null;
    if (quick?.trim ?? false) quick = null;
  });

  void close() {
    _set(() => quick = null);
    // Hand the keyboard back to the player's shortcuts.
    FocusManager.instance.primaryFocus?.unfocus();
  }

  /// Saves the bar's mark as [name] (or "Trim n" / "Marker n").
  Future<void> saveQuick(BuildContext context, String name) async {
    final q = quick;
    if (q == null || busy) return;
    final l10n = context.l10n;
    final n = marks().where((x) => x.marker == !q.trim).length + 1;
    final label = name.isNotEmpty ? name : (q.trim ? l10n.loggingTrimN('$n') : l10n.loggingMarkerN('$n'));
    _set(() => busy = true);
    final error = await save(CloudMark(id: 0, name: label, start: q.inS, end: q.trim ? q.outS : 0, marker: !q.trim));
    _set(() => busy = false);
    if (error != null) return say(error);
    say(q.trim ? l10n.loggingTrimAdded(label) : l10n.loggingMarkerAdded(label));
    if (q.trim) {
      inPoint = null;
      outPoint = null;
    }
    close();
  }

  /// The bar over the picture, while one is open.
  Widget? overlay(BuildContext context, double fps) {
    final q = quick;
    if (q == null) return null;
    return QuickMarkBar(
      key: ValueKey(q.seq),
      mark: q,
      fps: fps,
      marks: marks(),
      busy: busy,
      onSave: (name) => unawaited(saveQuick(context, name)),
      onCancel: close,
    );
  }
}

/// Logging bar over the bottom of the picture (the web's `QuickMarkBar`): shown after M
/// (marker) or O (trim out). Type a name and press Enter, or pick a recent name; Esc keeps
/// the marks and closes it.
class QuickMarkBar extends StatefulWidget {
  const QuickMarkBar({
    super.key,
    required this.mark,
    required this.fps,
    required this.marks,
    required this.busy,
    required this.onSave,
    required this.onCancel,
  });
  final QuickMark mark;
  final double fps;
  final List<CloudMark> marks;
  final bool busy;
  final ValueChanged<String> onSave;
  final VoidCallback onCancel;

  @override
  State<QuickMarkBar> createState() => _QuickMarkBarState();
}

class _QuickMarkBarState extends State<QuickMarkBar> {
  final _name = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Names already used on this asset, newest first: loggers reuse the same few labels.
  List<String> get _recent {
    final seen = <String>{};
    final out = <String>[];
    for (final m in [...widget.marks]..sort((a, b) => b.id.compareTo(a.id))) {
      final n = m.name.trim();
      if (n.isNotEmpty && m.marker == !widget.mark.trim && seen.add(n.toLowerCase())) out.add(n);
      if (out.length >= 4) break;
    }
    return out;
  }

  void _submit() {
    if (!widget.busy) widget.onSave(_name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final m = widget.mark;
    final fps = widget.fps;
    final tone = m.trim ? c.typeVideo : c.warn;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final roomy = w >= 460;
        final inset = roomy ? 8.0 : 6.0;
        final recent = _recent;
        return Stack(
          children: [
            Positioned(
              left: inset,
              right: inset,
              bottom: inset,
              child: GestureDetector(
                onTap: () {},
                onDoubleTap: () {},
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: PlayerChrome.bar.withValues(alpha: 0.92),
                    border: Border.all(color: PlayerChrome.white15),
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: c.shadowPop,
                  ),
                  child: CallbackShortcuts(
                    bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel},
                    child: Row(
                      children: [
                        Icon(m.trim ? LucideIcons.scissors : LucideIcons.bookmark, size: 14, color: tone),
                        if (w >= 380) ...[
                          const SizedBox(width: 6),
                          Text(
                            m.trim ? l10n.playerTrim : l10n.playerMarker,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tone),
                          ),
                        ],
                        SizedBox(width: roomy ? 8 : 6),
                        if (roomy) ...[
                          Text.rich(
                            TextSpan(
                              style: MamType.mono(size: 11, color: const Color(0xB3FFFFFF)),
                              children: m.trim
                                  ? [
                                      TextSpan(text: '${timecode(m.inS, fps)} '),
                                      const TextSpan(
                                        text: '→',
                                        style: TextStyle(color: Color(0x59FFFFFF)),
                                      ),
                                      TextSpan(text: ' ${timecode(m.outS, fps)} '),
                                      TextSpan(
                                        text: '· ${timecode(m.outS - m.inS, fps)}',
                                        style: const TextStyle(color: Color(0x73FFFFFF)),
                                      ),
                                    ]
                                  : [TextSpan(text: timecode(m.inS, fps))],
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 96),
                            child: SizedBox(
                              height: 28,
                              child: TextField(
                                controller: _name,
                                focusNode: _focus,
                                autofocus: true,
                                onSubmitted: (_) => _submit(),
                                cursorColor: c.accent,
                                style: const TextStyle(fontSize: 12, color: Colors.white),
                                decoration: InputDecoration(
                                  isDense: true,
                                  filled: true,
                                  fillColor: const Color(0x66000000),
                                  hintText: m.trim ? l10n.loggingNameTrim : l10n.loggingNameMarker,
                                  hintStyle: const TextStyle(fontSize: 12, color: Color(0x59FFFFFF)),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: const BorderSide(color: PlayerChrome.white15),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: BorderSide(color: c.accent),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (recent.isNotEmpty && w >= 560)
                          for (final n in recent) ...[
                            const SizedBox(width: 4),
                            Hoverable(
                              onTap: widget.busy ? null : () => widget.onSave(n),
                              builder: (context, hover) => Container(
                                height: 24,
                                constraints: const BoxConstraints(maxWidth: 112),
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                decoration: BoxDecoration(
                                  color: hover ? const Color(0x33FFFFFF) : PlayerChrome.white10,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    n,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10, color: Color(0xD9FFFFFF)),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        SizedBox(width: roomy ? 8 : 6),
                        Opacity(
                          opacity: widget.busy ? 0.5 : 1,
                          child: Hoverable(
                            onTap: widget.busy ? null : _submit,
                            builder: (context, hover) => Container(
                              height: 28,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: hover ? Color.lerp(c.accent, Colors.white, 0.1) : c.accent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (w >= 380) ...[
                                    Text(
                                      l10n.save,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  const Icon(LucideIcons.cornerDownLeft, size: 12, color: Colors.white),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: roomy ? 8 : 6),
                        Tooltip(
                          message: l10n.loggingCancel,
                          child: Hoverable(
                            onTap: widget.onCancel,
                            builder: (context, hover) => Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: hover ? PlayerChrome.white10 : null,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Icon(
                                LucideIcons.x,
                                size: 16,
                                color: hover ? Colors.white : const Color(0x99FFFFFF),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
