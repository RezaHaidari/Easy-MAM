import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../platform/local_ai.dart';
import '../../../platform/local_ai_engine.dart' show localAiProvider;
import '../../../shared/ui/ui.dart';
import '../ask_state.dart';
import '../find_tabs.dart';
import '../logic/query.dart';
import '../logic/slots.dart';
import '../logic/voice.dart';
import '../voice_input.dart';
import 'ask_kit.dart';
import 'find_guide.dart';
import 'person_avatar.dart';
import 'slot_suggestions.dart';

/// Files a request can search with (the web's `MEDIA_ACCEPT`).
const askMediaTypes = XTypeGroup(
  label: 'Media',
  extensions: [
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'heif', 'tif', 'tiff', 'bmp', //
    'mxf', 'mov', 'mkv', 'mp4', 'avi', 'm4v', 'webm', //
    'wav', 'mp3', 'aac', 'm4a', 'flac', 'ogg',
  ],
  mimeTypes: ['image/*', 'video/*', 'audio/*'],
  uniformTypeIdentifiers: ['public.image', 'public.movie', 'public.audio'],
);

/// Asks for a photo, video or sound to search with.
Future<XFile?> pickAskMedia() => openFile(acceptedTypeGroups: const [askMediaTypes]);

/// Where the voice shortcut is pressed (⌘⇧Space, Ctrl+Shift+Space elsewhere).
bool isVoiceShortcut(KeyEvent e) =>
    e is KeyDownEvent &&
    e.logicalKey == LogicalKeyboardKey.space &&
    HardwareKeyboard.instance.isShiftPressed &&
    (HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isControlPressed);

/// The Ask message box (`components/ask/composer.tsx`): type, or dictate. A photo, video or sound
/// (＋ menu or a drop on the page) searches with that file at once. Enter sends, Shift+Enter
/// starts a new line.
class AskComposer extends ConsumerStatefulWidget {
  const AskComposer({
    super.key,
    required this.onSend,
    required this.followUp,
    required this.onFile,
    this.people = const [],
    this.hero = false,
    this.mode = FindMode.find,
    this.working = 0,
    this.above,
  });

  /// Done once the request is taken (the composer is locked and shows it sending until then).
  final Future<void> Function(String prompt, {bool spoken}) onSend;
  final bool followUp;
  final ValueChanged<XFile> onFile;
  final List<AskPerson> people;

  /// In the middle of a new topic (else docked at the bottom of a conversation).
  final bool hero;
  final FindMode mode;

  /// Work: how many results the next action is for (the placeholder says so).
  final int working;

  /// Shown just above the box (Work's quick actions), hidden while typing or dictating.
  final Widget? above;

  @override
  ConsumerState<AskComposer> createState() => _AskComposerState();
}

typedef _Option = ({String key, String label, String? hint, Widget? avatar, int from, int to, String insert});

