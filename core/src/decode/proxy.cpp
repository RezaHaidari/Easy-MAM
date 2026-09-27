#include "decode/proxy.h"

#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstring>
#include <format>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/audio_fifo.h>
#include <libavutil/channel_layout.h>
#include <libavutil/hwcontext.h>
#include <libavutil/imgutils.h>
#include <libavutil/mem.h>
#include <libavutil/opt.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>
}

#include "common/error.h"
#include "common/log.h"
#include "decode/ffmpeg_common.h"

namespace emai {
namespace {

using ffmpeg::error_string;

// Thrown when the hardware decoder fails; the build restarts in software.
class HardwareFailure : public Error {
public:
    explicit HardwareFailure(const std::string& message) : Error(ErrorCode::Decode, message) {}
};

struct Quality {
    int crf;           // libx264
    int kbps_480p30;   // other encoders, scaled with pixels and frame rate
    int audio_kbps;
};

Quality quality_of(const std::string& q) {
    if (q == "low") return {28, 700, 64};
    if (q == "high") return {20, 2500, 128};
    return {23, 1200, 96};
}

const std::vector<std::string>& encoder_order() {
    // Software x264 first (fast, small, everywhere it is built in), then platform
    // encoders for builds without it (LGPL FFmpeg on Windows), then MPEG-4 Part 2,
    // which FFmpeg always has.
    static const std::vector<std::string> order{"libx264",  "h264_videotoolbox", "h264_mf",     "h264_nvenc",
                                                "h264_qsv", "h264_amf",          "libopenh264", "mpeg4"};
    return order;
}

AVPixelFormat pick_pixel_format(const AVCodec* codec) {
    const AVPixelFormat* fmts = nullptr;
#if LIBAVCODEC_VERSION_INT >= AV_VERSION_INT(61, 13, 100)
    const void* cfg = nullptr;
    int n = 0;
    if (avcodec_get_supported_config(nullptr, codec, AV_CODEC_CONFIG_PIX_FORMAT, 0, &cfg, &n) >= 0 && n > 0) {
        fmts = static_cast<const AVPixelFormat*>(cfg);
    }
#else
    fmts = codec->pix_fmts;
#endif
    if (!fmts) return AV_PIX_FMT_YUV420P;
    for (AVPixelFormat want : {AV_PIX_FMT_YUV420P, AV_PIX_FMT_NV12}) {
        for (const AVPixelFormat* p = fmts; *p != AV_PIX_FMT_NONE; ++p) {
            if (*p == want) return want;
        }
    }
    return fmts[0];
}

std::array<int, 2> proxy_size(int w, int h, int short_side) {
    const int shortest = std::min(w, h);
    const double scale = shortest > short_side ? static_cast<double>(short_side) / shortest : 1.0;
    auto even = [](double v) { return std::max(2, static_cast<int>(std::lround(v / 2.0)) * 2); };
    return {even(w * scale), even(h * scale)};
}

class Builder {
public:
    Builder(const fs::path& input, const fs::path& temp, const ProxyOptions& options, const std::string& hwaccel,
            const ProgressCallback& on_progress, const CancelToken& cancel)
        : input_(path_to_utf8(input)),
          temp_(path_to_utf8(temp)),
          options_(options),
          hwaccel_(hwaccel),
          on_progress_(on_progress),
          cancel_(cancel),
          quality_(quality_of(options.quality)) {}

    ~Builder() {
        av_frame_free(&frame_);
        av_frame_free(&sw_frame_);
        av_frame_free(&scaled_);
        av_frame_free(&audio_frame_);
        av_packet_free(&packet_);
        av_packet_free(&out_packet_);
        if (sws_) sws_freeContext(sws_);
        swr_free(&swr_);
        if (fifo_) av_audio_fifo_free(fifo_);
        avcodec_free_context(&vdec_);
        avcodec_free_context(&adec_);
        avcodec_free_context(&venc_);
        avcodec_free_context(&aenc_);
        av_buffer_unref(&hw_device_);
        if (out_) {
            if (out_->pb) avio_closep(&out_->pb);
            avformat_free_context(out_);
        }
        if (in_) avformat_close_input(&in_);
    }

