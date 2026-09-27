#pragma once

#include <string>
#include <vector>

#include "common/cancel.h"
#include "common/fs.h"
#include "config/json_util.h"
#include "config/pipeline_config.h"
#include "decode/frame_source.h"

namespace emai {

// A lightweight MP4 copy of a video (H.264, short GOP, no B-frames, AAC).
// Timestamps match the original, so every time in the index, the script and
// search results is valid for both files.
struct ProxyInfo {
    int width = 0;   // display orientation
    int height = 0;
    double fps = 0;
    bool has_audio = false;
    std::string encoder;
    int64_t bytes = 0;
    std::string signature;  // settings the proxy was built with (see proxy_signature)
    double build_sec = 0;

    Json to_json() const;
    static ProxyInfo from_json(const Json& j);
};

// Settings that change the proxy file; a different signature means rebuild.
std::string proxy_signature(const ProxyOptions& options);

// False when the source is already as light as the proxy would be (small H.264).
bool proxy_worthwhile(const VideoInfo& source, const ProxyOptions& options);

// H.264 encoders of this FFmpeg build, in the order "auto" tries them.
std::vector<std::string> available_proxy_encoders();

// Transcode `input` to `output` (written to a temporary file, then renamed).
// Hardware decoding is used when `hwaccel` allows it; a hardware failure
// restarts the build in software. Throws Error (Cancelled on cancellation).
ProxyInfo build_proxy(const fs::path& input, const fs::path& output, const ProxyOptions& options,
                      const std::string& hwaccel, const ProgressCallback& on_progress, const CancelToken& cancel);

}  // namespace emai
