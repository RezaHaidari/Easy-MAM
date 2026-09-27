#pragma once

#include <functional>
#include <memory>
#include <string>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "embed/embedding_model.h"
#include "embed/text_cache.h"
#include "index/data_cache.h"
#include "registry/registry.h"
#include "transcribe/transcriber.h"
#include "verify/verifier.h"

namespace emai {

// Everything a job needs, resolved by the Engine when the job starts.
struct JobContext {
    const BackendRegistry* registry = nullptr;
    std::shared_ptr<const EngineConfig> config;
    PipelineConfig pipeline;

    std::shared_ptr<IEmbeddingModel> encoder;  // nullptr when no frame encoder is configured
    std::string encoder_key;  // cache key of the active encoder

    ModelSpec shot_spec;
    std::string shot_key;  // cache key of the shot detector (id + params hash)

    // Lazily loads the verifier (VLM loading is expensive); returns nullptr when none is configured.
    std::function<std::shared_ptr<IVerifier>()> verifier;
    // Lazily loads the speech transcriber; nullptr when none is configured.
    std::function<std::shared_ptr<ITranscriber>()> transcriber;
    TextEmbeddingCache* text_cache = nullptr;
    DataCache* data = nullptr;  // optional: cached embedding indexes and scripts

    // The file the AI stages decode: the proxy when one exists and proxies are used
    // for analysis, otherwise the original. `need_audio` skips a silent proxy.
    fs::path analysis_media(const VideoStore& store, const fs::path& original, bool need_audio = false) const {
        const ProxyOptions& po = pipeline.indexing.proxy;
        if (!po.enabled || !po.use_for_analysis || !store.has_proxy()) return original;
        try {
            if (need_audio && !store.load_proxy().has_audio) return original;
        } catch (const Error&) {
            return original;
        }
        return store.proxy_file();
    }

    std::shared_ptr<const EmbeddingIndex> load_embeddings(const VideoStore& store) const {
        return data ? data->embeddings(store, encoder_key)
                    : std::make_shared<const EmbeddingIndex>(store.load_embeddings(encoder_key));
    }
};

}  // namespace emai
