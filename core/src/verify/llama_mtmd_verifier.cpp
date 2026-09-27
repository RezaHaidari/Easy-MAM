#include "verify/llama_mtmd_verifier.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <mutex>
#include <vector>

#include <llama.h>
#include <mtmd-helper.h>
#include <mtmd.h>

#include "common/error.h"
#include "common/log.h"
#include "common/memory.h"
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

// Splits a prompt template into the lines without placeholders (identical for every
// request) and the lines with them, so the fixed part can come first and be reused.
std::pair<std::string, std::string> split_template(const std::string& tmpl) {
    std::string fixed, varying;
    size_t pos = 0;
    while (pos <= tmpl.size()) {
        size_t end = tmpl.find('\n', pos);
        if (end == std::string::npos) end = tmpl.size();
        const std::string line = tmpl.substr(pos, end - pos);
        std::string& target = line.find("{{") == std::string::npos ? fixed : varying;
        target += line;
        target += '\n';
        pos = end + 1;
    }
    auto trim_blank = [](std::string& s) {
        while (!s.empty() && (s.back() == '\n' || s.back() == ' ')) s.pop_back();
        size_t i = 0;
        while (i < s.size() && s[i] == '\n') ++i;
        s.erase(0, i);
    };
    trim_blank(fixed);
    trim_blank(varying);
    return {fixed, varying};
}

// Tokens needed beyond the prompt, rounded so small differences reuse the context.
int64_t round_up(int64_t v, int64_t step) { return (v + step - 1) / step * step; }

}  // namespace

LlamaMtmdVerifier::LlamaMtmdVerifier(const ModelSpec& spec, const RuntimeOptions& runtime) : id_(spec.id) {
    init_backend_once();
    const Json& p = spec.params;
    max_tokens_ = get_or(p, "max_tokens", max_tokens_);
    describe_max_tokens_ = get_or(p, "describe_max_tokens", describe_max_tokens_);
    n_batch_ = std::max(256, get_or(p, "n_batch", n_batch_));
    // Compute buffers grow with the micro-batch; 512 keeps them small at little speed cost.
    n_ubatch_ = std::min(n_batch_, std::max(64, get_or(p, "n_ubatch", 512)));
    image_max_side_ = get_or(p, "image_max_side", image_max_side_);
    temperature_ = get_or(p, "temperature", temperature_);
    near_lossless_ = runtime.memory.near_lossless_enabled();
    const int gpu_layers = runtime.llama_gpu_layers.value_or(get_or(p, "n_gpu_layers", -1));
    threads_ = runtime.llama_threads > 0 ? runtime.llama_threads : compute_threads();
    n_ctx_max_ = get_or(p, "n_ctx", n_ctx_max_);

    const std::string model_path = path_to_utf8(spec.file("model", "model.gguf"));
    const std::string mmproj_path = path_to_utf8(spec.file("mmproj", "mmproj.gguf"));

    llama_model_params mp = llama_model_default_params();
    mp.n_gpu_layers = gpu_layers;
    model_ = llama_model_load_from_file(model_path.c_str(), mp);
    if (!model_) throw Error(ErrorCode::Model, "cannot load GGUF model: " + model_path);

    mtmd_context_params mcp = mtmd_context_params_default();
    mcp.use_gpu = gpu_layers != 0;
    mcp.n_threads = threads_;
    mcp.print_timings = false;
    mtmd_ = mtmd_init_from_file(mmproj_path.c_str(), model_, mcp);
    if (!mtmd_) throw Error(ErrorCode::Model, "cannot load vision projector: " + mmproj_path);
    if (!mtmd_support_vision(mtmd_)) throw Error(ErrorCode::Model, "model '" + id_ + "' has no vision support");

    const llama_vocab* vocab = llama_model_get_vocab(model_);
    verify_grammar_ = llama_sampler_init_grammar(vocab, verify_json_grammar(), "root");
    describe_grammar_ = llama_sampler_init_grammar(vocab, describe_json_grammar(), "root");
    if (!verify_grammar_ || !describe_grammar_) throw Error(ErrorCode::Internal, "invalid output grammar");
    if (temperature_ > 0.0f) {
        verify_chain_ = make_chain(verify_json_grammar());
        describe_chain_ = make_chain(describe_json_grammar());
    }
    log_info("verifier '{}' loaded (gpu layers {}, threads {}, {} KV cache)", id_, gpu_layers, threads_,
             near_lossless_ ? "8-bit" : "16-bit");
}

