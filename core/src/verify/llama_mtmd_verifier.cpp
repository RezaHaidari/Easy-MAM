#include "verify/llama_mtmd_verifier.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>
#include <mutex>
#include <vector>

#include <ggml-backend.h>
#include <llama.h>
#include <mtmd-helper.h>
#include <mtmd.h>

#include "common/error.h"
#include "common/log.h"
#include "common/memory.h"
#include "generate/generate_text.h"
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

// Follows JSON nesting (objects and lists) outside strings, so generation stops right
// after the outermost value closes (the grammar allows nothing else afterwards).
struct JsonEnd {
    int depth = 0;
    bool in_string = false, escaped = false, complete = false;
    void feed(std::string_view text) {
        for (char c : text) {
            if (in_string) {
                if (escaped) escaped = false;
                else if (c == '\\') escaped = true;
                else if (c == '"') in_string = false;
            } else if (c == '"') {
                in_string = true;
            } else if (c == '{' || c == '[') {
                ++depth;
            } else if ((c == '}' || c == ']') && depth > 0 && --depth == 0) {
                complete = true;
            }
        }
    }
};

constexpr int64_t kMiB = int64_t{1} << 20;

// Segments to decode together: more on machines with more memory, fewer when the GPU has
// little room left after the weights (each extra sequence needs its own KV cache).
int choose_parallelism(bool near_lossless) {
    if (!near_lossless) return 1;  // exact mode: batched matrix products are not bit-identical
    const int64_t physical = physical_memory_bytes();
    // Phones: every extra sequence costs its own KV cache, which a 2-3 GB app limit has
    // no room for.
    if (app_memory_limited() && physical < 4 * 1024 * kMiB) return 1;
    int p = physical > 0 && physical <= 9 * 1024 * kMiB ? 2 : physical > 0 && physical <= 17 * 1024 * kMiB ? 3 : 4;
    if (ggml_backend_dev_t dev = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_GPU)) {
        size_t free = 0, total = 0;
        ggml_backend_dev_memory(dev, &free, &total);
        const int64_t room = static_cast<int64_t>(free);
        while (p > 1 && room > 0 && room < 768 * kMiB + (p - 1) * 400 * kMiB) --p;
    }
    return p;
}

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
    safety_ = get_or(p, "safety", safety_);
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
    const char* tmpl = llama_model_chat_template(model_, nullptr);
    thinking_switch_ = tmpl && std::strstr(tmpl, "enable_thinking") != nullptr;
    parallel_forced_ = p.contains("parallel");
    parallel_ = std::max(1, get_or(p, "parallel", choose_parallelism(near_lossless_)));
    log_info("verifier '{}' loaded (gpu layers {}, threads {}, {} KV cache, {} segment(s) at once)", id_, gpu_layers,
             threads_, near_lossless_ ? "8-bit" : "16-bit", parallel_);
}