    ProxyInfo run() {
        open_input();
        open_output();
        transcode();
        ProxyInfo info;
        const bool swap = ffmpeg::display_rotation_turns(in_->streams[vidx_]) % 2 == 1;
        info.width = swap ? venc_->height : venc_->width;
        info.height = swap ? venc_->width : venc_->height;
        info.fps = out_fps_;
        info.has_audio = aenc_ != nullptr;
        info.encoder = encoder_name_;
        return info;
    }

private:
    [[noreturn]] void fail(const std::string& what, int err) const {
        throw Error(ErrorCode::Decode, what + ": " + error_string(err));
    }

    static AVPixelFormat pick_hw_format(AVCodecContext* ctx, const AVPixelFormat* fmts) {
        const auto* self = static_cast<const Builder*>(ctx->opaque);
        for (const AVPixelFormat* p = fmts; *p != AV_PIX_FMT_NONE; ++p) {
            if (*p == self->hw_pix_fmt_) return *p;
        }
        return fmts[0];
    }

    // ---- input ---------------------------------------------------------------------------------

    void open_input() {
        int err = avformat_open_input(&in_, input_.c_str(), nullptr, nullptr);
        if (err < 0) fail("cannot open video '" + input_ + "'", err);
        if ((err = avformat_find_stream_info(in_, nullptr)) < 0) fail("cannot read stream info", err);

        const AVCodec* vcodec = nullptr;
        vidx_ = av_find_best_stream(in_, AVMEDIA_TYPE_VIDEO, -1, -1, &vcodec, 0);
        if (vidx_ < 0 || !vcodec) throw Error(ErrorCode::Decode, "no decodable video stream in '" + input_ + "'");
        const AVStream* vst = in_->streams[vidx_];
        vtb_ = av_q2d(vst->time_base);
        vstart_ = vst->start_time != AV_NOPTS_VALUE ? vst->start_time : 0;
        if (vst->duration != AV_NOPTS_VALUE && vst->duration > 0) {
            duration_ = vst->duration * vtb_;
        } else if (in_->duration != AV_NOPTS_VALUE && in_->duration > 0) {
            duration_ = static_cast<double>(in_->duration) / AV_TIME_BASE;
        }
        const AVRational fr = av_guess_frame_rate(in_, const_cast<AVStream*>(vst), nullptr);
        const double src_fps = fr.num > 0 && fr.den > 0 ? av_q2d(fr) : 0.0;
        out_fps_ = src_fps > 0 ? (options_.max_fps > 0 ? std::min(src_fps, options_.max_fps) : src_fps)
                               : (options_.max_fps > 0 ? options_.max_fps : 30.0);

        vdec_ = avcodec_alloc_context3(vcodec);
        avcodec_parameters_to_context(vdec_, vst->codecpar);
        vdec_->thread_count = 0;
        vdec_->thread_type = FF_THREAD_FRAME | FF_THREAD_SLICE;
        for (AVHWDeviceType type : ffmpeg::candidate_devices(hwaccel_)) {
            for (int i = 0;; ++i) {
                const AVCodecHWConfig* cfg = avcodec_get_hw_config(vcodec, i);
                if (!cfg) break;
                if (!(cfg->methods & AV_CODEC_HW_CONFIG_METHOD_HW_DEVICE_CTX) || cfg->device_type != type) continue;
                if (av_hwdevice_ctx_create(&hw_device_, type, nullptr, nullptr, 0) == 0) {
                    hw_pix_fmt_ = cfg->pix_fmt;
                    vdec_->hw_device_ctx = av_buffer_ref(hw_device_);
                    vdec_->opaque = this;
                    vdec_->get_format = &Builder::pick_hw_format;
                    hw_name_ = av_hwdevice_get_type_name(type);
                }
                break;
            }
            if (hw_device_) break;
        }
        err = avcodec_open2(vdec_, vcodec, nullptr);
        if (err < 0 && hw_device_) throw HardwareFailure("hardware decoder failed to open: " + error_string(err));
        if (err < 0) fail("cannot open video decoder", err);

        if (options_.audio) {
            const AVCodec* acodec = nullptr;
            aidx_ = av_find_best_stream(in_, AVMEDIA_TYPE_AUDIO, -1, vidx_, &acodec, 0);
            if (aidx_ >= 0 && acodec) {
                adec_ = avcodec_alloc_context3(acodec);
                avcodec_parameters_to_context(adec_, in_->streams[aidx_]->codecpar);
                if (avcodec_open2(adec_, acodec, nullptr) < 0) {
                    log_warn("proxy: audio decoder failed to open; the proxy will be silent");
                    avcodec_free_context(&adec_);
                    aidx_ = -1;
                }
            } else {
                aidx_ = -1;
            }
        }
        frame_ = av_frame_alloc();
        sw_frame_ = av_frame_alloc();
        packet_ = av_packet_alloc();
        out_packet_ = av_packet_alloc();
    }

