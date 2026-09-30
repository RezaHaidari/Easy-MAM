import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/layout/breakpoints.dart';
import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../domain/entities/activity.dart';
import '../activity_text.dart';
import 'log_line.dart';

/// Every line the engine logged, newest at the bottom, with search and level filters.
class EngineLogView extends StatefulWidget {
  const EngineLogView({super.key, required this.entries, required this.onClear});

  final List<ActivityEntry> entries;
  final VoidCallback onClear;

  @override
  State<EngineLogView> createState() => _EngineLogViewState();
}

class _EngineLogViewState extends State<EngineLogView> {
  final _scroll = ScrollController();
  var _query = '';
  var _problemsOnly = false;
  var _follow = true;

  @override
  void didUpdateWidget(EngineLogView old) {
    super.didUpdateWidget(old);
    if (_follow && widget.entries.length != old.entries.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final q = _query.toLowerCase();
    final shown = widget.entries.where((e) {
      if (_problemsOnly && e.level.index < LogLevel.warn.index) return false;
      return q.isEmpty || e.message.toLowerCase().contains(q);
    }).toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(context.gutter, 0, context.gutter, Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Gap.md,
            runSpacing: Gap.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  decoration: InputDecoration(
                    hintText: l10n.activityEngineLogSearch,
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              FilterChip(
                label: Text(l10n.activityLevelProblems),
                selected: _problemsOnly,
                onSelected: (v) => setState(() => _problemsOnly = v),
              ),
              FilterChip(
                label: Text(l10n.activityFollow),
                selected: _follow,
                onSelected: (v) => setState(() => _follow = v),
              ),
              TextButton.icon(
                onPressed: shown.isEmpty
                    ? null
                    : () {
                        Clipboard.setData(ClipboardData(text: logText(shown)));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.activityLogCopied), duration: const Duration(seconds: 2)),
                        );
                      },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(l10n.activityCopyLog),
              ),
              TextButton(onPressed: widget.entries.isEmpty ? null : widget.onClear, child: Text(l10n.activityClear)),
              Text(
                l10n.activityLines(shown.length),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: shown.isEmpty
                  ? Center(
                      child: Text(
                        widget.entries.isEmpty ? l10n.activityEngineLogEmpty : l10n.activityNoLogLines,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    )
                  : NotificationListener<UserScrollNotification>(
                      // Scrolling up to read stops following new lines.
                      onNotification: (n) {
                        if (_follow && n.metrics.extentAfter > 40) setState(() => _follow = false);
                        return false;
                      },
                      child: ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                        itemCount: shown.length,
                        itemBuilder: (context, i) => LogLine(entry: shown[i]),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
