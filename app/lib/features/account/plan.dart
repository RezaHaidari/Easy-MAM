import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_models.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';
import '../cloud/cloud_capabilities.dart';

/// Where "Plan & billing" leads (the cloud settings).
const planRoute = '/settings/license';

enum PlanKind { active, expiring, expired, invalid, suspended, revoked, inactive, unknown }

enum PlanTone { ready, warn, danger, info }

/// The project license's state (the web's `getLicenseStatus`, `lib/ops/cloud.ts`).
class PlanStatus {
  const PlanStatus(this.kind, {required this.trial, this.restricted = false});

  final PlanKind kind;
  final bool trial;

  /// The server may refuse uploads, invitations and other actions.
  final bool restricted;

  static const _warningDays = 7;

  static PlanStatus of(CloudLicense license, {bool trialPlan = false, DateTime? now}) {
    final raw = license.status.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
    final at = now ?? DateTime.now();
    final expires = license.expiresAt;
    final trial = raw == 'defaulttrial' || raw == 'trial' || trialPlan;
    PlanStatus result(PlanKind k, {bool restricted = false}) => PlanStatus(k, trial: trial, restricted: restricted);
    if (raw == 'invalid') return result(PlanKind.invalid, restricted: true);
    if (raw == 'suspended') return result(PlanKind.suspended, restricted: true);
    if (raw == 'revoked') return result(PlanKind.revoked, restricted: true);
    if (const ['inactive', 'disabled', 'none', 'unlicensed', 'missing', 'notlicensed'].contains(raw)) {
      return result(PlanKind.inactive, restricted: true);
    }
    if (raw == 'expired' || (expires != null && !expires.isAfter(at))) {
      return result(PlanKind.expired, restricted: true);
    }
    if (!const ['valid', 'active', 'defaulttrial', 'trial'].contains(raw)) return result(PlanKind.unknown);
    if (expires != null && expires.difference(at) <= const Duration(days: _warningDays)) {
      return result(PlanKind.expiring);
    }
    return result(PlanKind.active);
  }

  String label(AppLocalizations l10n) => switch (kind) {
    PlanKind.active => l10n.planActive,
    PlanKind.expiring => l10n.planExpiring,
    PlanKind.expired => l10n.planExpiredShort,
    PlanKind.invalid => l10n.planInvalid,
    PlanKind.suspended => l10n.planSuspended,
    PlanKind.revoked => l10n.planRevoked,
    PlanKind.inactive => l10n.planInactive,
    PlanKind.unknown => l10n.planUnknown,
  };

  bool get danger => const [PlanKind.invalid, PlanKind.suspended, PlanKind.revoked, PlanKind.expired].contains(kind);
  bool get warning => const [PlanKind.inactive, PlanKind.unknown, PlanKind.expiring].contains(kind);
}

/// The project's plan in one place (the web's `usePlan`): for the plan chip, the account
/// panel and the cloud settings.
class PlanSummary {
  const PlanSummary({
    this.status,
    this.name,
    this.expiresAt,
    this.daysLeft,
    this.used,
    this.capacity,
    this.upgrade = false,
    this.loading = false,
  });

  final PlanStatus? status;

  /// The Store plan's name; null: "Free trial" or "Project license".
  final String? name;
  final DateTime? expiresAt;

  /// Whole days until the license ends (0 on its last day); null without an end date.
  final int? daysLeft;

  /// Storage used and the limit (null: no limit), when known.
  final int? used;
  final int? capacity;

  /// Show "Upgrade": a trial, an ended or restricted license, or no paid plan.
  final bool upgrade;
  final bool loading;

  double? get fraction => used == null || capacity == null || capacity == 0 ? null : math.min(1, used! / capacity!);

  PlanTone get tone {
    final s = status;
    if (s == null) return PlanTone.info;
    if (s.danger) return PlanTone.danger;
    if (s.warning) return PlanTone.warn;
    return s.trial ? PlanTone.info : PlanTone.ready;
  }

  /// A trial, a restricted license, or one that ends soon or has ended: shown in the toolbar.
  bool get attention {
    final s = status;
    return s != null && (s.trial || s.restricted || s.kind == PlanKind.expiring || s.kind == PlanKind.expired);
  }

