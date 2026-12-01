#pragma once

#include <mutex>

#include "config/engine_config.h"
#include "config/model_spec.h"
#include "transcribe/transcriber.h"

struct whisper_context;

namespace emai {

// whisper.cpp speech recognition (ggml-*.bin models). params: model, language,
// threads, translate, use_gpu, beam_size.
class WhisperTranscriber final : public ITranscriber {
public:
    WhisperTranscriber(const ModelSpec& spec, const RuntimeOptions& runtime);
    ~WhisperTranscriber() override;

    std::string id() const override { return id_; }
    std::vector<TranscriptSegment> transcribe(const std::vector<float>& pcm, const std::string& language,
                                              const std::function<void(double)>& on_progress,
                                              const CancelToken& cancel) override;
    Transcript transcribe_detailed(const std::vector<float>& pcm, const std::string& language,
                                   const std::function<void(double)>& on_progress, const CancelToken& cancel) override;

private:
    std::string id_;
    std::string default_language_ = "auto";
    int threads_ = 4;
    int beam_size_ = 1;
    bool translate_ = false;
    std::mutex mutex_;
    whisper_context* ctx_ = nullptr;
};

}  // namespace emai
