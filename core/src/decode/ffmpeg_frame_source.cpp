#include "decode/ffmpeg_frame_source.h"

#include <algorithm>
#include <cmath>
#include <format>
#include <limits>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/display.h>
#include <libavutil/hwcontext.h>
#include <libavutil/imgutils.h>
#include <libavutil/channel_layout.h>
#include <libavutil/opt.h>
#include <libavutil/pixdesc.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>
}

#include "common/error.h"
#include "decode/ffmpeg_common.h"
#include "common/log.h"

#include <cstdio>
#include <mutex>

namespace emai {
namespace {

using ffmpeg::candidate_devices;
using ffmpeg::display_rotation_turns;
std::string av_error(int err) { return ffmpeg::error_string(err); }
void install_av_logging() { ffmpeg::install_logging(); }

}  // namespace

struct FfmpegFrameSource::Impl {
    std::string hwaccel;
    AVFormatContext* fmt = nullptr;
    AVCodecContext* dec = nullptr;
    AVBufferRef* hw_device = nullptr;
    AVPixelFormat hw_pix_fmt = AV_PIX_FMT_NONE;
    AVPacket* pkt = nullptr;
    AVFrame* frame = nullptr;
    AVFrame* sw_frame = nullptr;
    SwsContext* sws = nullptr;
    int stream_index = -1;
    int rotation_turns = 0;
    int64_t start_pts = 0;
    double time_base = 0;
    bool eof_sent = false;
    // True from open() until the first packet is read: the reader is at the start, and
    // some demuxers (image2 for still images) cannot seek back there after probing.
    bool at_start = false;
    // A single still image (FFmpeg's image readers): every time maps to its one frame, and
    // it is rewound by reopening because those readers cannot seek.
    bool still = false;
    VideoInfo info;

    const AVCodec* codec = nullptr;
    AVDiscard skip = AVDISCARD_DEFAULT;  // survives decoder re-creation
    bool hw_frame_ready = false;         // sw_frame holds the download of the current hardware frame
    std::string hw_name;                 // active hardware decoder ("" = software)
    // Where decoding resumes after the hardware decoder fails mid-stream.
    double last_seek_t = 0;
    double last_frame_t = -1;
    size_t frames_since_seek = 0;
    double drop_before = -1;  // frames earlier than this were already delivered

    ~Impl() { close(); }

    void close() {
        if (sws) sws_freeContext(sws);
        sws = nullptr;
        av_frame_free(&frame);
        av_frame_free(&sw_frame);
        av_packet_free(&pkt);
        avcodec_free_context(&dec);
        av_buffer_unref(&hw_device);
        if (fmt) avformat_close_input(&fmt);
        stream_index = -1;
    }

    static AVPixelFormat pick_hw_format(AVCodecContext* ctx, const AVPixelFormat* fmts) {
        const auto* self = static_cast<const Impl*>(ctx->opaque);
        for (const AVPixelFormat* p = fmts; *p != AV_PIX_FMT_NONE; ++p) {
            if (*p == self->hw_pix_fmt) return *p;
        }
        return fmts[0];  // software fallback
    }

    void try_hw(const AVCodec* codec) {
        for (AVHWDeviceType type : candidate_devices(hwaccel)) {
            for (int i = 0;; ++i) {
                const AVCodecHWConfig* cfg = avcodec_get_hw_config(codec, i);
                if (!cfg) break;
                if ((cfg->methods & AV_CODEC_HW_CONFIG_METHOD_HW_DEVICE_CTX) && cfg->device_type == type) {
                    if (av_hwdevice_ctx_create(&hw_device, type, nullptr, nullptr, 0) == 0) {
                        hw_pix_fmt = cfg->pix_fmt;
                        dec->hw_device_ctx = av_buffer_ref(hw_device);
                        dec->opaque = this;
                        dec->get_format = &Impl::pick_hw_format;
                        hw_name = av_hwdevice_get_type_name(type);
                        log_info("hardware decoding: {}", hw_name);
                        return;
                    }
                }
            }
        }
    }

