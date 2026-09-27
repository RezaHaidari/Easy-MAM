#pragma once

#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "describe/scene_describer.h"
#include "verify/verifier.h"

struct llama_model;
struct llama_context;
struct llama_sampler;
struct mtmd_context;
struct mtmd_input_chunks;

namespace emai {

// Vision-language verifier running a GGUF model (Qwen3-VL, Gemma 3/4, ...)
// in-process through llama.cpp's libmtmd. Frames are passed as images
// interleaved with their timestamps; the answer is constrained to JSON with a
// GBNF grammar, so parsing never depends on the model's formatting habits.
//
// params: model, mmproj, n_ctx (upper bound), n_batch, n_gpu_layers, max_tokens, temperature, image_max_side
//
// Memory: the context (KV cache) is sized to each request rather than to n_ctx, and
// re-created only when a request needs more. In near-lossless mode the KV cache is
// 8-bit, and the fixed part of the instruction goes before the frames so its KV
// entries are reused by the next request (only the frames and the rest are evaluated).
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
    // The prompt: `head` is text before the frames, `tail` text after them.
    std::string build_prompt(const std::vector<VerifyFrame>& frames, const std::string& head,
                             const std::string& tail) const;
    std::string generate(const std::string& prompt, const std::vector<VerifyFrame>& frames, llama_sampler* grammar,
                         llama_sampler* chain, int max_tokens, const char* what, const CancelToken& cancel);
    std::string generate_once(const std::string& prompt, const std::vector<VerifyFrame>& frames,
                              llama_sampler* grammar, llama_sampler* chain, int max_tokens, const char* what,
                              const CancelToken& cancel);
    // Evaluates the prompt, reusing the KV entries of a common prefix; returns the position after it.
    int32_t eval_prompt(const ::mtmd_input_chunks* chunks, int32_t& reused);
    // Greedy choice constrained by `grammar`: only the best token is checked against the
    // grammar, the whole vocabulary only when it is rejected (same result, far fewer checks).
    int32_t sample_greedy(llama_sampler* grammar);
    llama_sampler* make_chain(const char* grammar) const;
    void ensure_context(int64_t needed_tokens);  // caller holds mutex_
    void drop_context();                        // caller holds mutex_

    std::string id_;
    int max_tokens_ = 256;
    int describe_max_tokens_ = 900;
    int n_batch_ = 1024;
    int n_ubatch_ = 512;
    int image_max_side_ = 448;
    float temperature_ = 0.0f;
    int n_ctx_max_ = 8192;
    int threads_ = 1;
    bool near_lossless_ = false;
    std::mutex mutex_;  // llama contexts are not thread-safe
    llama_model* model_ = nullptr;
    llama_context* ctx_ = nullptr;
    int64_t ctx_size_ = 0;
    std::vector<int32_t> kv_prefix_;  // tokens of the first text chunk now in the KV cache
    llama_sampler* verify_grammar_ = nullptr;
    llama_sampler* describe_grammar_ = nullptr;
    llama_sampler* verify_chain_ = nullptr;    // grammar + temperature (temperature > 0 only)
    llama_sampler* describe_chain_ = nullptr;
    mtmd_context* mtmd_ = nullptr;
};

}  // namespace emai
