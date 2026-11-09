import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../ui/ui.dart';

/// The groups of the palette, in order (by the first part of a command's id).
enum CommandGroup { nav, search, asset, view, app }

/// Something the palette can run (the web's `lib/commands.ts`): global ones come from the
/// shell, pages add theirs with [RegisterCommands] (group [CommandGroup.asset]).
class ShellCommand {
  const ShellCommand({
    required this.id,
    required this.group,
    required this.label,
    required this.run,
    this.shortcut,
    this.checked = false,
    this.enabled = true,
  });

  final String id;
  final CommandGroup group;
  final String label;
  final VoidCallback run;

  /// As shown ("⌘K", "F1").
  final String? shortcut;
  final bool checked;
  final bool enabled;
}

/// The commands pages have registered while they are shown.
final pageCommandsProvider = NotifierProvider<PageCommands, Map<String, ShellCommand>>(PageCommands.new);

class PageCommands extends Notifier<Map<String, ShellCommand>> {
  @override
  Map<String, ShellCommand> build() => const {};

  void register(Iterable<ShellCommand> commands) {
    if (ref.mounted) state = {...state, for (final c in commands) c.id: c};
  }

  void unregister(Iterable<String> ids) {
    if (!ref.mounted) return;
    state = {
      for (final e in state.entries)
        if (!ids.contains(e.key)) e.key: e.value,
    };
  }
}

/// Puts [commands] in the palette while this widget is shown.
class RegisterCommands extends ConsumerStatefulWidget {
  const RegisterCommands({super.key, required this.commands, required this.child});

  final List<ShellCommand> commands;
  final Widget child;

  @override
  ConsumerState<RegisterCommands> createState() => _RegisterCommandsState();
}