    // ---- output --------------------------------------------------------------------------------

    bool open_video_encoder(const std::string& name) {
        const AVCodec* codec = avcodec_find_encoder_by_name(name.c_str());
        if (!codec) return false;
        const AVStream* vst = in_->streams[vidx_];
        const auto size = proxy_size(vst->codecpar->width, vst->codecpar->height, options_.height);
        AVCodecContext* e = avcodec_alloc_context3(codec);
        e->width = size[0];
        e->height = size[1];
        e->pix_fmt = pick_pixel_format(codec);
        e->time_base = AVRational{1, 1000};
        e->framerate = av_d2q(out_fps_, 100000);
        e->gop_size = std::max(1, static_cast<int>(std::lround(options_.keyframe_sec * out_fps_)));
        e->max_b_frames = 0;  // every frame decodable in order: fast, exact seeks
        e->sample_aspect_ratio = vst->codecpar->sample_aspect_ratio;
        e->color_range = AVCOL_RANGE_MPEG;
        e->color_primaries = vst->codecpar->color_primaries;
        e->color_trc = vst->codecpar->color_trc;
        e->colorspace = vst->codecpar->color_space;
        e->thread_count = 0;
        if (out_->oformat->flags & AVFMT_GLOBALHEADER) e->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
        const double pixels = static_cast<double>(e->width) * e->height / (854.0 * 480.0);
        const int64_t kbps = std::clamp<int64_t>(
            std::llround(quality_.kbps_480p30 * pixels * std::sqrt(out_fps_ / 30.0)), 200, 40000);
        if (name == "libx264") {
            av_opt_set(e->priv_data, "preset", "veryfast", 0);
            av_opt_set(e->priv_data, "crf", std::to_string(quality_.crf).c_str(), 0);
            e->rc_max_rate = kbps * 2000;  // cap bursts (bits/s)
            e->rc_buffer_size = static_cast<int>(kbps * 4000);
        } else {
            e->bit_rate = kbps * 1000;
            e->rc_max_rate = kbps * 2000;
            e->rc_buffer_size = static_cast<int>(kbps * 2000);
            if (name == "h264_videotoolbox") av_opt_set_int(e->priv_data, "allow_sw", 1, 0);
        }
        const int err = avcodec_open2(e, codec, nullptr);
        if (err < 0) {
            log_debug("proxy: encoder {} unavailable: {}", name, error_string(err));
            avcodec_free_context(&e);
            return false;
        }
        venc_ = e;
        encoder_name_ = name;
        return true;
    }

    void open_audio_encoder() {
        const AVCodec* codec = avcodec_find_encoder(AV_CODEC_ID_AAC);
        if (!codec) {
            log_warn("proxy: no AAC encoder; the proxy will be silent");
            return;
        }
        AVCodecContext* e = avcodec_alloc_context3(codec);
        const int src_rate = adec_->sample_rate;
        e->sample_rate = (src_rate == 22050 || src_rate == 24000 || src_rate == 32000 || src_rate == 44100 ||
                          src_rate == 48000)
                             ? src_rate
                             : 48000;
        av_channel_layout_default(&e->ch_layout, std::clamp(adec_->ch_layout.nb_channels, 1, 2));
        e->sample_fmt = AV_SAMPLE_FMT_FLTP;
        e->bit_rate = static_cast<int64_t>(quality_.audio_kbps) * 1000;
        e->time_base = AVRational{1, e->sample_rate};
        if (out_->oformat->flags & AVFMT_GLOBALHEADER) e->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
        if (avcodec_open2(e, codec, nullptr) < 0) {
            log_warn("proxy: AAC encoder failed to open; the proxy will be silent");
            avcodec_free_context(&e);
            return;
        }
        AVChannelLayout in_layout;
        if (adec_->ch_layout.order == AV_CHANNEL_ORDER_UNSPEC) {
            av_channel_layout_default(&in_layout, adec_->ch_layout.nb_channels);
        } else {
            av_channel_layout_copy(&in_layout, &adec_->ch_layout);
        }
        const int err = swr_alloc_set_opts2(&swr_, &e->ch_layout, e->sample_fmt, e->sample_rate, &in_layout,
                                            adec_->sample_fmt, adec_->sample_rate, 0, nullptr);
        av_channel_layout_uninit(&in_layout);
        if (err < 0 || swr_init(swr_) < 0) {
            log_warn("proxy: cannot resample audio; the proxy will be silent");
            avcodec_free_context(&e);
            return;
        }
        fifo_ = av_audio_fifo_alloc(e->sample_fmt, e->ch_layout.nb_channels, 1);
        aenc_ = e;
    }

