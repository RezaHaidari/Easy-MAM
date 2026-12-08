import 'package:flutter/material.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/metadata_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/ui/results/result_asset.dart';
import '../../../shared/ui/results/type_groups.dart';
import '../../../shared/ui/ui.dart';

/// The media types of a metadata group in words and pills (the web's `components/metadata/
/// scope-ui.tsx` and the labels of `lib/metadata-scope.ts`).

/// "Video", "Photos" … (the type groups' labels).
String scopeLabel(AppLocalizations l, MediaScope s) => typeGroups[s.index].label(l);

/// "videos", "photos" … for sentences.
String scopeNoun(AppLocalizations l, MediaScope s) => switch (s) {
  MediaScope.video => l.msNounVideo,
  MediaScope.image => l.msNounImage,
  MediaScope.audio => l.msNounAudio,
  MediaScope.document => l.msNounDocument,
  MediaScope.graphics => l.msNounGraphics,
  MediaScope.caption => l.msNounCaption,
  MediaScope.file => l.msNounFile,
};

/// "Video · Audio", or "All media" when it is for every type.
String scopeText(AppLocalizations l, List<MediaScope>? types) =>
    types == null ? l.msAllMedia : types.map((s) => scopeLabel(l, s)).join(' · ');

/// "videos, audio files" for sentences.
String scopeNouns(AppLocalizations l, Iterable<MediaScope> types) => types.map((s) => scopeNoun(l, s)).join(', ');

/// The icon and colour of a scope (its first type's).
({IconData icon, Color Function(MamColors) color}) _meta(MediaScope s) {
  final m = kindMeta(resultKindOf(s.types.first));
  return (icon: m.icon, color: m.color);
}

/// The media types a metadata group is for, as small icon pills ("All media" when unset).
class ScopePills extends StatelessWidget {
  const ScopePills({super.key, required this.types});

  final List<MediaScope>? types;

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final types = this.types;
    if (types == null) return Text(l10n.msAllMedia, style: TextStyle(fontSize: MamType.xs2, color: c.fgFaint));
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final s in types)
          Container(
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(4)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_meta(s).icon, size: 12, color: _meta(s).color(c)),
                const SizedBox(width: 4),
                Text(scopeLabel(l10n, s), style: TextStyle(fontSize: MamType.xs2, color: c.fgMuted)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Which media types a group is for: a tile per type, plus "All media types". Unticking the
/// last type goes back to all of them (a group for no asset would only hide data).
class ScopePicker extends StatelessWidget {
  const ScopePicker({super.key, required this.value, required this.onChanged, this.disabled = false});

  final List<MediaScope>? value;
  final ValueChanged<List<MediaScope>?> onChanged;
  final bool disabled;

  void _toggle(MediaScope s) {
    final set = {...?value};
    set.contains(s) ? set.remove(s) : set.add(s);
    onChanged(
      set.isEmpty || set.length == MediaScope.values.length
          ? null
          : [
              for (final x in MediaScope.values)
                if (set.contains(x)) x,
            ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final l10n = context.l10n;
    final all = value == null;
    Widget tile({required bool on, required String label, required VoidCallback onTap, MediaScope? scope}) => Semantics(
      checked: on,
      enabled: !disabled,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : onTap,
        child: Opacity(
          opacity: disabled ? 0.5 : 1,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: on ? c.surface3 : null,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: on ? c.lineStrong : c.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: on ? c.accent : null,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: on ? c.accent : c.lineStrong),
                  ),
                  child: on ? const Icon(LucideIcons.check, size: 10, color: Colors.white) : null,
                ),
                const SizedBox(width: 8),
                if (scope != null) ...[
                  Icon(_meta(scope).icon, size: 14, color: _meta(scope).color(c)),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: MamType.sm, color: c.fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      label: l10n.msUsedFor,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 6) / 2;
          return Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              SizedBox(
                width: box.maxWidth,
                child: tile(on: all, label: l10n.msAllMediaTypes, onTap: () => onChanged(null)),
              ),
              for (final s in MediaScope.values)
                SizedBox(
                  width: w,
                  child: tile(
                    on: !all && value!.contains(s),
                    label: scopeLabel(l10n, s),
                    scope: s,
                    onTap: () => _toggle(s),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
