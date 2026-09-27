# Extending the engine

Every model runtime and media library is reached through one interface. You
add a backend by implementing the interface and registering it. Nothing else
in the pipeline, C API or app changes, because backends are chosen by the
`backend` string in configuration.

| To add | Implement | Register with | Selected by |
|---|---|---|---|
| a video decoder | `IFrameSource` (`core/src/decode/frame_source.h`) | `add_frame_source` | `pipeline.indexing.decoder` |
| a shot detector | `IShotDetector` (`core/src/shots/shot_detector.h`) | `add_shot_detector` | shot detector `model.json` `backend` |
| an encoder runtime | `IEmbeddingModel` (`core/src/embed/embedding_model.h`) | `add_embedding_model` | encoder `model.json` `backend` |
| a tokenizer | `ITokenizer` (`core/src/tokenize/tokenizer.h`) | `add_tokenizer` | `params.tokenizer.type` |
| a verifier (VLM runtime) | `IVerifier` (`core/src/verify/verifier.h`) | `add_verifier` | verifier `model.json` `backend` |

All registrations live in `core/src/registry/builtin_backends.cpp`.

## Example: a verifier on another runtime

```cpp
// core/src/verify/my_runtime_verifier.h
class MyRuntimeVerifier final : public IVerifier {
public:
    MyRuntimeVerifier(const ModelSpec& spec, const RuntimeOptions& rt) {
        const auto model = spec.file("model");   // resolves params.model inside the model folder
        // ... load it
    }
    std::string id() const override { return "my-runtime"; }
    VerifyResult verify(const VerifyRequest& r, const CancelToken& cancel) override {
        const std::string prompt = render_verify_prompt(r);  // shared prompt template
        // ... run the model on r.frames (RGB images + timestamps), check cancel regularly
        return parse_verify_response(answer_text, r);         // shared tolerant JSON parser
    }
};
```

```cpp
// builtin_backends.cpp
r.add_verifier("my_runtime", "My runtime (…)", [](const ModelSpec& s, const RuntimeOptions& rt) {
    return std::make_shared<MyRuntimeVerifier>(s, rt);
});
```

Then point the verifier at a folder whose `model.json` says
`"backend": "my_runtime"`.

## Contracts worth knowing

- **Throw `emai::Error`** with a meaningful `ErrorCode`; the job turns it into an `error` event. Never let exceptions escape through the C ABI.
- **`IEmbeddingModel`** must return L2-normalized rows and allow concurrent calls.
- **`IShotDetector::input_spec()`** declares the frame rate and size it wants. The decoder produces that stream in the same pass as the embedder.
- **`IVerifier`** may be slow. Check the `CancelToken` often, because users cancel searches.
- **Tests**: `core/tests/test_registry.cpp` shows how to plug a fake backend into a `BackendRegistry`. `test_integration.cpp` runs a scripted verifier through the real pipeline.

## Mobile and other platforms

The core has no desktop-only dependencies except the FFmpeg decoder. Future
Android/iOS work plugs in:

- `IFrameSource` over MediaCodec or AVFoundation;
- ONNX Runtime with the QNN or Core ML execution providers (already selectable with `runtime.onnx_providers`);
- an `IVerifier` over LiteRT-LM (Gemma 4 E2B).

## Flutter side

The app depends on `domain/services/analysis_engine.dart`, not on the FFI
package directly:

- `NativeAnalysisEngine` wraps the core.
- `FakeAnalysisEngine` is used by widget tests and `EMAI_FAKE_ENGINE=true`.
- `MediaPlayer` abstracts video playback (media_kit today).
- The repositories abstract storage.

Swap any of them by overriding the provider in `app/lib/app/providers.dart`.
