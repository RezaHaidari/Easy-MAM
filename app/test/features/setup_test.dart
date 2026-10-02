import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:easy_mam/app/app.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/domain/entities/auto_models.dart';
import 'package:easy_mam/domain/entities/model_descriptor.dart';
import 'package:easy_mam/domain/repositories/model_repository.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:easy_mam/features/settings/settings_controller.dart';
import 'package:easy_mam/features/setup/setup_controller.dart';
import 'package:easy_mam/platform/platform_services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import '../widget/image_flow_test.dart' show sampleImage;

const _gb = 1 << 30;

void main() {
  final tiers = parseAutoTiers(jsonDecode(File(repoPath('config/models.catalog.json')).readAsStringSync()));
  final catalog = bundledCatalog();

  Map<ModelRole, String> plan(double deviceGb, {int? limitMb, bool mobile = true}) => autoModelPlan(
    tiers,
    catalog,
    DeviceProfile(
      deviceBytes: (deviceGb * _gb).round(),
      limitBytes: limitMb == null ? null : limitMb << 20,
      mobile: mobile,
    ),
  );

  test('each class of device gets the best models it can run', () {
    // 4 GB phone (reports ~3.7 GB; the app may use ~2 GB): the light vision-language model.
    expect(plan(3.7, limitMb: 2098), {
      ModelRole.frameEncoder: 'siglip2-base-p16-224',
      ModelRole.verifier: 'qwen3.5-0.8b-q4_k_m',
      ModelRole.transcriber: 'whisper-base',
      ModelRole.segmenter: 'sam2.1-hiera-tiny',
    });
    // 6 and 8 GB phones: the 2B model.
    for (final gb in [5.6, 7.5]) {
      final p = plan(gb, limitMb: 3000);
      expect(p[ModelRole.verifier], 'qwen3-vl-2b-instruct-q4_k_m', reason: '$gb GB');
      expect(p[ModelRole.transcriber], 'whisper-large-v3-turbo-q5_0');
      expect(p[ModelRole.segmenter], 'sam2.1-hiera-small');
    }
    // More than 8 GB: the 4B model, when the app may use enough memory for it.
    expect(plan(11.5, limitMb: 6000)[ModelRole.verifier], 'qwen3-vl-4b-instruct-q4_k_m');
    expect(plan(11.5, limitMb: 3000)[ModelRole.verifier], 'qwen3-vl-2b-instruct-q4_k_m'); // falls back a row
    // Macs: no per-app limit; 16 GB and more also get the large encoder.
    expect(plan(8, mobile: false)[ModelRole.verifier], 'qwen3-vl-2b-instruct-q4_k_m');
    final mac = plan(16, mobile: false);
    expect(mac[ModelRole.verifier], 'qwen3-vl-4b-instruct-q4_k_m');
    expect(mac[ModelRole.frameEncoder], 'siglip2-large-p16-256');
    expect(plan(16)[ModelRole.frameEncoder], 'siglip2-base-p16-224'); // tablets keep the base encoder
    // Too little memory for any vision-language model: the rest still comes.
    final tiny = plan(3, limitMb: 1100);
    expect(tiny.containsKey(ModelRole.verifier), isFalse);
    expect(tiny[ModelRole.transcriber], 'whisper-base');
  });

  Future<ProviderContainer> pump(WidgetTester tester, TestHarness h) async {
    tester.view.physicalSize = const Size(393, 852) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(overrides: h.overrides(), child: const EasyMamApp()));
    await tester.pump();
    return ProviderScope.containerOf(tester.element(find.byType(EasyMamApp)));
  }

  testWidgets('first run: the setup screen downloads the plan, then files are analysed', (tester) async {
    final h = TestHarness(
      mobile: true,
      device: const DeviceProfile(deviceBytes: 4 * _gb, limitBytes: 2098 << 20, mobile: true),
      videos: [sampleImage().copyWith(pendingAnalysis: true)],
    );
    final gates = <String, Completer<void>>{};
    h.models.installing = (model, onProgress) {
      onProgress?.call(DownloadProgress(model.sizeBytes ~/ 2, model.sizeBytes));
      return (gates[model.id] = Completer<void>()).future;
    };
    final container = await pump(tester, h);
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Getting things ready'), findsOneWidget);
    for (final part in ['Visual search', 'Scene understanding', 'Speech', 'Object outlines']) {
      expect(find.text(part), findsOneWidget);
    }
    expect(find.textContaining('Qwen'), findsNothing); // no model names
    expect(find.textContaining('SigLIP'), findsNothing);
    expect(find.textContaining(' of '), findsOneWidget); // "x MB of y GB"
    // Nothing is analysed while the models download.
    expect(container.read(libraryProvider).analysis, isEmpty);
    final continueButton = find.widgetWithText(FilledButton, 'Continue');
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNull); // until visual search is ready

    gates['siglip2-base-p16-224']!.complete();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNotNull);

    for (final id in ['qwen3.5-0.8b-q4_k_m', 'whisper-base', 'sam2.1-hiera-tiny']) {
      await tester.pump(const Duration(milliseconds: 50));
      gates[id]!.complete();
    }
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final settings = container.read(settingsProvider);
    expect(settings.activeModels[ModelRole.verifier], 'qwen3.5-0.8b-q4_k_m');
    expect(settings.autoInstalled, containsAll(['siglip2-base-p16-224', 'sam2.1-hiera-tiny']));
    expect(settings.manualModels, isFalse);
    expect(find.text('Getting things ready'), findsNothing); // on to the library
    expect(container.read(libraryProvider).byId('i1')!.analyzedDepth, isNotNull); // the waiting image is analysed
  });

  testWidgets('on mobile data the setup waits for Wi-Fi unless allowed', (tester) async {
    final h = TestHarness(
      mobile: true,
      device: const DeviceProfile(deviceBytes: 6 * _gb, limitBytes: 3000 << 20, mobile: true),
    )..platform.network = NetworkKind.cellular;
    final container = await pump(tester, h);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Waiting for Wi-Fi.'), findsOneWidget);
    expect(container.read(setupProvider).phase, SetupPhase.waitingForWifi);
    // Downloads cannot go on now, so the app can be used meanwhile.
    final useData = find.textContaining('Use mobile data');
    await tester.ensureVisible(useData);
    await tester.pump();
    await tester.tap(useData);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(container.read(settingsProvider).cellularDownloads, isTrue);
    expect(container.read(setupProvider).active, isFalse);
    expect(container.read(settingsProvider).activeModels[ModelRole.verifier], 'qwen3-vl-2b-instruct-q4_k_m');
  });

  testWidgets('models chosen by hand in developer mode are left alone', (tester) async {
    final h = TestHarness(
      device: const DeviceProfile(deviceBytes: 16 * _gb),
      settings: const AppSettings(manualModels: true),
    );
    final container = await pump(tester, h);
    expect(container.read(setupProvider).active, isFalse);
    expect(find.text('Getting things ready'), findsNothing);
  });
}
