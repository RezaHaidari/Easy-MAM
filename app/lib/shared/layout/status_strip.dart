import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../features/activity/activity_controller.dart';
import '../../features/cloud/cloud_account.dart';
import '../../features/cloud/cloud_uploads.dart';
import '../../features/library/library_controller.dart';
import 'navigation.dart';

/// The app's version, for the status strip (set with --dart-define=APP_VERSION=…).
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '0.1.0');

/// What the current page reports in the status strip ("1–120 of 12,431", "3 selected").
final statusTextProvider = NotifierProvider<StatusText, ({String text, String selection})>(StatusText.new);

class StatusText extends Notifier<({String text, String selection})> {
  @override
  ({String text, String selection}) build() => (text: '', selection: '');

  void report(String text, [String selection = '']) {
    if (!ref.mounted) return;
    if (state.text != text || state.selection != selection) state = (text: text, selection: selection);
  }
}

/// Shows [text] (and [selection]) in the status strip while this widget is shown (the web's
/// `useReportStatus`).
class ReportStatus extends ConsumerStatefulWidget {
  const ReportStatus({super.key, required this.text, this.selection = '', required this.child});

  final String text;
  final String selection;
  final Widget child;

  @override
  ConsumerState<ReportStatus> createState() => _ReportStatusState();
}

class _ReportStatusState extends ConsumerState<ReportStatus> {
  late final StatusText _status = ref.read(statusTextProvider.notifier);

  void _report() => Future.microtask(() => _status.report(widget.text, widget.selection));

  @override
  void initState() {
    super.initState();
    _report();
  }

  @override
  void didUpdateWidget(ReportStatus old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text || old.selection != widget.selection) _report();
  }

  @override
  void dispose() {
    Future.microtask(() => _status.report(''));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The slim console-style strip at the foot of the window (the web's `StatusStrip`): the
/// link to the server, the deployment, the project, what the page reports, the selection,
/// uploads and the version.
class StatusStrip extends ConsumerWidget {
  const StatusStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mam;
    final l10n = context.l10n;
    final account = ref.watch(cloudAccountProvider);
    final status = ref.watch(statusTextProvider);
    final (active, failed, sent, size) = ref.watch(
      cloudUploadsProvider.select((s) {
        final (sent, size) = s.totals;
        return (s.activeCount, s.failedCount, sent, size);
      }),
    );
    final local = ref.watch(localLibraryProvider);
    final total = local ? ref.watch(libraryProvider.select((l) => l.total)) : 0;
    final running = local ? ref.watch(activityProvider.select((s) => s.records.where((r) => r.isRunning).length)) : 0;
    final style = TextStyle(fontSize: MamType.xs, color: c.fgFaint, height: 1);
    final mono = MamType.mono(size: MamType.xs, color: c.fgFaint).copyWith(height: 1);
    Widget cell(Widget child, {bool start = false, bool end = true, double? maxWidth}) => Container(
      constraints: maxWidth == null ? null : BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border(
          right: end ? BorderSide(color: c.line) : BorderSide.none,
          left: start ? BorderSide(color: c.line) : BorderSide.none,
        ),
      ),
      child: Align(widthFactor: 1, child: child),
    );
    Widget dot(Color color) => Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    // The app has no live link to the server yet (the web's realtime hub): it says so.
    final (linkLabel, linkTone) = account.signedIn
        ? (l10n.statusNoLiveUpdates, c.fgFaint)
        : (l10n.statusOffline, c.fgFaint);
    return Semantics(
      container: true,
      label: l10n.statusLabel,
      child: Container(
        height: MamSize.statusStrip,
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border(top: BorderSide(color: c.line)),
        ),
        child: DefaultTextStyle.merge(
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Tooltip(
                message: l10n.statusLinkTip,
                child: cell(Row(children: [dot(linkTone), const SizedBox(width: 6), Text(linkLabel)])),
              ),
              cell(
                Text(
                  l10n.deploymentCloud.toUpperCase(),
                  style: mono.copyWith(color: c.fgMuted, fontWeight: FontWeight.w600, letterSpacing: 0.3),
                ),
              ),
              if (account.project?.name case final project? when project.isNotEmpty)
                Flexible(child: cell(Text(project), maxWidth: 224)),
              if (local) cell(Text(l10n.statusItems(total))),
              if (running > 0)
                cell(Row(children: [dot(c.cued), const SizedBox(width: 6), Text(l10n.statusRunning(running))])),
              if (status.text.isNotEmpty) Flexible(child: cell(Text(status.text, style: mono))),
              if (status.selection.isNotEmpty) cell(Text(status.selection, style: TextStyle(color: c.accent))),
              const Spacer(),
              if (active > 0 || failed > 0)
                _Link(
                  onTap: () => context.go('/cloud/uploads'),
                  child: cell(
                    start: true,
                    end: false,
                    Row(
                      children: [
                        if (active > 0) ...[
                          Container(
                            width: 64,
                            height: 6,
                            color: c.surface4,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: size == 0 ? 0 : (sent / size).clamp(0, 1),
                              heightFactor: 1,
                              child: ColoredBox(color: c.accent),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(l10n.statusUploadingCount(active), style: mono),
                        ],
                        if (active > 0 && failed > 0) const SizedBox(width: 6),
                        if (failed > 0) Text(l10n.statusFailedCount(failed), style: TextStyle(color: c.danger)),
                      ],
                    ),
                  ),
                ),
              cell(Text('v$appVersion', style: mono), start: true, end: false),
            ],
          ),
        ),
      ),
    );
  }
}

class _Link extends StatefulWidget {
  const _Link({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Link> createState() => _LinkState();
}

class _LinkState extends State<_Link> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: _hover ? context.mam.fg : null),
        child: widget.child,
      ),
    ),
  );
}
