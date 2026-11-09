import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../features/cloud/cloud_account.dart';
import '../../features/cloud/cloud_search.dart';
import '../../features/search/search_controller.dart';
import '../../features/settings/settings_controller.dart';
import '../../app/theme.dart';
import '../ui/ui.dart';
import 'command_palette.dart';
import 'navigation.dart';
import 'upload_button.dart';

/// The shortcut shown for going to the [i]th place (⌥⌘1 on Apple platforms).
String goToShortcut(int i) => isApplePlatform ? '⌥⌘${i + 1}' : 'Ctrl+Alt+${i + 1}';

/// Light ↔ dark (the web's top-bar theme switch); from the system setting, the other one
/// of what is shown now.
void toggleTheme(BuildContext context, WidgetRef ref) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  unawaited(
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(themeMode: dark ? ThemeMode.light : ThemeMode.dark)),
  );
}

/// The theme switch of the toolbar: a sun in the dark theme, a moon in the light one.
class ThemeToggle extends ConsumerWidget {
  const ThemeToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox.square(
      dimension: isDesktopPlatform ? 32 : 40,
      child: MamButton.icon(
        icon: dark ? LucideIcons.sun : LucideIcons.moon,
        variant: MamButtonVariant.ghost,
        tooltip: dark ? l10n.themeLightTip : l10n.themeDarkTip,
        onPressed: () => toggleTheme(context, ref),
      ),
    );
  }
}

/// The application's own commands, as the web registers them in its app frame: the places,
/// search, upload, notifications, the theme, the palette, shortcuts and sign-out.
List<ShellCommand> globalCommands(
  BuildContext context,
  WidgetRef ref, {
  required List<NavDestination> destinations,
  required VoidCallback focusSearch,
  required VoidCallback openNotifications,
  required VoidCallback openPalette,
}) {
  final l10n = context.l10n;
  final router = GoRouter.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  final main = destinations.where((d) => d.section != NavSection.bottom).toList();
  final scope = ref.read(uploadScopeProvider);
  return [
    for (final (i, d) in main.indexed)
      ShellCommand(
        id: 'nav.${d.route}',
        group: CommandGroup.nav,
        label: d.label,
        shortcut: i < 9 ? goToShortcut(i) : null,
        run: () => router.go(d.route),
      ),
    for (final d in destinations.where((d) => d.section == NavSection.bottom))
      ShellCommand(id: 'nav.${d.route}', group: CommandGroup.nav, label: d.label, run: () => router.go(d.route)),
    ShellCommand(
      id: 'search.focus',
      group: CommandGroup.search,
      label: l10n.paletteFocusSearch,
      shortcut: '/',
      run: focusSearch,
    ),
    ShellCommand(
      id: 'search.new',
      group: CommandGroup.search,
      label: l10n.paletteNewSearch,
      run: () {
        if (ref.read(localLibraryProvider)) {
          ref.read(librarySearchProvider.notifier).type('');
        } else {
          unawaited(ref.read(cloudSearchProvider.notifier).run(text: ''));
        }
        router.go('/search');
      },
    ),
    ShellCommand(
      id: 'app.upload',
      group: CommandGroup.app,
      label: l10n.uploadFiles,
      shortcut: shortcutLabel('Ctrl+U'),
      enabled: ref.read(cloudAccountProvider).signedIn,
      run: () => unawaited(uploadFiles(context, into: scope)),
    ),
    ShellCommand(id: 'app.notifications', group: CommandGroup.app, label: l10n.notifications, run: openNotifications),
    ShellCommand(
      id: 'view.theme',
      group: CommandGroup.view,
      label: l10n.themeDarkTip,
      checked: dark,
      run: () => toggleTheme(context, ref),
    ),
    ShellCommand(
      id: 'app.palette',
      group: CommandGroup.app,
      label: l10n.commandPalette,
      shortcut: shortcutLabel('Ctrl+K'),
      run: openPalette,
    ),
    ShellCommand(
      id: 'app.shortcuts',
      group: CommandGroup.app,
      label: l10n.keyboardShortcuts,
      shortcut: 'F1',
      run: () => unawaited(showKeyboardShortcuts(context)),
    ),
    ShellCommand(
      id: 'app.signout',
      group: CommandGroup.app,
      label: l10n.cloudSignOut,
      enabled: ref.read(cloudAccountProvider).signedIn,
      run: () => unawaited(ref.read(cloudAccountProvider.notifier).signOut()),
    ),
  ];
}

/// Opens the palette with the application's commands, the page's, and the saved searches.
void openCommandPalette(
  BuildContext context,
  WidgetRef ref, {
  required List<NavDestination> destinations,
  required VoidCallback focusSearch,
  required VoidCallback openNotifications,
  required void Function(String query) runSearch,
}) {
  void again() => openCommandPalette(
    context,
    ref,
    destinations: destinations,
    focusSearch: focusSearch,
    openNotifications: openNotifications,
    runSearch: runSearch,
  );
  final commands = [
    ...globalCommands(
      context,
      ref,
      destinations: destinations,
      focusSearch: focusSearch,
      openNotifications: openNotifications,
      openPalette: again,
    ),
    ...ref.read(pageCommandsProvider).values,
  ];
  final saved = [for (final q in ref.read(settingsProvider).savedSearches) (name: q, run: () => runSearch(q))];
  unawaited(showCommandPalette(context, commands: commands, saved: saved));
}