void LlamaMtmdVerifier::ensure_context(int64_t needed_tokens) {
    if (ctx_ && ctx_size_ >= needed_tokens) return;
    if (needed_tokens > n_ctx_max_) {
        throw Error(ErrorCode::Model, std::format("request needs {} tokens but n_ctx is {} (fewer or smaller frames?)",
                                                  needed_tokens, n_ctx_max_));
    }
    drop_context();
    const int64_t size = std::min<int64_t>(n_ctx_max_, std::max<int64_t>(2048, round_up(needed_tokens, 1024)));
    auto create = [&](bool quantized) {
        llama_context_params cp = llama_context_default_params();
        cp.n_ctx = static_cast<uint32_t>(size);
        cp.n_batch = static_cast<uint32_t>(n_batch_);
        cp.n_ubatch = static_cast<uint32_t>(n_ubatch_);
        cp.n_threads = threads_;
        cp.n_threads_batch = threads_;
        if (quantized) {
            // A quantized V cache needs flash attention.
            cp.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_ENABLED;
            cp.type_k = GGML_TYPE_Q8_0;
            cp.type_v = GGML_TYPE_Q8_0;
        }
        return llama_init_from_model(model_, cp);
    };
    ctx_ = near_lossless_ ? create(true) : nullptr;
    if (!ctx_) ctx_ = create(false);
    if (!ctx_) throw Error(ErrorCode::Model, std::format("cannot create a {}-token llama context (out of memory?)", size));
    ctx_size_ = size;
    log_debug("verifier '{}': {}-token context", id_, size);
}

void LlamaMtmdVerifier::drop_context() {
    if (ctx_) llama_free(ctx_);
    ctx_ = nullptr;
    ctx_size_ = 0;
    kv_prefix_.clear();
}

bool LlamaMtmdVerifier::release_buffers() {
    std::lock_guard lock(mutex_);
    if (!ctx_) return false;
    drop_context();
    log_debug("verifier '{}': context released", id_);
    return true;
}

llama_sampler* LlamaMtmdVerifier::make_chain(const char* grammar_text) const {
    llama_sampler_chain_params sp = llama_sampler_chain_default_params();
    llama_sampler* chain = llama_sampler_chain_init(sp);
    const llama_vocab* vocab = llama_model_get_vocab(model_);
    llama_sampler* grammar = llama_sampler_init_grammar(vocab, grammar_text, "root");
    if (!grammar) {
        llama_sampler_free(chain);
        throw Error(ErrorCode::Internal, "invalid output grammar");
    }
    llama_sampler_chain_add(chain, grammar);
    llama_sampler_chain_add(chain, llama_sampler_init_temp(temperature_));
    llama_sampler_chain_add(chain, llama_sampler_init_dist(1234));
    return chain;
}

LlamaMtmdVerifier::~LlamaMtmdVerifier() {
    for (llama_sampler* s : {verify_grammar_, describe_grammar_, verify_chain_, describe_chain_}) {
        if (s) llama_sampler_free(s);
    }
    if (mtmd_) mtmd_free(mtmd_);
    drop_context();
    if (model_) llama_model_free(model_);
}

