#include "registry/registry.h"

#include "common/error.h"

namespace emai {

template <class F>
const F& BackendRegistry::lookup(const Table<F>& table, const std::string& kind, const std::string& id) {
    const auto it = table.find(id);
    if (it == table.end()) {
        std::string available;
        for (const auto& [name, _] : table) available += (available.empty() ? "" : ", ") + name;
        throw Error(ErrorCode::Unsupported,
                    "unknown " + kind + " backend '" + id + "' (available: " + available + ")");
    }
    return it->second.factory;
}

BackendRegistry BackendRegistry::with_builtins() {
    BackendRegistry r;
    register_builtin_backends(r);
    return r;
}

void BackendRegistry::add_frame_source(const std::string& id, const std::string& d, FrameSourceFactory f) {
    frame_sources_[id] = {d, std::move(f)};
}
void BackendRegistry::add_shot_detector(const std::string& id, const std::string& d, ShotDetectorFactory f) {
    shot_detectors_[id] = {d, std::move(f)};
}
void BackendRegistry::add_embedding_model(const std::string& id, const std::string& d, EmbeddingModelFactory f) {
    embedding_models_[id] = {d, std::move(f)};
}
void BackendRegistry::add_tokenizer(const std::string& id, const std::string& d, TokenizerFactory f) {
    tokenizers_[id] = {d, std::move(f)};
}
void BackendRegistry::add_verifier(const std::string& id, const std::string& d, VerifierFactory f) {
    verifiers_[id] = {d, std::move(f)};
}

void BackendRegistry::add_transcriber(const std::string& id, const std::string& d, TranscriberFactory f) {
    transcribers_[id] = {d, std::move(f)};
}

void BackendRegistry::add_segmenter(const std::string& id, const std::string& d, SegmenterFactory f) {
    segmenters_[id] = {d, std::move(f)};
}

std::unique_ptr<IFrameSource> BackendRegistry::create_frame_source(const IndexingOptions& options) const {
    return lookup(frame_sources_, "decoder", options.decoder)(options);
}

std::unique_ptr<IShotDetector> BackendRegistry::create_shot_detector(const ModelSpec& spec,
                                                                     const RuntimeOptions& rt) const {
    return lookup(shot_detectors_, "shot_detector", spec.backend)(spec, rt);
}

std::shared_ptr<IEmbeddingModel> BackendRegistry::create_embedding_model(const ModelSpec& spec,
                                                                         const RuntimeOptions& rt) const {
    return lookup(embedding_models_, "frame_encoder", spec.backend)(spec, rt, *this);
}

std::unique_ptr<ITokenizer> BackendRegistry::create_tokenizer(const Json& params, const ModelSpec& spec) const {
    const std::string type = get_or<std::string>(params, "type", "");
    return lookup(tokenizers_, "tokenizer", type)(params, spec);
}

std::shared_ptr<IVerifier> BackendRegistry::create_verifier(const ModelSpec& spec, const RuntimeOptions& rt) const {
    return lookup(verifiers_, "verifier", spec.backend)(spec, rt);
}

std::shared_ptr<ITranscriber> BackendRegistry::create_transcriber(const ModelSpec& spec,
                                                                  const RuntimeOptions& rt) const {
    return lookup(transcribers_, "transcriber", spec.backend)(spec, rt);
}

std::shared_ptr<ISegmenter> BackendRegistry::create_segmenter(const ModelSpec& spec, const RuntimeOptions& rt) const {
    return lookup(segmenters_, "segmenter", spec.backend)(spec, rt);
}

std::vector<BackendInfo> BackendRegistry::list() const {
    std::vector<BackendInfo> out;
    auto add = [&out](const auto& table, const char* kind) {
        for (const auto& [id, entry] : table) out.push_back({kind, id, entry.description});
    };
    add(frame_sources_, "decoder");
    add(shot_detectors_, "shot_detector");
    add(embedding_models_, "frame_encoder");
    add(tokenizers_, "tokenizer");
    add(verifiers_, "verifier");
    add(transcribers_, "transcriber");
    add(segmenters_, "segmenter");
    return out;
}

}  // namespace emai