  String displayName(AppLocalizations l10n) =>
      name ?? (status?.trial ?? false ? l10n.planFreeTrial : l10n.planProjectLicense);

  String _date(DateTime d) => DateFormat.yMMMd().format(d.toLocal());

  String _left(AppLocalizations l10n) {
    final d = daysLeft;
    if (d == null) return '';
    return d <= 0 ? l10n.planEndsToday : l10n.planDaysLeft(d);
  }

  /// "Free trial · 5 days left", "Renews or ends 3 Mar 2027", "Expired".
  String line(AppLocalizations l10n) {
    final s = status;
    if (s == null) return '';
    if (s.kind == PlanKind.expired) return s.trial ? l10n.planTrialEnded : l10n.planExpiredShort;
    if (s.restricted) return s.label(l10n);
    final left = _left(l10n);
    if (s.trial) return left.isEmpty ? l10n.planFreeTrial : '${l10n.planFreeTrial} · $left';
    if (expiresAt != null) return l10n.planRenewsOrEnds(_date(expiresAt!));
    return l10n.planActive;
  }

  /// The line under the plan's name: when it ends.
  String detail(AppLocalizations l10n) {
    final s = status;
    if (s == null || s.kind == PlanKind.expired || s.restricted || expiresAt == null) return line(l10n);
    final date = _date(expiresAt!);
    final left = _left(l10n);
    return '${s.trial ? l10n.planTrialEnds(date) : l10n.planRenewsOrEnds(date)}${left.isEmpty ? '' : ' · $left'}';
  }

  /// "12d left", "Ends today", "Trial ended": the toolbar's short form.
  String chip(AppLocalizations l10n) {
    final s = status!;
    if (s.kind == PlanKind.expired) return s.trial ? l10n.planTrialEnded : l10n.planExpiredShort;
    if (s.restricted) return s.label(l10n);
    final d = daysLeft;
    if (d == null) return s.trial ? l10n.planTrial : s.label(l10n);
    return d <= 0 ? l10n.planEndsToday : l10n.planDaysLeftShort(d);
  }
}

/// The project license (`Login/ProjectLicense`), fetched once per signed-in session.
final cloudLicenseProvider = FutureProvider<CloudLicense?>((ref) async {
  final signedIn = ref.watch(cloudAccountProvider.select((a) => a.signedIn ? a.project?.id : null));
  if (signedIn == null) return null;
  try {
    return await ref.read(cloudApiProvider).license();
  } on Object {
    return null;
  }
});

final planProvider = Provider<PlanSummary?>((ref) {
  final account = ref.watch(cloudAccountProvider);
  if (!account.signedIn) return null;
  final license = ref.watch(cloudLicenseProvider);
  final plan = account.plan;
  final quota = account.quota;
  final l = license.value;
  final status = l == null ? null : PlanStatus.of(l, trialPlan: plan?.trial ?? false);
  final expires = l?.expiresAt ?? plan?.expiresAt;
  final paid = plan != null && !plan.trial && plan.active;
  return PlanSummary(
    status: status,
    name: plan?.name,
    expiresAt: expires,
    daysLeft: expires == null ? null : math.max(0, (expires.difference(DateTime.now()).inMinutes / 1440).ceil()),
    used: quota?.usedBytes,
    capacity: quota?.capacityBytes,
    upgrade:
        status != null &&
        (status.trial ||
            status.restricted ||
            status.kind == PlanKind.expired ||
            status.kind == PlanKind.expiring ||
            !paid),
    loading: license.isLoading,
  );
});

Color planToneColor(BuildContext context, PlanTone tone, {Color? otherwise}) {
  final c = context.mam;
  return switch (tone) {
    PlanTone.danger => c.danger,
    PlanTone.warn => c.warn,
    _ => otherwise ?? c.fgMuted,
  };
}

/// The plan's state as an icon: a trial counts down, a paid plan is checked, an ended one
/// needs attention.
IconData planIcon(PlanSummary plan) {
  final s = plan.status;
  if (s == null) return LucideIcons.badgeCheck;
  if (s.kind == PlanKind.expired || s.restricted) return LucideIcons.alertCircle;
  if (s.trial || s.kind == PlanKind.expiring) return LucideIcons.hourglass;
  return LucideIcons.badgeCheck;
}