class _AskComposerState extends ConsumerState<AskComposer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _link = LayerLink();
  final _popup = OverlayPortalController();
  final _plus = GlobalKey();
  var _pick = 0;
  var _navigated = false;
  String? _dismissed;
  var _shownKey = '';
  String _before = '';
  late final VoiceController _voice;

  @override
  void initState() {
    super.initState();
    _voice = VoiceController(
      ai: ref.read(localAiProvider),
      onText: (said) => _setText(_join(said)),
      onDone: (said) {
        final message = _join(said);
        _setText(message);
        unawaited(_sendMessage(message, spoken: true));
      },
      onCancel: () => _setText(_before),
    )..addListener(_onVoice);
    _text.addListener(_onText);
    _focus.onKeyEvent = _onKey;
    HardwareKeyboard.instance.addHandler(_onGlobalKey);
    // The suggestions' layer is always there (empty without suggestions).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _popup.show();
    });
    // Text put in the box by an action button or an example: the caret goes where `|` is.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final draft = ref.read(composerDraftProvider);
      if (draft != null) _takeDraft(draft.text);
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onGlobalKey);
    _voice
      ..removeListener(_onVoice)
      ..dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _join(String said) => [_before.trimRight(), said].where((s) => s.isNotEmpty).join(' ');

  void _setText(String value, {int? caret}) {
    _text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: caret ?? value.length),
    );
  }

  var _wasListening = false;
  void _onVoice() {
    // Back in the box when dictation ends, ready to edit or send.
    if (_wasListening && !_voice.listening) _focus.requestFocus();
    _wasListening = _voice.listening;
    if (mounted) setState(() {});
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  void _takeDraft(String draft) {
    final at = draft.indexOf('|');
    final next = draft.replaceFirst('|', '');
    _setText(next, caret: at >= 0 ? at : next.length);
    ref.read(composerDraftProvider.notifier).taken();
    _focus.requestFocus();
  }

  int get _caret =>
      _text.selection.isValid ? _text.selection.baseOffset.clamp(0, _text.text.length) : _text.text.length;

  bool get _canSend => !_sending && !_voice.listening && _text.text.trim().isNotEmpty;

  /// A request on its way: the text stays (and the box is locked) until it is taken.
  var _sending = false;

  Future<void> _sendMessage(String message, {bool spoken = false}) async {
    if (_sending || message.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await widget.onSend(message, spoken: spoken);
      if (mounted && _text.text == message) _setText('');
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('${context.l10n.askSendFailed} $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _submit() {
    if (!_canSend) return;
    unawaited(_sendMessage(_text.text));
    _voice.clearError();
    _focus.requestFocus();
  }

  Future<void> _dictate() async {
    if (_sending) return;
    final ai = ref.read(localAiProvider);
    final status = await ai.availability(LocalAiCapability.transcribe);
    if (!mounted) return;
    if (status != LocalAiAvailability.available) {
      // The speech model is not set up yet: Settings is where it is.
      if (status != LocalAiAvailability.unavailable) context.go('/settings/preferences');
      return;
    }
    _before = _text.text;
    final lang = ref.read(askTopicsProvider).voiceLang;
    unawaited(_voice.start(lang));
  }

  bool _onGlobalKey(KeyEvent e) {
    if (!mounted) return false;
    // ⌘⇧Space: start listening; pressed again, send at once.
    if (isVoiceShortcut(e)) {
      if (_voice.listening) {
        unawaited(_voice.finish());
      } else {
        unawaited(_dictate());
      }
      return true;
    }
    if (_voice.listening && e is KeyDownEvent) {
      if (e.logicalKey == LogicalKeyboardKey.escape) {
        unawaited(_voice.cancel());
        return true;
      }
      if (e.logicalKey == LogicalKeyboardKey.enter) {
        unawaited(_voice.finish());
        return true;
      }
    }
    // "/" anywhere on the page puts the caret here (the top bar has no search box on Find).
    if (e is KeyDownEvent && e.character == '/' && !_focus.hasFocus) {
      final focused = FocusManager.instance.primaryFocus?.context?.widget;
      if (focused is EditableText) return false;
      _focus.requestFocus();
      return true;
    }
    return false;
  }

  List<_Option> _options(List<Suggestion> slotItems, Slot? slot, ({int from, int to, List<AskPerson> items})? found) {
    final l10n = context.l10n;
    final text = _text.text;
    if (slot != null && slotItems.isNotEmpty && _dismissed != '${slot.from}:${slot.fragment}') {
      final typed = fold(slot.fragment.trim().replaceFirst(RegExp('^#'), ''));
      return [
        for (final x in slotItems)
          if (fold(x.value) != typed)
            (
              key: '${x.source.name}:${x.value}',
              label: slot.kind == SlotKind.tag ? '#${x.value}' : x.value,
              hint: switch (x.source) {
                SuggestionSource.library => (x.count ?? 0) > 0 ? l10n.askInTheLibraryN(x.count!) : l10n.askInTheLibrary,
                SuggestionSource.recent => l10n.askRecent,
                SuggestionSource.nearby => l10n.askOnTheseClips,
                SuggestionSource.search => l10n.askYourSearch,
                SuggestionSource.clip => slot.kind == SlotKind.tag ? l10n.askInTheClip : null,
              },
              avatar: null,
              from: slot.from,
              to: slot.to,
              insert: x.value,
            ),
      ];
    }
    if (found != null && _dismissed != '${found.from}:${text.substring(found.from, found.to)}') {
      return [
        for (final p in found.items)
          (
            key: 'p${p.id}',
            label: p.name ?? '',
            hint: (p.media ?? 0) > 0 ? l10n.askNMedia(p.media!) : null,
            avatar: PersonAvatar(id: p.id, name: p.name, thumbnailFaceId: p.thumbnailFaceId, size: 24),
            from: found.from,
            to: found.to,
            insert: '${p.name ?? ''} ',
          ),
      ];
    }
    return const [];
  }

  void _choose(_Option o) {
    final text = _text.text;
    var rest = text.substring(o.to);
    if (o.insert.endsWith(' ')) rest = rest.replaceFirst(RegExp(r'^\s+'), '');
    final next = '${text.substring(0, o.from)}${o.insert}$rest';
    _setText(next, caret: o.from + o.insert.length);
    _focus.requestFocus();
  }

  List<_Option> _current = const [];

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final composing = _text.value.composing.isValid && !_text.value.composing.isCollapsed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final options = _current;
    // Suggestions: ↑ ↓ choose, Tab inserts, Enter inserts only after moving to one, Esc hides.
    if (options.isNotEmpty && !composing) {
      if (e.logicalKey == LogicalKeyboardKey.arrowDown || e.logicalKey == LogicalKeyboardKey.arrowUp) {
        final step = e.logicalKey == LogicalKeyboardKey.arrowDown ? 1 : -1;
        setState(() {
          _navigated = true;
          _pick = (_pick + step + options.length) % options.length;
        });
        return KeyEventResult.handled;
      }
      if (e.logicalKey == LogicalKeyboardKey.tab ||
          (e.logicalKey == LogicalKeyboardKey.enter && _navigated && !shift)) {
        _choose(options[_pick.clamp(0, options.length - 1)]);
        return KeyEventResult.handled;
      }
      if (e.logicalKey == LogicalKeyboardKey.escape) {
        final o = options.first;
        setState(() => _dismissed = '${o.from}:${_text.text.substring(o.from, o.to)}');
        return KeyEventResult.handled;
      }
    }
    if (e.logicalKey == LogicalKeyboardKey.enter && !shift && !composing) {
      _submit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _openPlus() async {
    final l10n = context.l10n;
    final topics = ref.read(askTopicsProvider);
    final store = ref.read(askTopicsProvider.notifier);
    final anchor = _plus.currentContext;
    if (anchor == null) return;
    await showMamMenuAt(
      anchor,
      entries: [
        MamMenuItem(label: l10n.askSearchWithMedia, icon: LucideIcons.imagePlus, onSelect: () => unawaited(_attach())),
        MamMenuItem(
          label: widget.mode == FindMode.work ? l10n.askWhatWorkCanDo : l10n.askWhatFindCanDo,
          icon: LucideIcons.sparkles,
          onSelect: () => unawaited(
            showFindGuide(
              context,
              mode: widget.mode,
              onPick: (x) {
                _setText(x);
                _focus.requestFocus();
              },
            ),
          ),
        ),
        const MamMenuSeparator(),
        MamMenuItem(
          label: l10n.askUseContext,
          icon: LucideIcons.link2,
          checked: topics.context,
          title: l10n.askUseContextHint,
          onSelect: () => store.setContext(!topics.context),
        ),
        MamSubmenu(
          label: l10n.askVoiceLanguage,
          icon: LucideIcons.languages,
          items: [
            for (final l in voiceLanguages)
              MamMenuItem(
                label: l.code.isEmpty ? l10n.askAuto : l.label,
                icon: LucideIcons.globe,
                checked: topics.voiceLang == l.code,
                onSelect: () => store.setVoiceLang(l.code),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _attach() async {
    final file = await pickAskMedia();
    if (file != null) widget.onFile(file);
  }

  Future<void> _voiceLanguages(BuildContext anchor) async {
    await showMamMenuAt(
      anchor,
      alignEnd: true,
      entries: [
        for (final code in languageChoices(_voice.lang, preferred: _systemLanguages()))
          MamMenuItem(
            label: languageName(code),
            icon: LucideIcons.globe,
            checked: code == _voice.lang,
            onSelect: () => unawaited(_voice.switchLanguage(code)),
          ),
      ],
    );
  }

  List<String> _systemLanguages() => [
    for (final l in WidgetsBinding.instance.platformDispatcher.locales)
      l.countryCode == null ? l.languageCode : '${l.languageCode}-${l.countryCode}',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final topics = ref.watch(askTopicsProvider);
    ref.listen(composerDraftProvider, (_, draft) {
      if (draft != null) _takeDraft(draft.text);
    });
    final voiceStatus = ref.watch(_voiceStatusProvider).value ?? LocalAiAvailability.unavailable;
    final text = _text.text;
    final caret = _caret;
    final slot = findSlot(text, caret, people: widget.people);
    final slotItems = ref.watch(slotSuggestionsProvider(slot == null ? null : SlotKey(slot)));
    final found = widget.people.isEmpty ? null : personSuggestions(text, caret, widget.people);
    final options = _voice.listening ? const <_Option>[] : _options(slotItems, slot, found);
    final optionsKey = options.map((o) => o.key).join(',');
    if (optionsKey != _shownKey) {
      _shownKey = optionsKey;
      _pick = 0;
      _navigated = false;
    }
    _current = options;

    final listening = _voice.listening;
    final work = widget.mode == FindMode.work;
    final placeholder = listening
        ? (_voice.ready ? (work ? l10n.askSpeakNowWork : l10n.askSpeakNowFind) : l10n.askStartingMicrophone)
        : work
        ? (widget.working > 0 ? l10n.askWorkPlaceholderN(widget.working) : l10n.askWorkPlaceholder)
        : widget.followUp
        ? l10n.askRefinePlaceholder
        // A phone has room for the request, not its example.
        : MediaQuery.sizeOf(context).width < 600
        ? l10n.askDescribeWhat
        : l10n.askFindPlaceholder;
    final hint =
        _voice.error ??
        (listening
            ? (_voice.ready
                  ? (work
                        ? l10n.askListeningWork(languageName(_voice.lang.isEmpty ? l10n.askAuto : _voice.lang))
                        : l10n.askListeningFind(languageName(_voice.lang.isEmpty ? l10n.askAuto : _voice.lang)))
                  : l10n.askStartingMicrophone)
            : '');

    final dock = !widget.hero;
    Widget round(
      IconData icon, {
      required String label,
      VoidCallback? onTap,
      AskVariant variant = AskVariant.ghost,
      String? tooltip,
      Key? key,
    }) => AskButton(
      key: key,
      icon: icon,
      iconSize: 18,
      height: tw(36),
      radius: 999,
      variant: variant,
      semanticLabel: label,
      tooltip: tooltip ?? label,
      onPressed: onTap,
    );

    final field = TextField(
      controller: _text,
      focusNode: _focus,
      readOnly: listening || _sending,
      minLines: 1,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      style: TextStyle(fontSize: 15, height: 22 / 15, color: c.fg),
      cursorHeight: 18,
      decoration: InputDecoration(
        isDense: true,
        isCollapsed: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.symmetric(horizontal: tw(6), vertical: tw(11)),
        hintText: placeholder,
        // One line: on a narrow screen the example is cut short rather than wrapping.
        hintMaxLines: 1,
        hintStyle: TextStyle(fontSize: 15, height: 22 / 15, color: c.fgFaint, overflow: TextOverflow.ellipsis),
      ),
    );

    final box = CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _popup,
        overlayChildBuilder: (context) => _current.isEmpty
            ? const SizedBox.shrink()
            : CompositedTransformFollower(
                link: _link,
                targetAnchor: Alignment.topLeft,
                followerAnchor: Alignment.bottomLeft,
                offset: Offset(tw(40), -6),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: _Suggestions(
                    options: _current,
                    pick: _pick,
                    title: slot != null && _current.isNotEmpty && _current.first.avatar == null
                        ? (slot.kind == SlotKind.tag ? l10n.askTags : l10n.askSuggestedNames)
                        : null,
                    onHover: (i) => setState(() => _pick = i),
                    onChoose: _choose,
                  ),
                ),
              ),
        child: AnimatedContainer(
          duration: MamMotion.of(context, MamMotion.fast),
          padding: EdgeInsets.symmetric(horizontal: tw(10), vertical: tw(8)),
          decoration: BoxDecoration(
            color: c.surface2,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: listening ? c.danger.withValues(alpha: 0.6) : (_focus.hasFocus ? c.lineStrong : c.line),
            ),
            boxShadow: [
              dock
                  ? const BoxShadow(color: Color(0x73000000), offset: Offset(0, 8), blurRadius: 30, spreadRadius: -12)
                  : const BoxShadow(color: Color(0x66000000), offset: Offset(0, 12), blurRadius: 48, spreadRadius: -16),
            ],
          ),
          child: _Row(
            children: [
              KeyedSubtree(
                key: _plus,
                child: round(
                  LucideIcons.plus,
                  label: l10n.askAdd,
                  onTap: listening ? null : () => unawaited(_openPlus()),
                ),
              ),
              if (!topics.context && !listening)
                Tooltip(
                  message: l10n.askContextOffHint,
                  child: Padding(
                    padding: EdgeInsets.only(left: tw(4)),
                    child: AskPill(
                      label: l10n.askContextOff,
                      icon: LucideIcons.link2Off,
                      iconColor: c.fgFaint,
                      padding: tw(8),
                      onTap: () => ref.read(askTopicsProvider.notifier).setContext(true),
                    ),
                  ),
                ),
              if (listening) _Recording(ready: _voice.ready, speaking: _voice.speaking, since: _voice.startedAt),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44, maxHeight: 220),
                  child: Semantics(
                    label: work ? l10n.askSayWhatToDo : l10n.askDescribeWhat,
                    textField: true,
                    child: field,
                  ),
                ),
              ),
              if (listening) ...[
                Builder(
                  builder: (anchor) => Padding(
                    padding: EdgeInsets.symmetric(horizontal: tw(4)),
                    child: AskPill(
                      label: languageShort(_voice.lang.isEmpty ? 'auto' : _voice.lang),
                      icon: LucideIcons.languages,
                      iconColor: c.fgMuted,
                      height: tw(28),
                      padding: tw(8),
                      semanticLabel: l10n.askVoiceLanguageIs(languageName(_voice.lang)),
                      onTap: () => unawaited(_voiceLanguages(anchor)),
                    ),
                  ),
                ),
                round(
                  LucideIcons.x,
                  label: l10n.askCancelVoice,
                  tooltip: l10n.askCancelEsc,
                  variant: AskVariant.standard,
                  onTap: () => unawaited(_voice.cancel()),
                ),
                SizedBox(width: tw(4)),
                round(
                  LucideIcons.mic,
                  label: l10n.askSearchNow,
                  tooltip: '${l10n.askSearchNow} · Enter / ${platformShortcut('Ctrl+Shift+Space')}',
                  variant: AskVariant.primary,
                  onTap: () => unawaited(_voice.finish()),
                ),
              ] else ...[
                round(
                  LucideIcons.mic,
                  label: l10n.askSearchByVoice,
                  tooltip: switch (voiceStatus) {
                    LocalAiAvailability.available =>
                      '${l10n.askSearchByVoice} · ${platformShortcut('Ctrl+Shift+Space')}',
                    LocalAiAvailability.unavailable => l10n.askVoiceUnavailable,
                    _ => l10n.askVoiceNeedsModel,
                  },
                  onTap: voiceStatus == LocalAiAvailability.unavailable || _sending ? null : () => unawaited(_dictate()),
                ),
                // Send appears once there is something to send.
                if (text.trim().isNotEmpty) ...[
                  SizedBox(width: tw(4)),
                  if (_sending)
                    AskButton(
                      iconWidget: SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.primaryFg),
                      ),
                      height: tw(36),
                      width: tw(36),
                      radius: 999,
                      variant: AskVariant.primary,
                      semanticLabel: l10n.askSending,
                      tooltip: l10n.askSending,
                      onPressed: null,
                    )
                  else
                    round(
                      LucideIcons.arrowUp,
                      label: l10n.askSend,
                      variant: AskVariant.primary,
                      onTap: _canSend ? _submit : null,
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );

    Widget centered(Widget child) => dock
        ? Center(
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 920), child: child),
          )
        : child;

    return Padding(
      padding: dock
          ? EdgeInsets.fromLTRB(usesDesktopSizes ? tw(32) : tw(16), tw(8), usesDesktopSizes ? tw(32) : tw(16), tw(16))
          : EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.above != null && text.isEmpty && !listening)
            centered(
              Padding(
                padding: EdgeInsets.only(bottom: tw(8)),
                child: widget.above!,
              ),
            ),
          centered(box),
          if (hint.isNotEmpty)
            centered(
              Padding(
                padding: EdgeInsets.fromLTRB(tw(4), tw(8), tw(4), 0),
                child: Semantics(
                  liveRegion: _voice.error != null,
                  child: Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: askText(MamType.xs2, color: _voice.error != null ? c.warn : c.fgFaint),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Whether the speech model can take dictation here.
final _voiceStatusProvider = FutureProvider.autoDispose<LocalAiAvailability>(
  (ref) => ref.watch(localAiProvider).availability(LocalAiCapability.transcribe),
);

/// One line: buttons centred on it; several lines: they stay at the bottom (as the web).
class _Row extends StatelessWidget {
  const _Row({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (final w in children)
        w is Expanded
            ? w
            : Padding(
                padding: EdgeInsets.only(bottom: tw(4)),
                child: w,
              ),
    ],
  );
}

/// The people, tags or names offered while one is typed (above the box, start-10, 320 wide).
class _Suggestions extends StatelessWidget {
  const _Suggestions({
    required this.options,
    required this.pick,
    required this.onHover,
    required this.onChoose,
    this.title,
  });

  final List<_Option> options;
  final int pick;
  final ValueChanged<int> onHover;
  final ValueChanged<_Option> onChoose;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: tw(320),
        padding: EdgeInsets.symmetric(vertical: tw(4)),
        decoration: BoxDecoration(
          color: c.surface2,
          borderRadius: BorderRadius.circular(tw(12)),
          border: Border.all(color: c.lineStrong),
          boxShadow: c.shadowPop,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: EdgeInsets.fromLTRB(tw(10), tw(4), tw(10), tw(2)),
                child: Text(
                  title!,
                  style: askText(MamType.xs2, weight: FontWeight.w500, color: c.fgFaint),
                ),
              ),
            for (final (i, o) in options.indexed)
              MouseRegion(
                onEnter: (_) => onHover(i),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => onChoose(o),
                  child: Container(
                    color: i == pick ? c.surfaceSel : null,
                    padding: EdgeInsets.symmetric(horizontal: tw(10), vertical: tw(6)),
                    child: Row(
                      children: [
                        if (o.avatar != null) ...[o.avatar!, SizedBox(width: tw(10))],
                        Expanded(
                          child: Text(
                            o.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: askText(MamType.sm, color: c.fg),
                          ),
                        ),
                        if (o.hint != null) ...[
                          SizedBox(width: tw(10)),
                          Text(o.hint!, style: askText(MamType.xs2, color: c.fgFaint)),
                        ],
                        if (i == pick) ...[
                          SizedBox(width: tw(10)),
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: tw(4)),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: c.lineStrong),
                            ),
                            child: Text('Tab', style: askMono(MamType.xs2, color: c.fgFaint)),
                          ),
                        ],
                      ],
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

/// While dictating: a red dot, the time and a meter that moves while speech is heard.
class _Recording extends StatefulWidget {
  const _Recording({required this.ready, required this.speaking, required this.since});

  final bool ready;
  final bool speaking;
  final DateTime since;

  @override
  State<_Recording> createState() => _RecordingState();
}

class _RecordingState extends State<_Recording> with SingleTickerProviderStateMixin {
  late final Timer _tick;
  late final _bars = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    _bars.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final s = DateTime.now().difference(widget.since).inSeconds.clamp(0, 1 << 30);
    return Padding(
      padding: EdgeInsets.only(left: tw(4), bottom: tw(13)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: tw(8),
            height: tw(8),
            decoration: BoxDecoration(color: widget.ready ? c.danger : c.fgFaint, shape: BoxShape.circle),
          ),
          SizedBox(width: tw(8)),
          SizedBox(
            width: tw(32),
            child: Text('${s ~/ 60}:${'${s % 60}'.padLeft(2, '0')}', style: askMono(MamType.xs, color: c.fgMuted)),
          ),
          SizedBox(width: tw(8)),
          AnimatedBuilder(
            animation: _bars,
            builder: (context, _) => Row(
              children: [
                for (var i = 0; i < 5; i++) ...[
                  if (i > 0) SizedBox(width: tw(3)),
                  Container(
                    width: tw(3),
                    height: widget.speaking
                        ? 4 +
                              10 *
                                  (0.5 +
                                      0.5 *
                                          (((_bars.value + i * 0.12) * 2 * 3.14159).remainder(6.28318) < 3.14159
                                              ? 1
                                              : 0))
                        : 4,
                    decoration: BoxDecoration(
                      color: c.danger.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
