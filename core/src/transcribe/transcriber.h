#pragma once

#include <functional>
#include <string>
#include <vector>

#include "common/cancel.h"

namespace emai {

struct TranscriptSegment {
    double start = 0;
    double end = 0;
    std::string text;
};

struct Transcript {
    std::vector<TranscriptSegment> segments;
    std::string language;  // ISO code the speech was recognised in (detected for "auto")
};

// Speech-to-text over mono float PCM.
class ITranscriber {
public:
    virtual ~ITranscriber() = default;
    virtual std::string id() const = 0;
    virtual int sample_rate() const { return 16000; }
    // Free working buffers between calls, keeping the weights (see IVerifier::release_buffers).
    virtual bool release_buffers() { return false; }
    // `language`: ISO code or "auto".
    virtual std::vector<TranscriptSegment> transcribe(const std::vector<float>& pcm, const std::string& language,
                                                      const std::function<void(double)>& on_progress,
                                                      const CancelToken& cancel) = 0;
    // The same, with the language that was used (or detected).
    virtual Transcript transcribe_detailed(const std::vector<float>& pcm, const std::string& language,
                                           const std::function<void(double)>& on_progress, const CancelToken& cancel) {
        return {transcribe(pcm, language, on_progress, cancel), language};
    }
};

}  // namespace emai