std::string LlamaMtmdVerifier::build_prompt(const std::vector<VerifyFrame>& frames, const std::string& head,
                                            const std::string& tail) const {
    std::string user = head;
    if (!user.empty()) user += "\n\n";
    for (const VerifyFrame& f : frames) {
        user += frame_label(f.time_sec);
        user += "\n";
        user += mtmd_default_marker();
        user += "\n";
    }
    user += tail;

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

int32_t LlamaMtmdVerifier::eval_prompt(const mtmd_input_chunks* chunks, int32_t& reused) {
    reused = 0;
    llama_memory_t mem = llama_get_memory(ctx_);
    const size_t n_chunks = mtmd_input_chunks_size(chunks);
    const mtmd_input_chunk* first = n_chunks > 0 ? mtmd_input_chunks_get(chunks, 0) : nullptr;
    size_t n_first = 0;
    const llama_token* first_tokens = first && mtmd_input_chunk_get_type(first) == MTMD_INPUT_CHUNK_TYPE_TEXT
                                          ? mtmd_input_chunk_get_tokens_text(first, &n_first)
                                          : nullptr;

    // Tokens of the leading text already in the KV cache from the previous request.
    size_t keep = 0;
    if (near_lossless_ && first_tokens && n_chunks > 1) {
        while (keep < n_first && keep < kv_prefix_.size() && kv_prefix_[keep] == first_tokens[keep]) ++keep;
    }
    if (keep > 0 && !llama_memory_seq_rm(mem, 0, static_cast<llama_pos>(keep), -1)) keep = 0;
    if (keep == 0) llama_memory_clear(mem, true);
    kv_prefix_.clear();

    llama_pos n_past = 0;
    size_t start_chunk = 0;
    if (keep > 0) {
        // Evaluate the rest of the leading text by hand, then continue with the chunk helper.
        n_past = static_cast<llama_pos>(keep);
        llama_batch batch = llama_batch_init(n_batch_, 0, 1);
        struct Guard {
            llama_batch& b;
            ~Guard() { llama_batch_free(b); }
        } guard{batch};
        for (size_t i = keep; i < n_first;) {
            batch.n_tokens = 0;
            for (; i < n_first && batch.n_tokens < n_batch_; ++i, ++batch.n_tokens) {
                batch.token[batch.n_tokens] = first_tokens[i];
                batch.pos[batch.n_tokens] = n_past++;
                batch.n_seq_id[batch.n_tokens] = 1;
                batch.seq_id[batch.n_tokens][0] = 0;
                batch.logits[batch.n_tokens] = 0;
            }
            if (batch.n_tokens > 0 && llama_decode(ctx_, batch) != 0) {
                throw Error(ErrorCode::Model, "failed to evaluate the prompt");
            }
        }
        reused = static_cast<int32_t>(keep);
        start_chunk = 1;
    }
    for (size_t c = start_chunk; c < n_chunks; ++c) {
        llama_pos next = n_past;
        if (mtmd_helper_eval_chunk_single(mtmd_, ctx_, mtmd_input_chunks_get(chunks, c), n_past, 0, n_batch_,
                                          c + 1 == n_chunks, &next) != 0) {
            throw Error(ErrorCode::Model, "failed to evaluate the prompt");
        }
        n_past = next;
    }
    if (first_tokens) kv_prefix_.assign(first_tokens, first_tokens + n_first);
    return n_past;
}

int32_t LlamaMtmdVerifier::sample_greedy(llama_sampler* grammar) {
    const float* logits = llama_get_logits_ith(ctx_, -1);
    const llama_vocab* vocab = llama_model_get_vocab(model_);
    const int32_t n_vocab = llama_vocab_n_tokens(vocab);
    llama_token best = static_cast<llama_token>(std::max_element(logits, logits + n_vocab) - logits);

    llama_token_data one{best, logits[best], 0.0f};
    llama_token_data_array single{&one, 1, -1, false};
    llama_sampler_apply(grammar, &single);
    if (!std::isinf(single.data[0].logit)) {
        llama_sampler_accept(grammar, best);
        return best;
    }
    thread_local std::vector<llama_token_data> cur;
    cur.resize(static_cast<size_t>(n_vocab));
    for (llama_token t = 0; t < n_vocab; ++t) cur[static_cast<size_t>(t)] = {t, logits[t], 0.0f};
    llama_token_data_array all{cur.data(), cur.size(), -1, false};
    llama_sampler_apply(grammar, &all);
    float best_logit = -INFINITY;
    for (size_t i = 0; i < all.size; ++i) {
        if (all.data[i].logit > best_logit) {
            best_logit = all.data[i].logit;
            best = all.data[i].id;
        }
    }
    llama_sampler_accept(grammar, best);
    return best;
}

std::string LlamaMtmdVerifier::generate_once(const std::string& prompt, const std::vector<VerifyFrame>& frames,
                                             llama_sampler* grammar, llama_sampler* chain, int max_tokens,
                                             const char* what, const CancelToken& cancel) {
    using Clock = std::chrono::steady_clock;
    const auto t0 = Clock::now();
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

    const int64_t prompt_tokens = static_cast<int64_t>(mtmd_helper_get_n_tokens(cleanup.chunks));
    ensure_context(prompt_tokens + max_tokens + 16);
    int32_t reused = 0;
    llama_pos n_past = eval_prompt(cleanup.chunks, reused);
    const auto t1 = Clock::now();

    llama_sampler* sampler = chain ? chain : grammar;
    llama_sampler_reset(sampler);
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
    int depth = 0, generated = 0;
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
        const llama_token token = chain ? llama_sampler_sample(chain, ctx_, -1) : sample_greedy(grammar);
        ++generated;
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
    const auto t2 = Clock::now();
    const double prefill = std::chrono::duration<double>(t1 - t0).count();
    const double gen = std::chrono::duration<double>(t2 - t1).count();
    log_info("{}: {} prompt tokens ({} reused, {} frames) in {:.1f} s; {} tokens in {:.1f} s ({:.1f} tok/s)", what,
             prompt_tokens, reused, frames.size(), prefill, generated, gen, gen > 0 ? generated / gen : 0.0);
    return out;
}

std::string LlamaMtmdVerifier::generate(const std::string& prompt, const std::vector<VerifyFrame>& frames,
                                        llama_sampler* grammar, llama_sampler* chain, int max_tokens,
                                        const char* what, const CancelToken& cancel) {
    try {
        return generate_once(prompt, frames, grammar, chain, max_tokens, what, cancel);
    } catch (const Cancelled&) {
        throw;
    } catch (const Error& e) {
        // A failed GPU command (typically out of memory) leaves the backend unusable, and
        // every later request would fail too: start over with a fresh, leaner context once.
        log_warn("{} failed ({}); retrying with a fresh context", what, e.what());
        drop_context();
        release_free_heap();
        const int saved = n_ubatch_;
        n_ubatch_ = std::max(64, n_ubatch_ / 2);
        try {
            std::string out = generate_once(prompt, frames, grammar, chain, max_tokens, what, cancel);
            n_ubatch_ = saved;
            return out;
        } catch (...) {
            n_ubatch_ = saved;
            drop_context();  // the next request starts clean
            throw;
        }
    }
}

VerifyResult LlamaMtmdVerifier::verify(const VerifyRequest& request, const CancelToken& cancel) {
    if (request.frames.empty()) throw Error(ErrorCode::InvalidArgument, "verification needs at least one frame");
    std::lock_guard lock(mutex_);
    std::string prompt;
    if (near_lossless_) {
        auto [fixed, varying] = split_template(request.prompt_template);
        VerifyRequest head = request, tail = request;
        head.prompt_template = fixed;
        tail.prompt_template = varying;
        prompt = build_prompt(request.frames, render_verify_prompt(head), render_verify_prompt(tail));
    } else {
        prompt = build_prompt(request.frames, "", render_verify_prompt(request));
    }
    const std::string answer =
        generate(prompt, request.frames, verify_grammar_, verify_chain_, max_tokens_, "verify", cancel);
    log_debug("verifier answer: {}", answer);
    return parse_verify_response(answer, request);
}

SceneDescription LlamaMtmdVerifier::describe(const DescribeRequest& request, const CancelToken& cancel) {
    if (request.frames.empty()) throw Error(ErrorCode::InvalidArgument, "description needs at least one frame");
    std::lock_guard lock(mutex_);
    std::string prompt;
    if (near_lossless_) {
        auto [fixed, varying] = split_template(request.prompt_template);
        DescribeRequest head = request, tail = request;
        head.prompt_template = fixed;
        tail.prompt_template = varying;
        prompt = build_prompt(request.frames, render_describe_prompt(head), render_describe_prompt(tail));
    } else {
        prompt = build_prompt(request.frames, "", render_describe_prompt(request));
    }
    const std::string answer =
        generate(prompt, request.frames, describe_grammar_, describe_chain_, describe_max_tokens_, "describe", cancel);
    log_debug("describer answer: {}", answer);
    return parse_scene_description(answer);
}

}  // namespace emai
