import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../data/cloud/cloud_api_features.dart';
import '../../../data/cloud/cloud_client.dart';
import '../../../data/cloud/cloud_models.dart';
import '../../../shared/ui/ui.dart';
import '../../cloud/cloud_account.dart';

/// Easy MAM Cloud in EMS Store (plans, upgrades, the subscription).
final storeUrl = Uri.parse('https://store.easymediasuite.com/products/easy-mam-cloud');

enum LicenseKind { active, expiring, expired, inactive, invalid, suspended, revoked, unknown }

/// Where the project's license stands (the web's `getLicenseStatus`).
class LicenseStatus {
  const LicenseStatus(this.kind, {required this.trial, required this.tone, this.daysLeft});

  final LicenseKind kind;
  final bool trial;

  /// danger, warn or neutral.
  final Tone tone;
  final int? daysLeft;

  bool get restricted => const {
    LicenseKind.invalid,
    LicenseKind.suspended,
    LicenseKind.revoked,
    LicenseKind.inactive,
    LicenseKind.expired,
  }.contains(kind);

  static const warningDays = 7;

  factory LicenseStatus.of(CloudLicense? license, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final raw = (license?.status ?? '').trim().toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
    final expires = license?.expiresAt;
    final trial =
        raw == 'defaulttrial' || raw == 'trial' || (license != null && license.licenseId == null && expires != null);
    LicenseStatus result(LicenseKind kind, Tone tone, {int? days}) =>
        LicenseStatus(kind, trial: trial, tone: tone, daysLeft: days);
    if (raw == 'invalid') return result(LicenseKind.invalid, Tone.danger);
    if (raw == 'suspended') return result(LicenseKind.suspended, Tone.danger);
    if (raw == 'revoked') return result(LicenseKind.revoked, Tone.danger);
    if (const ['inactive', 'disabled', 'none', 'unlicensed', 'missing', 'notlicensed'].contains(raw)) {
      return result(LicenseKind.inactive, Tone.warn);
    }
    if (raw == 'expired' || (expires != null && !expires.isAfter(at))) return result(LicenseKind.expired, Tone.danger);
    if (license == null ||
        !const ['valid', 'active', 'defaulttrial', 'trial'].contains(raw) ||
        (trial && expires == null)) {
      return result(LicenseKind.unknown, Tone.warn);
    }
    final days = expires == null ? null : (expires.difference(at).inMinutes / 1440).ceil();
    if (days != null && days <= warningDays) return result(LicenseKind.expiring, Tone.warn, days: days);
    return result(LicenseKind.active, Tone.neutral, days: days);
  }

  String label(BuildContext context) {
    final l10n = context.l10n;
    return switch (kind) {
      LicenseKind.invalid => l10n.pgLicInvalid,
      LicenseKind.suspended => l10n.pgLicSuspended,
      LicenseKind.revoked => l10n.pgLicRevoked,
      LicenseKind.inactive => l10n.pgLicInactive,
      LicenseKind.expired => l10n.pgLicExpired,
      LicenseKind.unknown => l10n.pgLicUnknown,
      LicenseKind.expiring => l10n.pgLicExpiring,
      LicenseKind.active => l10n.pgLicActive,
    };
  }

  String summary(BuildContext context) {
    final l10n = context.l10n;
    return switch (kind) {
      LicenseKind.invalid => l10n.pgLicInvalidSummary,
      LicenseKind.suspended => l10n.pgLicSuspendedSummary,
      LicenseKind.revoked => l10n.pgLicRevokedSummary,
      LicenseKind.inactive => l10n.pgLicInactiveSummary,
      LicenseKind.expired => trial ? l10n.pgLicTrialEnded : l10n.pgLicExpiredSummary,
      LicenseKind.unknown => l10n.pgLicUnknownSummary,
      LicenseKind.expiring => () {
        final when = daysLeft == 1 ? l10n.pgLicLessThanDay : l10n.pgLicInDays(daysLeft ?? 0);
        return trial ? l10n.pgLicTrialEndsIn(when) : l10n.pgLicExpiresIn(when);
      }(),
      LicenseKind.active => trial ? l10n.pgLicTrialActive : l10n.pgLicActiveSummary,
    };
  }

  /// What to do next, for the owner or for everyone else (the web's `licenseGuidance`).
  String guidance(BuildContext context, {required bool owner}) {
    final l10n = context.l10n;
    if (!owner) return kind == LicenseKind.active ? l10n.pgLicGuideOwnerActive : l10n.pgLicGuideContactOwner;
    return switch (kind) {
      LicenseKind.expired ||
      LicenseKind.expiring ||
      LicenseKind.inactive => trial ? l10n.pgLicGuidePurchase : l10n.pgLicGuideRenew,
      LicenseKind.invalid || LicenseKind.unknown => l10n.pgLicGuideSync,
      LicenseKind.suspended || LicenseKind.revoked => l10n.pgLicGuideReview,
      LicenseKind.active => l10n.pgLicGuideAfter,
    };
  }