    VideoInfo open(const fs::path& path) {
        close();
        const std::string p = path_to_utf8(path);
        int err = avformat_open_input(&fmt, p.c_str(), nullptr, nullptr);
        if (err < 0) throw Error(ErrorCode::Decode, "cannot open video '" + p + "': " + av_error(err));
        err = avformat_find_stream_info(fmt, nullptr);
        if (err < 0) throw Error(ErrorCode::Decode, "cannot read stream info: " + av_error(err));

        const AVCodec* codec = nullptr;
        stream_index = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, &codec, 0);
        if (stream_index < 0 || !codec) throw Error(ErrorCode::Decode, "no decodable video stream in '" + p + "'");
        AVStream* st = fmt->streams[stream_index];

        this->codec = codec;
        skip = AVDISCARD_DEFAULT;
        open_decoder(/*use_hw=*/true);

        pkt = av_packet_alloc();
        frame = av_frame_alloc();
        sw_frame = av_frame_alloc();
        time_base = av_q2d(st->time_base);
        start_pts = st->start_time != AV_NOPTS_VALUE ? st->start_time : 0;
        rotation_turns = display_rotation_turns(st);
        eof_sent = false;

        info = {};
        info.path = p;
        info.container = fmt->iformat && fmt->iformat->name ? fmt->iformat->name : "";
        info.video_codec = codec->name ? codec->name : "";
        const AVRational fr = av_guess_frame_rate(fmt, st, nullptr);
        info.fps = fr.num > 0 && fr.den > 0 ? av_q2d(fr) : 0.0;
        if (st->duration != AV_NOPTS_VALUE && st->duration > 0) {
            info.duration_sec = st->duration * time_base;
        } else if (fmt->duration != AV_NOPTS_VALUE && fmt->duration > 0) {
            info.duration_sec = static_cast<double>(fmt->duration) / AV_TIME_BASE;
        }
        const bool swap = rotation_turns % 2 == 1;
        info.width = swap ? st->codecpar->height : st->codecpar->width;
        info.height = swap ? st->codecpar->width : st->codecpar->height;
        info.frame_count = st->nb_frames > 0 ? st->nb_frames : static_cast<int64_t>(info.duration_sec * info.fps);
        info.has_audio = av_find_best_stream(fmt, AVMEDIA_TYPE_AUDIO, -1, -1, nullptr, 0) >= 0;
        // image2 (file patterns) and the *_pipe readers (jpeg_pipe, png_pipe, webp_pipe, ...)
        // hold one picture; their reported duration (e.g. one frame at 25 fps) is not real.
        const std::string_view demuxer = info.container;
        still = demuxer == "image2" || (demuxer.size() > 5 && demuxer.ends_with("_pipe"));
        if (still) {
            info.is_image = true;
            info.duration_sec = 0;
            info.frame_count = 1;
        }
        at_start = true;
        return info;
    }

    void open_decoder(bool use_hw) {
        AVStream* st = fmt->streams[stream_index];
        avcodec_free_context(&dec);
        av_buffer_unref(&hw_device);
        hw_pix_fmt = AV_PIX_FMT_NONE;
        hw_name.clear();
        dec = avcodec_alloc_context3(codec);
        avcodec_parameters_to_context(dec, st->codecpar);
        dec->thread_count = 0;
        dec->thread_type = FF_THREAD_FRAME | FF_THREAD_SLICE;
        if (use_hw) try_hw(codec);
        int err = avcodec_open2(dec, codec, nullptr);
        if (err < 0 && hw_device) {
            log_warn("hardware decoder failed to open ({}), using software", av_error(err));
            open_decoder(false);
            return;
        }
        if (err < 0) throw Error(ErrorCode::Decode, "cannot open decoder: " + av_error(err));
        dec->skip_frame = skip;
    }

    void set_skip(AVDiscard d) {
        skip = d;
        if (dec) dec->skip_frame = d;
    }