void LlamaMtmdVerifier::ensure_context(int64_t needed_tokens, int seqs) {
    if (ctx_ && ctx_size_ >= needed_tokens && ctx_seqs_ >= seqs) return;
    const int64_t limit = n_ctx_max_ * seqs;
    if (needed_tokens > limit) {
        throw Error(ErrorCode::Model, std::format("request needs {} tokens but n_ctx is {} (fewer or smaller frames?)",
                                                  needed_tokens, limit));
    }
    drop_context();
    const int64_t size = std::min<int64_t>(limit, std::max<int64_t>(2048, round_up(needed_tokens, 1024)));
    auto create = [&](bool quantized) {
        llama_context_params cp = llama_context_default_params();
        cp.n_ctx = static_cast<uint32_t>(size);
        cp.n_batch = static_cast<uint32_t>(n_batch_);
        cp.n_ubatch = static_cast<uint32_t>(n_ubatch_);
        cp.n_threads = threads_;
        cp.n_threads_batch = threads_;
        cp.n_seq_max = static_cast<uint32_t>(seqs);
        cp.kv_unified = true;  // sequences share one buffer, so a common prefix is shared, not copied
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
    ctx_seqs_ = seqs;
    log_debug("verifier '{}': {}-token context for {} sequence(s)", id_, size, seqs);
}

void LlamaMtmdVerifier::drop_context() {
    if (ctx_) llama_free(ctx_);
    ctx_ = nullptr;
    ctx_size_ = 0;
    ctx_seqs_ = 0;
    kv_prefix_.clear();
    kv_image_id_.clear();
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
    for (auto& [_, s] : image_grammars_) llama_sampler_free(s);
    if (mtmd_) mtmd_free(mtmd_);
    drop_context();
    if (model_) llama_model_free(model_);
}

std::string LlamaMtmdVerifier::build_prompt(const std::vector<VerifyFrame>& frames, const std::string& head,
                                            const std::string& tail, bool labels) const {
    std::string user = head;
    if (!user.empty()) user += "\n\n";
    for (const VerifyFrame& f : frames) {
        if (labels) {
            user += frame_label(f.time_sec);
            user += "\n";
        }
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

void LlamaMtmdVerifier::eval_tokens(const int32_t* tokens, size_t n, int32_t& n_past, int32_t seq, bool logits_last) {
    if (n == 0) return;
    llama_batch batch = llama_batch_init(n_batch_, 0, 1);
    struct Guard {
        llama_batch& b;
        ~Guard() { llama_batch_free(b); }
    } guard{batch};
    for (size_t i = 0; i < n;) {
        batch.n_tokens = 0;
        for (; i < n && batch.n_tokens < n_batch_; ++i, ++batch.n_tokens) {
            batch.token[batch.n_tokens] = tokens[i];
            batch.pos[batch.n_tokens] = n_past++;
            batch.n_seq_id[batch.n_tokens] = 1;
            batch.seq_id[batch.n_tokens][0] = seq;
            batch.logits[batch.n_tokens] = logits_last && i + 1 == n;
        }
        if (llama_decode(ctx_, batch) != 0) throw Error(ErrorCode::Model, "failed to evaluate the prompt");
    }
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
    // Same leading text and the same image after it (a second question about one photo):
    // keep the image's entries too, so only the new instruction is evaluated.
    const mtmd_input_chunk* second = n_chunks > 2 ? mtmd_input_chunks_get(chunks, 1) : nullptr;
    const char* second_id = second && mtmd_input_chunk_get_type(second) == MTMD_INPUT_CHUNK_TYPE_IMAGE
                                ? mtmd_input_chunk_get_id(second)
                                : nullptr;
    const bool same_image = keep == n_first && keep == kv_prefix_.size() && second_id && *second_id &&
                            !kv_image_id_.empty() && kv_image_id_ == second_id;
    const llama_pos keep_to = same_image ? kv_image_end_ : static_cast<llama_pos>(keep);
    if (keep_to > 0 && !llama_memory_seq_rm(mem, 0, keep_to, -1)) keep = 0;
    if (keep == 0) {
        llama_memory_clear(mem, true);
    } else {
        for (int s = 1; s < ctx_seqs_; ++s) llama_memory_seq_rm(mem, s, -1, -1);  // left by a batch
    }
    kv_prefix_.clear();
    const std::string kept_image = keep > 0 && same_image ? kv_image_id_ : std::string();
    kv_image_id_.clear();

    llama_pos n_past = 0;
    size_t start_chunk = 0;
    if (!kept_image.empty()) {
        n_past = keep_to;
        reused = keep_to;
        start_chunk = 2;
    } else if (keep > 0) {
        // Evaluate the rest of the leading text by hand, then continue with the chunk helper.
        n_past = static_cast<llama_pos>(keep);
        eval_tokens(first_tokens + keep, n_first - keep, n_past, 0, n_chunks == 1);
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
        if (c == 1 && second_id && *second_id) kv_image_end_ = n_past;
    }
    if (first_tokens) kv_prefix_.assign(first_tokens, first_tokens + n_first);
    if (second_id && *second_id) {
        kv_image_id_ = second_id;
        if (!kept_image.empty()) kv_image_end_ = keep_to;
    }
    return n_past;
}

int32_t LlamaMtmdVerifier::sample_greedy(llama_sampler* grammar, int32_t logits_index) {
    const float* logits = llama_get_logits_ith(ctx_, logits_index);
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
                                             const char* what, const CancelToken& cancel, int max_side) {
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
        const ImageRGB8 img = fit_within(f.image, max_side > 0 ? max_side : image_max_side_);
        bitmaps.push_back(mtmd_bitmap_init(static_cast<uint32_t>(img.width), static_cast<uint32_t>(img.height),
                                           img.pixels.data()));
        // Content id, so a second request about the same image can reuse its evaluation.
        uint64_t h = 1469598103934665603ull ^ (static_cast<uint64_t>(img.width) << 32 | static_cast<uint32_t>(img.height));
        for (uint8_t byte : img.pixels) h = (h ^ byte) * 1099511628211ull;
        mtmd_bitmap_set_id(bitmaps.back(), std::to_string(h).c_str());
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
    JsonEnd json;
    int generated = 0;
    for (int i = 0; i < max_tokens && !json.complete; ++i) {
        cancel.throw_if_cancelled();
        const llama_token token = chain ? llama_sampler_sample(chain, ctx_, -1) : sample_greedy(grammar);
        ++generated;
        if (llama_vocab_is_eog(vocab, token)) break;
        const int32_t n = llama_token_to_piece(vocab, token, piece, sizeof(piece), 0, false);
        if (n > 0) {
            out.append(piece, static_cast<size_t>(n));
            json.feed(std::string_view(piece, static_cast<size_t>(n)));
        }
        if (json.complete) break;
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
    single_seconds_ += prefill + gen;
    single_tokens_ += generated;
    log_info("{}: {} prompt tokens ({} reused, {} frames) in {:.1f} s; {} tokens in {:.1f} s ({:.1f} tok/s)", what,
             prompt_tokens, reused, frames.size(), prefill, generated, gen, gen > 0 ? generated / gen : 0.0);
    return out;
}

std::string LlamaMtmdVerifier::generate(const std::string& prompt, const std::vector<VerifyFrame>& frames,
                                        llama_sampler* grammar, llama_sampler* chain, int max_tokens,
                                        const char* what, const CancelToken& cancel, int max_side) {
    try {
        return generate_once(prompt, frames, grammar, chain, max_tokens, what, cancel, max_side);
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
            std::string out = generate_once(prompt, frames, grammar, chain, max_tokens, what, cancel, max_side);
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

std::string LlamaMtmdVerifier::describe_prompt(const DescribeRequest& request) const {
    if (!near_lossless_) return build_prompt(request.frames, "", render_describe_prompt(request));
    auto [fixed, varying] = split_template(request.prompt_template);
    DescribeRequest head = request, tail = request;
    head.prompt_template = fixed;
    tail.prompt_template = varying;
    return build_prompt(request.frames, render_describe_prompt(head), render_describe_prompt(tail));
}

SceneDescription LlamaMtmdVerifier::parse_description(std::string_view answer) const {
    SceneDescription d = parse_scene_description(answer);
    if (!safety_) d.safety.clear();
    return d;
}

SceneDescription LlamaMtmdVerifier::describe_locked(const DescribeRequest& request, const CancelToken& cancel) {
    if (request.frames.empty()) throw Error(ErrorCode::InvalidArgument, "description needs at least one frame");
    const std::string answer = generate(describe_prompt(request), request.frames, describe_grammar_, describe_chain_,
                                        describe_max_tokens_, "describe", cancel);
    log_debug("describer answer: {}", answer);
    return parse_description(answer);
}

SceneDescription LlamaMtmdVerifier::describe(const DescribeRequest& request, const CancelToken& cancel) {
    std::lock_guard lock(mutex_);
    return describe_locked(request, cancel);
}

llama_sampler* LlamaMtmdVerifier::image_grammar(bool /*with_objects*/, int max_objects) {
    const auto key = std::make_pair(true, max_objects);
    if (const auto it = image_grammars_.find(key); it != image_grammars_.end()) return it->second;
    const std::string text = locate_objects_json_grammar(max_objects);
    llama_sampler* g = llama_sampler_init_grammar(llama_model_get_vocab(model_), text.c_str(), "root");
    if (!g) throw Error(ErrorCode::Internal, "invalid object grammar");
    image_grammars_[key] = g;
    return g;
}

ImageDescription LlamaMtmdVerifier::describe_image(const ImageDescribeRequest& request, const CancelToken& cancel) {
    if (request.image.image.empty()) throw Error(ErrorCode::InvalidArgument, "image description needs an image");
    std::lock_guard lock(mutex_);
    const std::vector<VerifyFrame> frames{request.image};
    // The image comes first in both prompts: the second question (where are the objects?)
    // reuses the image's evaluation from the first (describe it).
    ImageDescription out;
    const std::string describe = build_prompt(frames, "", render_image_prompt(request, request.prompt_template), false);
    const std::string answer = generate(describe, frames, describe_grammar_, nullptr, describe_max_tokens_,
                                        "describe image", cancel, request.image_max_side);
    log_debug("image answer: {}", answer);
    out.scene = parse_description(answer);
    if (request.with_objects && request.max_objects > 0 && !request.locate_template.empty()) {
        const std::string locate =
            build_prompt(frames, "", render_image_prompt(request, request.locate_template), false);
        // An object with its box, label and keywords takes 20-30 tokens; a busy scene lists
        // many. A list cut short by the limit still yields its complete entries.
        const std::string boxes = generate(locate, frames, image_grammar(true, request.max_objects), nullptr,
                                           32 + 32 * request.max_objects, "locate objects", cancel,
                                           request.image_max_side);
        log_debug("objects answer: {}", boxes);
        try {
            out.objects = parse_located_objects(boxes, request.max_objects);
        } catch (const Error& e) {
            // The description is complete and stays; only the objects are missing.
            log_warn("image: objects skipped: {}", e.what());
        }
    }
    return out;
}

std::vector<DescribeOutcome> LlamaMtmdVerifier::describe_batch(const std::vector<DescribeRequest>& requests,
                                                               const CancelToken& cancel) {
    std::lock_guard lock(mutex_);
    std::vector<DescribeOutcome> out(requests.size());
    auto one_by_one = [&](size_t from) {
        for (size_t i = from; i < requests.size(); ++i) {
            try {
                out[i].description = describe_locked(requests[i], cancel);
            } catch (const Cancelled&) {
                throw;
            } catch (const Error& e) {
                out[i].error = e.what();
            }
        }
        return out;
    };
    // Sampling with temperature keeps the simple path (the batch path is greedy only).
    if (requests.size() < 2 || parallel_ < 2 || describe_chain_) return one_by_one(0);

    // Whether batching pays off depends on the GPU: a base M2 is already busy with one
    // sequence, larger GPUs are not. Unless forced, measure both paths on real segments
    // (one-at-a-time first, then batched), then keep the faster one.
    if (!parallel_forced_ && !parallel_decided_) {
        if (single_tokens_ == 0) return one_by_one(0);
        if (batch_tokens_ > 0) {
            const double single = single_seconds_ / static_cast<double>(single_tokens_);
            const double batched = batch_seconds_ / static_cast<double>(std::max<int64_t>(1, batch_tokens_));
            parallel_decided_ = true;
            if (batched > single * 0.87) {
                log_info("describing segments together is not faster here ({:.0f} vs {:.0f} ms per token): "
                         "describing them one at a time",
                         batched * 1000, single * 1000);
                parallel_ = 1;
                return one_by_one(0);
            }
            log_info("describing {} segments together ({:.0f} vs {:.0f} ms per token)", parallel_, batched * 1000,
                     single * 1000);
        }
    }

    std::vector<std::string> prompts;
    std::vector<const std::vector<VerifyFrame>*> frames;
    std::vector<size_t> index;  // batch slot -> request
    for (size_t i = 0; i < requests.size(); ++i) {
        if (requests[i].frames.empty()) {
            out[i].error = "description needs at least one frame";
            continue;
        }
        prompts.push_back(describe_prompt(requests[i]));
        frames.push_back(&requests[i].frames);
        index.push_back(i);
    }
    std::vector<std::string> answers;
    try {
        answers = generate_batch(prompts, frames, describe_max_tokens_, cancel);
    } catch (const Cancelled&) {
        drop_context();
        throw;
    } catch (const Error& e) {
        // Usually the GPU running out of memory for several sequences: continue one at a time.
        log_warn("describing {} segments together failed ({}); describing them one at a time from now on",
                 prompts.size(), e.what());
        drop_context();
        release_free_heap();
        parallel_ = 1;
        return one_by_one(0);
    }
    for (size_t k = 0; k < answers.size(); ++k) {
        DescribeOutcome& o = out[index[k]];
        try {
            log_debug("describer answer: {}", answers[k]);
            o.description = parse_description(answers[k]);
        } catch (const Error& e) {
            o.error = e.what();
        }
    }
    return out;
}

std::vector<std::string> LlamaMtmdVerifier::generate_batch(const std::vector<std::string>& prompts,
                                                           const std::vector<const std::vector<VerifyFrame>*>& frames,
                                                           int max_tokens, const CancelToken& cancel) {
    using Clock = std::chrono::steady_clock;
    const auto t0 = Clock::now();
    const size_t n = prompts.size();

    // ---- tokenize every prompt ------------------------------------------------------------
    struct Seq {
        mtmd_input_chunks* chunks = nullptr;
        std::vector<mtmd_bitmap*> bitmaps;
        const llama_token* first = nullptr;  // tokens of the leading text chunk
        size_t n_first = 0;
        int64_t tokens = 0;
        llama_sampler* grammar = nullptr;
        llama_pos n_past = 0;
        llama_token next = 0;
        std::string out;
        JsonEnd json;
        int generated = 0;
        bool done = false;
        ~Seq() {
            for (auto* b : bitmaps) mtmd_bitmap_free(b);
            if (chunks) mtmd_input_chunks_free(chunks);
            if (grammar) llama_sampler_free(grammar);
        }
    };
    std::vector<std::unique_ptr<Seq>> seqs;
    int64_t total = 0;
    for (size_t i = 0; i < n; ++i) {
        auto s = std::make_unique<Seq>();
        for (const VerifyFrame& f : *frames[i]) {
            const ImageRGB8 img = fit_within(f.image, image_max_side_);
            s->bitmaps.push_back(mtmd_bitmap_init(static_cast<uint32_t>(img.width), static_cast<uint32_t>(img.height),
                                                  img.pixels.data()));
        }
        s->chunks = mtmd_input_chunks_init();
        mtmd_input_text text{prompts[i].c_str(), prompts[i].size(), true, true};
        const int32_t rc = mtmd_tokenize(mtmd_, s->chunks, &text, const_cast<const mtmd_bitmap**>(s->bitmaps.data()),
                                         s->bitmaps.size());
        if (rc != 0) throw Error(ErrorCode::Model, "multimodal tokenization failed (code " + std::to_string(rc) + ")");
        const mtmd_input_chunk* c0 = mtmd_input_chunks_get(s->chunks, 0);
        if (mtmd_input_chunks_size(s->chunks) < 2 || mtmd_input_chunk_get_type(c0) != MTMD_INPUT_CHUNK_TYPE_TEXT) {
            throw Error(ErrorCode::Model, "unexpected prompt layout for batched description");
        }
        s->first = mtmd_input_chunk_get_tokens_text(c0, &s->n_first);
        s->tokens = static_cast<int64_t>(mtmd_helper_get_n_tokens(s->chunks));
        s->grammar = llama_sampler_clone(describe_grammar_);
        llama_sampler_reset(s->grammar);
        total += s->tokens + max_tokens + 16;
        seqs.push_back(std::move(s));
    }
    cancel.throw_if_cancelled();
    ensure_context(total, static_cast<int>(n));

    // ---- shared prefix: evaluated once in sequence 0, then shared with the others --------
    size_t shared = seqs[0]->n_first;
    for (const auto& s : seqs) {
        size_t k = 0;
        while (k < shared && k < s->n_first && s->first[k] == seqs[0]->first[k]) ++k;
        shared = k;
    }
    size_t keep = 0;  // part of it still in the KV cache from the previous request
    while (keep < shared && keep < kv_prefix_.size() && kv_prefix_[keep] == seqs[0]->first[keep]) ++keep;
    llama_memory_t mem = llama_get_memory(ctx_);
    if (keep > 0 && !llama_memory_seq_rm(mem, 0, static_cast<llama_pos>(keep), -1)) keep = 0;
    if (keep == 0) {
        llama_memory_clear(mem, true);
    } else {
        for (int s = 1; s < ctx_seqs_; ++s) llama_memory_seq_rm(mem, s, -1, -1);
    }
    kv_prefix_.clear();
    kv_image_id_.clear();
    llama_pos pos = static_cast<llama_pos>(keep);
    eval_tokens(seqs[0]->first + keep, shared - keep, pos, 0, false);
    for (size_t i = 1; i < n; ++i) llama_memory_seq_cp(mem, 0, static_cast<llama_seq_id>(i), 0, static_cast<llama_pos>(shared));

    // ---- the rest of each prompt; its first answer token is sampled right away ------------
    const llama_vocab* vocab = llama_model_get_vocab(model_);
    char piece[256];
    auto accept = [&](Seq& s, llama_token token) {
        ++s.generated;
        if (llama_vocab_is_eog(vocab, token)) {
            s.done = true;
            return;
        }
        const int32_t len = llama_token_to_piece(vocab, token, piece, sizeof(piece), 0, false);
        if (len > 0) {
            s.out.append(piece, static_cast<size_t>(len));
            s.json.feed(std::string_view(piece, static_cast<size_t>(len)));
        }
        s.done = s.json.complete || s.generated >= max_tokens;
        s.next = token;
    };
    for (size_t i = 0; i < n; ++i) {
        cancel.throw_if_cancelled();
        Seq& s = *seqs[i];
        const auto seq = static_cast<llama_seq_id>(i);
        s.n_past = static_cast<llama_pos>(shared);
        const size_t n_chunks = mtmd_input_chunks_size(s.chunks);
        eval_tokens(s.first + shared, s.n_first - shared, s.n_past, seq, false);
        for (size_t c = 1; c < n_chunks; ++c) {
            llama_pos next = s.n_past;
            if (mtmd_helper_eval_chunk_single(mtmd_, ctx_, mtmd_input_chunks_get(s.chunks, c), s.n_past, seq, n_batch_,
                                              c + 1 == n_chunks, &next) != 0) {
                throw Error(ErrorCode::Model, "failed to evaluate the prompt");
            }
            s.n_past = next;
        }
        accept(s, sample_greedy(s.grammar, -1));  // the next prompt overwrites these logits
    }
    kv_prefix_.assign(seqs[0]->first, seqs[0]->first + seqs[0]->n_first);
    const auto t1 = Clock::now();

    // ---- generate: one token per unfinished sequence per step ------------------------------
    llama_batch batch = llama_batch_init(static_cast<int32_t>(n), 0, 1);
    struct BatchGuard {
        llama_batch& b;
        ~BatchGuard() { llama_batch_free(b); }
    } guard{batch};
    std::vector<Seq*> slot(n);
    while (true) {
        cancel.throw_if_cancelled();
        batch.n_tokens = 0;
        for (size_t i = 0; i < n; ++i) {
            Seq& s = *seqs[i];
            if (s.done) continue;
            const int k = batch.n_tokens++;
            batch.token[k] = s.next;
            batch.pos[k] = s.n_past++;
            batch.n_seq_id[k] = 1;
            batch.seq_id[k][0] = static_cast<llama_seq_id>(i);
            batch.logits[k] = 1;
            slot[static_cast<size_t>(k)] = &s;
        }
        if (batch.n_tokens == 0) break;
        if (llama_decode(ctx_, batch) != 0) throw Error(ErrorCode::Model, "decode failed during generation");
        for (int k = 0; k < batch.n_tokens; ++k) accept(*slot[static_cast<size_t>(k)], sample_greedy(slot[static_cast<size_t>(k)]->grammar, k));
    }
    const auto t2 = Clock::now();

    int64_t prompt_tokens = 0, generated = 0;
    std::vector<std::string> out;
    for (const auto& s : seqs) {
        prompt_tokens += s->tokens;
        generated += s->generated;
        out.push_back(std::move(s->out));
    }
    const double prefill = std::chrono::duration<double>(t1 - t0).count();
    const double gen = std::chrono::duration<double>(t2 - t1).count();
    batch_seconds_ += prefill + gen;
    batch_tokens_ += generated;
    log_info("describe batch of {}: {} prompt tokens ({} shared) in {:.1f} s; {} tokens in {:.1f} s ({:.1f} tok/s)", n,
             prompt_tokens, shared, prefill, generated, gen, gen > 0 ? generated / gen : 0.0);
    return out;
}

// ---- free-form generation --------------------------------------------------------------------

std::string LlamaMtmdVerifier::chat_prompt(const GenerateRequest& request) const {
    std::string user;
    for (size_t i = 0; i < request.images.size(); ++i) {
        user += mtmd_default_marker();
        user += "\n";
    }
    user += request.prompt;
    std::vector<llama_chat_message> messages;
    if (!request.system.empty()) messages.push_back({"system", request.system.c_str()});
    for (const ChatTurn& turn : request.history) messages.push_back({turn.role.c_str(), turn.content.c_str()});
    messages.push_back({"user", user.c_str()});

    std::string out;
    if (const char* tmpl = llama_model_chat_template(model_, nullptr)) {
        size_t total = 0;
        for (const auto& m : messages) total += std::strlen(m.content);
        std::vector<char> buf(total * 2 + 1024);
        int32_t n = llama_chat_apply_template(tmpl, messages.data(), messages.size(), true, buf.data(),
                                              static_cast<int32_t>(buf.size()));
        if (n > static_cast<int32_t>(buf.size())) {
            buf.resize(static_cast<size_t>(n) + 1);
            n = llama_chat_apply_template(tmpl, messages.data(), messages.size(), true, buf.data(),
                                          static_cast<int32_t>(buf.size()));
        }
        if (n >= 0) out.assign(buf.data(), static_cast<size_t>(n));
    }
    if (out.empty()) {  // no template, or one llama.cpp does not know: ChatML is the common default
        for (const auto& m : messages) out += std::string("<|im_start|>") + m.role + "\n" + m.content + "<|im_end|>\n";
        out += "<|im_start|>assistant\n";
    }
    // Templates with a reasoning switch: an empty block turns reasoning off (what the template
    // does for enable_thinking=false); an open one starts it, and the filter hides it.
    if (thinking_switch_) out += request.think ? "<think>\n" : "<think>\n\n</think>\n\n";
    return out;
}

GenerateOutcome LlamaMtmdVerifier::generate_text(const GenerateRequest& request,
                                                 const std::function<void(std::string_view)>& on_text,
                                                 const CancelToken& cancel) {
    if (!request.images.empty() && !mtmd_) throw Error(ErrorCode::Unsupported, "model '" + id_ + "' cannot see images");
    std::lock_guard lock(mutex_);
    const std::string prompt = chat_prompt(request);
    bool emitted = false;
    try {
        return generate_text_once(request, prompt, on_text, emitted, cancel);
    } catch (const Cancelled&) {
        throw;
    } catch (const Error& e) {
        if (emitted || e.code() == ErrorCode::InvalidArgument) throw;  // part of the answer is out: no retry
        // As in generate(): a failed GPU command leaves the context unusable; retry once, leaner.
        log_warn("generate failed ({}); retrying with a fresh context", e.what());
        drop_context();
        release_free_heap();
        const int saved = n_ubatch_;
        n_ubatch_ = std::max(64, n_ubatch_ / 2);
        try {
            GenerateOutcome out = generate_text_once(request, prompt, on_text, emitted, cancel);
            n_ubatch_ = saved;
            return out;
        } catch (...) {
            n_ubatch_ = saved;
            drop_context();
            throw;
        }
    }
}

GenerateOutcome LlamaMtmdVerifier::generate_text_once(const GenerateRequest& request, const std::string& prompt,
                                                      const std::function<void(std::string_view)>& on_text,
                                                      bool& emitted, const CancelToken& cancel) {
    using Clock = std::chrono::steady_clock;
    const auto t0 = Clock::now();
    const llama_vocab* vocab = llama_model_get_vocab(model_);
    const int32_t n_vocab = llama_vocab_n_tokens(vocab);

    // ---- samplers: the answer's grammar is checked lazily (see sample below) --------------------
    struct Samplers {
        llama_sampler* chain = nullptr;
        llama_sampler* grammar = nullptr;
        ~Samplers() {
            if (chain) llama_sampler_free(chain);
            if (grammar) llama_sampler_free(grammar);
        }
    } s;
    if (!request.grammar.empty()) {
        s.grammar = llama_sampler_init_grammar(vocab, request.grammar.c_str(), "root");
        if (!s.grammar) throw Error(ErrorCode::InvalidArgument, "the answer grammar is invalid");
    }
    s.chain = llama_sampler_chain_init(llama_sampler_chain_default_params());
    if (request.repeat_penalty > 0 && request.repeat_penalty != 1.0f) {
        llama_sampler_chain_add(s.chain, llama_sampler_init_penalties(n_vocab, 64, request.repeat_penalty, 0, 0));
    }
    if (request.temperature <= 0) {
        llama_sampler_chain_add(s.chain, llama_sampler_init_greedy());
    } else {
        if (request.top_k > 0) llama_sampler_chain_add(s.chain, llama_sampler_init_top_k(request.top_k));
        if (request.top_p > 0 && request.top_p < 1) llama_sampler_chain_add(s.chain, llama_sampler_init_top_p(request.top_p, 1));
        llama_sampler_chain_add(s.chain, llama_sampler_init_temp(request.temperature));
        llama_sampler_chain_add(s.chain, llama_sampler_init_dist(request.seed ? request.seed : LLAMA_DEFAULT_SEED));
    }

    // ---- prompt ---------------------------------------------------------------------------------
    std::vector<mtmd_bitmap*> bitmaps;
    struct Cleanup {
        std::vector<mtmd_bitmap*>& b;
        mtmd_input_chunks* chunks = nullptr;
        ~Cleanup() {
            for (auto* x : b) mtmd_bitmap_free(x);
            if (chunks) mtmd_input_chunks_free(chunks);
        }
    } cleanup{bitmaps};
    for (const VerifyFrame& f : request.images) {
        const ImageRGB8 img = fit_within(f.image, request.image_max_side > 0 ? request.image_max_side : image_max_side_);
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
    if (prompt_tokens + 32 > n_ctx_max_) {
        throw Error(ErrorCode::InvalidArgument,
                    std::format("the prompt has {} tokens; this model reads at most {}", prompt_tokens, n_ctx_max_));
    }
    // A long prompt leaves less room for the answer (n_ctx bounds both).
    const int max_tokens = static_cast<int>(std::min<int64_t>(request.max_tokens, n_ctx_max_ - prompt_tokens - 16));
    ensure_context(prompt_tokens + max_tokens + 16);
    int32_t reused = 0;
    llama_pos n_past = eval_prompt(cleanup.chunks, reused);
    const auto t1 = Clock::now();

    // ---- sampling: the chain picks a token; only when the grammar rejects it is the grammar
    // applied to the whole vocabulary first (same result, far fewer grammar checks) --------------
    thread_local std::vector<llama_token_data> cur;
    auto sample = [&]() -> llama_token {
        const float* logits = llama_get_logits_ith(ctx_, -1);
        auto fill = [&] {
            cur.resize(static_cast<size_t>(n_vocab));
            for (llama_token t = 0; t < n_vocab; ++t) cur[static_cast<size_t>(t)] = {t, logits[t], 0.0f};
            return llama_token_data_array{cur.data(), cur.size(), -1, false};
        };
        llama_token_data_array all = fill();
        llama_sampler_apply(s.chain, &all);
        llama_token token = all.data[all.selected].id;
        if (s.grammar) {
            llama_token_data one{token, 1.0f, 0.0f};
            llama_token_data_array single{&one, 1, -1, false};
            llama_sampler_apply(s.grammar, &single);
            if (std::isinf(single.data[0].logit)) {
                all = fill();
                llama_sampler_apply(s.grammar, &all);
                llama_sampler_apply(s.chain, &all);
                token = all.data[all.selected].id;
            }
            llama_sampler_accept(s.grammar, token);
        }
        llama_sampler_accept(s.chain, token);
        return token;
    };

    llama_batch batch = llama_batch_init(1, 0, 1);
    struct BatchGuard {
        llama_batch& b;
        ~BatchGuard() { llama_batch_free(b); }
    } guard{batch};

    GenerateOutcome out;
    out.prompt_tokens = static_cast<int>(prompt_tokens);
    out.finish = "length";
    Utf8Joiner utf8;
    ReasoningFilter reasoning;
    if (thinking_switch_ && request.think) reasoning.feed("<think>");  // the prompt opened the block
    auto emit = [&](const std::string& piece) {
        if (piece.empty()) return;
        out.text += piece;
        emitted = true;
        if (on_text) on_text(piece);
    };
    char piece[256];
    for (int i = 0; i < max_tokens; ++i) {
        cancel.throw_if_cancelled();
        const llama_token token = sample();
        ++out.tokens;
        if (llama_vocab_is_eog(vocab, token)) {
            out.finish = "stop";
            break;
        }
        const int32_t n = llama_token_to_piece(vocab, token, piece, sizeof(piece), 0, false);
        if (n > 0) emit(reasoning.feed(utf8.feed(std::string_view(piece, static_cast<size_t>(n)))));
        batch.n_tokens = 1;
        batch.token[0] = token;
        batch.pos[0] = n_past++;
        batch.n_seq_id[0] = 1;
        batch.seq_id[0][0] = 0;
        batch.logits[0] = 1;
        if (llama_decode(ctx_, batch) != 0) throw Error(ErrorCode::Model, "decode failed during generation");
    }
    emit(reasoning.feed(utf8.flush()));
    emit(reasoning.flush());
    const auto t2 = Clock::now();
    const double prefill = std::chrono::duration<double>(t1 - t0).count();
    const double gen = std::chrono::duration<double>(t2 - t1).count();
    log_info("generate: {} prompt tokens ({} reused, {} images) in {:.1f} s; {} tokens in {:.1f} s ({:.1f} tok/s)",
             prompt_tokens, reused, request.images.size(), prefill, out.tokens, gen, gen > 0 ? out.tokens / gen : 0.0);
    return out;
}

}  // namespace emai