    void open_output() {
        int err = avformat_alloc_output_context2(&out_, nullptr, "mp4", temp_.c_str());
        if (err < 0 || !out_) fail("cannot create proxy file", err);

        std::vector<std::string> names;
        if (options_.encoder != "auto" && !options_.encoder.empty()) names.push_back(options_.encoder);
        for (const auto& n : encoder_order()) {
            if (std::find(names.begin(), names.end(), n) == names.end()) names.push_back(n);
        }
        for (const auto& n : names) {
            if (open_video_encoder(n)) break;
            if (n == options_.encoder) log_warn("proxy: encoder '{}' is not available, choosing another", n);
        }
        if (!venc_) throw Error(ErrorCode::Unsupported, "no video encoder available for proxies");

        const AVStream* vin = in_->streams[vidx_];
        vout_ = avformat_new_stream(out_, nullptr);
        avcodec_parameters_from_context(vout_->codecpar, venc_);
        vout_->time_base = venc_->time_base;
        vout_->avg_frame_rate = venc_->framerate;
        copy_display_matrix(vin, vout_);

        if (adec_) open_audio_encoder();
        if (aenc_) {
            aout_ = avformat_new_stream(out_, nullptr);
            avcodec_parameters_from_context(aout_->codecpar, aenc_);
            aout_->time_base = aenc_->time_base;
        }

        if ((err = avio_open(&out_->pb, temp_.c_str(), AVIO_FLAG_WRITE)) < 0) fail("cannot write proxy file", err);
        AVDictionary* opts = nullptr;
        av_dict_set(&opts, "movflags", "+faststart", 0);  // index at the front: instant open and seek
        err = avformat_write_header(out_, &opts);
        av_dict_free(&opts);
        if (err < 0) fail("cannot write proxy header", err);

        scaled_ = av_frame_alloc();
        scaled_->format = venc_->pix_fmt;
        scaled_->width = venc_->width;
        scaled_->height = venc_->height;
        if ((err = av_frame_get_buffer(scaled_, 0)) < 0) fail("out of memory", err);
    }

    static void copy_display_matrix(const AVStream* in, AVStream* out) {
#if LIBAVCODEC_VERSION_INT >= AV_VERSION_INT(60, 31, 102)
        const AVPacketSideData* sd = av_packet_side_data_get(in->codecpar->coded_side_data,
                                                             in->codecpar->nb_coded_side_data, AV_PKT_DATA_DISPLAYMATRIX);
        if (!sd) return;
        auto* data = static_cast<uint8_t*>(av_memdup(sd->data, sd->size));
        if (data && !av_packet_side_data_add(&out->codecpar->coded_side_data, &out->codecpar->nb_coded_side_data,
                                              AV_PKT_DATA_DISPLAYMATRIX, data, sd->size, 0)) {
            av_free(data);
        }
#else
        size_t size = 0;
        const uint8_t* m = av_stream_get_side_data(in, AV_PKT_DATA_DISPLAYMATRIX, &size);
        if (!m) return;
        uint8_t* dst = av_stream_new_side_data(out, AV_PKT_DATA_DISPLAYMATRIX, size);
        if (dst) std::memcpy(dst, m, size);
#endif
    }