class _RegisterCommandsState extends ConsumerState<RegisterCommands> {
  late final PageCommands _registry = ref.read(pageCommandsProvider.notifier);

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _registry.register(widget.commands));
  }

  @override
  void didUpdateWidget(RegisterCommands old) {
    super.didUpdateWidget(old);
    Future.microtask(() {
      _registry.unregister(old.commands.map((c) => c.id));
      _registry.register(widget.commands);
    });
  }

  @override
  void dispose() {
    final ids = widget.commands.map((c) => c.id).toList();
    Future.microtask(() => _registry.unregister(ids));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A saved search for the palette: its name and how to run it.
typedef SavedSearchCommand = ({String name, VoidCallback run});

/// The command palette (⌘K): a field and the commands by group, then the saved searches.
Future<void> showCommandPalette(
  BuildContext context, {
  required List<ShellCommand> commands,
  List<SavedSearchCommand> saved = const [],
}) async {
  final run = await showMamDialog<VoidCallback>(
    context,
    builder: (_) => MamDialog(
      title: context.l10n.commandPalette,
      icon: LucideIcons.search,
      size: MamDialogSize.md,
      padBody: false,
      body: _Palette(commands: commands, saved: saved),
    ),
  );
  // After the dialog has gone (a command may open another).
  if (run != null) Future.delayed(Duration.zero, run);
}

class _Entry {
  const _Entry({
    required this.label,
    required this.run,
    this.shortcut,
    this.checked = false,
    this.enabled = true,
    this.saved = false,
  });
  final String label;
  final VoidCallback run;
  final String? shortcut;
  final bool checked;
  final bool enabled;
  final bool saved;
}

class _Palette extends StatefulWidget {
  const _Palette({required this.commands, required this.saved});

  final List<ShellCommand> commands;
  final List<SavedSearchCommand> saved;

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  int _index = 0;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _groupLabel(CommandGroup g) {
    final l10n = context.l10n;
    return switch (g) {
      CommandGroup.nav => l10n.paletteGoTo,
      CommandGroup.search => l10n.navSearch,
      CommandGroup.asset => l10n.paletteAsset,
      CommandGroup.view => l10n.paletteView,
      CommandGroup.app => l10n.paletteApplication,
    };
  }

  /// The groups with the entries that match what was typed (every word somewhere in the
  /// group, the label or the id, as cmdk's filter finds them).
  List<(String, List<_Entry>)> _groups() {
    final words = _text.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    bool hit(String hay) => words.every(hay.toLowerCase().contains);
    final out = <(String, List<_Entry>)>[];
    for (final g in CommandGroup.values) {
      final label = _groupLabel(g);
      final items = [
        for (final c in widget.commands)
          if (c.group == g && hit('$label ${c.label} ${c.id}'))
            _Entry(label: c.label, run: c.run, shortcut: c.shortcut, checked: c.checked, enabled: c.enabled),
      ];
      if (items.isNotEmpty) out.add((label, items));
    }
    final saved = [
      for (final s in widget.saved)
        if (hit('saved ${s.name}')) _Entry(label: s.name, run: s.run, saved: true),
    ];
    if (saved.isNotEmpty) out.add((context.l10n.paletteSavedSearches, saved));
    return out;
  }

  void _move(int by, int count) {
    if (count == 0) return;
    setState(() => _index = (_index + by) % count);
    // Rows are 32 pt, headings about 26: keep the chosen one in view.
    final target = _index * 32.0;
    if (_scroll.hasClients) {
      final p = _scroll.position;
      if (target < p.pixels) _scroll.jumpTo(target);
      if (target + 64 > p.pixels + p.viewportDimension) {
        _scroll.jumpTo((target + 64 - p.viewportDimension).clamp(0, p.maxScrollExtent));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final groups = _groups();
    final flat = [for (final (_, items) in groups) ...items];
    if (_index >= flat.length) _index = 0;
    void choose(_Entry e) {
      if (e.enabled) Navigator.of(context).pop(e.run);
    }

    var i = 0;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1, flat.length),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1, flat.length),
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (flat.isNotEmpty) choose(flat[_index]);
        },
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: isDesktopPlatform ? 36 : 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            alignment: Alignment.centerLeft,
            child: TextField(
              controller: _text,
              autofocus: true,
              onChanged: (_) => setState(() => _index = 0),
              style: TextStyle(fontSize: MamType.md, color: c.fg),
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: l10n.paletteHint,
                hintStyle: TextStyle(fontSize: MamType.md, color: c.fgFaint),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.55),
            child: flat.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      l10n.paletteEmpty,
                      style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                    ),
                  )
                : ListView(
                    controller: _scroll,
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(4),
                    children: [
                      for (final (label, items) in groups) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                          child: Text(label, style: MamType.label(context)),
                        ),
                        for (final e in items)
                          Builder(
                            builder: (context) {
                              final index = i++;
                              final on = index == _index;
                              final fg = on ? Colors.white : c.fg;
                              return MouseRegion(
                                onHover: (_) {
                                  if (_index != index) setState(() => _index = index);
                                },
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => choose(e),
                                  child: Opacity(
                                    opacity: e.enabled ? 1 : 0.4,
                                    child: Container(
                                      height: isDesktopPlatform ? 32 : 44,
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                      decoration: BoxDecoration(
                                        color: on ? c.accent : null,
                                        borderRadius: BorderRadius.circular(MamRadius.menuItem),
                                      ),
                                      child: Row(
                                        children: [
                                          if (e.saved) ...[
                                            Icon(LucideIcons.bookmark, size: 14, color: fg.withValues(alpha: 0.7)),
                                            const SizedBox(width: 8),
                                          ],
                                          Expanded(
                                            child: Text(
                                              e.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: MamType.sm, color: fg),
                                            ),
                                          ),
                                          if (e.checked) ...[
                                            Icon(LucideIcons.check, size: 14, color: fg, semanticLabel: l10n.commandOn),
                                            const SizedBox(width: 8),
                                          ],
                                          if (e.shortcut != null)
                                            Text(
                                              e.shortcut!,
                                              style: MamType.mono(size: MamType.xs, color: fg.withValues(alpha: 0.7)),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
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

/// The keyboard shortcuts (F1), by where they work, with a filter (the web's
/// `ShortcutsDialog`).
Future<void> showKeyboardShortcuts(BuildContext context) => showMamDialog<void>(
  context,
  builder: (_) => MamDialog(
    title: context.l10n.keyboardShortcuts,
    icon: LucideIcons.keyboard,
    size: MamDialogSize.lg,
    body: const _Shortcuts(),
  ),
);

/// ⌘ for Ctrl, ⌥ for Alt, ⇧ for Shift on Apple platforms (the web's `shortcutLabel`).
String shortcutLabel(String s) => isApplePlatform
    ? s.replaceAll('Ctrl+', '⌘').replaceAll('Alt+', '⌥').replaceAll('Shift+', '⇧')
    : s.replaceAll('⌘', 'Ctrl+');

class _Shortcuts extends StatefulWidget {
  const _Shortcuts();

  @override
  State<_Shortcuts> createState() => _ShortcutsState();
}

class _ShortcutsState extends State<_Shortcuts> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    // Go to: ⌥⌘1 … on Macs (⌥1 types a character there), Ctrl+Alt+1 … elsewhere.
    final goTo = isApplePlatform ? '⌥⌘1 … 6' : 'Ctrl+Alt+1 … 6';
    final groups = <(String, List<(String, String)>)>[
      (
        l10n.shortcutsAnywhere,
        [
          ('/', l10n.paletteFocusSearch),
          ('Ctrl+K', l10n.commandPalette),
          ('F1', l10n.keyboardShortcuts),
          (goTo, l10n.shortcutsGoTo),
          ('Ctrl+U', l10n.uploadFiles),
        ],
      ),
      (
        l10n.shortcutsResults,
        [
          ('← → ↑ ↓', l10n.shortcutsMove),
          ('Shift+arrows', l10n.shortcutsExtend),
          ('Ctrl+A', l10n.shortcutsSelectAll),
          ('Space', l10n.shortcutsQuickLook),
          ('Enter', l10n.shortcutsOpenAsset),
          ('I', l10n.shortcutsPreview),
          ('Ctrl+C', l10n.shortcutsCopyIds),
          ('Esc', l10n.shortcutsClearSelection),
          ('1 2 3 4', l10n.shortcutsViews),
          ('+ / −', l10n.shortcutsSizes),
        ],
      ),
      (
        l10n.shortcutsPlayer,
        [
          ('Space or K', l10n.shortcutsPlayPause),
          ('J / L', l10n.shortcutsShuttle),
          ('← / →', l10n.shortcutsFrame),
          ('Shift+← / →', l10n.shortcutsSecond),
          ('Home / End', l10n.shortcutsStartEnd),
          ('I / O', l10n.shortcutsInOut),
          ('M', l10n.shortcutsMarker),
          ('F', l10n.shortcutsFullScreen),
          ('0 … 9', l10n.shortcutsJump),
        ],
      ),
      (
        l10n.shortcutsQuickLookGroup,
        [('← / →', l10n.shortcutsPrevNext), ('Enter', l10n.shortcutsOpenAsset), ('Esc', l10n.shortcutsClose)],
      ),
    ];
    final f = _filter.trim().toLowerCase();
    final shown = [
      for (final (g, keys) in groups)
        if (keys.where((k) => f.isEmpty || k.$1.toLowerCase().contains(f) || k.$2.toLowerCase().contains(f)).toList()
            case final list when list.isNotEmpty)
          (g, list),
    ];
    Widget section(String title, List<(String, String)> keys) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(title, style: MamType.label(context)),
        ),
        for (final (k, d) in keys)
          Container(
            constraints: const BoxConstraints(minHeight: 28),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line.withValues(alpha: 0.6))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    d,
                    style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: c.surface3,
                    border: Border.all(color: c.lineStrong),
                    borderRadius: BorderRadius.circular(MamRadius.button),
                  ),
                  child: Text(
                    shortcutLabel(k),
                    style: MamType.mono(size: MamType.xs, color: c.fg),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: isDesktopPlatform ? 28 : 38,
          child: TextField(
            autofocus: isDesktopPlatform,
            onChanged: (v) => setState(() => _filter = v),
            style: TextStyle(fontSize: MamType.base),
            decoration: InputDecoration(hintText: l10n.shortcutsFilter, isDense: true),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final two = box.maxWidth >= 600;
            if (!two) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (g, keys) in shown) ...[section(g, keys), const SizedBox(height: 16)],
                ],
              );
            }
            final rows = <Widget>[];
            for (var i = 0; i < shown.length; i += 2) {
              rows.add(
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: section(shown[i].$1, shown[i].$2)),
                      const SizedBox(width: 24),
                      Expanded(
                        child: i + 1 < shown.length ? section(shown[i + 1].$1, shown[i + 1].$2) : const SizedBox(),
                      ),
                    ],
                  ),
                ),
              );
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
          },
        ),
      ],
    );
  }
}
