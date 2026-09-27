#pragma once

#include <array>
#include <vector>

#include "config/json_util.h"
#include "shots/shot_detector.h"

namespace emai {

// Hard-cut detector comparing HSV colour histograms of consecutive frames
// (similar to PySceneDetect's ContentDetector). Cheap enough for any device.
class HistogramShotDetector final : public IShotDetector {
public:
    struct Options {
        double fps = 4.0;           // analysis rate
        double threshold = 0.35;    // histogram distance (0..1) that counts as a cut
        double min_shot_sec = 1.0;  // ignore cuts closer than this to the previous one
        int max_side = 64;          // analysis resolution

        static Options from_json(const Json& j);
    };

    explicit HistogramShotDetector(Options options) : options_(options) {}

    StreamSpec input_spec() const override;
    void begin(const VideoInfo& info) override;
    void push(const Frame& frame) override;
    std::vector<double> finish() override;

    static constexpr int kBins = 16 * 4 * 4;
    using Histogram = std::array<float, kBins>;
    static Histogram histogram(const ImageRGB8& image);
    static float distance(const Histogram& a, const Histogram& b);  // total variation, 0..1

private:
    Options options_;
    Histogram prev_{};
    bool has_prev_ = false;
    double last_cut_ = 0.0;
    std::vector<double> cuts_;
};

}  // namespace emai