    // The hardware decoder failed mid-stream (seen with VideoToolbox on 4K HEVC after
    // seeks): continue in software from where decoding stood, without repeating frames.
    void fall_back_to_software(const std::string& reason) {
        log_warn("hardware decoder ({}) failed: {}; continuing with software decoding", hw_name, reason);
        const bool resume_after_frame = frames_since_seek > 0;
        const double resume = resume_after_frame ? last_frame_t : last_seek_t;
        open_decoder(false);
        hwaccel = "none";  // stay in software for the rest of this source's life
        seek(resume);
        drop_before = resume_after_frame ? resume + 1e-6 : -1;
    }

    std::string where() const {
        const double t = frames_since_seek > 0 ? last_frame_t : last_seek_t;
        return std::format(" ({} decoding near {:.1f} s)", hw_name.empty() ? "software" : hw_name, t);
    }

    void require_open() const {
        if (!fmt || !dec) throw Error(ErrorCode::InvalidArgument, "frame source is not open");
    }

    // Decode the next frame into `frame`; false at end of stream. Pixels are read with
    // current(), which downloads hardware frames only when they are actually used.
    bool next_frame() {
        while (true) {
            bool got = false;
            try {
                got = next_frame_once();
            } catch (const Error& e) {
                if (hw_name.empty()) throw;
                fall_back_to_software(e.what());
                continue;
            }
            if (!got) return false;
            const double t = frame_time();
            if (drop_before >= 0 && t >= 0 && t < drop_before) continue;  // re-decoded after a fallback
            drop_before = -1;
            last_frame_t = t;
            ++frames_since_seek;
            return true;
        }
    }

    bool next_frame_once() {
        while (true) {
            int err = avcodec_receive_frame(dec, frame);
            if (err == 0) {
                hw_frame_ready = false;
                return true;
            }
            if (err == AVERROR_EOF) return false;
            if (err != AVERROR(EAGAIN)) throw Error(ErrorCode::Decode, "decode error" + where() + ": " + av_error(err));
            if (eof_sent) return false;

            err = av_read_frame(fmt, pkt);
            at_start = false;
            if (err == AVERROR_EOF) {
                avcodec_send_packet(dec, nullptr);
                eof_sent = true;
                continue;
            }
            if (err < 0) throw Error(ErrorCode::Decode, "read error" + where() + ": " + av_error(err));
            if (pkt->stream_index == stream_index) {
                err = avcodec_send_packet(dec, pkt);
                if (err < 0 && err != AVERROR(EAGAIN) && err != AVERROR_INVALIDDATA) {
                    av_packet_unref(pkt);
                    throw Error(ErrorCode::Decode, "decode error" + where() + ": " + av_error(err));
                }
            }
            av_packet_unref(pkt);
        }
    }

    // Pixels of the current frame; a hardware frame is downloaded here, once, and only
    // for frames that are used (a 4K download costs milliseconds; most frames are skipped).
    const AVFrame* current() {
        if (frame->format != hw_pix_fmt || hw_pix_fmt == AV_PIX_FMT_NONE) return frame;
        if (!hw_frame_ready) {
            av_frame_unref(sw_frame);
            if (const int err = av_hwframe_transfer_data(sw_frame, frame, 0); err < 0) {
                // Re-decode this frame in software and return its pixels instead.
                const double want = frame_time();
                fall_back_to_software("failed to download a frame: " + av_error(err));
                seek(want);
                while (next_frame_once()) {
                    const double t = frame_time();
                    if (t < 0 || t + 1e-6 >= want) {
                        last_frame_t = t;
                        ++frames_since_seek;
                        return frame;
                    }
                }
                throw Error(ErrorCode::Decode, "frame lost after a hardware decoder failure" + where());
            }
            sw_frame->pts = frame->pts;
            sw_frame->best_effort_timestamp = frame->best_effort_timestamp;
            hw_frame_ready = true;
        }
        return sw_frame;
    }

    double frame_time() const {
        int64_t ts = frame->best_effort_timestamp;
        if (ts == AV_NOPTS_VALUE) ts = frame->pts;
        if (ts == AV_NOPTS_VALUE) return -1.0;
        return (ts - start_pts) * time_base;
    }

