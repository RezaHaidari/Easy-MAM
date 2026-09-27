#pragma once

#include <vector>

#include "decode/frame_source.h"

namespace emai {

// Streaming shot-boundary detector. The pipeline asks for its preferred input
// stream, pushes frames in time order and collects cut times at the end.
class IShotDetector {
public:
    virtual ~IShotDetector() = default;
    virtual StreamSpec input_spec() const = 0;
    virtual void begin(const VideoInfo& info) = 0;
    virtual void push(const Frame& frame) = 0;
    // Sorted cut times in seconds (start times of every shot except the first).
    virtual std::vector<double> finish() = 0;
};

}  // namespace emai
