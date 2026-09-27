import 'dart:io';

import 'package:easy_mam/app/engine_config_builder.dart';
import 'package:easy_mam/core/app_paths.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/domain/entities/model_descriptor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  final paths = AppPaths(Directory('/data'));

  EngineConfigBuilder builder(Map<String, String> installed) => EngineConfigBuilder(
    paths: paths,
    pipelineDefaults: pipelineDefaults(),
    catalog: bundledCatalog(),
    installed: installed,
  );

  test('nothing installed: no encoder, built-in shot detector', () {
    final json = builder({}).build(const AppSettings()).toJson();
    final models = json['models'] as Map;
    expect(models['frame_encoder'], isNull);
    expect(models['verifier'], isNull);
    expect((models['shot_detector'] as Map)['backend'], 'histogram');
    expect(json['cache_dir'], '/data/cache');
  });

  test('recommended installed models are picked automatically; user choice wins', () {
    final b = builder({
      'siglip2-base-p16-224': '/m/siglip',
      'pe-core-s16-384': '/m/pe',
      'qwen3-vl-2b-instruct-q4_k_m': '/m/q2',
    });
    expect(b.activeModel(const AppSettings(), ModelRole.frameEncoder), 'siglip2-base-p16-224');
    final chosen = const AppSettings().withActiveModel(ModelRole.frameEncoder, 'pe-core-s16-384');
    expect((b.build(chosen).toJson()['models'] as Map)['frame_encoder'], '/m/pe');
    expect(b.activeModel(const AppSettings(), ModelRole.verifier), 'qwen3-vl-2b-instruct-q4_k_m');
  });

  test('memory settings map onto the engine runtime', () {
    final json = builder({}).build(const AppSettings(keepModelsMinutes: 5, memoryLimitGb: 8)).toJson();
    final memory = (json['runtime'] as Map)['memory'] as Map;
    expect(memory['keep_warm_sec'], 300);
    expect(memory['budget_mb'], 8192);
    final defaults = (builder({}).build(const AppSettings()).toJson()['runtime'] as Map)['memory'] as Map;
    expect(defaults['keep_warm_sec'], 900);
    expect(defaults['budget_mb'], 0); // automatic
  });

  test('an installed speech model becomes the transcriber', () {
    final json = builder({'whisper-small': '/m/whisper'}).build(const AppSettings()).toJson();
    expect((json['models'] as Map)['transcriber'], '/m/whisper');
    expect(((json['pipeline'] as Map)['analysis'] as Map)['depths'], isA<Map<String, dynamic>>());
  });

  test('settings map onto runtime and pipeline overrides', () {
    final s = const AppSettings(
      onnxProvider: 'cuda',
      gpuLayers: 0,
      pipeline: {
        'smoothing': {'window_sec': 5.0},
      },
    );
    final json = builder({}).build(s).toJson();
    expect((json['runtime'] as Map)['onnx_providers'], ['cuda', 'cpu']);
    expect((json['runtime'] as Map)['llama_gpu_layers'], 0);
    final smoothing = (json['pipeline'] as Map)['smoothing'] as Map;
    expect(smoothing['window_sec'], 5.0);
    expect(smoothing['method'], 'viterbi'); // default kept
  });
}