    ImageRGB8 convert(const AVFrame* f, const StreamSpec& spec) {
        const bool swap = rotation_turns % 2 == 1;
        // Target size in display orientation, then map back to coded orientation for sws.
        int dw, dh;
        if (spec.exact_width > 0 && spec.exact_height > 0) {
            dw = spec.exact_width;
            dh = spec.exact_height;
        } else {
            const auto s = fit_size(swap ? f->height : f->width, swap ? f->width : f->height, spec.max_side);
            dw = s[0];
            dh = s[1];
        }
        const int cw = swap ? dh : dw;
        const int ch = swap ? dw : dh;
        const bool downscale = cw < f->width / 2;
        sws = sws_getCachedContext(sws, f->width, f->height, static_cast<AVPixelFormat>(f->format), cw, ch,
                                   AV_PIX_FMT_RGB24, downscale ? SWS_AREA : SWS_BILINEAR, nullptr, nullptr, nullptr);
        if (!sws) throw Error(ErrorCode::Decode, "cannot create colour converter");
        ImageRGB8 img(cw, ch);
        uint8_t* dst[4] = {img.pixels.data(), nullptr, nullptr, nullptr};
        int dst_stride[4] = {cw * 3, 0, 0, 0};
        sws_scale(sws, f->data, f->linesize, 0, f->height, dst, dst_stride);
        return rotation_turns ? rotate_quarter_turns(img, rotation_turns) : img;
    }

    void seek(double t) {
        if (at_start && (still || t <= 1e-6)) return;  // already there (and still images cannot seek)
        if (still) {
            const std::string path = info.path;
            open(path_from_utf8(path));  // rewind
            return;
        }
        const int64_t ts = start_pts + static_cast<int64_t>(std::max(0.0, t) / time_base);
        av_seek_frame(fmt, stream_index, ts, AVSEEK_FLAG_BACKWARD);
        avcodec_flush_buffers(dec);
        eof_sent = false;
        last_seek_t = t;
        frames_since_seek = 0;
        drop_before = -1;
    }
};

FfmpegFrameSource::FfmpegFrameSource(std::string hwaccel) : impl_(std::make_unique<Impl>()) {
    install_av_logging();
    impl_->hwaccel = std::move(hwaccel);
}

FfmpegFrameSource::~FfmpegFrameSource() = default;

VideoInfo FfmpegFrameSource::open(const fs::path& path) { return impl_->open(path); }

void FfmpegFrameSource::decode(const std::vector<StreamSpec>& streams, const FrameCallback& on_frame,
                               const ProgressCallback& on_progress, const CancelToken& cancel) {
    Impl& m = *impl_;
    m.require_open();
    m.seek(0.0);

    // When every consumer samples far below the native rate, skip decoding of
    // non-reference frames (roughly halves decode time; timestamps stay exact).
    double max_fps = 0;
    for (const StreamSpec& s : streams) max_fps = std::max(max_fps, s.fps);
    m.set_skip((m.info.fps > 0 && max_fps * 4 <= m.info.fps) ? AVDISCARD_NONREF : AVDISCARD_DEFAULT);

    std::vector<double> next_t(streams.size(), 0.0);
    std::vector<int64_t> counters(streams.size(), 0);
    const double duration = m.info.duration_sec;
    int last_pct = -1;
    double last_t = 0.0;

    while (m.next_frame()) {
        cancel.throw_if_cancelled();
        double t = m.frame_time();
        if (t < 0) t = last_t;  // missing timestamp: reuse previous
        last_t = t;
        for (size_t s = 0; s < streams.size(); ++s) {
            const double step = 1.0 / std::max(1e-3, streams[s].fps);
            if (t + 1e-4 < next_t[s]) continue;
            Frame f;
            f.stream = static_cast<int>(s);
            f.index = counters[s]++;
            f.time_sec = t;
            f.image = m.convert(m.current(), streams[s]);
            on_frame(std::move(f));
            do {
                next_t[s] += step;
            } while (next_t[s] <= t + 1e-4);
        }
        if (on_progress && duration > 0) {
            const int pct = static_cast<int>(std::clamp(t / duration, 0.0, 1.0) * 100.0);
            if (pct != last_pct) {
                last_pct = pct;
                on_progress(pct / 100.0);
            }
        }
    }
    m.set_skip(AVDISCARD_DEFAULT);
    if (on_progress) on_progress(1.0);
}

