import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../domain/entities/app_settings.dart' show FileLayout;
import '../../shared/layout/breakpoints.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/file_layout.dart';
import '../../shared/widgets/page_header.dart';
import 'cloud_account.dart';
import 'cloud_favorites.dart';
import 'cloud_search_page.dart' show CloudAssetCard;
import 'widgets/cloud_sign_in_view.dart';

enum _FavoriteAction { open, remove }

/// The cloud files the user starred, newest first (as the web's Favorites).
class CloudFavoritesPage extends ConsumerWidget {
  const CloudFavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.mam;
    if (!ref.watch(cloudAccountProvider.select((s) => s.signedIn))) return const CloudSignInView();
    final favorites = ref.watch(cloudFavoritesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(title: l10n.navFavorites),
        Expanded(
          child: favorites.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.star, size: 32, color: c.fgFaint),
                      const SizedBox(height: Gap.md),
                      Text(l10n.cloudFavoritesEmpty, style: TextStyle(color: c.fgMuted)),
                    ],
                  ),
                )
              : LayoutBuilder(
                  builder: (context, box) {
                    final pad = context.gutter;
                    final grid = FileGridMetrics(
                      FileLayout.large,
                      box.maxWidth - 2 * pad,
                      compact: WindowSize.of(context).isCompact,
                    );
                    return GridView.builder(
                      padding: EdgeInsets.fromLTRB(pad, Gap.sm, pad, pad),
                      gridDelegate: grid.delegate,
                      itemCount: favorites.length,
                      itemBuilder: (context, i) {
                        final asset = favorites[i];
                        return ContextMenuRegion<_FavoriteAction>(
                          items: (context) => [
                            NativeMenuItem(
                              value: _FavoriteAction.open,
                              icon: Icons.open_in_new_rounded,
                              label: l10n.open,
                            ),
                            NativeMenuItem(
                              value: _FavoriteAction.remove,
                              icon: Icons.star_border_rounded,
                              label: l10n.removeFromFavorites,
                            ),
                          ],
                          onSelected: (a) => switch (a) {
                            _FavoriteAction.open => unawaited(context.push('/cloud/asset/${asset.id}', extra: asset)),
                            _FavoriteAction.remove => ref.read(cloudFavoritesProvider.notifier).set([asset], false),
                          },
                          child: CloudAssetCard(asset: asset),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
