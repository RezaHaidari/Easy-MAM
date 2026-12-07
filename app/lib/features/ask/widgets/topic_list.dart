import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/ui/ui.dart';
import '../ask_state.dart';
import '../logic/topics.dart';
import 'ask_kit.dart';

/// "just now", "5 min ago", "3 h ago", else the day ("2 Dec").
String topicAge(int at, {DateTime? now}) {
  final s = ((now ?? DateTime.now()).millisecondsSinceEpoch - at) / 1000;
  if (s < 60) return 'just now';
  if (s < 3600) return '${(s / 60).floor()} min ago';
  if (s < 86400) return '${(s / 3600).floor()} h ago';
  return DateFormat('d MMM').format(DateTime.fromMillisecondsSinceEpoch(at));
}

/// The topics of this project (the web's `TopicList`): 256 px open, a 48 px strip closed, hidden
/// on phones. New topic, a search over titles and messages, and each topic with its age.
class TopicList extends ConsumerStatefulWidget {
  const TopicList({
    super.key,
    required this.topics,
    required this.active,
    required this.blank,
    required this.onOpen,
    this.inSheet = false,
  });

  final List<AskTopic> topics;
  final String? active;

  /// A new topic is open already (nothing asked yet).
  final bool blank;
  final ValueChanged<String?> onOpen;
  final bool inSheet;

  @override
  ConsumerState<TopicList> createState() => _TopicListState();
}

