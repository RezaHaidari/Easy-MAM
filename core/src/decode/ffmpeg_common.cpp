#include "decode/ffmpeg_common.h"

#include <cmath>
#include <cstdio>
#include <mutex>

extern "C" {
#include <libavutil/display.h>
}

#include "common/log.h"

namespace emai::ffmpeg {

// Route FFmpeg's own logging into the emai logger (hardware probing failures
// are expected on machines without that hardware and are logged at debug).
namespace {
void forward_av_log(void*, int level, const char* fmt, va_list args) {
    if (level > AV_LOG_WARNING) return;
    char line[1024];
    std::vsnprintf(line, sizeof(line), fmt, args);
    std::string_view msg(line);
    while (!msg.empty() && (msg.back() == '\n' || msg.back() == '\r')) msg.remove_suffix(1);
    if (msg.empty()) return;
    const LogLevel lvl = level <= AV_LOG_FATAL ? LogLevel::Error : LogLevel::Debug;
    if (Log::enabled(lvl)) Log::write(lvl, std::string("ffmpeg: ") + std::string(msg));
}

}  // namespace

void install_logging() {
    static std::once_flag once;
    std::call_once(once, [] { av_log_set_callback(forward_av_log); });
}

std::string error_string(int err) {
    char buf[AV_ERROR_MAX_STRING_SIZE] = {0};
    av_strerror(err, buf, sizeof(buf));
    return buf;
}

std::vector<AVHWDeviceType> candidate_devices(const std::string& hwaccel) {
    if (hwaccel == "none" || hwaccel.empty()) return {};
    if (hwaccel != "auto") {
        const AVHWDeviceType t = av_hwdevice_find_type_by_name(hwaccel.c_str());
        if (t == AV_HWDEVICE_TYPE_NONE) {
            log_warn("unknown hwaccel '{}', using software decoding", hwaccel);
            return {};
        }
        return {t};
    }
#if defined(__APPLE__)
    return {AV_HWDEVICE_TYPE_VIDEOTOOLBOX};
#elif defined(_WIN32)
    return {AV_HWDEVICE_TYPE_D3D11VA, AV_HWDEVICE_TYPE_CUDA, AV_HWDEVICE_TYPE_DXVA2};
#else
    return {AV_HWDEVICE_TYPE_CUDA, AV_HWDEVICE_TYPE_VAAPI};
#endif
}

int display_rotation_turns(const AVStream* st) {
    const uint8_t* matrix = nullptr;
#if LIBAVCODEC_VERSION_INT >= AV_VERSION_INT(60, 31, 102)
    const AVPacketSideData* sd = av_packet_side_data_get(st->codecpar->coded_side_data,
                                                         st->codecpar->nb_coded_side_data, AV_PKT_DATA_DISPLAYMATRIX);
    if (sd) matrix = sd->data;
#else
    matrix = av_stream_get_side_data(st, AV_PKT_DATA_DISPLAYMATRIX, nullptr);
#endif
    if (!matrix) return 0;
    const double angle = av_display_rotation_get(reinterpret_cast<const int32_t*>(matrix));
    if (std::isnan(angle)) return 0;
    // av_display_rotation_get returns counter-clockwise degrees; we rotate clockwise.
    const int turns = static_cast<int>(std::lround(-angle / 90.0));
    return ((turns % 4) + 4) % 4;
}

}  // namespace emai::ffmpeg
