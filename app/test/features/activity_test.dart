import 'dart:async';

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/app/providers.dart';
import 'package:easy_mam/data/engine/fake_analysis_engine.dart';
import 'package:easy_mam/domain/entities/activity.dart';
import 'package:easy_mam/domain/services/analysis_engine.dart';
import 'package:easy_mam/features/activity/activity_controller.dart';
import 'package:easy_mam/features/activity/widgets/log_line.dart';
import 'package:emai_engine/emai_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:easy_mam/domain/entities/app_settings.dart';

import 'package:easy_mam/features/activity/file_history.dart';

import '../helpers/fakes.dart';

/// A job that logs, warns, then fails like the core does for an unindexed video.
class _FailingJob implements AnalysisJob<AnalyzeResult> {
  _FailingJob() {
    scheduleMicrotask(() {
      _events
        ..add(const ProgressEvent(stage: 'tags', fraction: 0))
        ..add(const LogEvent(2, "provider 'coreml' failed for text_encoder.onnx"))
        ..add(const LogEvent(3, 'job 7 failed: video is not indexed yet'))
        ..add(const ErrorEvent('not_indexed', 'video is not indexed yet'));
      unawaited(_events.close());
      _result.completeError(const EmaiException('not_indexed', 'video is not indexed yet'));
    });
    _result.future.ignore();
  }

  final _events = StreamController<EngineEvent>();
  final _result = Completer<AnalyzeResult>();

  @override
  Stream<EngineEvent> get events => _events.stream;
  @override
  Future<AnalyzeResult> get result => _result.future;
  @override
  void cancel() {}
}

class _FailingEngine extends FakeAnalysisEngine {
  _FailingEngine() : super(step: const Duration(milliseconds: 5));
  @override
  AnalysisJob<AnalyzeResult> analyze(AnalyzeRequest request) => _FailingJob();
}

