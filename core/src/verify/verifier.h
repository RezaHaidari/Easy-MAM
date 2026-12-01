#pragma once

#include <string>
#include <vector>

#include "common/cancel.h"
#include "common/image.h"

namespace emai {

class ISceneDescriber;

struct VerifyFrame {
    double time_sec = 0;
    ImageRGB8 image;
};

struct VerifyRequest {
    std::string query;
    double start_sec = 0;
    double end_sec = 0;
    std::vector<VerifyFrame> frames;
    std::string prompt_template;  // with {{query}}, {{start}}, {{end}}, {{start_sec}}, {{end_sec}}
};

enum class Verdict { Yes, Partial, No };

struct VerifyResult {
    Verdict verdict = Verdict::No;
    double start_sec = 0;
    double end_sec = 0;
    float confidence = 0;
    std::string caption;
};

// Second-opinion model (a VLM) that confirms, rejects or tightens a candidate segment.
class IVerifier {
public:
    virtual ~IVerifier() = default;
    virtual std::string id() const = 0;
    virtual VerifyResult verify(const VerifyRequest& request, const CancelToken& cancel) = 0;

    // Vision-language models can usually also describe a segment in full; the
    // same loaded model then serves both roles. nullptr when unsupported.
    virtual ISceneDescriber* describer() { return nullptr; }

    // Still images: a full description plus located objects (boxes). nullptr when unsupported.
    virtual class IImageDescriber* image_describer() { return nullptr; }

    // Free-form text generation with the same loaded model. nullptr when unsupported.
    virtual class ITextGenerator* text_generator() { return nullptr; }

    // Free large working buffers (context, KV cache) while keeping the weights
    // loaded; they are re-created on the next call. Returns true when something
    // was released. Safe to call at any time (waits for a running request).
    virtual bool release_buffers() { return false; }
};

}  // namespace emai
