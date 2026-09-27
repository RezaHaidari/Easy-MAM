#pragma once

#include <memory>
#include <mutex>
#include <string>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "describe/scene_describer.h"
#include "verify/verifier.h"

struct llama_model;
struct llama_context;
struct llama_sampler;
struct mtmd_context;

namespace emai {

// Vision-language verifier running a GGUF model (Qwen3-VL, Gemma 3/4, ...)
// in-process through llama.cpp's libmtmd. Frames are passed as images
// interleaved with their timestamps; the answer is constrained to JSON with a
// GBNF grammar, so parsing never depends on the model's formatting habits.
//
// params: model, mmproj, n_ctx, n_batch, n_gpu_layers, max_tokens, temperature, image_max_side
class LlamaMtmdVerifier final : public IVerifier, public ISceneDescriber {
public:
    LlamaMtmdVerifier(const ModelSpec& spec, const RuntimeOptions& runtime);
    ~LlamaMtmdVerifier() override;

    std::string id() const override { return id_; }
    VerifyResult verify(const VerifyRequest& request, const CancelToken& cancel) override;
    ISceneDescriber* describer() override { return this; }
    SceneDescription describe(const DescribeRequest& request, const CancelToken& cancel) override;
    // Frees the llama context (KV cache and compute buffers, often 1 GB+); weights and
    // the vision projector stay loaded and the context is re-created on the next request.
    bool release_buffers() override;

private:
    std::string build_prompt(const std::vector<VerifyFrame>& frames, const std::string& instruction) const;
    std::string generate(const std::string& prompt, const std::vector<VerifyFrame>& frames, llama_sampler* sampler,
                         int max_tokens, const CancelToken& cancel);
    llama_sampler* make_sampler(const char* grammar) const;
    void ensure_context();  // caller holds mutex_

    std::string id_;
    int max_tokens_ = 256;
    int describe_max_tokens_ = 900;
    int n_batch_ = 1024;
    int image_max_side_ = 448;
    float temperature_ = 0.0f;
    int n_ctx_ = 8192;
    int threads_ = 1;
    std::mutex mutex_;  // llama contexts are not thread-safe
    llama_model* model_ = nullptr;
    llama_context* ctx_ = nullptr;
    llama_sampler* sampler_ = nullptr;           // verification grammar
    llama_sampler* describe_sampler_ = nullptr;  // scene description grammar
    mtmd_context* mtmd_ = nullptr;
};

}  // namespace emai