std::vector<Frame> FfmpegFrameSource::grab(const std::vector<double>& times_sec, int max_side,
                                           const CancelToken& cancel) {
    Impl& m = *impl_;
    m.require_open();
    std::vector<Frame> out;
    if (times_sec.empty()) return out;
    StreamSpec spec;
    spec.max_side = max_side;
    // At 30 fps and above, decoding only reference frames on the way to each target is
    // several times faster (4K60 especially); the frame returned is at most a few
    // frames later than requested.
    const AVDiscard saved_skip = m.skip;
    if (m.info.fps >= 30) m.set_skip(AVDISCARD_NONREF);
    struct Restore {
        Impl& m;
        AVDiscard skip;
        ~Restore() { m.set_skip(skip); }
    } restore{m, saved_skip};

    double decoded_t = std::numeric_limits<double>::infinity();  // time of the last decoded frame
    bool have_frame = false;
    ImageRGB8 prev_img;
    double prev_t = 0;
    for (size_t i = 0; i < times_sec.size(); ++i) {
        cancel.throw_if_cancelled();
        const double target = m.still ? 0.0 : times_sec[i];
        // Re-seek when going backwards or jumping far ahead; otherwise keep decoding forward.
        if (!have_frame || target < decoded_t - 1e-3 || target > decoded_t + 8.0) {
            m.seek(target);
            have_frame = false;
            prev_img = {};
        }
        bool found = false;
        if (have_frame && decoded_t + 1e-3 >= target) {
            out.push_back({0, static_cast<int64_t>(i), prev_t, prev_img});
            continue;
        }
        while (m.next_frame()) {
            double t = m.frame_time();
            if (t < 0) t = target;
            decoded_t = t;
            have_frame = true;
            if (t + 1e-3 >= target) {
                prev_img = m.convert(m.current(), spec);
                prev_t = t;
                out.push_back({0, static_cast<int64_t>(i), t, prev_img});
                found = true;
                break;
            }
        }
        if (!found) {
            // Past the end of the stream: reuse the last decoded frame when available.
            if (!prev_img.empty()) out.push_back({0, static_cast<int64_t>(i), prev_t, prev_img});
            have_frame = false;
        }
    }
    return out;
}

std::vector<float> FfmpegFrameSource::decode_audio(int sample_rate, const ProgressCallback& on_progress,
                                                   const CancelToken& cancel) {
    Impl& m = *impl_;
    m.require_open();
    // A separate demuxer so audio decoding never disturbs the video decoder state.
    return decode_audio_file(path_from_utf8(m.info.path), sample_rate, on_progress, cancel, m.info.duration_sec);
}

