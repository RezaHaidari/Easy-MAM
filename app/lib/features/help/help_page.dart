import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/json.dart';
import '../../shared/layout/app_frame.dart' show AppFrameState;
import '../../shared/layout/command_palette.dart' show showKeyboardShortcuts;
import '../../shared/layout/status_strip.dart' show appVersion;
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../legal/legal_page.dart';

/// The web's rem in the Modern skin (its `rem`-based spacing is drawn at 12.5 px).
const _rem = 12.5;

/// One release of the release notes (`assets/version/history.json`, oldest first in the file).
class Release {
  const Release({
    required this.version,
    required this.date,
    this.features = const [],
    this.improvements = const [],
    this.fixes = const [],
  });

  factory Release.fromJson(JsonMap j) {
    List<String> list(Object? v) => [for (final s in asJsonList(v)) '$s'];
    return Release(
      version: '${j['version'] ?? ''}',
      date: '${j['date'] ?? ''}',
      features: list(j['features']),
      improvements: list(j['improvements']),
      fixes: list(j['fixes']),
    );
  }

  final String version;
  final String date;
  final List<String> features;
  final List<String> improvements;
  final List<String> fixes;

  int get notes => features.length + improvements.length + fixes.length;
}

/// Releases whose version, date or any note contains every word of [q].
List<Release> filterReleases(List<Release> list, String q) {
  final words = q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return list;
  return list.where((r) {
    final text = [r.version, r.date, ...r.features, ...r.improvements, ...r.fixes].join(' ').toLowerCase();
    return words.every(text.contains);
  }).toList();
}

/// The release notes, newest first.
final releaseNotesProvider = FutureProvider<List<Release>>((ref) async {
  final data = jsonDecode(await rootBundle.loadString('assets/version/history.json'));
  return [for (final r in asJsonList(data)) Release.fromJson(asJsonMap(r))].reversed.toList();
});

/// Help (the web's `help-page.tsx`): which app and API you are on, where to find shortcuts and
/// settings, and the release notes with search.
class HelpPage extends ConsumerStatefulWidget {
  const HelpPage({super.key});

  @override
  ConsumerState<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends ConsumerState<HelpPage> {
  var _q = '';

  /// Releases opened or closed by hand (by version); the rest follow the default.
  final _toggled = <String, bool>{};

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final releases = ref.watch(releaseNotesProvider);
    final server = ref.watch(cloudClientProvider.select((client) => client.server));
    final mod = isApplePlatform ? '⌘K' : 'Ctrl+K';

    final about = _Card(
      icon: LucideIcons.info,
      title: l10n.pgHelpAbout,
      children: [
        PropertyList(
          labelWidth: 120,
          items: [
            (l10n.pgHelpAppVersion, Text(appVersion, style: MamType.mono(size: MamType.sm, color: c.fg))),
            (l10n.pgHelpDeployment, const Text('Easy MAM Cloud')),
            (l10n.pgHelpApi, Text(server, style: MamType.mono(size: MamType.sm, color: c.fg))),
          ],
        ),
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          child: const PolicyLinks(from: PolicySource.help),
        ),
      ],
    );
    final getAround = _Card(
      icon: LucideIcons.sparkles,
      title: l10n.pgHelpGetAround,
      children: [
        Text(
          l10n.pgHelpGetAroundBody,
          style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _KbdButton(
              label: l10n.pgHelpShortcuts,
              icon: LucideIcons.keyboard,
              keys: 'F1',
              onPressed: () => unawaited(showKeyboardShortcuts(context)),
            ),
            _KbdButton(
              label: l10n.pgHelpPalette,
              icon: LucideIcons.sparkles,
              keys: mod,
              onPressed: () => context.findAncestorStateOfType<AppFrameState>()?.openPalette(),
            ),
            MamButton(label: l10n.pgHelpSettings, icon: LucideIcons.settings, onPressed: () => context.go('/settings')),
          ],
        ),
      ],
    );

    final notes = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(MamRadius.card),
        border: Border.all(color: c.line),
      ),
      child: Semantics(
        label: l10n.pgHelpReleaseNotes,
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 0.75 * _rem, vertical: 0.375 * _rem),
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.scrollText, size: 14, color: c.fgFaint),
                      const SizedBox(width: 8),
                      Text(
                        l10n.pgHelpReleaseNotes,
                        style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                      ),
                    ],
                  ),
                  MamFilterInput(
                    placeholder: l10n.pgHelpSearchNotes,
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ],
              ),
            ),
            releases.when(
              loading: () => const SizedBox(height: 120, child: MamLoading()),
              error: (e, _) => MamErrorState(
                message: '$e',
                what: l10n.pgHelpNotesWhat,
                onRetry: () => ref.invalidate(releaseNotesProvider),
              ),
              data: (all) {
                final shown = filterReleases(all, _q);
                if (shown.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 32),
                    child: Text(
                      _q.isNotEmpty ? l10n.pgHelpNoMatch(_q) : l10n.pgHelpNoNotes,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, r) in shown.indexed)
                      _ReleaseView(
                        release: r,
                        first: i == 0,
                        open: _toggled[r.version] ?? (i == 0 || _q.isNotEmpty),
                        onToggle: (open) => setState(() => _toggled[r.version] = open),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );

    return ColoredBox(
      color: c.surface0,
      child: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700 + 2 * _rem),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _rem, vertical: 1.25 * _rem),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.lifeBuoy, size: 16, color: c.accent),
                      const SizedBox(width: 8),
                      Text(
                        l10n.navHelp,
                        style: TextStyle(fontSize: MamType.md, fontWeight: FontWeight.w600, color: c.fg),
                      ),
                    ],
                  ),
                  const SizedBox(height: _rem),
                  // The web's `md:grid-cols-2`: side by side from 768 px of window.
                  if (MediaQuery.sizeOf(context).width >= 768)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: about),
                          const SizedBox(width: _rem),
                          Expanded(child: getAround),
                        ],
                      ),
                    )
                  else ...[
                    about,
                    const SizedBox(height: _rem),
                    getAround,
                  ],
                  const SizedBox(height: _rem),
                  notes,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One release: a summary line that opens its notes (Features, Improvements, Fixes).
