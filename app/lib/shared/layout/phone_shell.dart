import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../features/account/account_menu.dart';
import '../../features/activity/notifications.dart';
import '../ui/ui.dart';
import 'desktop_shell.dart' show ShellChrome;
import 'navigation.dart';
import 'shell_commands.dart';
import 'shell_search.dart';
import 'upload_button.dart';

/// The iPhone layout, the web's phone frame made native: a top bar (the logo, the search
/// field, notifications, the theme switch and the account), the page, and a translucent
/// tab bar with the first four places and More for the rest. Video and image pages use the
/// whole screen (no bars).
class PhoneShell extends ConsumerStatefulWidget {
  const PhoneShell({super.key, required this.location, required this.showTabs, required this.child});

  final String location;
  final bool showTabs;
  final Widget child;

  @override
  ConsumerState<PhoneShell> createState() => _PhoneShellState();
}

class _PhoneShellState extends ConsumerState<PhoneShell> {
  final _search = FocusNode(debugLabel: 'phone search');

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _more(BuildContext context, List<NavDestination> more) async {
    final picked = await NativeMenu.showSheet<String>(
      context,
      entries: [for (final d in more) NativeMenuItem(value: d.route, icon: d.icon, label: d.label)],
    );
    if (picked != null && context.mounted) context.go(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final all = appDestinations(
      context,
      developer: ref.watch(developerModeProvider),
      manager: ref.watch(projectManagerProvider),
      local: ref.watch(localLibraryProvider),
    );
    final main = all.where((d) => d.section == NavSection.main).toList();
    final tabs = main.take(4).toList();
    final more = [...main.skip(4), ...all.where((d) => d.section != NavSection.main)];
    final current = destinationOf(all, widget.location);
    final at = current == null ? 0 : tabs.indexWhere((t) => t.route == current.route);
    final index = at >= 0 ? at : tabs.length;
    final badges = ref.watch(navBadgesProvider);

    Widget icon(IconData glyph, String route) {
      final b = badges[route];
      final i = Icon(glyph, size: 20);
      if (b == null || !b.visible) return i;
      return Badge(
        backgroundColor: b.alert ? c.danger : c.accent,
        textColor: Colors.white,
        offset: const Offset(10, -4),
        label: b.count > 0 ? Text('${b.count}', style: MamType.mono(size: 10, weight: FontWeight.w600)) : null,
        child: i,
      );
    }

    final body = widget.showTabs
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TopBar(search: _search),
              Expanded(
                child: ShellChrome(toolbar: true, child: SafeArea(top: false, child: widget.child)),
              ),
            ],
          )
        : SafeArea(child: widget.child);
    return Scaffold(
      extendBody: true,
      body: body,
      bottomNavigationBar: widget.showTabs
          ? ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: CupertinoTabBar(
                  height: 56,
                  currentIndex: index,
                  activeColor: c.accent,
                  inactiveColor: c.fgFaint,
                  backgroundColor: c.material,
                  border: Border(top: BorderSide(color: c.hairline, width: 0.5)),
                  iconSize: 20,
                  onTap: (i) {
                    unawaited(HapticFeedback.selectionClick());
                    if (i < tabs.length) {
                      context.go(tabs[i].route);
                    } else {
                      unawaited(_more(context, more));
                    }
                  },
                  items: [
                    for (final d in tabs) BottomNavigationBarItem(icon: icon(d.icon, d.route), label: d.label),
                    BottomNavigationBarItem(icon: icon(LucideIcons.moreHorizontal, ''), label: l10n.tabMore),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

/// The phone's top bar (the web's top bar on phones): the logo (home), the search field,
/// notifications, the theme switch and the account (with Upload files in its panel).
class _TopBar extends StatelessWidget {
  const _TopBar({required this.search});

  final FocusNode search;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      decoration: BoxDecoration(
        color: c.toolbar,
        border: Border(bottom: BorderSide(color: c.hairline)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: MamSize.toolbar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Semantics(
                  button: true,
                  label: context.l10n.homeLabel,
                  child: GestureDetector(
                    onTap: () => context.go('/search'),
                    child: Image.asset(
                      'assets/brand/logo.png',
                      width: 28,
                      height: 28,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: ShellSearch(focusNode: search)),
                const SizedBox(width: 8),
                const NotificationBell(),
                const ThemeToggle(),
                Builder(builder: (context) => AccountButton(onUpload: () => unawaited(uploadFiles(context)))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