    // ---- transcoding ---------------------------------------------------------------------------

    void write_packets(AVCodecContext* enc, AVStream* st) {
        while (true) {
            const int err = avcodec_receive_packet(enc, out_packet_);
            if (err == AVERROR(EAGAIN) || err == AVERROR_EOF) return;
            if (err < 0) fail("proxy encoding failed", err);
            av_packet_rescale_ts(out_packet_, enc->time_base, st->time_base);
            out_packet_->stream_index = st->index;
            const int w = av_interleaved_write_frame(out_, out_packet_);
            if (w < 0) fail("cannot write proxy file", w);
        }
    }

    void encode_video(AVFrame* f) {
        const int err = avcodec_send_frame(venc_, f);
        if (err < 0 && err != AVERROR_EOF) fail("proxy encoding failed", err);
        write_packets(venc_, vout_);
    }

    void on_video_frame() {
        AVFrame* src = frame_;
        if (hw_device_ && frame_->format == hw_pix_fmt_) {
            av_frame_unref(sw_frame_);
            const int err = av_hwframe_transfer_data(sw_frame_, frame_, 0);
            if (err < 0) throw HardwareFailure("cannot download a hardware frame: " + error_string(err));
            src = sw_frame_;
        }
        int64_t ts = frame_->best_effort_timestamp;
        if (ts == AV_NOPTS_VALUE) ts = frame_->pts;
        const double t = ts == AV_NOPTS_VALUE ? last_t_ + 1.0 / out_fps_ : (ts - vstart_) * vtb_;
        last_t_ = t;
        // Frame-rate reduction: keep the first frame at or after each output tick.
        const double step = 1.0 / out_fps_;
        if (t + 1e-4 < next_t_) return;
        next_t_ = std::max(next_t_ + step, std::floor((t + 1e-4) / step) * step + step);

        const bool downscale = scaled_->width < src->width / 2;
        sws_ = sws_getCachedContext(sws_, src->width, src->height, static_cast<AVPixelFormat>(src->format),
                                    scaled_->width, scaled_->height, static_cast<AVPixelFormat>(scaled_->format),
                                    downscale ? SWS_AREA : SWS_BILINEAR, nullptr, nullptr, nullptr);
        if (!sws_) throw Error(ErrorCode::Decode, "cannot create proxy scaler");
        int err = av_frame_make_writable(scaled_);
        if (err < 0) fail("out of memory", err);
        sws_scale(sws_, src->data, src->linesize, 0, src->height, scaled_->data, scaled_->linesize);
        int64_t pts = std::llround(std::max(0.0, t) * 1000.0);
        if (pts <= last_pts_) pts = last_pts_ + 1;
        last_pts_ = pts;
        scaled_->pts = pts;
        encode_video(scaled_);

        if (on_progress_ && duration_ > 0) {
            const int pct = static_cast<int>(std::clamp(t / duration_, 0.0, 1.0) * 100);
            if (pct != last_pct_) on_progress_((last_pct_ = pct) / 100.0);
        }
    }

    void drain_video() {
        while (true) {
            const int err = avcodec_receive_frame(vdec_, frame_);
            if (err == AVERROR(EAGAIN) || err == AVERROR_EOF) return;
            if (err < 0) {
                if (hw_device_) throw HardwareFailure("hardware decoder failed: " + error_string(err));
                fail("decode error", err);
            }
            on_video_frame();
            av_frame_unref(frame_);
        }
    }

    void push_audio(const uint8_t** data, int samples) {
        const int max_out = swr_get_out_samples(swr_, samples);
        if (max_out <= 0) return;
        uint8_t** buf = nullptr;
        if (av_samples_alloc_array_and_samples(&buf, nullptr, aenc_->ch_layout.nb_channels, max_out,
                                               aenc_->sample_fmt, 0) < 0) {
            throw Error(ErrorCode::Internal, "out of memory");
        }
        const int n = swr_convert(swr_, buf, max_out, data, samples);
        if (n > 0) av_audio_fifo_write(fifo_, reinterpret_cast<void**>(buf), n);
        av_freep(&buf[0]);
        av_freep(&buf);
    }