class _ReleaseView extends StatefulWidget {
  const _ReleaseView({required this.release, required this.first, required this.open, required this.onToggle});

  final Release release;
  final bool first;
  final bool open;
  final ValueChanged<bool> onToggle;

  @override
  State<_ReleaseView> createState() => _ReleaseViewState();
}

class _ReleaseViewState extends State<_ReleaseView> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final r = widget.release;
    final groups = [
      (LucideIcons.sparkles, l10n.pgHelpFeatures, r.features),
      (LucideIcons.wrench, l10n.pgHelpImprovements, r.improvements),
      (LucideIcons.bug, l10n.pgHelpFixes, r.fixes),
    ].where((g) => g.$3.isNotEmpty).toList();
    Widget group((IconData, String, List<String>) g) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(g.$1, size: 12, color: c.fgMuted),
            const SizedBox(width: 6),
            Text(g.$2, style: MamType.label(context)),
          ],
        ),
        const SizedBox(height: 6),
        for (final (i, n) in g.$3.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.check, size: 14, color: c.ready),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    n,
                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    return Container(
      decoration: BoxDecoration(
        border: widget.first ? null : Border(top: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: Semantics(
              button: true,
              expanded: widget.open,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onToggle(!widget.open),
                child: Container(
                  color: _hover ? c.surface3 : Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 0.75 * _rem, vertical: 0.5 * _rem),
                  child: Row(
                    children: [
                      Text(
                        r.version,
                        style: MamType.mono(size: MamType.sm, color: c.fg).copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (r.version == appVersion) ...[
                        const SizedBox(width: 8),
                        ToneBadge(l10n.pgHelpThisVersion, tone: Tone.ready),
                      ],
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          r.date,
                          style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                        ),
                      ),
                      Text(
                        l10n.pgHelpNNotes(r.notes),
                        style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (widget.open)
            Padding(
              padding: const EdgeInsets.fromLTRB(0.75 * _rem, 0.25 * _rem, 0.75 * _rem, 0.75 * _rem),
              child: MediaQuery.sizeOf(context).width >= 768
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (i, g) in groups.indexed) ...[
                          if (i > 0) const SizedBox(width: 12),
                          Expanded(child: group(g)),
                        ],
                        for (var i = groups.length; i < 3; i++) ...[const SizedBox(width: 12), const Spacer()],
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, g) in groups.indexed) ...[if (i > 0) const SizedBox(height: 12), group(g)],
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

/// A standard button with its keyboard shortcut after the label (the web's `<kbd>` inside).
class _KbdButton extends StatefulWidget {
  const _KbdButton({required this.label, required this.icon, required this.keys, required this.onPressed});

  final String label;
  final IconData icon;
  final String keys;
  final VoidCallback onPressed;

  @override
  State<_KbdButton> createState() => _KbdButtonState();
}

class _KbdButtonState extends State<_KbdButton> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final desktop = usesDesktopSizes;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Container(
            height: MamSize.buttonMd,
            padding: EdgeInsets.symmetric(horizontal: desktop ? 12 : 14),
            decoration: BoxDecoration(
              color: _hover ? c.controlHover : c.controlBg,
              borderRadius: BorderRadius.circular(MamRadius.button),
              boxShadow: c.controlEdge,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: MamSize.iconInButton, color: c.controlFg),
                SizedBox(width: desktop ? 5 : 6),
                Text(
                  widget.label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: c.controlFg,
                    fontSize: desktop ? 12 : MamType.base,
                    fontWeight: FontWeight.w500,
                    height: 1.1,
                  ),
                ),
                SizedBox(width: desktop ? 5 : 6),
                Text(widget.keys, style: MamType.mono(size: MamType.xs2, color: c.fgFaint)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The web's settings `Card`: a 28-px header strip with an icon, then the body.
class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.title, required this.children});
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(MamRadius.card),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 2.25 * _rem,
            padding: const EdgeInsets.symmetric(horizontal: 0.75 * _rem),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Icon(icon, size: 14, color: c.fgFaint),
                const SizedBox(width: 0.5 * _rem),
                Text(
                  title,
                  style: TextStyle(fontSize: MamType.sm, fontWeight: FontWeight.w600, color: c.fg),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(_rem),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 0.75 * _rem), w],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