/// A compact chip in the toolbar while on a trial or when the plan needs attention: the
/// time left, then the way up (the web's `PlanChip`). Hidden in narrow windows.
class PlanChip extends ConsumerStatefulWidget {
  const PlanChip({super.key});

  @override
  ConsumerState<PlanChip> createState() => _PlanChipState();
}

class _PlanChipState extends ConsumerState<PlanChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider);
    if (plan == null || !plan.attention || MediaQuery.sizeOf(context).width < 768) return const SizedBox.shrink();
    final billingAvailable = ref.watch(cloudCapabilitiesProvider).value?.licenseLinkingEnabled == true;
    final showUpgrade = plan.upgrade && billingAvailable;
    final c = context.mam;
    final l10n = context.l10n;
    final color = planToneColor(context, plan.tone);
    final line = plan.line(l10n);
    return Tooltip(
      message: line,
      child: Semantics(
        link: billingAvailable,
        label: showUpgrade ? '$line · ${l10n.planUpgrade}' : line,
        child: MouseRegion(
          cursor: billingAvailable ? SystemMouseCursors.click : MouseCursor.defer,
          onEnter: (_) => setState(() => _hover = billingAvailable),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: billingAvailable ? () => context.go(planRoute) : null,
            child: Container(
              height: 28,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: _hover ? c.surface4 : null,
                borderRadius: BorderRadius.circular(MamRadius.capsule),
                border: Border.all(color: c.lineStrong),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        Icon(planIcon(plan), size: 14, color: color),
                        const SizedBox(width: 4),
                        Text(
                          plan.chip(l10n),
                          style: TextStyle(
                            fontSize: MamType.xs,
                            color: color,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showUpgrade)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: c.lineStrong)),
                      ),
                      child: Text(
                        l10n.planUpgrade,
                        style: TextStyle(fontSize: MamType.xs, fontWeight: FontWeight.w600, color: c.accent),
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

/// Storage used against the limit, with a bar (the web's `StorageMeter`).
class StorageMeter extends StatelessWidget {
  const StorageMeter({super.key, required this.plan, this.compact = false});

  final PlanSummary plan;
  final bool compact;

  static String bytes(int b) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
    var v = b.toDouble();
    var i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v >= 100 || i == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1)} ${units[i]}';
  }

  @override
  Widget build(BuildContext context) {
    final used = plan.used;
    if (used == null) return const SizedBox.shrink();
    final c = context.mam;
    final l10n = context.l10n;
    final f = plan.fraction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Icon(LucideIcons.hardDrive, size: 12, color: c.fgMuted),
            const SizedBox(width: 6),
            Text(
              l10n.storageLabel,
              style: TextStyle(fontSize: MamType.xs, color: c.fgMuted),
            ),
            const Spacer(),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: bytes(used),
                    style: TextStyle(fontWeight: FontWeight.w600, color: c.fg),
                  ),
                  TextSpan(text: plan.capacity != null ? ' / ${bytes(plan.capacity!)}' : ' · ${l10n.storageNoLimit}'),
                ],
              ),
              style: MamType.mono(size: MamType.xs, color: c.fgMuted),
            ),
          ],
        ),
        if (f != null) ...[
          const SizedBox(height: 4),
          Semantics(
            label: l10n.storageMeterLabel,
            value: '${(f * 100).round()}%',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(MamRadius.capsule),
              child: Container(
                height: compact ? 4 : 6,
                color: c.surface4,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: math.max(0.02, f),
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: f > 0.9
                          ? c.danger
                          : f > 0.75
                          ? c.warn
                          : c.accent,
                      borderRadius: BorderRadius.circular(MamRadius.capsule),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Re-reads the license (after a purchase, a renewal).
void refreshPlan(WidgetRef ref) {
  ref.invalidate(cloudLicenseProvider);
  unawaited(ref.read(cloudAccountProvider.notifier).refreshDetails());
}
