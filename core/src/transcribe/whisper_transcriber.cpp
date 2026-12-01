#include "transcribe/whisper_transcriber.h"

#include <algorithm>
#include <memory>
#include <thread>

#include <whisper.h>

#include "common/error.h"
#include "common/log.h"
#include "common/memory.h"
#include "common/strings.h"

namespace emai {

WhisperTranscriber::WhisperTranscriber(const ModelSpec& spec, const RuntimeOptions& runtime) : id_(spec.id) {
    const Json& p = spec.params;
    default_language_ = get_or<std::string>(p, "language", default_language_);
    beam_size_ = std::max(1, get_or(p, "beam_size", beam_size_));
    translate_ = get_or(p, "translate", translate_);
    threads_ = runtime.llama_threads > 0 ? runtime.llama_threads : std::min(8, compute_threads());
    whisper_context_params cp = whisper_context_default_params();
    cp.use_gpu = get_or(p, "use_gpu", true) && runtime.llama_gpu_layers.value_or(-1) != 0;
    // Smaller attention buffers and faster encoding on the GPU (near-lossless mode; the
    // exact mode keeps whisper.cpp's default).
    if (runtime.memory.near_lossless_enabled()) cp.flash_attn = get_or(p, "flash_attn", cp.use_gpu);
    const std::string model = path_to_utf8(spec.file("model", "model.bin"));
    // Weights only: the (large) decoding state is created per transcription and freed after it.
    ctx_ = whisper_init_from_file_with_params_no_state(model.c_str(), cp);
    if (!ctx_) throw Error(ErrorCode::Model, "cannot load whisper model: " + model);
    log_info("transcriber '{}' loaded", id_);
}

WhisperTranscriber::~WhisperTranscriber() {
    if (ctx_) whisper_free(ctx_);
}

namespace {
struct CallbackState {
    const CancelToken* cancel;
    const std::function<void(double)>* progress;
};
}  // namespace

std::vector<TranscriptSegment> WhisperTranscriber::transcribe(const std::vector<float>& pcm, const std::string& language,
                                                              const std::function<void(double)>& on_progress,
                                                              const CancelToken& cancel) {
    return transcribe_detailed(pcm, language, on_progress, cancel).segments;
}

Transcript WhisperTranscriber::transcribe_detailed(const std::vector<float>& pcm, const std::string& language,
                                                   const std::function<void(double)>& on_progress,
                                                   const CancelToken& cancel) {
    std::lock_guard lock(mutex_);
    const std::string lang = language.empty() || language == "default" ? default_language_ : language;
    if (pcm.empty()) return {{}, lang == "auto" ? std::string() : lang};
    whisper_full_params wp = whisper_full_default_params(beam_size_ > 1 ? WHISPER_SAMPLING_BEAM_SEARCH
                                                                        : WHISPER_SAMPLING_GREEDY);
    wp.language = lang.c_str();
    wp.detect_language = false;
    wp.translate = translate_;
    wp.n_threads = threads_;
    wp.print_progress = false;
    wp.print_realtime = false;
    wp.print_timestamps = false;
    wp.print_special = false;
    wp.no_context = true;
    wp.beam_search.beam_size = beam_size_;
    CallbackState state{&cancel, &on_progress};
    wp.progress_callback = [](whisper_context*, whisper_state*, int progress, void* user) {
        auto* s = static_cast<CallbackState*>(user);
        if (*s->progress) (*s->progress)(progress / 100.0);
    };
    wp.progress_callback_user_data = &state;
    // Called between compute graphs: a safe point to wait while the engine is paused.
    wp.abort_callback = [](void* user) {
        const CancelToken* cancel = static_cast<CallbackState*>(user)->cancel;
        cancel->wait_if_paused();
        return cancel->is_cancelled();
    };
    wp.abort_callback_user_data = &state;

    std::unique_ptr<whisper_state, void (*)(whisper_state*)> ws(whisper_init_state(ctx_), whisper_free_state);
    if (!ws) throw Error(ErrorCode::Model, "cannot allocate speech recognition buffers");
    const int rc = whisper_full_with_state(ctx_, ws.get(), wp, pcm.data(), static_cast<int>(pcm.size()));
    cancel.throw_if_cancelled();
    if (rc != 0) throw Error(ErrorCode::Model, "speech recognition failed (code " + std::to_string(rc) + ")");

    Transcript transcript;
    const int lang_id = whisper_full_lang_id_from_state(ws.get());
    transcript.language = lang_id >= 0 ? whisper_lang_str(lang_id) : (lang == "auto" ? "" : lang);
    std::vector<TranscriptSegment>& out = transcript.segments;
    const int n = whisper_full_n_segments_from_state(ws.get());
    for (int i = 0; i < n; ++i) {
        std::string text = trim(whisper_full_get_segment_text_from_state(ws.get(), i));
        if (text.empty() || text == "[BLANK_AUDIO]" || text == "[Music]" || text == "(music)") continue;
        // timestamps are in centiseconds
        out.push_back({whisper_full_get_segment_t0_from_state(ws.get(), i) / 100.0,
                       whisper_full_get_segment_t1_from_state(ws.get(), i) / 100.0, std::move(text)});
    }
    return transcript;
}

}  // namespace emai
