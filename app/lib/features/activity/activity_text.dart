import 'package:flutter/material.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/formatters.dart';
import '../../domain/entities/activity.dart';
import '../../l10n/app_localizations.dart';

// Plain-language names and explanations for processes, steps and errors.

String kindLabel(AppLocalizations l10n, ActivityKind kind) => switch (kind) {
  ActivityKind.indexing => l10n.activityKindIndex,
  ActivityKind.analyze => l10n.activityKindAnalyze,
  ActivityKind.search => l10n.activityKindSearch,
  ActivityKind.query => l10n.activityKindQuery,
  ActivityKind.validate => l10n.activityKindValidate,
  ActivityKind.download => l10n.activityKindDownload,
  ActivityKind.image => l10n.activityKindImage,
};

IconData kindIcon(ActivityKind kind) => switch (kind) {
  ActivityKind.indexing => Icons.grid_view_rounded,
  ActivityKind.analyze => Icons.auto_awesome_rounded,
  ActivityKind.search => Icons.manage_search_rounded,
  ActivityKind.query => Icons.center_focus_strong_rounded,
  ActivityKind.validate => Icons.fact_check_outlined,
  ActivityKind.download => Icons.download_rounded,
  ActivityKind.image => Icons.image_search_rounded,
};

String statusLabel(AppLocalizations l10n, ActivityStatus status) => switch (status) {
  ActivityStatus.running => l10n.activityStatusRunning,
  ActivityStatus.succeeded => l10n.activityStatusSucceeded,
  ActivityStatus.failed => l10n.activityStatusFailed,
  ActivityStatus.cancelled => l10n.activityStatusCancelled,
};

Color statusColor(BuildContext context, ActivityStatus status) => switch (status) {
  ActivityStatus.running => Theme.of(context).colorScheme.primary,
  ActivityStatus.succeeded => StatusPalette.success,
  ActivityStatus.failed => StatusPalette.error,
  ActivityStatus.cancelled => Theme.of(context).colorScheme.onSurfaceVariant,
};

Color levelColor(BuildContext context, LogLevel level) => switch (level) {
  LogLevel.debug => Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
  LogLevel.info => Theme.of(context).colorScheme.primary,
  LogLevel.warn => StatusPalette.warning,
  LogLevel.error => StatusPalette.error,
};

/// Name of a step as the user should read it.
String stageLabel(AppLocalizations l10n, String stage) => switch (stage) {
  'starting' => l10n.stageStarting,
  'preparing' => l10n.stagePreparing,
  'proxy' => l10n.stageProxy,
  'indexing' => l10n.stageIndexing,
  'saving' => l10n.stageSaving,
  'scoring' => l10n.stageScoring,
  'loading_verifier' || 'loading_describer' => l10n.stageLoadingVlm,
  'verifying' => l10n.stageVerifying,
  'tags' => l10n.stageTags,
  'loading_transcriber' => l10n.stageLoadingTranscriber,
  'audio' => l10n.stageAudio,
  'speech' => l10n.stageSpeech,
  'scenes' => l10n.stageScenes,
  'searching' => l10n.stageSearching,
  'validating' => l10n.stageValidating,
  'downloading' => l10n.stageDownloading,
  'decoding' => l10n.stageDecoding,
  'embedding' => l10n.stageEmbedding,
  'describing' => l10n.stageDescribing,
  'loading_segmenter' => l10n.stageLoadingSegmenter,
  'masking' => l10n.stageMasking,
  _ => stage.isEmpty ? stage : '${stage[0].toUpperCase()}${stage.substring(1).replaceAll('_', ' ')}',
};

