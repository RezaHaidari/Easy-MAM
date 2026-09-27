#include "verify/llama_mtmd_verifier.h"

#include <algorithm>
#include <mutex>
#include <thread>
#include <vector>

#include <llama.h>
#include <mtmd-helper.h>
#include <mtmd.h>

#include "common/error.h"
#include "common/log.h"
#include "verify/verify_prompt.h"

namespace emai {
namespace {

void forward_llama_log(ggml_log_level level, const char* text, void*) {
    if (!text) return;
    std::string_view msg(text);
    while (!msg.empty() && (msg.back() == '\n' || msg.back() == '\r')) msg.remove_suffix(1);
    if (msg.empty()) return;
    if (level == GGML_LOG_LEVEL_ERROR) {
        Log::write(LogLevel::Error, msg);
    } else if (Log::enabled(LogLevel::Debug)) {
        Log::write(LogLevel::Debug, msg);
    }
}

void init_backend_once() {
    static std::once_flag once;
    std::call_once(once, [] {
        llama_log_set(forward_llama_log, nullptr);
        mtmd_log_set(forward_llama_log, nullptr);
        llama_backend_init();
    });
}

std::string chatml(const std::string& user) {
    return "<|im_start|>user\n" + user + "<|im_end|>\n<|im_start|>assistant\n";
}

}  // namespace

LlamaMtmdVerifier::LlamaMtmdVerifier(const ModelSpec& spec, const RuntimeOptions& runtime) : id_(spec.id) {
    init_backend_once();
    const Json& p = spec.params;
    max_tokens_ = get_or(p, "max_tokens", max_tokens_);
    describe_max_tokens_ = get_or(p, "describe_max_tokens", describe_max_tokens_);
    n_batch_ = std::max(256, get_or(p, "n_batch", n_batch_));
    image_max_side_ = get_or(p, "image_max_side", image_max_side_);
    temperature_ = get_or(p, "temperature", temperature_);
    const int gpu_layers = runtime.llama_gpu_layers.value_or(get_or(p, "n_gpu_layers", -1));
    const int threads = runtime.llama_threads > 0 ? runtime.llama_threads
                                                  : static_cast<int>(std::max(1u, std::thread::hardware_concurrency()));
    threads_ = threads;
    n_ctx_ = get_or(p, "n_ctx", n_ctx_);

    const std::string model_path = path_to_utf8(spec.file("model", "model.gguf"));
    const std::string mmproj_path = path_to_utf8(spec.file("mmproj", "mmproj.gguf"));

    llama_model_params mp = llama_model_default_params();
    mp.n_gpu_layers = gpu_layers;
    model_ = llama_model_load_from_file(model_path.c_str(), mp);
    if (!model_) throw Error(ErrorCode::Model, "cannot load GGUF model: " + model_path);

    ensure_context();  // fail early on an impossible n_ctx

    mtmd_context_params mcp = mtmd_context_params_default();
    mcp.use_gpu = gpu_layers != 0;
    mcp.n_threads = threads;
    mcp.print_timings = false;
    mtmd_ = mtmd_init_from_file(mmproj_path.c_str(), model_, mcp);
    if (!mtmd_) throw Error(ErrorCode::Model, "cannot load vision projector: " + mmproj_path);
    if (!mtmd_support_vision(mtmd_)) throw Error(ErrorCode::Model, "model '" + id_ + "' has no vision support");

    sampler_ = make_sampler(verify_json_grammar());
    describe_sampler_ = make_sampler(describe_json_grammar());
    log_info("verifier '{}' loaded (gpu layers {}, threads {})", id_, gpu_layers, threads);
}

void LlamaMtmdVerifier::ensure_context() {
    if (ctx_) return;
    llama_context_params cp = llama_context_default_params();
    cp.n_ctx = static_cast<uint32_t>(n_ctx_);
    cp.n_batch = static_cast<uint32_t>(n_batch_);
    cp.n_ubatch = static_cast<uint32_t>(n_batch_);
    cp.n_threads = threads_;
    cp.n_threads_batch = threads_;
    ctx_ = llama_init_from_model(model_, cp);
    if (!ctx_) throw Error(ErrorCode::Model, "cannot create llama context (try a smaller n_ctx)");
}

bool LlamaMtmdVerifier::release_buffers() {
    std::lock_guard lock(mutex_);
    if (!ctx_) return false;
    llama_free(ctx_);
    ctx_ = nullptr;
    log_debug("verifier '{}': context released", id_);
    return true;
}

llama_sampler* LlamaMtmdVerifier::make_sampler(const char* grammar_text) const {
    llama_sampler_chain_params sp = llama_sampler_chain_default_params();
    llama_sampler* chain = llama_sampler_chain_init(sp);
    const llama_vocab* vocab = llama_model_get_vocab(model_);
    llama_sampler* grammar = llama_sampler_init_grammar(vocab, grammar_text, "root");
    if (!grammar) {
        llama_sampler_free(chain);
        throw Error(ErrorCode::Internal, "invalid output grammar");
    }
    llama_sampler_chain_add(chain, grammar);
    if (temperature_ > 0.0f) {
        llama_sampler_chain_add(chain, llama_sampler_init_temp(temperature_));
        llama_sampler_chain_add(chain, llama_sampler_init_dist(1234));
    } else {
        llama_sampler_chain_add(chain, llama_sampler_init_greedy());
    }
    return chain;
}

LlamaMtmdVerifier::~LlamaMtmdVerifier() {
    if (describe_sampler_) llama_sampler_free(describe_sampler_);
    if (sampler_) llama_sampler_free(sampler_);
    if (mtmd_) mtmd_free(mtmd_);
    if (ctx_) llama_free(ctx_);
    if (model_) llama_model_free(model_);
}

std::string LlamaMtmdVerifier::build_prompt(const std::vector<VerifyFrame>& frames, const std::string& instruction) const {
    std::string user;
    for (const VerifyFrame& f : frames) {
        user += frame_label(f.time_sec);
        user += "\n";
        user += mtmd_default_marker();
        user += "\n";
    }
    user += instruction;

    const char* tmpl = llama_model_chat_template(model_, nullptr);
    if (!tmpl) return chatml(user);
    llama_chat_message msg{"user", user.c_str()};
    std::vector<char> buf(user.size() * 2 + 1024);
    int32_t n = llama_chat_apply_template(tmpl, &msg, 1, true, buf.data(), static_cast<int32_t>(buf.size()));
    if (n > static_cast<int32_t>(buf.size())) {
        buf.resize(static_cast<size_t>(n) + 1);
        n = llama_chat_apply_template(tmpl, &msg, 1, true, buf.data(), static_cast<int32_t>(buf.size()));
    }
    if (n < 0) return chatml(user);  // template not recognised by llama.cpp: ChatML is the common default
    return std::string(buf.data(), static_cast<size_t>(n));
}

std::string LlamaMtmdVerifier::generate(const std::string& prompt, const std::vector<VerifyFrame>& frames,
                                        llama_sampler* sampler, int max_tokens, const CancelToken& cancel) {
    ensure_context();
    llama_memory_clear(llama_get_memory(ctx_), true);
    llama_sampler_reset(sampler);

    std::vector<mtmd_bitmap*> bitmaps;
    struct Cleanup {
        std::vector<mtmd_bitmap*>& b;
        mtmd_input_chunks* chunks = nullptr;
        ~Cleanup() {
            for (auto* x : b) mtmd_bitmap_free(x);
            if (chunks) mtmd_input_chunks_free(chunks);
        }
    } cleanup{bitmaps};

    for (const VerifyFrame& f : frames) {
        const ImageRGB8 img = fit_within(f.image, image_max_side_);
        bitmaps.push_back(mtmd_bitmap_init(static_cast<uint32_t>(img.width), static_cast<uint32_t>(img.height),
                                           img.pixels.data()));
    }
    cleanup.chunks = mtmd_input_chunks_init();
    mtmd_input_text text{prompt.c_str(), prompt.size(), true, true};
    const int32_t tok = mtmd_tokenize(mtmd_, cleanup.chunks, &text, const_cast<const mtmd_bitmap**>(bitmaps.data()),
                                      bitmaps.size());
    if (tok != 0) throw Error(ErrorCode::Model, "multimodal tokenization failed (code " + std::to_string(tok) + ")");
    cancel.throw_if_cancelled();

    llama_pos n_past = 0;
    if (mtmd_helper_eval_chunks(mtmd_, ctx_, cleanup.chunks, 0, 0, n_batch_, true, &n_past) != 0) {
        throw Error(ErrorCode::Model, "failed to evaluate the prompt (context too small?)");
    }

    const llama_vocab* vocab = llama_model_get_vocab(model_);
    llama_batch batch = llama_batch_init(1, 0, 1);
    struct BatchGuard {
        llama_batch& b;
        ~BatchGuard() { llama_batch_free(b); }
    } guard{batch};

    std::string out;
    char piece[256];
    // Track JSON nesting outside of strings so generation stops right after the
    // closing brace (the grammar allows nothing else afterwards).
    int depth = 0;
    bool in_string = false, escaped = false, complete = false;
    auto feed = [&](std::string_view text) {
        for (char c : text) {
            if (in_string) {
                if (escaped) escaped = false;
                else if (c == '\\') escaped = true;
                else if (c == '"') in_string = false;
            } else if (c == '"') {
                in_string = true;
            } else if (c == '{') {
                ++depth;
            } else if (c == '}' && depth > 0 && --depth == 0) {
                complete = true;
            }
        }
    };
    for (int i = 0; i < max_tokens && !complete; ++i) {
        cancel.throw_if_cancelled();
        const llama_token token = llama_sampler_sample(sampler, ctx_, -1);
        if (llama_vocab_is_eog(vocab, token)) break;
        const int32_t n = llama_token_to_piece(vocab, token, piece, sizeof(piece), 0, false);
        if (n > 0) {
            out.append(piece, static_cast<size_t>(n));
            feed(std::string_view(piece, static_cast<size_t>(n)));
        }
        if (complete) break;
        batch.n_tokens = 1;
        batch.token[0] = token;
        batch.pos[0] = n_past++;
        batch.n_seq_id[0] = 1;
        batch.seq_id[0][0] = 0;
        batch.logits[0] = 1;
        if (llama_decode(ctx_, batch) != 0) throw Error(ErrorCode::Model, "decode failed during generation");
    }
    return out;
}

VerifyResult LlamaMtmdVerifier::verify(const VerifyRequest& request, const CancelToken& cancel) {
    if (request.frames.empty()) throw Error(ErrorCode::InvalidArgument, "verification needs at least one frame");
    std::lock_guard lock(mutex_);
    const std::string prompt = build_prompt(request.frames, render_verify_prompt(request));
    const std::string answer = generate(prompt, request.frames, sampler_, max_tokens_, cancel);
    log_debug("verifier answer: {}", answer);
    return parse_verify_response(answer, request);
}

SceneDescription LlamaMtmdVerifier::describe(const DescribeRequest& request, const CancelToken& cancel) {
    if (request.frames.empty()) throw Error(ErrorCode::InvalidArgument, "description needs at least one frame");
    std::lock_guard lock(mutex_);
    const std::string prompt = build_prompt(request.frames, render_describe_prompt(request));
    const std::string answer = generate(prompt, request.frames, describe_sampler_, describe_max_tokens_, cancel);
    log_debug("describer answer: {}", answer);
    return parse_scene_description(answer);
}

}  // namespace emai
