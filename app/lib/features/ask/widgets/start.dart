import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../shared/layout/compact_panel.dart';
import '../../../shared/ui/ui.dart';
import '../find_tabs.dart';
import 'ask_kit.dart';
import 'person_avatar.dart';

/// The first person face recognition knows, for the Find example ("Elif Yılmaz in an HD 16:9 video").
typedef StartPerson = ({int id, String name, int? thumbnailFaceId});

/// A new topic (`components/ask/start.tsx`): one question, the message box in the middle of the
/// page and a few quiet examples under it. Find examples search at once; Work examples are put in
/// the box to finish ([onDraft]), since an action needs its own words (a tag, a folder).
class AskStart extends StatelessWidget {
  const AskStart({
    super.key,
    required this.mode,
    required this.composer,
    required this.onPick,
    required this.onDraft,
    this.person,
  });

  final FindMode mode;
  final Widget composer;
  final ValueChanged<String> onPick;
  final ValueChanged<String> onDraft;
  final StartPerson? person;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final work = mode == FindMode.work;
    final p = person;
    final examples = <({Widget icon, String label, String text, bool draft})>[
      if (work) ...[
        (icon: const Icon(LucideIcons.tag), label: l10n.askStartTagLabel, text: l10n.askStartTagText, draft: true),
        (icon: const Icon(LucideIcons.scissors), label: l10n.askStartCutLabel, text: l10n.askStartCutText, draft: true),
        (
          icon: const Icon(LucideIcons.folderInput),
          label: l10n.askStartMoveLabel,
          text: l10n.askStartMoveText,
          draft: true,
        ),
        (
          icon: const Icon(LucideIcons.fileText),
          label: l10n.askStartSummaryLabel,
          text: l10n.askStartSummaryText,
          draft: true,
        ),
      ] else ...[
        if (p != null)
          (
            icon: PersonAvatar(id: p.id, name: p.name, thumbnailFaceId: p.thumbnailFaceId, size: 16),
            label: l10n.askStartPerson(p.name),
            text: l10n.askStartPerson(p.name),
            draft: false,
          )
        else
          (icon: const Icon(LucideIcons.smile), label: l10n.askStartSmiling, text: l10n.askStartSmiling, draft: false),
        (icon: const Icon(LucideIcons.film), label: l10n.askStartDrone, text: l10n.askStartDrone, draft: false),
        (
          icon: const Icon(LucideIcons.messageSquare),
          label: l10n.askStartElection,
          text: l10n.askStartElection,
          draft: false,
        ),
        (
          icon: const Icon(LucideIcons.scanLine),
          label: l10n.askStartBreaking,
          text: l10n.askStartBreaking,
          draft: false,
        ),
      ],
    ];
    final phone = !usesDesktopSizes;
    final panel = CompactPanelHost.active(context);
    return LayoutBuilder(
      builder: (context, box) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight.isFinite ? box.maxHeight : 0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              // pb-[12vh]: the group sits a little above the middle.
              padding: EdgeInsets.only(bottom: panel ? 0 : MediaQuery.sizeOf(context).height * 0.12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      work ? l10n.workStartTitle : l10n.findStartTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: panel ? 22 : 28,
                        height: 1.25,
                        fontWeight: FontWeight.w400,
                        letterSpacing: -0.025 * 28,
                        color: c.fg,
                      ),
                    ),
                  ),
                  SizedBox(height: panel ? 14 : tw(28)),
                  composer,
                  SizedBox(height: panel ? 10 : tw(20)),
                  Semantics(
                    label: l10n.askExamples,
                    container: true,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: tw(12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final e in examples)
                            _Example(
                              icon: e.icon,
                              label: e.label,
                              big: phone,
                              onTap: () => e.draft ? onDraft(e.text) : onPick(e.text),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An example row (`h-10 rounded-lg px-2 text-[15px] text-muted hover:bg-surface-3`).
class _Example extends StatelessWidget {
  const _Example({required this.icon, required this.label, required this.onTap, this.big = false});

  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Semantics(
      button: true,
      label: label,
      child: Hover(
        onTap: onTap,
        builder: (context, hover) => Container(
          height: tw(40),
          padding: EdgeInsets.symmetric(horizontal: tw(8)),
          decoration: BoxDecoration(color: hover ? c.surface3 : null, borderRadius: BorderRadius.circular(tw(8))),
          child: Row(
            children: [
              IconTheme(
                data: IconThemeData(size: tw(16), color: c.fgFaint),
                child: icon,
              ),
              SizedBox(width: tw(12)),
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: askText(15, color: hover ? c.fg : c.fgMuted, height: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