  /// The colour of the plan (the web's `planTone`).
  Tone get planTone => tone == Tone.danger
      ? Tone.danger
      : tone == Tone.warn
      ? Tone.warn
      : (trial ? Tone.info : Tone.ready);
}

/// Settings → Plan & billing (the web's `LicensePage`): the plan at a glance, storage and
/// seats, the license details, and (for the owner) renewal and synchronisation.
class LicenseSection extends ConsumerStatefulWidget {
  const LicenseSection({super.key});

  @override
  ConsumerState<LicenseSection> createState() => _LicenseSectionState();
}

class _LicenseSectionState extends ConsumerState<LicenseSection> {
  CloudLicense? _license;
  ProjectQuota? _quota;
  String? _error;
  String? _quotaError;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = ref.read(cloudApiProvider);
    try {
      final license = await api.license();
      if (mounted) {
        setState(() {
          _license = license;
          _error = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    try {
      final quota = await api.quota();
      if (mounted) {
        setState(() {
          _quota = quota;
          _quotaError = null;
        });
      }
    } on CloudException catch (e) {
      if (mounted) setState(() => _quotaError = e.message);
    }
  }

  Future<void> _change(Future<void> Function() action, String done) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      await _load();
      await ref.read(cloudAccountProvider.notifier).refreshDetails();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${l10n.pgLicUpdateFailed}: ${e.message}')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final license = _license;
    if (license == null) {
      return _error != null
          ? MamErrorState(message: _error!, what: l10n.pgLicWhat, onRetry: () => unawaited(_load()))
          : SizedBox(height: 200, child: MamLoading(label: l10n.pgLicLoading));
    }
    final account = ref.watch(cloudAccountProvider);
    final owner = account.project?.role == 'Owner';
    final status = LicenseStatus.of(license);
    final tone = status.planTone;
    final toneColor = switch (tone) {
      Tone.danger => c.danger,
      Tone.warn => c.warn,
      Tone.ready => c.ready,
      _ => c.fg,
    };
    final planName = account.plan?.name ?? (status.trial ? l10n.pgLicFreeTrial : l10n.pgLicProjectLicense);
    final daysLeft = license.expiresAt == null
        ? null
        : (license.expiresAt!.difference(DateTime.now()).inMinutes / 1440).ceil().clamp(0, 1 << 31);
    final upgrade = status.trial || status.restricted || status.kind == LicenseKind.expiring;

    final hero = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: tone == Tone.danger ? c.danger : (tone == Tone.warn ? c.warn : c.accent)),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: c.surface3,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.line),
                  ),
                  child: Icon(
                    status.restricted
                        ? LucideIcons.alertCircle
                        : (status.trial || status.kind == LicenseKind.expiring
                              ? LucideIcons.hourglass
                              : LucideIcons.badgeCheck),
                    size: 24,
                    color: toneColor,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.pgLicCurrentPlan, style: MamType.label(context)),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            planName,
                            style: TextStyle(fontSize: MamType.xl, fontWeight: FontWeight.w600, color: c.fg),
                          ),
                          ToneBadge(
                            status.kind == LicenseKind.active ? l10n.pgLicActive : status.label(context),
                            tone: tone,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        status.kind == LicenseKind.active
                            ? status.summary(context)
                            : '${status.summary(context)} ${status.guidance(context, owner: owner)}',
                        style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                      ),
                    ],
                  ),
                ),
                if (daysLeft != null && status.kind != LicenseKind.expired)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$daysLeft',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                          color: tone == Tone.danger ? c.danger : (tone == Tone.warn ? c.warn : c.fg),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        daysLeft == 1 ? l10n.pgLicDayLeft : l10n.pgLicDaysLeft,
                        style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(top: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    status.trial
                        ? l10n.pgLicTrialEnds(formatShortDate(license.expiresAt))
                        : license.expiresAt != null
                        ? l10n.pgLicValidUntil(formatShortDate(license.expiresAt))
                        : l10n.pgLicNoEndDate,
                    style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
                  ),
                ),
                if (upgrade)
                  MamButton.primary(
                    label: status.trial ? l10n.pgLicChoosePlan : l10n.pgLicUpgrade,
                    trailingIcon: LucideIcons.arrowUpRight,
                    onPressed: () => unawaited(launchUrl(storeUrl, mode: LaunchMode.externalApplication)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero,
        const SizedBox(height: 20),
        _UsageCards(quota: _quota, error: _quotaError, onRetry: () => unawaited(_load())),
        if (license.lastError?.isNotEmpty ?? false) ...[
          const SizedBox(height: 20),
          MamBanner(text: l10n.pgLicSyncFailedBanner, rounded: true),
        ],
        const SizedBox(height: 20),
        MamCard(
          title: l10n.pgLicDetails,
          icon: LucideIcons.creditCard,
          children: [
            PropertyList(
              labelWidth: 150,
              items: [
                (status.trial ? l10n.pgLicTrialEndsLabel : l10n.pgLicExpires, Text(formatShortDate(license.expiresAt))),
                (l10n.pgLicLastSynced, Text(formatShortDate(license.lastCheckedAt))),
                (l10n.pgLicAccount, Text(license.linked ? l10n.pgLicConnected : l10n.pgLicNotConnected)),
                if (license.licenseId != null)
                  (
                    l10n.pgLicLicense,
                    Text(
                      license.licenseId!,
                      style: MamType.mono(size: MamType.sm, color: c.fg),
                    ),
                  ),
              ],
            ),
            if (owner)
              Container(
                padding: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.pgLicAfterPurchase,
                      style: TextStyle(fontSize: MamType.sm, color: c.fgMuted),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        MamButton.primary(
                          label: l10n.pgLicCheckRenewed,
                          onPressed: _busy
                              ? null
                              : () => unawaited(_change(ref.read(cloudApiProvider).renewLicense, l10n.pgLicChecked)),
                        ),
                        MamButton(
                          label: l10n.pgLicSynchronize,
                          icon: LucideIcons.refreshCw,
                          onPressed: _busy
                              ? null
                              : () => unawaited(_change(ref.read(cloudApiProvider).syncLicense, l10n.pgLicSynced)),
                        ),
                        MamButton(
                          label: license.linked ? l10n.pgLicReconnect : l10n.pgLicConnect,
                          icon: LucideIcons.link2,
                          onPressed: _busy
                              ? null
                              : () => unawaited(launchUrl(storeUrl, mode: LaunchMode.externalApplication)),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            else
              Text(
                l10n.pgLicOwnerOnly,
                style: TextStyle(fontSize: MamType.sm, color: c.fgFaint),
              ),
          ],
        ),
      ],
    );
  }
}

