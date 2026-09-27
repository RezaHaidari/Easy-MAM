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
    final h = TestHarness(engine: _FailingEngine());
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
    expect(find.textContaining('Index it again from the Library'), findsOneWidget);
    expect(find.text('Tagging objects and actions'), findsWidgets);
    final coreml = find.byWidgetPredicate((w) => w is LogLine && w.entry.message.contains("provider 'coreml' failed"));
    await tester.scrollUntilVisible(coreml, 200, scrollable: find.byType(Scrollable).last);
    expect(coreml, findsOneWidget);

    // The engine log tab lists what the engine wrote.
    await tester.tap(find.text('Engine log'));
    await tester.pump();
    expect(find.text('The engine has not logged anything yet.'), findsOneWidget);
  });
}
