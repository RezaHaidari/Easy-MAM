import 'dart:async';

import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n.dart';
import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../core/formatters.dart';
import '../../../shared/widgets/pill.dart';

/// Live memory use: the app's total and each loaded model with its state,
/// plus a button that frees everything that is not in use.
class MemoryUsage extends ConsumerStatefulWidget {
  const MemoryUsage({super.key});

  @override
  ConsumerState<MemoryUsage> createState() => _MemoryUsageState();
}

class _MemoryUsageState extends ConsumerState<MemoryUsage> {
  MemoryInfo? _info;
  Timer? _timer;
  var _freeing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => unawaited(_refresh()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final info = await ref.read(analysisEngineProvider).memoryInfo();
      if (mounted) setState(() => _info = info);
    } catch (_) {
      // engine unavailable: keep the last value
    }
  }

  Future<void> _free() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _freeing = true);
    try {
      final r = await ref.read(analysisEngineProvider).trim(2);
      PaintingBinding.instance.imageCache.clear();
      final freed = r.rssBefore - r.rssAfter;
      messenger.showSnackBar(SnackBar(content: Text(l10n.memoryFreed(formatBytes(freed > 0 ? freed : 0)))));
    } finally {
      if (mounted) setState(() => _freeing = false);
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final info = _info;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.memoryInUse, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 2),
                    Text(
                      info == null
                          ? '…'
                          : info.physicalBytes > 0
                          ? l10n.memoryOfTotal(formatBytes(info.rssBytes), formatBytes(info.physicalBytes))
                          : formatBytes(info.rssBytes),
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    if (info != null && info.peakRssBytes > 0)
                      Text(
                        [
                          l10n.memoryPeak(formatBytes(info.peakRssBytes)),
                          if (info.gpuBytes > 0) l10n.memoryGpu(formatBytes(info.gpuBytes)),
                        ].join('  ·  '),
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _freeing ? null : _free,
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: Text(l10n.freeMemory),
              ),
            ],
          ),
          if (info != null && info.models.isNotEmpty) ...[
            const SizedBox(height: Gap.sm),
            for (final m in info.models)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${m.id}${m.bytes > 0 ? '  ·  ${formatBytes(m.bytes)}' : ''}',
                        style: theme.textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    _StatePill(state: m.state),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _StatePill extends StatelessWidget {
  const _StatePill({required this.state});
  final String state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return switch (state) {
      'active' => Pill(label: l10n.modelActive, color: Theme.of(context).colorScheme.primary, filled: true),
      'ready' => Pill(label: l10n.modelReady, color: const Color(0xFF10B981)),
      _ => Pill(label: l10n.modelLight),
    };
  }
}
