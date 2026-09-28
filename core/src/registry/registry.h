#pragma once

#include <functional>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "decode/frame_source.h"
#include "embed/embedding_model.h"
#include "segment/segmenter.h"
#include "shots/shot_detector.h"
#include "tokenize/tokenizer.h"
#include "transcribe/transcriber.h"
#include "verify/verifier.h"

namespace emai {

struct BackendInfo {
    std::string kind;  // decoder | shot_detector | frame_encoder | tokenizer | verifier | transcriber
    std::string id;
    std::string description;
};

class BackendRegistry;

using FrameSourceFactory = std::function<std::unique_ptr<IFrameSource>(const IndexingOptions&)>;
using ShotDetectorFactory = std::function<std::unique_ptr<IShotDetector>(const ModelSpec&, const RuntimeOptions&)>;
using EmbeddingModelFactory =
    std::function<std::shared_ptr<IEmbeddingModel>(const ModelSpec&, const RuntimeOptions&, const BackendRegistry&)>;
using TokenizerFactory = std::function<std::unique_ptr<ITokenizer>(const Json& params, const ModelSpec&)>;
using VerifierFactory = std::function<std::shared_ptr<IVerifier>(const ModelSpec&, const RuntimeOptions&)>;
using TranscriberFactory = std::function<std::shared_ptr<ITranscriber>(const ModelSpec&, const RuntimeOptions&)>;
using SegmenterFactory = std::function<std::shared_ptr<ISegmenter>(const ModelSpec&, const RuntimeOptions&)>;

// Maps backend ids used in configuration ("ffmpeg", "onnx_clip", "llama_mtmd", ...)
// to factories. Swapping a model or library is a config change; adding a new
// implementation is one class plus one add_*() call in builtin_backends.cpp.
class BackendRegistry {
public:
    static BackendRegistry with_builtins();

    void add_frame_source(const std::string& id, const std::string& description, FrameSourceFactory f);
    void add_shot_detector(const std::string& id, const std::string& description, ShotDetectorFactory f);
    void add_embedding_model(const std::string& id, const std::string& description, EmbeddingModelFactory f);
    void add_tokenizer(const std::string& id, const std::string& description, TokenizerFactory f);
    void add_verifier(const std::string& id, const std::string& description, VerifierFactory f);
    void add_transcriber(const std::string& id, const std::string& description, TranscriberFactory f);
    void add_segmenter(const std::string& id, const std::string& description, SegmenterFactory f);

    std::unique_ptr<IFrameSource> create_frame_source(const IndexingOptions& options) const;
    std::unique_ptr<IShotDetector> create_shot_detector(const ModelSpec& spec, const RuntimeOptions& rt) const;
    std::shared_ptr<IEmbeddingModel> create_embedding_model(const ModelSpec& spec, const RuntimeOptions& rt) const;
    std::unique_ptr<ITokenizer> create_tokenizer(const Json& params, const ModelSpec& spec) const;
    // Returns nullptr for the "none" verifier.
    std::shared_ptr<IVerifier> create_verifier(const ModelSpec& spec, const RuntimeOptions& rt) const;
    // Returns nullptr for the "none" transcriber.
    std::shared_ptr<ITranscriber> create_transcriber(const ModelSpec& spec, const RuntimeOptions& rt) const;
    // Returns nullptr for the "none" segmenter.
    std::shared_ptr<ISegmenter> create_segmenter(const ModelSpec& spec, const RuntimeOptions& rt) const;

    std::vector<BackendInfo> list() const;

private:
    template <class F>
    struct Entry {
        std::string description;
        F factory;
    };
    template <class F>
    using Table = std::map<std::string, Entry<F>>;

    template <class F>
    static const F& lookup(const Table<F>& table, const std::string& kind, const std::string& id);

    Table<FrameSourceFactory> frame_sources_;
    Table<ShotDetectorFactory> shot_detectors_;
    Table<EmbeddingModelFactory> embedding_models_;
    Table<TokenizerFactory> tokenizers_;
    Table<VerifierFactory> verifiers_;
    Table<TranscriberFactory> transcribers_;
    Table<SegmenterFactory> segmenters_;
};

// Registers every backend compiled into this build.
void register_builtin_backends(BackendRegistry& registry);

}  // namespace emai
