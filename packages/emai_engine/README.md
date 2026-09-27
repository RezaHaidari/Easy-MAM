# emai_engine

Flutter FFI plugin that builds and bundles the Easy MAM AI C++ core (`core/`) and
exposes it to Dart.

- **Linux / Windows:** `flutter build` compiles the core through CMake
  (`linux/CMakeLists.txt` adds `../../../core`) and bundles `libemai`,
  ONNX Runtime and (on Windows) FFmpeg next to the app.
- **macOS:** run `scripts/build_core.sh macos` first; it places the dylibs in
  `macos/Libraries/`, which the podspec vendors.

```dart
final engine = EmaiEngine.create(EngineConfig(
  cacheDir: cacheDir,
  resourcesDir: resourcesDir,
  models: ModelSelection(frameEncoder: '/models/siglip2-base-p16-224'),
));
final job = engine.query(QueryRequest(video: path, query: 'riding a bicycle'));
job.events.listen((event) { /* progress, candidates, verified segments */ });
final result = await job.result;
```

The low-level bindings (`lib/src/emai_bindings.g.dart`) are generated from
`core/include/emai/emai.h` with `dart run ffigen --config ffigen.yaml`.

Tests: `flutter test` runs the pure-Dart tests. To also exercise the native
library, build the core and fixtures first, then:

```sh
EMAI_LIBRARY_PATH=../../core/build/libemai.so EMAI_FIXTURES=../../core/build/fixtures flutter test
```
