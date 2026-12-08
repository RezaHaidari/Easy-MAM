import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../ui/lucide_icons.dart';

/// The native tray hosts the running Flutter view, including its navigator and open dialogs.
class CompactPanelHost extends StatefulWidget {
  const CompactPanelHost({super.key, required this.child});
  final Widget child;

  static const channel = MethodChannel('easymam/compact');

  static bool active(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PanelMode>()?.active ?? false;

  /// The one-row toolbars (a folder menu and one "…" menu) of the tray, narrow windows and phones.
  static bool compactToolbar(BuildContext context) => active(context) || MediaQuery.sizeOf(context).width < 768;

  @override
  State<CompactPanelHost> createState() => _CompactPanelHostState();
}

class _CompactPanelHostState extends State<CompactPanelHost> {
  bool _active = false;
  bool _receivedEvent = false;
  final _supported = defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    if (!_supported) return;
    CompactPanelHost.channel.setMethodCallHandler((call) async {
      if (call.method == 'modeChanged') {
        _receivedEvent = true;
        _setMode(call.arguments == true);
      }
    });
    unawaited(_readMode());
  }

  Future<void> _readMode() async {
    try {
      final active = await CompactPanelHost.channel.invokeMethod<bool>('isCompact');
      if (!_receivedEvent) _setMode(active == true);
    } on MissingPluginException {
      // Allows the UI to run with an older runner.
    }
  }

  void _setMode(bool value) {
    if (mounted && _active != value) setState(() => _active = value);
  }

  @override
  void dispose() {
    if (_supported) CompactPanelHost.channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported) return widget.child;
    return _PanelMode(
      active: _active,
      child: Column(
        children: [
          if (_active) const _PanelTitleBar(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) => MediaQuery(
                data: MediaQuery.of(context).copyWith(size: bounds.biggest),
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PanelMode extends InheritedWidget {
  const _PanelMode({required this.active, required super.child});
  final bool active;
  @override
  bool updateShouldNotify(_PanelMode oldWidget) => active != oldWidget.active;
}

class _PanelTitleBar extends StatelessWidget {
  const _PanelTitleBar();

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Material(
      color: c.toolbar,
      child: Container(
        height: 32,
        padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.hairline)),
        ),
        child: Row(
          children: [
            Image.asset('assets/brand/logo.png', width: 20, height: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.appTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (MediaQuery.sizeOf(context).width >= 400)
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(fontSize: 12),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => CompactPanelHost.channel.invokeMethod<void>('restore'),
                icon: const Icon(LucideIcons.maximize2, size: 14),
                label: Text(l10n.panelOpenWindow),
              )
            else
              Semantics(
                label: l10n.panelOpenWindow,
                child: IconButton(
                  icon: const Icon(LucideIcons.maximize2, size: 14),
                  onPressed: () => CompactPanelHost.channel.invokeMethod<void>('restore'),
                ),
              ),
            Semantics(
              label: l10n.panelHide,
              child: IconButton(
                icon: const Icon(LucideIcons.x, size: 16),
                onPressed: () => CompactPanelHost.channel.invokeMethod<void>('dismiss'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