    void encode_audio_fifo(bool flush) {
        const int frame_size = aenc_->frame_size > 0 ? aenc_->frame_size : 1024;
        while (av_audio_fifo_size(fifo_) >= frame_size || (flush && av_audio_fifo_size(fifo_) > 0)) {
            const int n = std::min(frame_size, av_audio_fifo_size(fifo_));
            av_frame_free(&audio_frame_);
            audio_frame_ = av_frame_alloc();
            audio_frame_->nb_samples = n;
            audio_frame_->format = aenc_->sample_fmt;
            audio_frame_->sample_rate = aenc_->sample_rate;
            av_channel_layout_copy(&audio_frame_->ch_layout, &aenc_->ch_layout);
            if (av_frame_get_buffer(audio_frame_, 0) < 0) throw Error(ErrorCode::Internal, "out of memory");
            av_audio_fifo_read(fifo_, reinterpret_cast<void**>(audio_frame_->data), n);
            audio_frame_->pts = audio_pts_;
            audio_pts_ += n;
            const int err = avcodec_send_frame(aenc_, audio_frame_);
            if (err < 0) fail("proxy audio encoding failed", err);
            write_packets(aenc_, aout_);
        }
    }

    void drain_audio() {
        while (true) {
            const int err = avcodec_receive_frame(adec_, frame_);
            if (err < 0) return;  // EAGAIN, EOF or a damaged packet: audio is best effort
            if (audio_pts_ < 0) {
                // Align the proxy's audio with the video timeline (both start at the video's start).
                const AVStream* ast = in_->streams[aidx_];
                const int64_t ts = frame_->best_effort_timestamp != AV_NOPTS_VALUE ? frame_->best_effort_timestamp : 0;
                const double t = ts * av_q2d(ast->time_base) - vstart_ * vtb_;
                audio_pts_ = std::max<int64_t>(0, std::llround(t * aenc_->sample_rate));
            }
            push_audio(const_cast<const uint8_t**>(frame_->extended_data), frame_->nb_samples);
            av_frame_unref(frame_);
            encode_audio_fifo(false);
        }
    }

    void transcode() {
        while (true) {
            cancel_.throw_if_cancelled();
            int err = av_read_frame(in_, packet_);
            if (err == AVERROR_EOF) break;
            if (err < 0) fail("read error", err);
            if (packet_->stream_index == vidx_) {
                err = avcodec_send_packet(vdec_, packet_);
                if (err < 0 && err != AVERROR(EAGAIN) && err != AVERROR_INVALIDDATA) {
                    av_packet_unref(packet_);
                    if (hw_device_) throw HardwareFailure("hardware decoder failed: " + error_string(err));
                    fail("decode error", err);
                }
                drain_video();
            } else if (aenc_ && packet_->stream_index == aidx_) {
                if (avcodec_send_packet(adec_, packet_) >= 0) drain_audio();
            }
            av_packet_unref(packet_);
        }
        avcodec_send_packet(vdec_, nullptr);
        drain_video();
        encode_video(nullptr);
        if (aenc_) {
            avcodec_send_packet(adec_, nullptr);
            drain_audio();
            if (audio_pts_ < 0) audio_pts_ = 0;
            push_audio(nullptr, 0);  // resampler tail
            encode_audio_fifo(true);
            avcodec_send_frame(aenc_, nullptr);
            write_packets(aenc_, aout_);
        }
        const int err = av_write_trailer(out_);
        if (err < 0) fail("cannot finish proxy file", err);
        if (last_pts_ < 0) throw Error(ErrorCode::Decode, "no frames could be decoded from the video");
    }

    std::string input_, temp_;
    ProxyOptions options_;
    std::string hwaccel_;
    const ProgressCallback& on_progress_;
    const CancelToken& cancel_;
    Quality quality_;

