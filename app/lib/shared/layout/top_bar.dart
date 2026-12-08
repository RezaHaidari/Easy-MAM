import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../features/account/account_menu.dart';
import '../../features/account/connect_ai.dart';
import '../../features/account/plan.dart' show PlanChip;
import '../../features/activity/notifications.dart';
import '../../features/ask/find_tabs.dart';
import '../../features/cloud/cloud_capabilities.dart';
import '../ui/ui.dart';
import 'breakpoints.dart';
import 'compact_panel.dart';
import 'shell_commands.dart';
import 'shell_search.dart';
import 'upload_button.dart';

/// The web's top bar (`components/shell/top-bar.tsx`), 52 px: on phones the logo first; Connect
/// AI (where the server has API tokens) left of the search box, or the Find | Work tabs on the
/// Find page; then Upload (not on phones), the plan, notifications, the theme switch and the
/// account. On macOS empty space moves the window and a double-click zooms it.
class TopBar extends ConsumerWidget {
  const TopBar({
    super.key,
    required this.location,
    required this.search,
    required this.bell,
    this.searchKey,
    this.onDrag,
    this.onZoom,
  });

  final String location;
  final FocusNode search;
  final GlobalKey bell;
  final GlobalKey<ShellSearchState>? searchKey;
  final VoidCallback? onDrag;
  final VoidCallback? onZoom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final bp = context.breakpoint;
    final phone = bp == Breakpoint.phone;
    final onFind = isFindPath(location);
    final connectAi = ref.watch(apiTokensAvailableProvider) && !phone;

    if (CompactPanelHost.active(context)) {
      return Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: c.toolbar,
          border: Border(bottom: BorderSide(color: c.hairline)),
        ),
        child: Row(
          children: [
            Expanded(
              child: ShellSearch(key: searchKey, focusNode: search),
            ),
            const SizedBox(width: 4),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
              tooltip: l10n.uploadFiles,
              icon: Icon(LucideIcons.upload, size: 19, color: c.accent),
              onPressed: () => uploadFiles(context, into: ref.read(uploadScopeProvider)),
            ),
            NotificationBell(key: bell),
            const AccountButton(),
          ],
        ),
      );
    }

    // Find | Work sits in the middle of the bar itself, not of the room left between the buttons,
    // where the window is wide enough for that not to run into them.
    final pinTabs = onFind && !phone && MediaQuery.sizeOf(context).width >= 1280;
    final center = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (connectAi) ...[
          Tooltip(
            message: l10n.connectAiTip,
            child: MamButton(
              icon: LucideIcons.bot,
              label: bp == Breakpoint.desktop ? l10n.connectAi : null,
              tooltip: bp == Breakpoint.desktop ? null : l10n.connectAi,
              onPressed: () => openConnectAi(context),
            ),
          ),
          SizedBox(width: phone ? 8 : 12),
        ],
        if (onFind)
          if (phone || pinTabs) const Spacer() else const Flexible(child: Center(child: FindTabs()))
        else
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ShellSearch(key: searchKey, focusNode: search),
            ),
          ),
      ],
    );

    final row = Padding(
      padding: EdgeInsets.symmetric(horizontal: phone ? 12 : 16),
      child: Row(
        children: [
          if (phone) ...[
            Semantics(
              link: true,
              label: l10n.homeLabel,
              child: GestureDetector(
                onTap: () => context.go('/ask'),
                child: Image.asset('assets/brand/logo.png', width: 28, height: 28, filterQuality: FilterQuality.medium),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: center),
          SizedBox(width: phone ? 8 : 12),
          if (!phone) ...[const UploadButton(), const SizedBox(width: 4)],
          const PlanChip(),
          const SizedBox(width: 4),
          NotificationBell(key: bell),
          const SizedBox(width: 4),
          const ThemeToggle(),
          const SizedBox(width: 4),
          Builder(
            builder: (context) => AccountButton(onUpload: phone ? () => unawaited(uploadFiles(context)) : null),
          ),
        ],
      ),
    );
    final mac = defaultTargetPlatform == TargetPlatform.macOS && onDrag != null;
    // On macOS the empty bar moves the window and a double-click zooms it. The buttons sit above
    // that area (not inside it), so their clicks are not held back waiting for a double-click.
    return SizedBox(
      height: MamSize.topbar,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: mac ? (_) => onDrag!() : null,
            onDoubleTap: mac ? onZoom : null,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.toolbar,
                border: Border(bottom: BorderSide(color: c.hairline)),
              ),
            ),
          ),
          row,
          if (pinTabs) const Center(child: FindTabs()),
        ],
      ),
    );
  }
}
