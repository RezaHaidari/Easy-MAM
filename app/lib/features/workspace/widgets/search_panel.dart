import 'package:emai_engine/emai_engine.dart' show SegmentResult, SegmentStatus;
import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../domain/entities/search_label.dart';
import '../../../shared/widgets/native_menu.dart';

/// Search field with the Fast/Accurate switch.
class SearchBox extends StatefulWidget {
  const SearchBox({
    super.key,
    required this.onSearch,
    required this.mode,
    required this.onModeChanged,
    required this.accurateAvailable,
    this.focusNode,
    this.enabled = true,
  });

  final void Function(String query) onSearch;
  final SearchMode mode;
  final ValueChanged<SearchMode> onModeChanged;
  final bool accurateAvailable;
  final FocusNode? focusNode;
  final bool enabled;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    widget.onSearch(q);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          focusNode: widget.focusNode,
          enabled: widget.enabled,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: l10n.searchHint,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: ValueListenableBuilder(
              valueListenable: _controller,
              builder: (context, value, _) => IconButton(
                tooltip: l10n.search,
                icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                onPressed: value.text.trim().isEmpty ? null : _submit,
              ),
            ),
          ),
        ),
        const SizedBox(height: Gap.sm),
        SegmentedButton<SearchMode>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: SearchMode.fast,
              icon: const Icon(Icons.bolt_rounded, size: 16),
              label: Text(l10n.modeFast),
              tooltip: l10n.modeFastTooltip,
            ),
            ButtonSegment(
              value: SearchMode.accurate,
              icon: const Icon(Icons.verified_outlined, size: 16),
              label: Text(l10n.modeAccurate),
              tooltip: widget.accurateAvailable ? l10n.modeAccurateTooltip : l10n.modeAccurateUnavailable,
              enabled: widget.accurateAvailable,
            ),
          ],
          selected: {widget.accurateAvailable ? widget.mode : SearchMode.fast},
          onSelectionChanged: (s) => widget.onModeChanged(s.first),
        ),
      ],
    );
  }
}

/// Example queries shown before the first search.
class SearchSuggestions extends StatelessWidget {
  const SearchSuggestions({super.key, required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final examples = [l10n.example1, l10n.example2, l10n.example3, l10n.example4, l10n.example5];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.noSearchesTitle, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            l10n.noSearchesBody,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: Gap.md),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in examples)
                ActionChip(
                  label: Text(e, style: const TextStyle(fontSize: 12.5)),
                  onPressed: () => onPick(e),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

enum LabelAction { rerunFast, rerunAccurate, toggleVisible, cancel, remove }

class LabelTile extends StatelessWidget {
  const LabelTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onAction,
  });