/// One sentence on what a step does, or null for unknown stages.
String? stageDescription(AppLocalizations l10n, String stage) => switch (stage) {
  'starting' => l10n.stageStartingHint,
  'preparing' => l10n.stagePreparingHint,
  'proxy' => l10n.stageProxyHint,
  'indexing' => l10n.stageIndexingHint,
  'saving' => l10n.stageSavingHint,
  'scoring' => l10n.stageScoringHint,
  'loading_verifier' || 'loading_describer' => l10n.stageLoadingVlmHint,
  'verifying' => l10n.stageVerifyingHint,
  'tags' => l10n.stageTagsHint,
  'loading_transcriber' => l10n.stageLoadingTranscriberHint,
  'audio' => l10n.stageAudioHint,
  'speech' => l10n.stageSpeechHint,
  'scenes' => l10n.stageScenesHint,
  'searching' => l10n.stageSearchingHint,
  'validating' => l10n.stageValidatingHint,
  'downloading' => l10n.stageDownloadingHint,
  'decoding' => l10n.stageDecodingHint,
  'embedding' => l10n.stageEmbeddingHint,
  'describing' => l10n.stageDescribingHint,
  'loading_segmenter' => l10n.stageLoadingSegmenterHint,
  'masking' => l10n.stageMaskingHint,
  _ => null,
};

/// What the user can do about a failure.
String failureHint(AppLocalizations l10n, String? code, String? message) {
  final m = (message ?? '').toLowerCase();
  if (m.contains('no space left') || m.contains('disk full') || m.contains('enospc')) return l10n.hintDiskFull;
  return switch (code) {
    'not_indexed' => l10n.hintNotIndexed,
    'not_found' => l10n.hintNotFound,
    'model' => l10n.hintModel,
    'decode' => l10n.hintDecode,
    'io' => l10n.hintIo,
    'unsupported' => l10n.hintUnsupported,
    'invalid_argument' => l10n.hintInvalidArgument,
    'download' => l10n.hintDownload,
    'validation' => l10n.hintValidation,
    'unavailable' => l10n.hintUnavailable,
    _ => l10n.hintInternal,
  };
}

/// A step that has not moved for this long gets a "no progress" notice.
const stallAfter = Duration(seconds: 45);

String _levelTag(LogLevel level) => level.name.toUpperCase().padRight(5);

/// Plain-text report of a process, for the clipboard (bug reports, support).
String activityReport(BuildContext context, ActivityRecord r, {DateTime? now}) {
  final l10n = context.l10n;
  final at = now ?? DateTime.now();
  final b = StringBuffer()
    ..writeln('Easy MAM AI · ${kindLabel(l10n, r.kind)}')
    ..writeln('${r.subject}${r.subjectPath != null && r.subjectPath != r.subject ? ' (${r.subjectPath})' : ''}')
    ..writeln(
      '${statusLabel(l10n, r.status)} · ${r.startedAt.toIso8601String().substring(0, 19).replaceFirst('T', ' ')}'
      ' · ${formatDuration(r.elapsed(at))}',
    );
  if (r.summary != null) b.writeln(r.summary);
  if (r.errorMessage != null) b.writeln('Error (${r.errorCode ?? 'unknown'}): ${r.errorMessage}');
  if (r.context.isNotEmpty) {
    b.writeln('\nSettings');
    for (final e in r.context.entries) {
      b.writeln('  ${e.key}: ${e.value}');
    }
  }
  if (r.steps.isNotEmpty) {
    b.writeln('\nSteps');
    for (final (i, s) in r.steps.indexed) {
      final pct = s.status == StepStatus.running ? ' · ${formatPercent(s.fraction)}' : '';
      b.writeln(
        '  ${i + 1}. ${stageLabel(l10n, s.stage)} [${s.stage}] · ${s.status.name} · ${formatDuration(s.elapsed(at))}'
        '$pct${s.detail != null ? ' · ${s.detail}' : ''}',
      );
    }
  }
  if (r.entries.isNotEmpty) {
    b.writeln('\nLog');
    for (final e in r.entries) {
      b.writeln('  ${formatTimeOfDay(e.time, millis: true)} ${_levelTag(e.level)} ${e.message}');
    }
  }
  return b.toString();
}

/// The engine log (or a filtered part of it) as text.
String logText(Iterable<ActivityEntry> entries) =>
    [for (final e in entries) '${formatTimeOfDay(e.time, millis: true)} ${_levelTag(e.level)} ${e.message}'].join('\n');
