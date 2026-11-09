import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../features/cloud/cloud_search.dart';
import '../../features/cloud/search/omnibox.dart';
import '../../features/search/search_controller.dart';
import '../../features/search/widgets/search_field.dart';
import 'navigation.dart';

/// The search field of the toolbar (the web top bar's omnibox): fully in the cloud it
/// searches the cloud on Enter; with the library of this device, as one types.
class ShellSearch extends ConsumerStatefulWidget {
  const ShellSearch({super.key, required this.focusNode});

  final FocusNode focusNode;

  @override
  ConsumerState<ShellSearch> createState() => ShellSearchState();
}

class ShellSearchState extends ConsumerState<ShellSearch> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: ref.read(librarySearchProvider).query);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _cloud => !ref.read(localLibraryProvider);

  void _typed(String q) {
    if (_cloud) {
      if (q.trim().isEmpty) unawaited(ref.read(cloudSearchProvider.notifier).run(text: ''));
      return;
    }
    ref.read(librarySearchProvider.notifier).type(q);
    final at = GoRouterState.of(context).uri.path;
    if (q.trim().isNotEmpty && at != '/search') context.go('/search');
  }

  /// Searches [q] (Enter in the field, a saved search from the palette).
  void submit(String q) {
    if (_text.text != q) _text.text = q;
    if (_cloud) {
      ref.read(librarySearchProvider.notifier).remember(q);
      unawaited(ref.read(cloudSearchProvider.notifier).run(text: q));
      if (GoRouterState.of(context).uri.path != '/search') context.go('/search');
      return;
    }
    final search = ref.read(librarySearchProvider.notifier)..remember(q);
    unawaited(search.search(q));
    if (GoRouterState.of(context).uri.path != '/search') context.go('/search');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Follow searches started elsewhere (a suggestion, a keyword on a video page).
    final local = ref.watch(localLibraryProvider);
    ref.listen(librarySearchProvider.select((s) => s.query), (_, q) {
      if (local && q != _text.text) _text.text = q;
    });
    ref.listen(cloudSearchProvider, (_, _) {
      final w = ref.read(cloudSearchProvider.notifier).words;
      if (!local && w != _text.text) _text.text = w;
    });
    // Fully in the cloud: the web's omnibox (it steps aside for the start page's large search
    // box).
    if (!local) {
      return Visibility(
        visible: !ref.watch(heroSearchShownProvider),
        maintainState: true,
        child: Omnibox(focusNode: widget.focusNode, height: isDesktopPlatform ? 30 : 36),
      );
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _text.clear();
          _typed('');
          widget.focusNode.unfocus();
        },
      },
      child: LibrarySearchField(
        controller: _text,
        focusNode: widget.focusNode,
        onChanged: _typed,
        onSubmitted: submit,
        height: isDesktopPlatform ? 30 : 36,
        typedFilters: local,
        hint: local ? null : l10n.cloudSearchHint,
      ),
    );
  }
}