std::vector<float> decode_audio_file(const fs::path& path, int sample_rate, const ProgressCallback& on_progress,
                                     const CancelToken& cancel, double duration_sec) {
    const std::string p = path_to_utf8(path);
    AVFormatContext* fmt = nullptr;
    if (avformat_open_input(&fmt, p.c_str(), nullptr, nullptr) < 0) {
        throw Error(ErrorCode::Decode, "cannot open '" + p + "' for audio");
    }
    struct Guard {
        AVFormatContext*& f;
        AVCodecContext* dec = nullptr;
        SwrContext* swr = nullptr;
        AVPacket* pkt = nullptr;
        AVFrame* frame = nullptr;
        ~Guard() {
            av_frame_free(&frame);
            av_packet_free(&pkt);
            swr_free(&swr);
            avcodec_free_context(&dec);
            avformat_close_input(&f);
        }
    } g{fmt};
    avformat_find_stream_info(fmt, nullptr);
    const AVCodec* codec = nullptr;
    const int idx = av_find_best_stream(fmt, AVMEDIA_TYPE_AUDIO, -1, -1, &codec, 0);
    if (idx < 0 || !codec) return {};
    AVStream* st = fmt->streams[idx];
    g.dec = avcodec_alloc_context3(codec);
    avcodec_parameters_to_context(g.dec, st->codecpar);
    if (avcodec_open2(g.dec, codec, nullptr) < 0) throw Error(ErrorCode::Decode, "cannot open audio decoder");

    AVChannelLayout mono;
    av_channel_layout_default(&mono, 1);
    if (swr_alloc_set_opts2(&g.swr, &mono, AV_SAMPLE_FMT_FLT, sample_rate, &g.dec->ch_layout, g.dec->sample_fmt,
                            g.dec->sample_rate, 0, nullptr) < 0 ||
        swr_init(g.swr) < 0) {
        throw Error(ErrorCode::Decode, "cannot create audio resampler");
    }
    g.pkt = av_packet_alloc();
    g.frame = av_frame_alloc();
    std::vector<float> pcm;
    const double duration = duration_sec > 0                                         ? duration_sec
                            : fmt->duration != AV_NOPTS_VALUE && fmt->duration > 0 ? static_cast<double>(fmt->duration) / AV_TIME_BASE
                                                                                   : 0.0;
    // One allocation of the expected size instead of repeated doubling (1 h at 16 kHz = 230 MB).
    if (duration > 0) pcm.reserve(static_cast<size_t>((duration + 1.0) * sample_rate));
    int last_pct = -1;

    auto drain = [&] {
        while (true) {
            const int err = avcodec_receive_frame(g.dec, g.frame);
            if (err == AVERROR(EAGAIN) || err == AVERROR_EOF) return;
            if (err < 0) throw Error(ErrorCode::Decode, "audio decode error: " + av_error(err));
            const int max_out = swr_get_out_samples(g.swr, g.frame->nb_samples);
            const size_t offset = pcm.size();
            pcm.resize(offset + static_cast<size_t>(std::max(0, max_out)));
            uint8_t* out[1] = {reinterpret_cast<uint8_t*>(pcm.data() + offset)};
            const int n = swr_convert(g.swr, out, max_out, const_cast<const uint8_t**>(g.frame->extended_data),
                                      g.frame->nb_samples);
            pcm.resize(offset + static_cast<size_t>(std::max(0, n)));
            av_frame_unref(g.frame);
        }
    };
    while (av_read_frame(fmt, g.pkt) >= 0) {
        cancel.throw_if_cancelled();
        if (g.pkt->stream_index == idx && avcodec_send_packet(g.dec, g.pkt) >= 0) drain();
        av_packet_unref(g.pkt);
        if (on_progress && duration > 0) {
            const int pct = static_cast<int>(std::min(1.0, pcm.size() / (duration * sample_rate)) * 100);
            if (pct != last_pct) on_progress((last_pct = pct) / 100.0);
        }
    }
    avcodec_send_packet(g.dec, nullptr);
    drain();
    // Flush the samples still buffered in the resampler.
    while (true) {
        const int max_out = swr_get_out_samples(g.swr, 0);
        if (max_out <= 0) break;
        const size_t offset = pcm.size();
        pcm.resize(offset + static_cast<size_t>(max_out));
        uint8_t* out[1] = {reinterpret_cast<uint8_t*>(pcm.data() + offset)};
        const int n = swr_convert(g.swr, out, max_out, nullptr, 0);
        pcm.resize(offset + static_cast<size_t>(std::max(0, n)));
        if (n <= 0) break;
    }
    if (pcm.capacity() > pcm.size() + pcm.size() / 8) pcm.shrink_to_fit();
    return pcm;
}

Json VideoInfo::to_json() const {
    return Json{{"path", path},       {"container", container}, {"video_codec", video_codec},
                {"duration_sec", duration_sec}, {"fps", fps},   {"width", width},
                {"height", height},   {"frame_count", frame_count}, {"has_audio", has_audio},
                {"is_image", is_image}};
}

}  // namespace emai
