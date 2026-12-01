#pragma once

#include <memory>
#include <string>

#include "decode/frame_source.h"

namespace emai {

// FFmpeg-based decoder. `hwaccel` is "auto", "none" or an FFmpeg device type
// name (cuda, vaapi, videotoolbox, d3d11va, dxva2, qsv ...). Hardware decoding
// silently falls back to software when unavailable.
class FfmpegFrameSource final : public IFrameSource {
public:
    explicit FfmpegFrameSource(std::string hwaccel);
    ~FfmpegFrameSource() override;

    VideoInfo open(const fs::path& path) override;
    void decode(const std::vector<StreamSpec>& streams, const FrameCallback& on_frame,
                const ProgressCallback& on_progress, const CancelToken& cancel) override;
    std::vector<Frame> grab(const std::vector<double>& times_sec, int max_side, const CancelToken& cancel) override;
    std::vector<float> decode_audio(int sample_rate, const ProgressCallback& on_progress,
                                    const CancelToken& cancel) override;

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

// The audio track of any audio or video file as mono float PCM at `sample_rate` Hz (empty
// when there is none). `duration_sec` (when known) only drives progress.
std::vector<float> decode_audio_file(const fs::path& path, int sample_rate, const ProgressCallback& on_progress,
                                     const CancelToken& cancel, double duration_sec = 0);

}  // namespace emai
