#pragma once

// FFmpeg helpers shared by the frame source and the proxy builder (internal header).

#include <string>
#include <vector>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/hwcontext.h>
}

namespace emai::ffmpeg {

// Route FFmpeg's logging into the emai logger (once per process).
void install_logging();

std::string error_string(int err);

// Hardware device types to try for `hwaccel` (auto | none | a device name), in order.
std::vector<AVHWDeviceType> candidate_devices(const std::string& hwaccel);

// Clockwise quarter turns from the stream's display matrix (0..3).
int display_rotation_turns(const AVStream* st);

}  // namespace emai::ffmpeg
