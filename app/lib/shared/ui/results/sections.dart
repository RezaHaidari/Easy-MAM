import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// A heading over a run of the (sorted) results, in every view (the web's `ViewSection`): one
/// per day on the timeline, one per media type when grouped.
class ViewSection {
  const ViewSection({required this.key, required this.start, required this.count, required this.label, this.detail});

  final String key;

  /// The index of the run's first item, and how many it has.
  final int start;
  final int count;
  final Widget label;

  /// Faint, after the label (how many, a total).
  final String? detail;

  int get end => start + count;
}

/// The heading row of a section (`SectionHeading`): 44 pt high, the label at the bottom.
class SectionHeading extends StatelessWidget {
  const SectionHeading({super.key, required this.section, this.pad = 16, this.background});

  final ViewSection section;
  final double pad;

  /// Behind the heading while it is pinned at the top.
  final Color? background;

  static const height = 44.0;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      height: height,
      color: background,
      alignment: AlignmentDirectional.bottomStart,
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          DefaultTextStyle.merge(
            style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
            child: section.label,
          ),
          if (section.detail != null) ...[
            const SizedBox(width: 8),
            Text(section.detail!, style: MamType.mono(size: MamType.xs, color: c.fgFaint)),
          ],
        ],
      ),
    );
  }
}

/// Keeps a section's heading at the top while its run scrolls under it (`PinnedHeading`).
class PinnedSectionHeader extends SliverPersistentHeaderDelegate {
  PinnedSectionHeader(this.section, {this.pad = 16, required this.background});

  final ViewSection section;
  final double pad;
  final Color background;

  @override
  double get minExtent => SectionHeading.height;
  @override
  double get maxExtent => SectionHeading.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      SectionHeading(section: section, pad: pad, background: background);

  @override
  bool shouldRebuild(PinnedSectionHeader old) =>
      old.section.key != section.key ||
      old.section.count != section.count ||
      old.section.detail != section.detail ||
      old.background != background;
}

/// The section at scroll offset [offset], given where each section starts ([tops], same order).
int sectionAt(List<double> tops, double offset) {
  var at = 0;
  for (var i = 0; i < tops.length; i++) {
    if (tops[i] <= offset + 1) at = i;
  }
  return at;
}