    AVFormatContext* in_ = nullptr;
    AVFormatContext* out_ = nullptr;
    AVCodecContext* vdec_ = nullptr;
    AVCodecContext* adec_ = nullptr;
    AVCodecContext* venc_ = nullptr;
    AVCodecContext* aenc_ = nullptr;
    AVStream* vout_ = nullptr;
    AVStream* aout_ = nullptr;
    AVBufferRef* hw_device_ = nullptr;
    AVPixelFormat hw_pix_fmt_ = AV_PIX_FMT_NONE;
    std::string hw_name_;
    std::string encoder_name_;
    AVFrame* frame_ = nullptr;
    AVFrame* sw_frame_ = nullptr;
    AVFrame* scaled_ = nullptr;
    AVFrame* audio_frame_ = nullptr;
    AVPacket* packet_ = nullptr;
    AVPacket* out_packet_ = nullptr;
    SwsContext* sws_ = nullptr;
    SwrContext* swr_ = nullptr;
    AVAudioFifo* fifo_ = nullptr;
    int vidx_ = -1;
    int aidx_ = -1;
    double vtb_ = 0;
    int64_t vstart_ = 0;
    double duration_ = 0;
    double out_fps_ = 30;
    double next_t_ = 0;  // next output tick (seconds)
    double last_t_ = 0;
    int64_t last_pts_ = -1;
    int64_t audio_pts_ = -1;
    int last_pct_ = -1;
};

}  // namespace

Json ProxyInfo::to_json() const {
    return Json{{"width", width},       {"height", height}, {"fps", fps},           {"has_audio", has_audio},
                {"encoder", encoder},   {"bytes", bytes},   {"signature", signature}, {"build_sec", build_sec}};
}

ProxyInfo ProxyInfo::from_json(const Json& j) {
    ProxyInfo p;
    p.width = get_or(j, "width", 0);
    p.height = get_or(j, "height", 0);
    p.fps = get_or(j, "fps", 0.0);
    p.has_audio = get_or(j, "has_audio", false);
    p.encoder = get_or<std::string>(j, "encoder", "");
    p.bytes = get_or<int64_t>(j, "bytes", 0);
    p.signature = get_or<std::string>(j, "signature", "");
    p.build_sec = get_or(j, "build_sec", 0.0);
    return p;
}

std::string proxy_signature(const ProxyOptions& o) {
    return std::format("h{}-f{}-{}-a{}-{}-k{}", o.height, o.max_fps, o.quality, o.audio ? 1 : 0, o.encoder,
                       o.keyframe_sec);
}

bool proxy_worthwhile(const VideoInfo& source, const ProxyOptions& o) {
    const int shortest = std::min(source.width, source.height);
    if (shortest <= 0) return true;  // unknown: build it
    if (shortest > o.height + 16) return true;
    if (o.max_fps > 0 && source.fps > o.max_fps * 1.2) return true;
    // Codecs that are slow to decode or seek even at small sizes.
    return source.video_codec != "h264";
}

std::vector<std::string> available_proxy_encoders() {
    std::vector<std::string> out;
    for (const auto& n : encoder_order()) {
        if (avcodec_find_encoder_by_name(n.c_str())) out.push_back(n);
    }
    return out;
}

ProxyInfo build_proxy(const fs::path& input, const fs::path& output, const ProxyOptions& options,
                      const std::string& hwaccel, const ProgressCallback& on_progress, const CancelToken& cancel) {
    ffmpeg::install_logging();
    const auto started = std::chrono::steady_clock::now();
    fs::create_directories(output.parent_path());
    const fs::path temp = output.parent_path() / (output.stem().string() + ".partial.mp4");
    auto attempt = [&](const std::string& hw) {
        try {
            Builder b(input, temp, options, hw, on_progress, cancel);
            return b.run();
        } catch (...) {
            std::error_code ec;
            fs::remove(temp, ec);
            throw;
        }
    };
    ProxyInfo info;
    try {
        info = attempt(hwaccel);
    } catch (const HardwareFailure& e) {
        log_warn("proxy: {}; building in software", e.what());
        info = attempt("none");
    }
    std::error_code ec;
    fs::rename(temp, output, ec);
    if (ec) {
        fs::remove(temp, ec);
        throw Error(ErrorCode::Io, "cannot save proxy file: " + path_to_utf8(output));
    }
    info.bytes = static_cast<int64_t>(fs::file_size(output, ec));
    info.signature = proxy_signature(options);
    info.build_sec = std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
    log_info("proxy: {}x{} @ {:.0f} fps, {} ({:.1f} MB) in {:.1f} s", info.width, info.height, info.fps, info.encoder,
             info.bytes / 1e6, info.build_sec);
    return info;
}

}  // namespace emai