  final SearchLabel label;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<LabelAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = LabelPalette.of(label.colorIndex);
    final count = label.visibleSegments().length;
    final Widget status = switch (label.status) {
      LabelStatus.searching || LabelStatus.verifying => SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          value: label.status == LabelStatus.verifying ? label.progress : null,
        ),
      ),
      LabelStatus.failed => Tooltip(
        message: label.error ?? '',
        child: Icon(Icons.error_outline, size: 18, color: scheme.error),
      ),
      LabelStatus.cancelled => Tooltip(
        message: l10n.cancelled,
        child: Icon(Icons.stop_circle_outlined, size: 18, color: scheme.onSurfaceVariant),
      ),
      LabelStatus.done => Text('$count', style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
    };
    final subtitle = switch (label.status) {
      LabelStatus.searching => l10n.labelSearching,
      LabelStatus.verifying => l10n.labelVerifying(formatPercent(label.progress ?? 0)),
      LabelStatus.failed => label.error == 'not_indexed' ? l10n.labelNeedsIndex : l10n.labelFailed,
      LabelStatus.cancelled => l10n.cancelled,
      LabelStatus.done =>
        '${label.mode == SearchMode.accurate ? l10n.modeAccurate : l10n.modeFast} · ${l10n.momentsCount(count)}',
    };
    return Material(
      color: selected ? scheme.primary.withValues(alpha: 0.08) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: label.visible ? color : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label.query,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              status,
              PopupMenuButton<LabelAction>(
                tooltip: l10n.moreActions,
                iconSize: 18,
                icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant, size: 18),
                onSelected: onAction,
                itemBuilder: (context) => [
                  if (label.isRunning)
                    NativeMenuItem(value: LabelAction.cancel, icon: Icons.stop_circle_outlined, label: l10n.cancel),
                  NativeMenuItem(value: LabelAction.rerunFast, label: l10n.rerunFast),
                  NativeMenuItem(value: LabelAction.rerunAccurate, label: l10n.rerunAccurate),
                  NativeMenuItem(
                    value: LabelAction.toggleVisible,
                    label: label.visible ? l10n.hideOnTimeline : l10n.showOnTimeline,
                  ),
                  NativeMenuItem(
                    value: LabelAction.remove,
                    icon: Icons.delete_outline_rounded,
                    destructive: true,
                    label: l10n.delete,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SegmentTile extends StatelessWidget {
  const SegmentTile({
    super.key,
    required this.segment,
    required this.color,
    required this.selected,
    required this.feedback,
    required this.onTap,
    required this.onFeedback,
  });

  final SegmentResult segment;
  final Color color;
  final bool selected;
  final bool? feedback;
  final VoidCallback onTap;
  final ValueChanged<bool> onFeedback;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = segment;
    final rejected = s.status == SegmentStatus.rejected;
    final statusIcon = switch (s.status) {
      SegmentStatus.verified => Tooltip(
        message: l10n.segmentVerified,
        child: const Icon(Icons.verified_rounded, size: 15, color: Color(0xFF10B981)),
      ),
      SegmentStatus.rejected => Tooltip(
        message: l10n.segmentRejected,
        child: Icon(Icons.block_rounded, size: 15, color: scheme.onSurfaceVariant),
      ),
      SegmentStatus.candidate => Tooltip(
        message: l10n.segmentCandidate,
        child: Icon(Icons.radio_button_unchecked, size: 13, color: color),
      ),
    };
    return Material(
      color: selected ? scheme.primary.withValues(alpha: 0.08) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: statusIcon),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${formatClock(s.start)} – ${formatClock(s.end)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            decoration: rejected ? TextDecoration.lineThrough : null,
                            color: rejected ? scheme.onSurfaceVariant : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ConfidenceBar(value: s.displayConfidence, color: rejected ? scheme.outline : color),
                        ),
                      ],
                    ),
                    if (s.caption != null && s.caption!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          s.caption!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
              _FeedbackButton(
                icon: Icons.thumb_up_alt_outlined,
                activeIcon: Icons.thumb_up_alt_rounded,
                active: feedback == true,
                tooltip: l10n.markCorrect,
                onPressed: () => onFeedback(true),
              ),
              _FeedbackButton(
                icon: Icons.thumb_down_alt_outlined,
                activeIcon: Icons.thumb_down_alt_rounded,
                active: feedback == false,
                tooltip: l10n.markWrong,
                onPressed: () => onFeedback(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedbackButton extends StatelessWidget {
  const _FeedbackButton({
    required this.icon,
    required this.activeIcon,
    required this.active,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final IconData activeIcon;
  final bool active;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 16,
      onPressed: onPressed,
      icon: Icon(
        active ? activeIcon : icon,
        color: active ? scheme.primary : scheme.onSurfaceVariant.withValues(alpha: 0.7),
      ),
    );
  }
}

class _ConfidenceBar extends StatelessWidget {
  const _ConfidenceBar({required this.value, required this.color});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: context.l10n.confidence(formatPercent(value)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: value.clamp(0, 1).toDouble(),
          minHeight: 4,
          color: color,
          backgroundColor: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}