/// Storage and seats, each with its meter and what is left (the web's `UsageCards`).
class _UsageCards extends StatelessWidget {
  const _UsageCards({required this.quota, required this.error, required this.onRetry});

  final ProjectQuota? quota;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.mam;
    final q = quota;
    if (q == null) {
      return error != null
          ? MamErrorState(message: error!, what: l10n.pgUsageWhat, onRetry: onRetry)
          : SizedBox(height: 128, child: MamLoading(label: l10n.pgUsageLoading));
    }
    Widget bar(double? f) {
      if (f == null) return const SizedBox.shrink();
      return ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: c.surface4)),
              FractionallySizedBox(
                widthFactor: f.clamp(0.02, 1.0),
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: f > 0.9 ? c.danger : (f > 0.75 ? c.warn : c.accent),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget card({
      required IconData icon,
      required String title,
      required String big,
      required String rest,
      required double? fraction,
      required List<Widget> notes,
    }) => Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: c.fgMuted),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: big,
                  style: TextStyle(fontSize: MamType.xxl, fontWeight: FontWeight.w600, color: c.fg),
                ),
                TextSpan(
                  text: ' $rest',
                  style: TextStyle(color: c.fgMuted),
                ),
              ],
            ),
            style: TextStyle(fontSize: MamType.sm, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          if (fraction != null) ...[const SizedBox(height: 8), bar(fraction)],
          for (final n in notes) ...[const SizedBox(height: 8), n],
        ],
      ),
    );

    final used = q.usedBytes + q.reservedBytes;
    final storage = card(
      icon: LucideIcons.hardDrive,
      title: l10n.pgUsageStorage,
      big: formatBytes(used),
      rest: q.capacityBytes != null ? l10n.pgUsageOf(formatBytes(q.capacityBytes!)) : l10n.pgUsageNoLimit,
      fraction: q.capacityBytes != null && q.capacityBytes! > 0 ? used / q.capacityBytes! : null,
      notes: [
        Text(
          [
            q.remainingBytes == null
                ? l10n.pgUsageUnlimited
                : l10n.pgUsageAvailable(formatBytes(q.remainingBytes!.clamp(0, 1 << 62))),
            if (q.reservedBytes > 0) l10n.pgUsageReserved(formatBytes(q.reservedBytes)),
          ].join(' · '),
          style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
        ),
        if (!q.canUpload)
          Text(
            l10n.pgUsageUploadsPaused,
            style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.danger),
          ),
      ],
    );
    final members = card(
      icon: LucideIcons.users,
      title: l10n.pgUsageMembers,
      big: '${q.allocatedUsers}',
      rest: q.userLimit != null ? l10n.pgUsageOfSeats(q.userLimit!) : l10n.pgUsageUnlimitedSeats,
      fraction: q.userLimit != null && q.userLimit! > 0 ? q.allocatedUsers / q.userLimit! : null,
      notes: [
        Text(
          l10n.pgUsageActivePending(q.activeUsers, q.pendingInvitations),
          style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
        ),
        if (!q.canInvite)
          Text(
            l10n.pgUsageSeatLimit,
            style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w500, color: c.warn),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 640
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: storage),
                  const SizedBox(width: 12),
                  Expanded(child: members),
                ],
              ),
            )
          : Column(children: [storage, const SizedBox(height: 12), members]),
    );
  }
}
