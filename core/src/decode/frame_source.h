#pragma once

#include <cstdint>
#include <functional>
#include <string>
#include <vector>

#include "common/cancel.h"
#include "common/fs.h"
#include "common/image.h"
#include "config/json_util.h"

namespace emai {

struct VideoInfo {
    std::string path;
    std::string container;
    std::string video_codec;
    double duration_sec = 0.0;
    double fps = 0.0;
    int width = 0;
    int height = 0;
    int64_t frame_count = 0;  // estimate
    bool has_audio = false;
    bool is_image = false;  // a still image (analysed by the image job)

    Json to_json() const;
};

// One output stream of a decode pass. A single pass over the video feeds every
// consumer (embedder, shot detector, thumbnails) at its own rate and size.
struct StreamSpec {
    double fps = 1.0;      // sampling rate; frames are emitted at most once per 1/fps seconds
    int max_side = 512;    // fit within this size (ignored when exact size is set)
    int exact_width = 0;   // force exact output size (e.g. TransNetV2's 48x27)
    int exact_height = 0;
};

struct Frame {
    int stream = 0;       // index into the StreamSpec list
    int64_t index = 0;    // running index within the stream
    double time_sec = 0;  // presentation time of the decoded frame
    ImageRGB8 image;
};

using FrameCallback = std::function<void(Frame&&)>;
using ProgressCallback = std::function<void(double fraction)>;

// Adapter interface over a video decoding library.
class IFrameSource {
public:
    virtual ~IFrameSource() = default;

    virtual VideoInfo open(const fs::path& path) = 0;

    // Decode the whole video once, delivering frames for every requested stream.
    virtual void decode(const std::vector<StreamSpec>& streams, const FrameCallback& on_frame,
                        const ProgressCallback& on_progress, const CancelToken& cancel) = 0;

    // Decode frames closest to the given (ascending) timestamps.
    virtual std::vector<Frame> grab(const std::vector<double>& times_sec, int max_side, const CancelToken& cancel) = 0;

    // Decode the whole audio track as mono float PCM at `sample_rate` Hz.
    // Returns an empty vector when the video has no audio.
    virtual std::vector<float> decode_audio(int sample_rate, const ProgressCallback& on_progress,
                                            const CancelToken& cancel) = 0;
};

}  // namespace emai