void main() {
  test('a script job is recorded step by step, with one line per warning', () async {
    final h = TestHarness();
    final container = ProviderContainer(overrides: h.overrides());
    addTearDown(container.dispose);
    final engine = container.read(analysisEngineProvider);

    final job = engine.analyze(const AnalyzeRequest(video: '/videos/trip.mp4', depth: AnalysisDepth.quick));
    unawaited(job.events.drain<void>());
    await job.result;
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final r = container.read(activityProvider).records.single;
    expect(r.kind, ActivityKind.analyze);
    expect(r.subject, 'trip.mp4');
    expect(r.subjectPath, '/videos/trip.mp4');
    expect(r.status, ActivityStatus.succeeded);
    expect(r.context['Depth'], 'quick');
    expect(r.steps.map((s) => s.stage), ['starting', 'tags', 'loading_transcriber', 'loading_describer', 'scenes']);
    expect(r.steps.every((s) => s.status == StepStatus.done && s.endedAt != null), isTrue);
    // The engine logs the warning and also reports it as an event: shown once.
    expect(r.warningCount, 1);
    expect(r.entries.firstWhere((e) => e.level == LogLevel.warn).stage, 'loading_transcriber');
    expect(r.summary, contains('scene'));
    // Finished processes are saved for the next session.
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    expect(h.activity.saved.single.id, r.id);
    expect(ActivityRecord.fromJson(r.toJson()).steps.length, r.steps.length);
  });

  test('a failed job keeps the error, the failing step and no duplicate line', () async {
    final h = TestHarness(engine: _FailingEngine());
    final container = ProviderContainer(overrides: h.overrides());
    addTearDown(container.dispose);
    final job = container.read(analysisEngineProvider).analyze(const AnalyzeRequest(video: '/v.mp4'));
    unawaited(job.events.drain<void>());
    await expectLater(job.result, throwsA(isA<EmaiException>()));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final r = container.read(activityProvider).records.single;
    expect(r.status, ActivityStatus.failed);
    expect((r.errorCode, r.errorMessage), ('not_indexed', 'video is not indexed yet'));
    expect(r.currentStep!.stage, 'tags');
    expect(r.currentStep!.status, StepStatus.failed);
    expect(r.errorCount, 1); // "job 7 failed: ..." already says it
    expect(r.warningCount, 1);
  });

  testWidgets('the Activity page shows steps, the failure and what to try', (tester) async {
    final h = TestHarness(engine: _FailingEngine(), settings: const AppSettings(developerMode: true));
    tester.view.physicalSize = const Size(1440, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: h.overrides(),
        child: const EasyMamApp(initialLocation: '/activity'),
      ),
    );
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
    expect(find.text('Nothing here yet'), findsWidgets);

    final job = container.read(analysisEngineProvider).analyze(const AnalyzeRequest(video: '/videos/holiday.mp4'));
    unawaited(job.events.drain<void>());
    job.result.ignore();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    await tester.tap(find.text('holiday.mp4'));
    await tester.pump();
    expect(find.text('Writing script'), findsWidgets);
    expect(find.text('Failed'), findsWidgets);
    expect(find.text('What went wrong'), findsOneWidget);
    expect(find.textContaining('Analyse it again from the Library'), findsOneWidget);
    expect(find.text('Tagging objects and actions'), findsWidgets);
    final coreml = find.byWidgetPredicate((w) => w is LogLine && w.entry.message.contains("provider 'coreml' failed"));
    await tester.scrollUntilVisible(
      coreml,
      200,
      scrollable: find.ancestor(of: find.text('What went wrong'), matching: find.byType(Scrollable)).first,
    );
    expect(coreml, findsOneWidget);

    // The engine log tab lists what the engine wrote.
    await tester.tap(find.text('Engine log'));
    await tester.pump();
    expect(find.text('The engine has not logged anything yet.'), findsOneWidget);
  });

  testWidgets('without developer mode, Activity shows each file as a plain time-lapse', (tester) async {
    final h = TestHarness(engine: _FailingEngine());
    tester.view.physicalSize = const Size(393, 852) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: h.overrides(),
        child: const EasyMamApp(initialLocation: '/activity'),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('History')); // the overview comes first
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
    final job = container.read(analysisEngineProvider).analyze(const AnalyzeRequest(video: '/videos/holiday.mp4'));
    unawaited(job.events.drain<void>());
    job.result.ignore();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('holiday.mp4'), findsOneWidget);
    expect(find.textContaining("Couldn't finish"), findsWidgets);
    await tester.tap(find.text('holiday.mp4'));
    await tester.pumpAndSettle();
    expect(find.text('Spotting topics and objects'), findsOneWidget); // the engine's "tags" step
    // No logs, engine stages or model names.
    expect(find.text('Engine log'), findsNothing);
    expect(find.textContaining('coreml'), findsNothing);
    expect(find.text('Tagging objects and actions'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('file histories fold engine stages into plain steps without model names', () {
    final t0 = DateTime(2026, 10, 2, 9);
    ActivityStep step(String stage, int from, int to) =>
        ActivityStep(
            stage: stage,
            startedAt: t0.add(Duration(seconds: from)),
          )
          ..endedAt = t0.add(Duration(seconds: to))
          ..status = StepStatus.done;
    final index =
        ActivityRecord(
            id: 'a',
            kind: ActivityKind.indexing,
            subject: 'trip.mp4',
            subjectPath: '/v/trip.mp4',
            startedAt: t0,
          )
          ..steps.addAll([step('preparing', 0, 1), step('indexing', 1, 9), step('saving', 9, 10)])
          ..endedAt = t0.add(const Duration(seconds: 10))
          ..status = ActivityStatus.succeeded;
    final analyze =
        ActivityRecord(
            id: 'b',
            kind: ActivityKind.analyze,
            subject: 'trip.mp4',
            subjectPath: '/v/trip.mp4',
            startedAt: t0.add(const Duration(seconds: 11)),
          )
          ..steps.addAll([
            step('tags', 11, 12),
            step('loading_transcriber', 12, 13),
            step('audio', 13, 14),
            step('speech', 14, 20),
            step('loading_describer', 20, 25),
            step('scenes', 25, 60),
          ])
          ..endedAt = t0.add(const Duration(seconds: 60))
          ..status = ActivityStatus.succeeded;
    final search = ActivityRecord(id: 'c', kind: ActivityKind.search, subject: 'dogs', startedAt: t0);
    final histories = fileHistories([analyze, search, index]);
    expect(histories, hasLength(1));
    final steps = histories.single.steps();
    expect(
      [for (final s in steps) s.stage],
      [HistoryStage.open, HistoryStage.frames, HistoryStage.topics, HistoryStage.speech, HistoryStage.scenes],
    );
    expect(steps[3].elapsed(t0), const Duration(seconds: 8)); // loading + audio + speech
    expect(steps[4].elapsed(t0), const Duration(seconds: 40)); // the model load counts toward scenes
    expect(histories.single.elapsed(t0), const Duration(seconds: 60));
  });
}
