import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/ui/strings.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/results/results_view.dart';
import '../../shared/ui/ui.dart';
import '../../shared/widgets/page_header.dart';
import 'cloud_account.dart';
import 'cloud_favorites.dart';
import 'cloud_results.dart';
import 'widgets/cloud_sign_in_view.dart';

/// The cloud files the user starred, newest first, in the shared results view.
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
          child: ResultsView<CloudAsset>(
            page: 'favorites',
            items: favorites,
            asset: (a) => cloudResult(a, favorite: true),
            actions: CloudResultActions(context, ref),
            media: CloudResultMedia(ref),
            ranked: false,
            empty: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.star, size: 32, color: c.fgFaint),
                  const SizedBox(height: 12),
                  Text(
                    tr.libNoFavoritesYet,
                    style: TextStyle(fontSize: MamType.base, fontWeight: FontWeight.w600, color: c.fg),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.cloudFavoritesEmpty,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
