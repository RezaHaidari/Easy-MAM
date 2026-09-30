import 'dart:io';

import 'package:easy_mam/core/app_paths.dart';
import 'package:easy_mam/data/repositories/file_library_repository.dart';
import 'package:easy_mam/domain/entities/model_descriptor.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/platform/background_work.dart';
import 'package:easy_mam/features/library/library_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  group('paths inside the app survive the container moving (iOS updates)', () {
    const old = '/private/var/mobile/Containers/Data/Application/11111111-2222-3333-4444-555555555555';
    const now = '/private/var/mobile/Containers/Data/Application/AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE';
    final paths = AppPaths(Directory('$now/Library/Application Support'), documents: Directory('$now/Documents'));

    test('stored relative, resolved against the current container', () {
      expect(paths.toStored('$now/Documents/Imported/clip.mov'), '{documents}/Imported/clip.mov');
      expect(paths.toStored('$now/Library/Application Support/posters/a.jpg'), '{data}/posters/a.jpg');
      expect(paths.resolve('{documents}/Imported/clip.mov'), '$now/Documents/Imported/clip.mov');
      expect(paths.resolve('{data}/posters/a.jpg'), '$now/Library/Application Support/posters/a.jpg');
      expect(paths.toStored('/Volumes/Media/clip.mov'), '/Volumes/Media/clip.mov'); // outside: unchanged
    });

    test('absolute paths saved by an older version move to the new container', () {
      expect(paths.resolve('$old/Documents/Imported/clip.mov'), '$now/Documents/Imported/clip.mov');
      expect(paths.resolve('$now/Documents/x.jpg'), '$now/Documents/x.jpg');
    });

    test('the library file stores relative paths and reads them back', () async {
      final root = await Directory.systemTemp.createTemp('emai_paths');
      addTearDown(() => root.delete(recursive: true));
      final local = AppPaths(Directory('${root.path}/support'), documents: Directory('${root.path}/docs'));
      await local.ensure();
      final repo = FileLibraryRepository(local);
      final item = VideoItem(
        id: 'a',
        path: '${root.path}/docs/Imported/clip.mov',
        name: 'clip.mov',
        addedAt: DateTime(2026),
        posterPath: '${root.path}/support/posters/a.jpg',
      );
      await repo.saveVideos([item]);
      final saved = await File('${root.path}/support/library.json').readAsString();
      expect(saved, contains('{documents}/Imported/clip.mov'));
      expect(saved, contains('{data}/posters/a.jpg'));
      final loaded = (await repo.loadVideos()).single;
      expect(loaded.path, item.path);
      expect(loaded.posterPath, item.posterPath);
    });
  });

  test('models are recommended for what the device lets the app use', () {
    ModelDescriptor m(String id, int mb, int size, {bool recommended = false}) => ModelDescriptor(
      id: id,
      name: id,
      role: ModelRole.verifier,
      backend: 'llama_mtmd',
      spec: const {},
      minMemoryMb: mb,
      sizeBytes: size,
      recommended: recommended,
    );
    final catalog = [m('vlm-4b', 4600, 3400, recommended: true), m('vlm-2b', 2800, 1900)];
    expect(recommendedModelId(catalog, ModelRole.verifier, null), 'vlm-4b'); // desktop
    expect(recommendedModelId(catalog, ModelRole.verifier, 6 << 30), 'vlm-4b'); // 8 GB phone, paid team
    expect(recommendedModelId(catalog, ModelRole.verifier, 3 << 30), 'vlm-2b'); // 6 GB phone
    expect(recommendedModelId(catalog, ModelRole.verifier, 2 << 30), isNull); // 4 GB phone: no VLM
    expect(catalog.first.fits(3 << 30), isFalse);
  });

  testWidgets('leaving the app pauses running work; returning resumes it', (tester) async {
    final h = TestHarness(videos: [sampleVideo(indexedWith: 'fake')], mobile: true);
    final container = ProviderContainer(overrides: h.overrides());
    container.read(backgroundWorkProvider);
    await tester.pump();
    // Work starts in the foreground: the screen stays on and a continued-processing task is asked for.
    final done = container.read(libraryProvider.notifier).analyze('v1');
    await tester.pump();
    expect(h.platform.keepAwake, [true]);
    expect(h.platform.continued, contains('start'));

    // The system did not grant the GPU in the background: the engine waits there.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(h.engine.pauses.last, isTrue);
    expect(container.read(backgroundWorkProvider).paused, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(h.engine.pauses.last, isFalse);

    // Done: the task and keep-awake end.
    for (var i = 0; i < 100 && container.read(libraryProvider).analysis.isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(await done, isTrue);
    await tester.pump();
    expect(h.platform.keepAwake.last, isFalse);
    expect(h.platform.continued.last, 'finish');
    await tester.pump(const Duration(seconds: 2)); // pending saves
    container.dispose();
  });
}