class _TopicListState extends ConsumerState<TopicList> {
  final _find = TextEditingController();

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final shown = widget.inSheet || ref.watch(askTopicsOpenProvider);
    void show(bool open) => ref.read(askTopicsOpenProvider.notifier).set(open);
    final border = Border(right: BorderSide(color: c.line));
    if (!shown) {
      return Semantics(
        label: l10n.askTopics,
        container: true,
        child: Container(
          width: tw(48),
          padding: EdgeInsets.only(top: tw(12)),
          decoration: BoxDecoration(color: c.surface1, border: border),
          child: Column(
            children: [
              AskButton(
                icon: LucideIcons.panelLeftOpen,
                variant: AskVariant.ghost,
                height: tw(32),
                tooltip: l10n.askShowTopics,
                onPressed: () => show(true),
              ),
              SizedBox(height: tw(4)),
              AskButton(
                icon: LucideIcons.plus,
                variant: AskVariant.ghost,
                height: tw(32),
                tooltip: widget.blank ? l10n.askNewTopicAlready : l10n.askNewTopic,
                semanticLabel: l10n.askNewTopic,
                onPressed: widget.blank ? null : () => widget.onOpen(null),
              ),
            ],
          ),
        ),
      );
    }
    final needle = _find.text.trim().toLowerCase();
    final listed = needle.isEmpty
        ? widget.topics
        : [
            for (final x in widget.topics)
              if (x.title.toLowerCase().contains(needle) || x.turns.any((u) => u.prompt.toLowerCase().contains(needle)))
                x,
          ];
    return Semantics(
      label: l10n.askTopics,
      container: true,
      child: Container(
        width: tw(256),
        decoration: BoxDecoration(color: c.surface1, border: border),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.inSheet)
              Padding(
                padding: EdgeInsets.fromLTRB(tw(12), tw(16), tw(8), tw(12)),
                child: Row(
                  children: [
                    Icon(LucideIcons.sparkles, size: tw(16), color: c.accent),
                    SizedBox(width: tw(8)),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.findTab,
                          style: askText(MamType.md, weight: FontWeight.w600, color: c.fg),
                        ),
                      ),
                    ),
                    AskButton(
                      icon: LucideIcons.panelLeftClose,
                      variant: AskVariant.ghost,
                      height: tw(28),
                      tooltip: l10n.askHideTopics,
                      onPressed: () => show(false),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(tw(8), 0, tw(8), tw(8)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AskButton(
                    icon: LucideIcons.plus,
                    label: l10n.askNewTopic,
                    expand: true,
                    alignStart: true,
                    active: widget.blank,
                    tooltip: widget.blank ? l10n.askNewTopicAlready : null,
                    onPressed: widget.blank ? null : () => widget.onOpen(null),
                  ),
                  if (widget.topics.isNotEmpty) ...[
                    SizedBox(height: tw(8)),
                    _TopicSearch(controller: _find, onChanged: () => setState(() {})),
                  ],
                ],
              ),
            ),
            Expanded(
              child: widget.topics.isEmpty
                  ? Padding(
                      padding: EdgeInsets.fromLTRB(tw(18), tw(8), tw(18), tw(8)),
                      child: Text(l10n.askNoTopicsYet, style: askText(MamType.xs, color: c.fgFaint)),
                    )
                  : listed.isEmpty
                  ? Padding(
                      padding: EdgeInsets.fromLTRB(tw(16), tw(12), tw(16), tw(12)),
                      child: Text(l10n.askNoTopicMentions, style: askText(MamType.xs, color: c.fgFaint)),
                    )
                  : ListView(
                      padding: EdgeInsets.fromLTRB(tw(8), 0, tw(8), tw(12)),
                      children: [
                        for (final x in listed)
                          Padding(
                            padding: EdgeInsets.only(bottom: tw(2)),
                            child: _TopicRow(
                              topic: x,
                              active: x.id == widget.active,
                              onOpen: () => widget.onOpen(x.id),
                              onDelete: () {
                                ref.read(askTopicsProvider.notifier).remove(x.id);
                                if (x.id == widget.active) widget.onOpen(null);
                              },
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The topics' search box (`h-7 rounded-sm border bg-surface-0 px-2`, a 14 px search icon).
class _TopicSearch extends StatefulWidget {
  const _TopicSearch({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  State<_TopicSearch> createState() => _TopicSearchState();
}

class _TopicSearchState extends State<_TopicSearch> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    return Container(
      height: tw(28),
      padding: EdgeInsets.symmetric(horizontal: tw(8)),
      decoration: BoxDecoration(
        color: c.surface0,
        borderRadius: BorderRadius.circular(MamRadius.field + 2),
        border: Border.all(color: _focus.hasFocus ? c.accent : c.line),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.search, size: tw(14), color: c.fgFaint),
          SizedBox(width: tw(6)),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              onChanged: (_) => widget.onChanged(),
              style: askText(MamType.sm, color: c.fg, height: 1.2),
              cursorHeight: 14,
              decoration: InputDecoration(
                isDense: true,
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: l10n.askSearchTopics,
                hintStyle: askText(MamType.sm, color: c.fgFaint, height: 1.2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A topic: its title (a wand when it is shown in Work) and age; Delete on hover.
class _TopicRow extends StatelessWidget {
  const _TopicRow({required this.topic, required this.active, required this.onOpen, required this.onDelete});

  final AskTopic topic;
  final bool active;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final title = topic.title.isEmpty ? l10n.askNewTopic : topic.title;
    return Semantics(
      button: true,
      selected: active,
      label: title,
      child: Hover(
        onTap: onOpen,
        builder: (context, hover) => Container(
          padding: EdgeInsets.fromLTRB(tw(10), tw(6), tw(6), tw(6)),
          decoration: BoxDecoration(
            color: active ? c.surfaceSel : (hover ? c.surface4 : null),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (topic.mode == AskMode.work) ...[
                          Tooltip(
                            message: l10n.workTab,
                            child: Icon(LucideIcons.wand2, size: tw(12), color: c.accent, semanticLabel: l10n.workTab),
                          ),
                          SizedBox(width: tw(6)),
                        ],
                        Expanded(
                          child: ExcludeSemantics(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: askText(MamType.sm, color: c.fg),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(topicAge(topic.updatedAt), style: askText(MamType.xs2, color: c.fgFaint)),
                  ],
                ),
              ),
              SizedBox(
                width: tw(24),
                height: tw(24),
                child: hover
                    ? AskButton(
                        icon: LucideIcons.trash2,
                        variant: AskVariant.ghost,
                        height: tw(24),
                        iconSize: tw(14),
                        radius: 6,
                        hoverForeground: c.danger,
                        foreground: c.fgFaint,
                        semanticLabel: l10n.askDeleteTopic(topic.title),
                        onPressed: onDelete,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
