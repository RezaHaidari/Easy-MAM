#pragma once

#include <cstdint>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "describe/image_describer.h"
#include "describe/scene_describer.h"
#include "generate/text_generator.h"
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
//
// The same loaded model also answers free-form requests (ITextGenerator: emai_generate).
class LlamaMtmdVerifier final : public IVerifier,
                                public ISceneDescriber,
                                public IImageDescriber,
                                public ITextGenerator {
public:
    LlamaMtmdVerifier(const ModelSpec& spec, const RuntimeOptions& runtime);
    ~LlamaMtmdVerifier() override;

    std::string id() const override { return id_; }
    VerifyResult verify(const VerifyRequest& request, const CancelToken& cancel) override;
    ISceneDescriber* describer() override { return this; }
    IImageDescriber* image_describer() override { return this; }
    ITextGenerator* text_generator() override { return this; }
    bool supports_images() const override { return mtmd_ != nullptr; }
    GenerateOutcome generate_text(const GenerateRequest& request, const std::function<void(std::string_view)>& on_text,
                                  const CancelToken& cancel) override;
    ImageDescription describe_image(const ImageDescribeRequest& request, const CancelToken& cancel) override;
    SceneDescription describe(const DescribeRequest& request, const CancelToken& cancel) override;
    // Near-lossless mode: several segments decoded together as separate sequences. Each
    // step reads the weights once for all of them, so generation (bound by memory
    // bandwidth) gets much faster; every segment still sees only its own frames.
    int parallelism() const override { return parallel_; }
    // params.safety = false: the model's safety flags are dropped (see ISceneDescriber).
    bool reports_safety() const override { return safety_; }
    std::vector<DescribeOutcome> describe_batch(const std::vector<DescribeRequest>& requests,
                                                const CancelToken& cancel) override;
    // Frees the llama context (KV cache and compute buffers, often 1 GB+); weights and
    // the vision projector stay loaded and the context is re-created on the next request.
    bool release_buffers() override;

private:
    // The prompt: `head` is text before the frames, `tail` text after them.
    // `labels` = false for a still image (no timestamps).
    std::string build_prompt(const std::vector<VerifyFrame>& frames, const std::string& head, const std::string& tail,
                             bool labels = true) const;
    // `max_side`: frame size sent to the model (0 = params.image_max_side).
    std::string generate(const std::string& prompt, const std::vector<VerifyFrame>& frames, llama_sampler* grammar,
                         llama_sampler* chain, int max_tokens, const char* what, const CancelToken& cancel,
                         int max_side = 0);
    std::string generate_once(const std::string& prompt, const std::vector<VerifyFrame>& frames,
                              llama_sampler* grammar, llama_sampler* chain, int max_tokens, const char* what,
                              const CancelToken& cancel, int max_side);
    llama_sampler* image_grammar(bool with_objects, int max_objects);  // cached per shape
    // Evaluates the prompt, reusing the KV entries of a common prefix; returns the position after it.
    int32_t eval_prompt(const ::mtmd_input_chunks* chunks, int32_t& reused);
    // Decodes `n` text tokens into sequence `seq` from position `n_past` (advanced).
    void eval_tokens(const int32_t* tokens, size_t n, int32_t& n_past, int32_t seq, bool logits_last);
    std::string describe_prompt(const DescribeRequest& request) const;
    SceneDescription describe_locked(const DescribeRequest& request, const CancelToken& cancel);
    SceneDescription parse_description(std::string_view answer) const;  // honours safety_
    // Batched generation: one sequence per prompt, prompts' common prefix evaluated once.
    std::vector<std::string> generate_batch(const std::vector<std::string>& prompts,
                                            const std::vector<const std::vector<VerifyFrame>*>& frames,
                                            int max_tokens, const CancelToken& cancel);
    // Greedy choice constrained by `grammar`: only the best token is checked against the
    // grammar, the whole vocabulary only when it is rejected (same result, far fewer checks).
    int32_t sample_greedy(llama_sampler* grammar, int32_t logits_index = -1);
    llama_sampler* make_chain(const char* grammar) const;
    // Free-form generation: the chat prompt (system, history, user turn with its images).
    std::string chat_prompt(const GenerateRequest& request) const;
    GenerateOutcome generate_text_once(const GenerateRequest& request, const std::string& prompt,
                                       const std::function<void(std::string_view)>& on_text, bool& emitted,
                                       const CancelToken& cancel);
    void ensure_context(int64_t needed_tokens, int seqs = 1);  // caller holds mutex_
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
    bool safety_ = true;
    bool thinking_switch_ = false;  // the chat template can turn reasoning on and off (Qwen3, Qwen3.5)
    std::mutex mutex_;  // llama contexts are not thread-safe
    llama_model* model_ = nullptr;
    llama_context* ctx_ = nullptr;
    int64_t ctx_size_ = 0;
    int ctx_seqs_ = 0;   // sequences the context was created for
    int parallel_ = 1;   // segments described together (see parallelism())
    bool parallel_forced_ = false;  // set by params.parallel: no measuring
    // Measured cost per generated token (prefill included) of both paths; batching stays
    // on only when it is clearly faster on this machine.
    double single_seconds_ = 0, batch_seconds_ = 0;
    int64_t single_tokens_ = 0, batch_tokens_ = 0;
    bool parallel_decided_ = false;
    std::vector<int32_t> kv_prefix_;  // tokens of the first text chunk now in the KV cache
    std::string kv_image_id_;         // id of the image right after that chunk (still images)
    int32_t kv_image_end_ = 0;        // position after that image
    llama_sampler* verify_grammar_ = nullptr;
    llama_sampler* describe_grammar_ = nullptr;
    llama_sampler* verify_chain_ = nullptr;    // grammar + temperature (temperature > 0 only)
    llama_sampler* describe_chain_ = nullptr;
    mtmd_context* mtmd_ = nullptr;
    std::map<std::pair<bool, int>, llama_sampler*> image_grammars_;
};

}  // namespace emai
